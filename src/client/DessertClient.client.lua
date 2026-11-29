-- 디저트 바 → 라테 미니게임 잇기 (묶음 1204, GDD 24장 D73). 서버(재료·판매·주문 손님)는 저장·부지 세션.
-- 약속 (제안, 2026-12-04 — 서버와 이름이 다르면 아래 R 표만 고침):
--   디저트 바 ProximityPrompt 이름 "DessertPrompt" (속성 Menu = "latte", 없으면 latte) 를 누르면
--   Remotes.DessertAction:InvokeServer("start", menu) → { ok, id, target(0~1), reason }   (재료 확인·차감은 서버)
--   Making/Latte 미니게임 (5~8초)
--   Remotes.DessertAction:InvokeServer("finish", id, { level, t }) → { ok, good, coins, reason }   (good·×1.2는 서버가 다시 판정)
--   못 끝내면 ("cancel", id) — 재료는 finish 때 차감이라 안 사라짐 (서버 feat/order-1204 6f6d253, DessertService)
-- 미니게임 동안은 걷기를 멈춤. Studio에서만 _G.LatteTest(target)으로 서버 없이 한 판.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Latte = require(script.Parent:WaitForChild("Making"):WaitForChild("Latte"))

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
	hold(true)
	local r = Latte.play({ target = s.target })
	hold(false)
	local id = s.id or s.token
	local ok2, f = false, nil
	if not r.quit then
		ok2, f = pcall(function()
			return rf:InvokeServer("finish", id, { level = r.level, t = r.t })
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
			toast(string.format("달고나 라테 완성%s · +%d", f.good and " (팁 ×1.2)" or "", f.coins))
		end
	elseif ok2 and type(f) == "table" and f.reason then
		toast(tostring(f.reason))
	end
end

ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt.Name ~= R.prompt then
		return
	end
	make(prompt:GetAttribute("Menu") or "latte")
end)

if RunService:IsStudio() then
	_G.LatteTest = function(target)
		hold(true)
		local r = Latte.play({ target = target })
		hold(false)
		print(string.format("[Latte] test level %.3f target %.3f diff %.3f good %s score %d t %.1f", r.level, r.target, r.diff, tostring(r.good), r.score, r.t))
		return r
	end
end
