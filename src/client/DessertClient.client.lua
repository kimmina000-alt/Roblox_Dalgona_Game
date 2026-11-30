-- 디저트 바 → 디저트 미니게임 잇기 (묶음 1204 라테, 1209 아이스크림·토스트, GDD 24장 D73). 서버(재료·판매·주문 손님)는 저장·부지 세션.
-- 약속 (서버와 이름이 다르면 아래 R·GAMES 표만 고침):
--   디저트 바 ProximityPrompt 이름 "DessertPrompt"를 누르면
--   Remotes.DessertAction:InvokeServer("start") → 서버가 줄의 디저트 손님 메뉴를 고름 → { ok, id, menu, target, goodTol, … }
--   형식 두 가지를 다 받음 (메시지가 엇갈려서, 2026-12-09):
--   ① game 없음 (feat/dessert-menu-1209 d40e68e, 메뉴마다 target·goodTol): finish(id, { level, t, round? })
--     latte = 우유 목표선 / icecream = 원 크기(통 반지름 대비) + round ≥ 0.75 / toast = 알맞은 초(level = 탭한 초, t = 걸린 초)
--   ② game 있음 (3249c04):
--     "pour"  = Making/Latte (우유 붓기 멈추기): start의 target → finish { level, t }
--     "scoop" = Making/IceCream (원 그려 퍼 올리기, turns = 1): finish { score = 0~1, t }  (0.7 이상이면 잘함)
--     "toast" = Making/Toast (구워진 순간 탭): start의 toast = { gold = {시작초, 끝초}, burn } → finish { t = 탭한 초 (start 응답부터) }
--   Remotes.DessertAction:InvokeServer("finish", id, 결과) → { ok, good, coins, reason }   (good·×1.2는 서버가 다시 판정)
--   못 끝내면 ("cancel", id) — 재료는 finish 때 차감이라 안 사라짐 (서버 feat/order-1204 6f6d253, DessertService)
-- 미니게임 동안은 걷기를 멈춤. Studio에서만 _G.LatteTest(target) · _G.IceCreamTest(target) · _G.ToastTest(target)으로 서버 없이 한 판.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local UI = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiStyle")) -- D78 돈 글씨 UI.won
local Making = script.Parent:WaitForChild("Making")
local Latte = require(Making:WaitForChild("Latte"))
local NAMES = { latte = "달고나 라테", icecream = "달고나 아이스크림", toast = "달고나 토스트" }
local IceCream = require(Making:WaitForChild("IceCream"))
local Toast = require(Making:WaitForChild("Toast"))
-- 서버 game 값 → 미니게임 + 시작 옵션 + finish에 보낼 결과
local GAMES = {
	pour = {
		mod = Latte,
		opts = function(s)
			return { target = s.target }
		end,
		result = function(r)
			return { level = r.level, t = r.t }
		end,
	},
	scoop = {
		mod = IceCream,
		opts = function(s)
			return { target = s.target } -- 서버가 크기를 안 주면 기본 0.65
		end,
		result = function(r)
			return { score = (r.score or 0) / 100, t = r.t }
		end,
	},
	toast = {
		mod = Toast,
		opts = function(s)
			local tt = type(s.toast) == "table" and s.toast or {}
			return { gold = tt.gold, burn = tt.burn }
		end,
		result = function(r)
			return { t = r.level } -- 탭한 초 (start 응답부터)
		end,
	},
}
-- ① game 없는 형식: 메뉴 id → 미니게임 (target·goodTol을 메뉴마다 서버가 줌)
local BY_MENU = {
	latte = GAMES.pour,
	icecream = {
		mod = IceCream,
		opts = function(s)
			return { target = s.target, goodTol = s.goodTol, roundMin = s.roundMin }
		end,
		result = function(r)
			return { level = r.level, round = r.round, t = r.t }
		end,
	},
	toast = {
		mod = Toast,
		opts = function(s)
			local tg, tol = tonumber(s.target), tonumber(s.goodTol) or 0.35
			if not tg then
				return {}
			end
			return { gold = { tg - tol, tg + tol }, burn = tg + 2.5 }
		end,
		result = function(r)
			return { level = r.level, t = r.t } -- level = 탭한 초, t = 걸린 초
		end,
	},
}

local player = Players.LocalPlayer
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local R = {
	prompt = "DessertPrompt",
	action = "DessertAction",
}

local busy = false

local function hold(on)
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if not hum then
		return
	end
	if on then
		hum:SetAttribute("LatteWalk", hum:GetAttribute("LatteWalk") or hum.WalkSpeed)
		hum.WalkSpeed = 0
	else
		local w = hum:GetAttribute("LatteWalk")
		if w then
			hum.WalkSpeed = w
			hum:SetAttribute("LatteWalk", nil)
		end
	end
end

local function toast(text)
	-- Hud 알림이 있으면 그걸로 (없으면 출력만)
	local ok = pcall(function()
		game:GetService("StarterGui"):SetCore("SendNotification", { Title = "디저트 바", Text = text, Duration = 3 })
	end)
	if not ok then
		print("[Dessert]", text)
	end
