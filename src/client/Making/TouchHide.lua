-- 폰 이동 조이스틱·점프 버튼 숨기기 (1232 사용자 폰 사진: 제작 화면 중에도 조이스틱·점프가 떠서 도안 카드를 가림).
-- TouchGui.Enabled만 끄면 Roblox 조작 스크립트가 다시 켤 때가 있어서 GuiService.TouchControlsEnabled로 숨김.
-- 여러 화면이 같이 써도 서로 덮어쓰지 않게 이름(key)별로 모음: 하나라도 숨기는 중이면 숨김, 다 풀리면 되돌림.
--   TouchHide.set("making", true) / TouchHide.set("making", false)
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")

local TouchHide = {}

local keys = {} -- [이름] = true
local original = nil -- 처음 숨기기 전 값 (다 풀리면 이 값으로)

local function anyOn()
	return next(keys) ~= nil
end

local function apply()
	if anyOn() then
		if original == nil then
			original = GuiService.TouchControlsEnabled
		end
		GuiService.TouchControlsEnabled = false
	elseif original ~= nil then
		GuiService.TouchControlsEnabled = original
		original = nil
	end
end

function TouchHide.set(key, on)
	keys[key] = on and true or nil
	apply()
end

function TouchHide.isOn(key)
	return keys[key] == true
end

-- 다른 스크립트·리스폰이 다시 켜도 숨기는 동안은 계속 숨김
GuiService:GetPropertyChangedSignal("TouchControlsEnabled"):Connect(function()
	if anyOn() and GuiService.TouchControlsEnabled then
		GuiService.TouchControlsEnabled = false
	end
end)
Players.LocalPlayer.CharacterAdded:Connect(function()
	task.defer(apply)
end)

return TouchHide
