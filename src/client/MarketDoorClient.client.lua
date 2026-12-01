-- 골목 슈퍼 미닫이 문 (2026-12-01 사용자 "새 슈퍼 골목에 배치", "슈퍼 문 열릴 때 효과음 추가")
--   문짝 = Workspace.Alley.AlleyMarket 안에서 속성 DoorSlide(숫자, 스터드)가 있는 Model 또는 BasePart (편집 화면 틀 AlleyMarket에서 넣음).
--   내 캐릭터가 문(MarketDoor 표시, 없으면 MarketSpot) 가까이 오면 문짝이 문 가운데에서 바깥쪽 옆으로 DoorSlide만큼 밀려 열리고,
--   멀어지면 닫힘. 내 화면에서만 움직임 (문짝 충돌도 열려 있는 동안 내 화면에서 끔 → 들어갈 수 있음).
--   열릴 때 가게 문 종소리 (Pro Sound Effects "Shop Door Bell", 무료).

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local me = Players.LocalPlayer

local OPEN_DIST = 9 -- 문 가운데에서 이만큼 안으로 오면 열림 (수평 거리)
local CLOSE_DIST = 12 -- 이만큼 밖으로 나가면 닫힘
local SLIDE_TIME = 0.45
local BELL_ID = "rbxassetid://9125935023"
local BELL_VOLUME = 0.6

local state = nil -- { market, door, leaves = { { parts = { [part] = closedCF }, offset = Vector3 } }, open, sound }

local function partsOf(leaf)
	local out = {}
	if leaf:IsA("BasePart") then
		table.insert(out, leaf)
	end
	for _, d in ipairs(leaf:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(out, d)
		end
	end
	return out
end

local function centerOf(parts)
	local sum = Vector3.zero
	for _, p in ipairs(parts) do
		sum += p.Position
	end
	return #parts > 0 and sum / #parts or Vector3.zero
end

local function setup(m)
	local door = m:FindFirstChild("MarketDoor", true) or m:FindFirstChild("MarketSpot", true)
	if not (door and door:IsA("BasePart")) then
		return nil
	end
	local right = door.CFrame.RightVector
	local st = { market = m, door = door, leaves = {}, open = false }
	for _, d in ipairs(m:GetDescendants()) do
		local slide = d:GetAttribute("DoorSlide")
		if type(slide) == "number" and (d:IsA("Model") or d:IsA("BasePart")) then
			local parts = partsOf(d)
			if #parts > 0 then
				-- 문 가운데에서 이 문짝이 있는 쪽으로 밀림 (양쪽 미닫이)
				local side = (centerOf(parts) - door.Position):Dot(right) >= 0 and 1 or -1
				local leaf = { parts = {}, offset = right * side * slide }
				for _, p in ipairs(parts) do
					leaf.parts[p] = { cf = p.CFrame, collide = p.CanCollide }
				end
				table.insert(st.leaves, leaf)
			end
		end
	end
	if #st.leaves == 0 then
		return nil
	end
	local s = Instance.new("Sound")
	s.Name = "DoorBell"
	s.SoundId = BELL_ID
	s.Volume = BELL_VOLUME
	s.RollOffMaxDistance = 60
	s.Parent = door
	st.sound = s
	return st
end

local function move(open)
	if not state or state.open == open then
		return
	end
	state.open = open
	local info = TweenInfo.new(SLIDE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, leaf in ipairs(state.leaves) do
		for p, c in pairs(leaf.parts) do
			if p.Parent then
				local goal = open and (c.cf + leaf.offset) or c.cf
				TweenService:Create(p, info, { CFrame = goal }):Play()
				if open then
					p.CanCollide = false
				end
			end
		end
	end
	if not open then
		-- 다 닫힌 뒤 충돌을 원래대로
		task.delay(SLIDE_TIME, function()
			if state and not state.open then
				for _, leaf in ipairs(state.leaves) do
					for p, c in pairs(leaf.parts) do
						if p.Parent then
							p.CanCollide = c.collide
						end
					end
				end
			end
		end)
	end
	if open and state.sound then
		state.sound.TimePosition = 0
		state.sound:Play()
	end
end

local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 0.15 then
		return
	end
	acc = 0
	if not state or not state.market.Parent then
		local alley = workspace:FindFirstChild("Alley")
		local m = alley and alley:FindFirstChild("AlleyMarket")
		state = m and setup(m) or nil
		if not state then
			return
		end
	end
	local char = me.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then
		return
	end
	local d = root.Position - state.door.Position
	local flat = Vector3.new(d.X, 0, d.Z).Magnitude
	if not state.open and flat <= OPEN_DIST then
		move(true)
	elseif state.open and flat >= CLOSE_DIST then
		move(false)
	end
end)
