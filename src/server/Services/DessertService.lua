-- 디저트 바 (D73 안 A 첫 묶음 = 달고나 라테, 2026-12-04 사용자 확정, GDD 24장, 저장·부지 세션). 수치는 GrowthConfig.Desserts
--   가구 상점 "디저트 바"(Lv8, 3,000, 1개)를 사면 Lv8부터 일반 손님의 20%가 디저트 주문 말풍선을 들고 계산 줄에 섬 (SalesService.rollDessert).
--   디저트 바 가까이에서 만들기 시작 → 미니게임(제작 화면 세션 "우유 붓기 멈추기") → 끝내면 줄의 그 손님에게 건넴 = 계산 (D56).
--   재료: 달고나 1개(보관함, 값이 낮은 것부터 · 아무 품질) + 메뉴 use(우유 1 · 커피 1). 판매가 price, 잘하면 × goodMult. 수제 ×1.5 없음.
--   계산 알바는 디저트를 못 만듦 (SalesService 계산 알바가 디저트 손님을 건너뜀). 만드는 동안 그 손님 인내는 멈춤
--
-- 1209 (D73 둘째 묶음, 사용자 결정): 메뉴 셋 — 라테(Lv8) · 아이스크림(Lv12, 아이스크림 1 + 콘 1) · 토스트(Lv15, 식빵 1 + 버터 1).
--   메뉴는 줄의 디저트 손님이 정함 (start 인자가 그 손님 메뉴와 다르면 무시하고 손님 메뉴로). 미니게임 형식 = 메뉴 game (G.Desserts 주석)
--
-- 원격 (화면·제작 화면 세션): Remotes.DessertAction:InvokeServer(what, ...)
--   ("get") → { ok, menu = { { id, name, icon, price, goodMult, use, game, level, unlocked } }, waiting = 디저트 손님 수, waitingMenu = 그 손님 메뉴 id | nil,
--               hasBar, level, ingredients = { [재료 id] = 개수 (메뉴에 쓰는 재료 전부) }, dalgona = 쓸 수 있는 보관함 달고나 수, reason = 지금 못 만드는 이유 | nil }
--   ("start", 메뉴 id | nil) → { ok, id(= token), token, menu, game, customer = 손님 종류 id, reason, + 미니게임 값 }
--       game "pour"  → target (0~1, 우유 목표선)
--       game "scoop" → turns (원 몇 바퀴, 1)
--       game "toast" → toast = { gold = { 시작 초, 끝 초 }, burn = 초 } (start 응답을 받은 때부터 잼)
--   ("finish", id, 결과) → { ok, coins, good, menu, reason }  (good·×goodMult는 서버가 다시 판정, t < minSeconds면 "너무 빨라요" — 다시 finish 가능)
--       pour  결과 = { level = 0~1.2, t = 걸린 초 }       → |level − target| ≤ goodTol
--       scoop 결과 = { score = 0~1 (원 완성도), t }         → score ≥ goodScore
--       toast 결과 = { t = 탭한 초 (start부터) }            → gold 안이면 잘함 (burn 넘기면 못함, 그래도 팔림)
--       (어느 메뉴든 { good = bool } / { score = 0~1 }도 받음.) 재료(달고나 1 + 메뉴 use)는 finish 때 확인·차감 (취소하면 안 씀)
--   디저트 바 = 부지 안 Furn_<번호>(FurnitureKey "dessertBar") 안에 서버가 ProximityPrompt "DessertPrompt"를 만듦 → 화면이 눌림을 받아 start(nil)
--   ("cancel", token) → { ok }
--   손님 모델 속성 Dessert = 메뉴 id (말풍선), 플레이어 속성 DessertMaking = 메뉴 id (만드는 중, 끝나면 nil)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local G = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GrowthConfig"))

local DessertService = {}

local D = G.Desserts
local Data, Economy, Plots, Sales

local making = {} -- [player] = { token, menu, c, index, item id, at }
local nextToken = 0

local function hasBar(d)
	for _, f in ipairs(d.furniture or {}) do
		if f.k == D.bar then
			return f
		end
	end
	return nil
end

-- 보관함 달고나 중 재료로 쓸 것 (진열·들고 있는 것은 빼고, 값이 낮은 것부터)
local function pickDalgona(player, d)
	local carrying = player:GetAttribute("Carrying")
	local best = nil
	for _, it in ipairs(d.stock) do
		if type(it) == "table" and it.sl == nil and it.id ~= carrying then
			if not best or (tonumber(it.p) or 0) < (tonumber(best.p) or 0) then
				best = it
			end
		end
	end
	return best
end

local function countDalgona(player, d)
	local carrying = player:GetAttribute("Carrying")
	local n = 0
	for _, it in ipairs(d.stock) do
		if type(it) == "table" and it.sl == nil and it.id ~= carrying then
			n += 1
		end
	end
	return n
end

