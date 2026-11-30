-- 첫 60초 안내 (21번, 2026-11-22): 처음 온 사람이 1분 안에 첫 달고나를 만들어 팔게 (DEVELOPMENT_PLAN 6장 Phase 6)
-- 2026-12-14 (D77, GDD 25-4, 묶음 1214): 인트로(6장면) 뒤 buy → go → press → make → place → sale → presser → cutters.
--  - 새 저장(introDone = false)이면 플레이어 속성 Intro = true → 클라 IntroClient가 보여 주고 끝나거나 건너뛰면 Tutorial:FireServer("introDone")
--    → Intro를 지우고 buy 단계부터. 이전 저장(v21 이전)은 인트로·안내 없음
--  - buy = 설탕·소다를 둘 다 가지면, presser·cutters = 그 도구를 사면 서버가 넘김 (cutters를 사면 끝)
--  - 지금 단계는 저장 tutorialStep에도 남겨, 다시 들어오면 그 단계부터 (presser·cutters는 돈을 모으는 긴 단계라)
--  - 새 플레이어(저장 데이터 tutorialDone = false)만. 지금 단계 = 플레이어 속성 Tutorial (0 = 안 함/끝)
--  - 서버가 단계를 넘김: 제작 시작(Economy "started"), 다 만듦("handMade"), 진열("placed" → 손님 바로 오게), 팔림("sold")
--  - 클라이언트(TutorialClient)가 알리는 것: "near"(작업대에 가까이 감), "making"(제작 화면 열림), "shop"(슈퍼 창·길 안내 열었음, 지금은 듣기만),
--    "skip"(건너뛰기), "introDone"(인트로 끝·건너뜀, IntroClient)
--    → Remotes.Tutorial (RemoteEvent)
--  - 끝나거나 건너뛰면 tutorialDone = true (저장)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local G = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GrowthConfig"))
local T = G.Tutorial

local TutorialService = {}

local Data, Economy = nil, nil
local Sales = nil

-- 단계 key → 번호 (G.Tutorial.steps 순서)
local IDX = {}
for i, st in ipairs(T.steps) do
	IDX[st.key] = i
end
local LAST = #T.steps

local function step(player)
	return player:GetAttribute("Tutorial") or 0
end

local function keyOf(n)
	local st = T.steps[n]
	return st and st.key or nil
end

local function setStep(player, n)
	if step(player) ~= n then
		player:SetAttribute("Tutorial", n)
		print(string.format("[Tutorial] %s step %d %s", player.Name, n, tostring(keyOf(n))))
	end
	-- 다시 들어오면 이 단계부터 (Data.update 안 부름: Changed → autoSkip 되풀이를 피함. 다음 저장 때 같이 저장)
	local d = Data.get(player)
	if d then
		d.tutorialStep = n
	end
end

local function finish(player, skipped)
	Data.update(player, function(d)
		d.tutorialDone = true
		d.tutorialStep = nil
	end)
	setStep(player, 0)
	print(string.format("[Tutorial] %s %s", player.Name, skipped and "skipped" or "done"))
end

-- 이미 된 단계는 건너뜀: buy(설탕·소다 있음), presser·cutters(그 도구 있음). 마지막을 넘으면 끝
local function autoSkip(player)
	for _ = 1, LAST do
		local s = step(player)
		if s <= 0 then
			return
		end
		local d = Data.get(player)
		if not d then
			return
		end
		local key = keyOf(s)
		local skip = false
		if key == "buy" then
			skip = (d.ingredients.sugar or 0) > 0 and (d.ingredients.soda or 0) > 0
		elseif key == "presser" or key == "cutters" then
			skip = G.hasTool(d, key)
		end
		if not skip then
			return
		end
		if s >= LAST then
			finish(player, false)
			return
		end
		setStep(player, s + 1)
	end
end

