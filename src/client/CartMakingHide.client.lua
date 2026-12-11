-- 출장지 만들기 화면에서 리어카 파라솔 숨기기 (1298-2, 2026-12-12 사용자 "파라솔 처음 높이로, 만들기 화면에서 안 보이게")
--   출장지에서는 작업대가 리어카 윗판에 0.43배로 올라가 만들기 카메라(윗판 위 y 9~11)가 파라솔 천 안에 들어간다.
--   내가 만드는 동안(속성 Making) 내 출장 공간(workspace.Trips.Trip_<내 UserId>) 안에서
--   속성 HideInMaking이 켜진 부품(파라솔 천·기둥·전구 줄, 전구 폴더 Bulbs 안 전부)을 내 화면에서만 숨긴다.
--   서버 값은 그대로 (LocalTransparencyModifier, 빛은 Enabled만 잠깐 끔).

local Players = game:GetService("Players")

local player = Players.LocalPlayer
local hidden = {} -- [Instance] = 원래 값 (빛만)
local active = false

local function eachTarget(root, fn)
	for _, d in ipairs(root:GetDescendants()) do
		if d:GetAttribute("HideInMaking") then
			if d:IsA("BasePart") or d:IsA("Light") then
				fn(d)
			end
			for _, k in ipairs(d:GetDescendants()) do
				if k:IsA("BasePart") or k:IsA("Light") then
					fn(k)
				end
			end
		end
	end
end

local function hide(x)
	if hidden[x] ~= nil then
		return
	end
	if x:IsA("Light") then
		hidden[x] = x.Enabled
		x.Enabled = false
	else
		hidden[x] = true
		x.LocalTransparencyModifier = 1
	end
end

local function showAll()
	for x, v in pairs(hidden) do
		if x.Parent then
			if x:IsA("Light") then
				x.Enabled = v
			else
				x.LocalTransparencyModifier = 0
			end
		end
	end
	table.clear(hidden)
end

local function myTrip()
	local trips = workspace:FindFirstChild("Trips")
	return trips and trips:FindFirstChild("Trip_" .. player.UserId)
end

local function update()
	local want = player:GetAttribute("Making") == true and player:GetAttribute("OnTrip") ~= nil
	if want then
		local trip = myTrip()
		if trip then
			eachTarget(trip, hide)
		end
		active = true
	elseif active then
		active = false
		showAll()
	end
end

player:GetAttributeChangedSignal("Making"):Connect(update)
player:GetAttributeChangedSignal("OnTrip"):Connect(update)
-- 스트리밍으로 리어카가 늦게 들어와도 숨김 (만드는 동안만 1초마다 다시 봄)
task.spawn(function()
	while true do
		task.wait(1)
		if active then
			update()
		end
	end
end)
update()