local function nearBar(player, plot, f)
	local m = plot and f and plot.model:FindFirstChild("Furn_" .. tostring(f.id))
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (m and root) then
		return false
	end
	local cf = m:GetBoundingBox()
	local v = cf.Position - root.Position
	return Vector3.new(v.X, 0, v.Z).Magnitude <= (D.barRange or 12)
end

-- 지금 못 만드는 이유 (메뉴 m 기준). 괜찮으면 nil
local function whyNot(player, d, m, index, plot)
	if (d.level or 1) < D.level then
		return string.format("디저트 바는 Lv%d부터예요", D.level)
	end
	local f = hasBar(d)
	if not f then
		return "가구 상점에서 디저트 바를 사요"
	end
	if not G.shopOpen(d) then
		return "가게를 열어야 만들 수 있어요"
	end
	if m and (d.level or 1) < (m.level or 1) then
		return string.format("%s는 Lv%d부터예요", m.name, m.level)
	end
	if m then
		for id, n in pairs(m.use or {}) do
			if (d.ingredients[id] or 0) < n then
				local ing = nil
				for _, e in ipairs(G.Ingredients) do
					if e.id == id then
						ing = e
					end
				end
				return string.format("%s이(가) 모자라요 · 골목 슈퍼에서 사요", ing and ing.name or id)
			end
		end
	end
	if countDalgona(player, d) <= 0 then
		return "보관함에 달고나가 없어요 (아무 품질이나 1개)"
	end
	if not nearBar(player, plot, f) then
		return "디저트 바 가까이 가요"
	end
	return nil
end

local function clearMaking(player)
	local mk = making[player]
	making[player] = nil
	player:SetAttribute("DessertMaking", nil)
	if mk and mk.c then
		Sales.dessertHold(mk.c, false)
	end
end

function DessertService.action(player, what, a, b)
	local d = Data.get(player)
	if not d then
		return { ok = false, reason = "불러오는 중이에요" }
	end
	local plot, index = Plots.get(player)
	if what == "get" then
		local menu = {}
		for _, id in ipairs(D.order) do
			local m = D.menu[id]
			if m then
				table.insert(menu, { id = id, name = m.name, icon = m.icon, price = m.price, goodMult = m.goodMult, use = m.use, game = m.game, level = m.level, unlocked = (d.level or 1) >= (m.level or 1) })
			end
		end
		local waiting = 0
		local c = index and Sales.dessertWaiting(index)
		if c then
			waiting = 1
		end
		local ings = {}
		for _, mm in pairs(D.menu) do
			for id in pairs(mm.use or {}) do
				ings[id] = d.ingredients[id] or 0
			end
		end
		return {
			ok = true,
			menu = menu,
			waiting = waiting,
			waitingMenu = c and c.dessert or nil,
			hasBar = hasBar(d) ~= nil,
			level = D.level,
			ingredients = ings,
			dalgona = countDalgona(player, d),
			reason = whyNot(player, d, c and D.menu[c.dessert] or nil, index, plot) or (not c and "디저트 주문 손님이 없어요" or nil),
		}
	end
	if what == "start" then
		if making[player] then
			clearMaking(player)
		end
		local c = index and Sales.dessertWaiting(index)
		if not c then
			return { ok = false, reason = "디저트 주문 손님이 없어요" }
		end
		-- 메뉴는 손님이 정함 (예전 화면은 늘 "latte"를 보내므로 다르면 무시)
		local menuId = c.dessert
		local m = D.menu[menuId]
		if not m then
			return { ok = false, reason = "모르는 메뉴예요" }
		end
		local why = whyNot(player, d, m, index, plot)
		if why then
			return { ok = false, reason = why }
		end
		nextToken += 1
		local game = m.game or "pour"
		local target, toast = nil, nil
		if game == "pour" then
			local T = D.target or { 0.7, 0.88 }
			target = T[1] + math.random() * (T[2] - T[1])
		elseif game == "toast" then
			-- 알맞게 구워진 구간: gold 범위 안에서 goldWidth 길이를 무작위로
			local g, w = m.gold or { 3.0, 4.6 }, m.goldWidth or 0.9
			local from = g[1] + math.random() * math.max(0, g[2] - w - g[1])
			toast = { gold = { from, from + w }, burn = m.burn or 6.5 }
		end
		making[player] = { token = nextToken, menu = menuId, game = game, c = c, index = index, at = os.clock(), target = target, toast = toast }
		Sales.dessertHold(c, true)
		player:SetAttribute("DessertMaking", menuId)
		local token = nextToken
		task.delay(D.makeTimeout or 60, function()
			local mk = making[player]
			if mk and mk.token == token then
				clearMaking(player)
				Economy.notify(player, "디저트 만들기를 그만뒀어요")
			end
		end)
		return { ok = true, id = token, token = token, menu = menuId, game = game, target = target, turns = game == "scoop" and (m.turns or 1) or nil, toast = toast, customer = c.ctype and c.ctype.id or nil }
	end
	if what == "cancel" then
		local mk = making[player]
		if mk and (a == nil or mk.token == a) then
			clearMaking(player)
		end
		return { ok = true }
	end
	if what == "finish" then
		local mk = making[player]
		if not (mk and mk.token == a) then
			return { ok = false, reason = "만들던 디저트가 없어요" }
		end
		local m = D.menu[mk.menu]
		if not (mk.c and mk.c.model and mk.c.model.Parent and mk.c.dessert == mk.menu) then
			clearMaking(player)
			return { ok = false, reason = "손님이 떠났어요" }
		end
		local why = whyNot(player, d, m, index, plot)
		if why then
			clearMaking(player)
			return { ok = false, reason = why }
		end
		local res = type(b) == "table" and b or {}
		local t = tonumber(res.t)
		if (t and t < (D.minSeconds or 1.5)) or os.clock() - mk.at < (D.minSeconds or 1.5) - 0.5 then
			return { ok = false, reason = "너무 빨라요" } -- 만들기는 그대로 (다시 finish 가능)
		end
		local good
		if mk.game == "pour" and tonumber(res.level) then
			good = math.abs(tonumber(res.level) - (mk.target or 0.8)) <= (D.goodTol or 0.05)
		elseif mk.game == "toast" and t and mk.toast then
			-- 화면 t가 서버에서 지난 시간보다 크게 앞서면 못함으로
			good = t >= mk.toast.gold[1] and t <= mk.toast.gold[2] and t <= (os.clock() - mk.at) + 1.0
		else
			good = res.good == true or (tonumber(res.score) or 0) >= (D.goodScore or 0.7)
		end
		local coins = math.floor(m.price * (good and (m.goodMult or 1) or 1) + 0.5)
		local used = nil
		Data.update(player, function(dd)
			local it = pickDalgona(player, dd)
			if not it then
				return false
			end
			local i = table.find(dd.stock, it)
			table.remove(dd.stock, i)
			used = it
			for id, n in pairs(m.use or {}) do
				dd.ingredients[id] = math.max(0, (dd.ingredients[id] or 0) - n)
			end
			dd.coins += coins
			dd.stats.coinsEarned = (dd.stats.coinsEarned or 0) + coins
			dd.stats.desserts = (dd.stats.desserts or 0) + 1
		end)
		if not used then
			clearMaking(player)
			return { ok = false, reason = "보관함에 달고나가 없어요" }
		end
		local c = mk.c
		making[player] = nil
		player:SetAttribute("DessertMaking", nil)
		Sales.dessertServe(mk.index, c, coins, good)
		Economy.push(player)
		return { ok = true, coins = coins, good = good, menu = mk.menu }
	end
	return { ok = false, reason = "잘못된 요청" }