end

local function make(menu)
	if busy then
		return
	end
	local rf = Remotes:FindFirstChild(R.action)
	if not rf then
		toast("디저트 바가 아직 준비 중이에요")
		return
	end
	busy = true
	local ok, s = pcall(function()
		return rf:InvokeServer("start", menu)
	end)
	if not (ok and type(s) == "table" and s.ok) then
		busy = false
		toast(ok and type(s) == "table" and tostring(s.reason or "못 만들어요") or "잠깐 뒤에 다시 해 봐요")
		return
	end
	local menuId = s.menu or menu or "latte"
	local mini
	if s.game then
		mini = GAMES[s.game] -- ② 형식
	else
		mini = BY_MENU[menuId] -- ① 형식
	end
	local id = s.id or s.token
	if not mini then
		-- 화면에 아직 없는 메뉴: 만들기를 바로 취소 (손님·재료가 묶이지 않게)
		pcall(function()
			rf:InvokeServer("cancel", id)
		end)
		busy = false
		toast("아직 못 만드는 메뉴예요")
		return
	end
	hold(true)
	local r = mini.mod.play(mini.opts(s))
	hold(false)
	local ok2, f = false, nil
	if not r.quit then
		ok2, f = pcall(function()
			return rf:InvokeServer("finish", id, mini.result(r))
		end)
	end
	if not (ok2 and type(f) == "table" and f.ok) then
		-- 못 끝냄(창이 닫힘·너무 빠름·오류): 손님·재료가 묶여 있지 않게 취소
		pcall(function()
			rf:InvokeServer("cancel", id)
		end)
	end
	busy = false
	if ok2 and type(f) == "table" and f.ok then
		if f.coins then
			toast(string.format("%s 완성%s · +%s", NAMES[menuId] or "디저트", f.good and " (팁 ×1.2)" or "", UI.won(f.coins)))
		end
	elseif ok2 and type(f) == "table" and f.reason then
		toast(tostring(f.reason))
	end
end

-- 디저트 바 버튼은 가게 주인 화면에서만 켬 (묶음 1210 사용자 결정 "주인만 보이게", 공장 제어대와 같은 방식).
-- 부지 모델(ShopPlots.Plot<i>) 속성 OwnerUserId = 주인. 서버도 내 가게 손님·내 디저트 바만 받음 (DessertService)
local function plotOf(inst)
	local plots = workspace:FindFirstChild("ShopPlots")
	local x = inst
	while x and x.Parent and x.Parent ~= plots do
		x = x.Parent
	end
	return x and x.Parent == plots and x or nil
end
local hookedPlot = {}
local function setPrompt(pp)
	local plot = plotOf(pp)
	pp.Enabled = plot ~= nil and plot:GetAttribute("OwnerUserId") == player.UserId
	if plot and not hookedPlot[plot] then
		hookedPlot[plot] = true
		plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
			for _, d in ipairs(plot:GetDescendants()) do
				if d:IsA("ProximityPrompt") and d.Name == R.prompt then
					setPrompt(d)
				end
			end
		end)
	end
end
task.spawn(function()
	local plots = workspace:WaitForChild("ShopPlots")
	for _, d in ipairs(plots:GetDescendants()) do
		if d:IsA("ProximityPrompt") and d.Name == R.prompt then
			setPrompt(d)
		end
	end
	plots.DescendantAdded:Connect(function(d)
		if d:IsA("ProximityPrompt") and d.Name == R.prompt then
			task.defer(setPrompt, d)
		end
	end)
end)

ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt.Name ~= R.prompt then
		return
	end
	local plot = plotOf(prompt)
	if plot and plot:GetAttribute("OwnerUserId") ~= player.UserId then
		return -- 남의 가게 디저트 바
	end
	make(nil) -- 메뉴는 서버가 줄의 디저트 손님 주문으로 고름 (버튼 속성 Menu는 안 씀: 손님마다 다름)
end)

if RunService:IsStudio() then
	_G.LatteTest = function(target)
		hold(true)
		local r = Latte.play({ target = target })
		hold(false)
		print(string.format("[Latte] test level %.3f target %.3f diff %.3f good %s score %d t %.1f", r.level, r.target, r.diff, tostring(r.good), r.score, r.t))
		return r
	end
	_G.IceCreamTest = function(target)
		hold(true)
		local r = IceCream.play({ target = target })
		hold(false)
		print(string.format("[IceCream] test level %.3f round %.3f target %.3f good %s score %d t %.1f", r.level, r.round, r.target or 0, tostring(r.good), r.score, r.t))
		return r
	end
	_G.ToastTest = function(target)
		hold(true)
		local tg = target or 3.6
		local r = Toast.play({ gold = { tg - 0.45, tg + 0.45 }, burn = 6.5 })
		hold(false)
		print(string.format("[Toast] test tap %.2fs target %.2fs diff %.2f good %s score %d", r.level, r.target, r.diff, tostring(r.good), r.score))
		return r
	end
end
