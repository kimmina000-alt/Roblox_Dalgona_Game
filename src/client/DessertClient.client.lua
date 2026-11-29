-- 디저트 바 → 디저트 미니게임 잇기 (묶음 1204 라테, 1209 아이스크림·토스트, GDD 24장 D73). 서버(재료·판매·주문 손님)는 저장·부지 세션.
-- 약속 (서버와 이름이 다르면 아래 R·GAMES 표만 고침):
--   디저트 바 ProximityPrompt 이름 "DessertPrompt"를 누르면
--   Remotes.DessertAction:InvokeServer("start") → 서버가 줄의 디저트 손님 메뉴를 고름 → { ok, id, target, menu, reason }
--   menu에 맞는 미니게임 (5~8초): latte = Making/Latte(우유 붓기 멈추기), icecream = Making/IceCream(원 그려 퍼 올리기),
--     toast = Making/Toast(구워진 순간 탭). target 뜻은 메뉴마다 (우유 목표선 / 원 크기 / 알맞게 구워지는 초)
--   Remotes.DessertAction:InvokeServer("finish", id, { level, t, round? }) → { ok, good, coins, reason }   (good·×1.2는 서버가 다시 판정)
--   못 끝내면 ("cancel", id) — 재료는 finish 때 차감이라 안 사라짐 (서버 feat/order-1204 6f6d253, DessertService)
-- 미니게임 동안은 걷기를 멈춤. Studio에서만 _G.LatteTest(target) · _G.IceCreamTest(target) · _G.ToastTest(target)으로 서버 없이 한 판.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Making = script.Parent:WaitForChild("Making")
local Latte = require(Making:WaitForChild("Latte"))
local NAMES = { latte = "달고나 라테", icecream = "달고나 아이스크림", toast = "달고나 토스트" }
local GAMES = {
	latte = Latte,
	icecream = require(Making:WaitForChild("IceCream")),
	toast = require(Making:WaitForChild("Toast")),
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
	local mini = GAMES[menuId]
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
	local r = mini.play({ target = s.target })
	hold(false)
	local ok2, f = false, nil
	if not r.quit then
		ok2, f = pcall(function()
			return rf:InvokeServer("finish", id, { level = r.level, t = r.t, round = r.round })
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
			toast(string.format("%s 완성%s · +%d", NAMES[menuId] or "디저트", f.good and " (팁 ×1.2)" or "", f.coins))
		end
	elseif ok2 and type(f) == "table" and f.reason then
		toast(tostring(f.reason))
	end
end

ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt.Name ~= R.prompt then
		return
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
		local r = GAMES.icecream.play({ target = target })
		hold(false)
		print(string.format("[IceCream] test level %.3f round %.3f target %.3f good %s score %d t %.1f", r.level, r.round, r.target, tostring(r.good), r.score, r.t))
		return r
	end
	_G.ToastTest = function(target)
		hold(true)
		local r = GAMES.toast.play({ target = target })
		hold(false)
		print(string.format("[Toast] test tap %.2fs target %.2fs diff %.2f good %s score %d", r.level, r.target, r.diff, tostring(r.good), r.score))
		return r
	end
end