end

-- 디저트 바 가구에 만들기 버튼 (ProximityPrompt "DessertPrompt"). 화면(제작 화면 세션)이 Triggered를 받아 start
local function addPrompt(m)
	if not (m:IsA("Model") and m:GetAttribute("FurnitureKey") == D.bar) or m:FindFirstChild("DessertPrompt", true) then
		return
	end
	local host = m.PrimaryPart or m:FindFirstChildWhichIsA("BasePart", true)
	if not host then
		return
	end
	local pp = Instance.new("ProximityPrompt")
	pp.Name = "DessertPrompt"
	pp.ActionText = "디저트 만들기" -- 메뉴는 줄의 디저트 손님이 정함 (1209)
	pp.ObjectText = "디저트 바"
	pp.HoldDuration = 0
	pp.RequiresLineOfSight = false
	pp.MaxActivationDistance = G.PromptDistance or 6
	pp.Parent = host
end

function DessertService.init(dataService, economyService, plotService)
	Data, Economy, Plots = dataService, economyService, plotService
	task.spawn(function()
		local plots = workspace:WaitForChild("ShopPlots")
		for _, d in ipairs(plots:GetDescendants()) do
			pcall(addPrompt, d)
		end
		plots.DescendantAdded:Connect(function(d)
			if d:IsA("Model") then
				task.defer(function()
					pcall(addPrompt, d)
				end)
			end
		end)
	end)
	Sales = require(script.Parent:WaitForChild("SalesService"))
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local fn = remotes:FindFirstChild("DessertAction")
	if not fn then
		fn = Instance.new("RemoteFunction")
		fn.Name = "DessertAction"
		fn.Parent = remotes
	end
	local last = {}
	fn.OnServerInvoke = function(player, what, a, b)
		if what ~= "get" and what ~= "cancel" then -- 취소는 막지 않음 (finish 실패 바로 뒤에 cancel이 오므로)
			if last[player] and os.clock() - last[player] < 0.3 then
				return { ok = false, reason = "천천히!" }
			end
			last[player] = os.clock()
		end
		local ok, res = pcall(DessertService.action, player, what, a, b)
		if not ok then
			warn("[Dessert]", res)
			return { ok = false, reason = "오류가 났어요" }
		end
		return res
	end
	Players.PlayerRemoving:Connect(function(p)
		last[p] = nil
		making[p] = nil
	end)
end

return DessertService
