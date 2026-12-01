-- 미닫이 자동문 (2026-12-01 사용자 "사람 다가가면 문이 옆으로 밀리면서 열리게", 새 슈퍼 Workspace.AlleyMarket_New1130)
--   Workspace 안 속성 AutoDoor = true인 Model(또는 Folder)이 문 한 짝. 안의 부품을 모두 같이 움직임.
--     DoorSlide (Vector3, 월드 방향) = 열렸을 때 옮겨 가는 거리 (새 슈퍼: 오른쪽 문이 왼쪽 문 앞으로 8.24)
--     DoorRange (숫자, 기본 10) = 문 가운데에서 이 거리 안에 사람(캐릭터)이 있으면 열림. 모두 나가면 1초 뒤 닫힘
--   부품은 Anchored 그대로 CFrame만 Tween (서버에서 움직여 모두에게 같게 보임). 열리면 문 부품 충돌을 꺼서 걸리지 않게 함.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local AutoDoor = {}

local OPEN_TIME = 0.45
local CLOSE_DELAY = 1.0

local doors = {}

local function add(m)
	local parts = {}
	local sum, n = Vector3.zero, 0
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			table.insert(parts, { part = d, home = d.CFrame, collide = d.CanCollide })
			sum += d.Position
			n += 1
		end
	end
	if n == 0 then
		return
	end
	local slide = m:GetAttribute("DoorSlide")
	if typeof(slide) ~= "Vector3" then
		return
	end
	table.insert(doors, {
		model = m,
		parts = parts,
		center = sum / n,
		slide = slide,
		range = tonumber(m:GetAttribute("DoorRange")) or 10,
		open = false,
		lastNear = 0,
	})
end

local function setOpen(door, open)
	if door.open == open then
		return
	end
	door.open = open
	door.model:SetAttribute("DoorOpen", open)
	local info = TweenInfo.new(OPEN_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, e in ipairs(door.parts) do
		if open then
			e.part.CanCollide = false
		end
		local tw = TweenService:Create(e.part, info, { CFrame = open and (e.home + door.slide) or e.home })
		if not open then
			tw.Completed:Connect(function(state)
				if state == Enum.PlaybackState.Completed and not door.open then
					e.part.CanCollide = e.collide
				end
			end)
		end
		tw:Play()
	end
end

local function anyoneNear(door)
	for _, plr in ipairs(Players:GetPlayers()) do
		local char = plr.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and (root.Position - door.center).Magnitude <= door.range then
			return true
		end
	end
	return false
end

function AutoDoor.init()
	for _, d in ipairs(workspace:GetDescendants()) do
		if (d:IsA("Model") or d:IsA("Folder")) and d:GetAttribute("AutoDoor") then
			add(d)
		end
	end
	print(string.format("[AutoDoor] 자동문 %d짝", #doors))
	if #doors == 0 then
		return
	end
	task.spawn(function()
		while true do
			local now = os.clock()
			for _, door in ipairs(doors) do
				if door.model.Parent then
					if anyoneNear(door) then
						door.lastNear = now
						setOpen(door, true)
					elseif door.open and now - door.lastNear >= CLOSE_DELAY then
						setOpen(door, false)
					end
				end
			end
			task.wait(0.15)
		end
	end)
end

return AutoDoor