-- key 단계 이하에 있으면 다음 단계로 (지금 단계가 그 이하일 때만: 순서를 건너뛰어도 앞으로만 감)
local function advance(player, upToKey, nextKey)
	local s = step(player)
	local upTo, nxt = IDX[upToKey], IDX[nextKey]
	if s > 0 and upTo and nxt and s <= upTo then
		setStep(player, nxt)
		autoSkip(player)
	end
end

local function begin(player, n)
	setStep(player, math.clamp(math.floor(tonumber(n) or 1), 1, LAST))
	autoSkip(player)
end

function TutorialService.init(dataService, economyService, remotes)
	Data, Economy = dataService, economyService
	local ok, mod = pcall(require, script.Parent:WaitForChild("SalesService"))
	Sales = ok and mod or nil

	local ev = remotes:FindFirstChild("Tutorial")
	if not ev then
		ev = Instance.new("RemoteEvent")
		ev.Name = "Tutorial"
		ev.Parent = remotes
	end

	-- 처음 불러올 때: 새 저장이면 인트로부터 (Intro 속성), 인트로를 봤으면 저장된 단계부터. 그 뒤로는 바뀔 때마다 이미 된 단계 건너뛰기
	local seen = {}
	Data.Changed:Connect(function(player)
		local d = Data.get(player)
		if not d then
			return
		end
		if not seen[player] then
			seen[player] = true
			if not d.introDone then
				player:SetAttribute("Intro", true)
			elseif not d.tutorialDone then
				begin(player, d.tutorialStep or 1)
			end
			return
		end
		autoSkip(player)
	end)
	Players.PlayerRemoving:Connect(function(p)
		seen[p] = nil
	end)

	Economy.on("started", function(player)
		advance(player, "make", "make") -- 작업대로 가기·E를 건너뛰고 바로 시작해도 만들기 단계로
	end)
	Economy.on("handMade", function(player)
		advance(player, "make", "place")
	end)
	Economy.on("placed", function(player)
		local s = step(player)
		if s > 0 and s <= IDX.place then
			setStep(player, IDX.sale)
			if T.hurryCustomer and Sales and Sales.hurry then
				Sales.hurry(player) -- 첫 판은 손님이 바로 오게
			end
		end
	end)
	Economy.on("sold", function(player)
		advance(player, "sale", "presser")
	end)
	Economy.on("toolBought", function(player)
		autoSkip(player)
	end)

	-- Studio 전용: 안내를 처음부터 다시 (ServerStorage.DevTutorial:Invoke(userId, 인트로도 = true))
	if game:GetService("RunService"):IsStudio() then
		local dev = Instance.new("BindableFunction")
		dev.Name = "DevTutorial"
		dev.OnInvoke = function(userId, withIntro)
			local p = Players:GetPlayerByUserId(userId)
			if not p then
				return "no player"
			end
			Data.update(p, function(d)
				d.tutorialDone = false
				d.tutorialStep = 1
				if withIntro then
					d.introDone = false
				end
			end)
			if withIntro then
				setStep(p, 0)
				p:SetAttribute("Intro", true)
			else
				begin(p, 1)
			end
			return "restarted"
		end
		dev.Parent = game:GetService("ServerStorage")
	end

	ev.OnServerEvent:Connect(function(player, what)
		if what == "introDone" then
			if player:GetAttribute("Intro") ~= true then
				return
			end
			player:SetAttribute("Intro", nil)
			local d = Data.get(player)
			Data.update(player, function(dd)
				dd.introDone = true
			end)
			if d and not d.tutorialDone then
				begin(player, 1)
			end
			return
		end
		local s = step(player)
		if s <= 0 then
			return
		end
		if what == "skip" then
			finish(player, true)
		elseif what == "near" then
			advance(player, "go", "press")
		elseif what == "making" then
			advance(player, "press", "make") -- 제작 화면이 열림 (도안 고르기부터)
		end
		-- "shop": 슈퍼 창을 열었음 (buy 단계는 실제로 사야 넘어감, 듣기만)
	end)
end

return TutorialService
