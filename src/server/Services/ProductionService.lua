-- 제작 세션과 서버 점수 계산 (DEVELOPMENT_PLAN.md 4장 "서버 검증")
-- 클라이언트는 단계마다 시각과 측정값, 표본(최대 60개)만 보낸다.
-- 서버는 세션 ID, 단계 순서, 최소/최대 시간을 확인하고, 표본이 있으면 비율을 다시 계산한 뒤
-- 공유 Scoring 공식으로 점수를 낸다. 클라이언트 점수는 받지 않는다. (Phase 1: 저장 없음)

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("DalgonaConfig"))
local Scoring = require(Shared:WaitForChild("Scoring"))
local ShapeCatalog = require(Shared:WaitForChild("ShapeCatalog"))
local PpopgiRules = require(Shared:WaitForChild("PpopgiRules"))
local WorkstationBuilder = require(script.Parent:WaitForChild("WorkstationBuilder"))

local COAL_PER_MAKE = 0.1 -- 연탄 1장으로 10번 만듦

local ProductionService = {}

-- 저장·가게(Phase 2) 연결: canStart(player, shape) -> ok, 이유 / onStart(player, shape) 세션 열림(젓가락) /
-- onResult(player, shape, result) -> 보상 / mods(player) -> { stove = 화로 Lv, presser = 누르개 Lv } (장비 업그레이드, Phase 4)
ProductionService.hooks = {}
local STOVE_BAND = 0.08 -- GrowthConfig.StoveBandPerLevel 과 같은 값 (서버만 씀)
local STOVE_MAX = 5 -- 화로 최고 단계 = 가스화로 (GrowthConfig: #Upgrades.stove.costs + 1)
local PRESSER_BAND = 0.08

local sessions = {} -- [player] = { id, t0, lastStart }
local ppopgiOpen = {} -- [player] = { t, shape } 제출이 끝나고 뽑기를 할 수 있는 달고나 (15번, 2026-11-20)
local PPOPGI_WINDOW = 150 -- 제출 뒤 이 안에 뽑기 결과를 보내야 함 (결과 연출 + 뽑기 최대 75초)

-- 이 플레이어가 쓰는 작업대 (17b: 내 가게 작업대, hooks.workstation = PlotService.workstation)
local function workstationOf(player)
	if ProductionService.hooks.workstation then
		return ProductionService.hooks.workstation(player)
	end
	return workspace:FindFirstChild("DalgonaWorkstation")
end

local function num(v, lo, hi, default)
	if type(v) ~= "number" or v ~= v then
		return default
	end
	return math.clamp(v, lo, hi)
end

-- 각 단계에서 받을 숫자 필드: { 이름, 최소, 최대, 기본값 }
local FIELDS = {
	sugar = { { "white", 0, 3, 0 }, { "brown", 0, 1, 0 }, { "spill", 0, 10, 10 } },
	melt = { { "green", 0, 1, 0 }, { "tempOk", 0, 1, 0 }, { "scorch", 0, 5, 5 }, { "burn", 0, 1, 1 } },
	soda = { { "delay", 0, 120, 120 }, { "amount", 0, 3, 0 }, { "fastFrac", 0, 1, 0 }, { "puff", 0, 1, 0 } },
	pour = { { "dist", 0, 10, 10 }, { "remain", 0, 1, 1 }, { "spread", 1, 5, 1 }, { "round", 0, 1, 1 } },
	press = {},
	bread = { { "amount", 0, 2, 0 } }, -- 달고나빵: 누르기·모양 찍기 대신 설탕 뿌리기 (2026-11-27)
	stamp = { { "dist", 0, 10, 10 }, { "angle", -180, 180, 180 }, { "hold", 0, 10, 10 }, { "skipped", 0, 1, 0 } }, -- skipped: 틀을 안 찍고 끝냄 (2026-11-20)
}

-- 표본으로 비율 다시 계산: 표본 = { zone(1 느림, 2 적당, 3 빠름), temp }
local function recomputeMelt(rec, samples, bandMul)
	if type(samples) ~= "table" or #samples < 5 then
		return
	end
	local n, green, ok, counted = 0, 0, 0, 0
	local started = false
	-- 화로 업그레이드: 적정 온도 구간을 가운데 기준으로 넓힘
	local mid = (Config.Melt.tempLow + Config.Melt.tempHigh) / 2
	local half = (Config.Melt.tempHigh - Config.Melt.tempLow) / 2 * (bandMul or 1)
	local okLow, okHigh = mid - half, mid + half
	for i, s in ipairs(samples) do
		if i > Config.Server.maxSamples then
			break
		end
		if type(s) == "table" then
			local zone = num(s[1], 1, 3, 1)
			local temp = num(s[2], 0, 400, 0)
			n += 1
			if zone == 2 then
				green += 1
			end
			if temp >= Config.Melt.tempLow - 5 then
				started = true
			end
			if started then
				counted += 1
				if temp >= okLow - 5 and temp <= okHigh + 3 then
					ok += 1
				end
			end
		end
	end
	if n > 0 then
		rec.green = green / n
	end
	if counted > 0 then
		rec.tempOk = ok / counted
	end
end

local function recomputeSoda(rec, samples)
	if type(samples) ~= "table" or #samples < 3 then
		return
	end
	-- 1263: 처음 빠르게(zone 3)까지 올리는 가속 구간(앞쪽 느린 표본)은 Config.Soda.rampForgive초 분량까지 안 셈
	local skip = math.floor((Config.Soda.rampForgive or 0) / (Config.Soda.sampleEvery or 0.15) + 0.5)
	local n, fast, seenFast = 0, 0, false
	for i, s in ipairs(samples) do
		if i > Config.Server.maxSamples then
			break
		end
		if type(s) == "table" then
			local fastNow = num(s[1], 1, 3, 1) == 3
			seenFast = seenFast or fastNow
			if not seenFast and skip > 0 then
				skip -= 1
			else
				n += 1
				if fastNow then
					fast += 1
				end
			end
		end
	end
	if n > 0 then
		rec.fastFrac = fast / n
	end
end

-- 반환: records(정리된 것) 또는 nil, 이유
local function sanitize(session, raw, mods)
	mods = mods or {}
	if type(raw) ~= "table" then
		return nil, "bad payload"
	end
	local out = {}
	local prevEnd = session.t0 - 1
	local burnt = false
	for _, step in ipairs(Config.Steps) do
		local r = raw[step.key]
		-- 달고나빵 (2026-11-27): 붓기 뒤 누르기·모양 찍기 없이 설탕 뿌리기(raw.bread) 하나로 끝
		if r == nil and step.key == "press" and type(raw.bread) == "table" and out.pour and not burnt then
			local b = raw.bread
			local t0, t1 = num(b.t0, 0, math.huge, -1), num(b.t1, 0, math.huge, -1)
			if t0 < prevEnd - 0.5 or t1 <= t0 then
				return nil, "bad order bread"
			end
			if t1 - t0 < Config.Server.minStep or t1 - t0 > Config.Server.maxStep then
				return nil, string.format("bad duration bread %.2f", t1 - t0)
			end
			prevEnd = t1
			out.bread = { t0 = t0, t1 = t1, amount = num(b.amount, 0, 2, 0) }
			break
		end
		if r == nil then
			if burnt then
				break -- 녹이다 태우면 뒤 단계 없음
			end
			return nil, "missing step " .. step.key
		end
		if type(r) ~= "table" then
			return nil, "bad step " .. step.key
		end
		local t0, t1 = num(r.t0, 0, math.huge, -1), num(r.t1, 0, math.huge, -1)
		if t0 < prevEnd - 0.5 or t1 <= t0 then
			return nil, "bad order " .. step.key
		end
		local dur = t1 - t0
		if dur < Config.Server.minStep or dur > Config.Server.maxStep then
			return nil, string.format("bad duration %s %.2f", step.key, dur)
		end
		prevEnd = t1
		local rec = { t0 = t0, t1 = t1 }
		for _, f in ipairs(FIELDS[step.key]) do
			rec[f[1]] = num(r[f[1]], f[2], f[3], f[4])
		end
		if step.key == "melt" then
			rec.burnt = r.burnt == true or rec.burn >= 1
			burnt = rec.burnt
			recomputeMelt(rec, r.samples, 1 + STOVE_BAND * ((mods.stove or 1) - 1))
			-- 가스화로(화로 Lv5 = 최고 단계, 1265-4): 온도를 화로가 맞추니 "온도 유지"는 만점 (높이 조절 없음)
			if (mods.stove or 1) >= STOVE_MAX then
				rec.tempOk = 1
			end
		elseif step.key == "soda" then
			recomputeSoda(rec, r.samples)
		elseif step.key == "press" then
			rec.thick = {}
			local thick = type(r.thick) == "table" and r.thick or {}
			for i = 1, 3 do
				rec.thick[i] = num(thick[i], 0, 2, 1)
			end
			rec.cracked = r.cracked == true or rec.thick[3] < Config.Press.crack
			rec.tolMul = 1 + PRESSER_BAND * ((mods.presser or 1) - 1) -- 누르개 업그레이드: 두께 판정 폭
		end
		out[step.key] = rec
	end
	return out, prevEnd
end

function ProductionService.start(player, shapeId)
	local now = workspace:GetServerTimeNow()
	local old = sessions[player]
	if old and now - old.t0 < 1 then
		return nil -- 1초에 한 번
	end
	-- 내 가게 작업대가 있어야 만듦 (공용 작업대는 없앰, U8)
	local ws = workstationOf(player)
	if not ws then
		return nil, "가게를 받으면 내 작업대에서 만들 수 있어요"
	end
	-- 고른 도안 (모르는 id면 기본 도안). 가격은 서버 목록에서만 가져온다
	local shape = ShapeCatalog.get(type(shapeId) == "string" and shapeId or "") or ShapeCatalog.get(ShapeCatalog.default)
	-- 도구 (D77, GDD 25-3): 모양틀이 없으면 달고나빵·민짜만 → 도안은 Circle만 (제작 화면 세션과 약속)
	local tools = ProductionService.hooks.tools and ProductionService.hooks.tools(player) or nil
	if tools and not tools.cutters and shape.id ~= "Circle" then
		return nil, "모양틀을 사면 다른 모양을 찍을 수 있어요"
	end
	if ProductionService.hooks.canStart then
		local ok, why = ProductionService.hooks.canStart(player, shape)
		if not ok then
			return nil, why -- 재료 부족 등: 클라이언트가 이유를 보여 주고 끝냄
		end
	end
	-- 연탄 (D44): 다 탔으면 보관한 연탄 1장을 갈아 넣음 (없으면 canStart가 이미 막음). 훅이 없으면 예전처럼 공짜 새 연탄
	if ProductionService.hooks.coalStart then
		WorkstationBuilder.setCoal(ws, ProductionService.hooks.coalStart(player))
	elseif (ws:GetAttribute("CoalLeft") or 1) <= 0.001 then
		WorkstationBuilder.setCoal(ws, 1)
	end
	local s = { id = HttpService:GenerateGUID(false), t0 = now, shape = shape }
	sessions[player] = s
	if ProductionService.hooks.onStart then
		ProductionService.hooks.onStart(player, shape)
	end
	return s.id, s.t0
end

function ProductionService.submit(player, sessionId, raw)
	local s = sessions[player]
	if not s or type(sessionId) ~= "string" or sessionId ~= s.id then
		return { ok = false, reason = "no session" }
	end
	sessions[player] = nil -- 한 세션은 한 번만 제출
	local now = workspace:GetServerTimeNow()
	local mods = ProductionService.hooks.mods and ProductionService.hooks.mods(player) or nil
	local records, lastEnd = sanitize(s, raw, mods)
	if not records then
		warn("[Production] rejected", player.Name, lastEnd)
		return { ok = false, reason = lastEnd }
	end
	if lastEnd > now + 1 or now - s.t0 > Config.Server.maxTotal then
		return { ok = false, reason = "time" }
	end
	-- 도구 검사 (D77, GDD 25-3): 누름판 없이 누르기 결과, 모양틀 없이 모양 찍기 결과가 오면 거절 (도구 없이 높은 값 못 받게)
	local tools = ProductionService.hooks.tools and ProductionService.hooks.tools(player) or nil
	if tools then
		local why = nil
		if not tools.presser and records.press then
			why = "no presser"
		elseif not tools.cutters and records.stamp and (records.stamp.skipped or 0) < 0.5 then
			why = "no cutters"
		elseif not tools.cutters and s.shape.id ~= "Circle" then
			why = "no cutters shape"
		end
		if why then
			warn("[Production] rejected", player.Name, why)
			return { ok = false, reason = why }
		end
	end
	local result = Scoring.compute(records, s.shape)
	result.ok = true
	result.shapeId = s.shape.id
	-- 쓸수록 연탄이 낮아지고 잿빛이 됨 (작업대마다)
	local ws = workstationOf(player)
	if ws then
		local left = (ws:GetAttribute("CoalLeft") or 1) - COAL_PER_MAKE
		if ProductionService.hooks.coalBurn then
			left = ProductionService.hooks.coalBurn(player, COAL_PER_MAKE) -- 저장 (D44)
		end
		WorkstationBuilder.setCoal(ws, left)
	end
	if ProductionService.hooks.onResult then
		local ok, reward = pcall(ProductionService.hooks.onResult, player, s.shape, result)
		if ok then
			result.reward = reward
		else
			warn("[Production] onResult failed", reward)
		end
	end
	-- 뽑기는 모양을 찍었고 타거나 망가지지 않았을 때만 (틀 자국을 따라 긁음)
	local stamp = records.stamp
	if not result.burnt and not result.misshaped and stamp and (stamp.skipped or 0) < 1 then
		ppopgiOpen[player] = { t = now, shape = s.shape }
		result.ppopgiOk = true
	else
		ppopgiOpen[player] = nil
	end
	print(string.format("[Production] %s %s Q=%d %s price=%d (T%d M%d P%d S%d)", player.Name, s.shape.id, result.Q, result.grade, result.price, result.T, result.M, result.P, result.S))
	return result
end

-- 뽑기 결과 (15번): raw = { samples = { t, x, y, down, ... }, quit = bool }. 서버가 표본으로 다시 계산
function ProductionService.submitPpopgi(player, raw)
	local open = ppopgiOpen[player]
	if not open then
		return { ok = false, reason = "no ppopgi" }
	end
	ppopgiOpen[player] = nil -- 한 번만
	local now = workspace:GetServerTimeNow()
	local since = now - open.t
	if since > PPOPGI_WINDOW or type(raw) ~= "table" then
		return { ok = false, reason = "time" }
	end
	local path = PpopgiRules.path(open.shape.id)
	if not path then
		return { ok = false, reason = "no path" }
	end
	-- 표본 시각은 뽑기 시작부터 잰 초. 제출 뒤 지난 시간보다 길 수 없음
	local res, why = PpopgiRules.evaluate(path, raw.samples, math.min(since + 1, PpopgiRules.MAX_TIME + 1))
	if not res then
		warn("[Production] ppopgi rejected", player.Name, why)
		return { ok = false, reason = why }
	end
	res.ok = true
	if ProductionService.hooks.onPpopgi then
		local ok, out = pcall(ProductionService.hooks.onPpopgi, player, open.shape, res)
		if ok and type(out) == "table" then
			res.price = out.price
			res.dexNew = out.dexNew
			res.extraAdded = out.extraAdded
		elseif not ok then
			warn("[Production] onPpopgi failed", out)
		end
	end
	print(string.format("[Production] %s ppopgi %s cov=%.2f cracks=%d acc=%.2f broken=%s extra=%d price=%s t=%.1f", player.Name, open.shape.id, res.coverage, res.cracks, res.acc, tostring(res.broken), res.extraAdded or 0, tostring(res.price), res.time))
	return res
end

-- 지금 손으로 만드는 중인가 (D34: 그동안 화로 알바생은 쉼). 제출 안 하고 나간 판은 최대 시간이 지나면 끝난 것으로
function ProductionService.isMaking(player)
	local s = sessions[player]
	return s ~= nil and workspace:GetServerTimeNow() - s.t0 < Config.Server.maxTotal
end

function ProductionService.init(remotes)
	remotes.StartProduction.OnServerInvoke = ProductionService.start
	remotes.SubmitProduction.OnServerInvoke = ProductionService.submit
	if remotes.SubmitPpopgi then
		remotes.SubmitPpopgi.OnServerInvoke = ProductionService.submitPpopgi
	end
	game:GetService("Players").PlayerRemoving:Connect(function(p)
		sessions[p] = nil
		ppopgiOpen[p] = nil
	end)
	-- 손 제작 화면을 열고 닫았다는 신호 (2026-11-24 "만드는 동안 칭호 숨기기"): 플레이어 속성 Making = true / nil.
	-- 모두의 화면에서 머리 위 칭호(UI TitleTags)가 이걸 보고 숨김. 보이기만 바꾸는 값이라 검사 없이 받음
	if remotes.MakingState then
		remotes.MakingState.OnServerEvent:Connect(function(player, on)
			player:SetAttribute("Making", on == true or nil)
		end)
	end
end

return ProductionService
