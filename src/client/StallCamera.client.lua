-- 노점 천막·파라솔 안 자리 고정 (묶음 1219, 사용자 사진 req-1219-3 → 고쳐 달라고 함):
--   내 노점 천막(또는 파라솔) 아래로 걸어 들어가면 캐릭터가 손 제작대 앞(만드는 사람 자리)에 서서 제작대를 봄.
--   카메라는 평소 플레이 카메라 그대로 (돌려 보기·확대·축소 됨). 이동 막대·WASD로는 자리를 못 벗어나고(걷기 속도 0),
--   점프하면 천막 밖(들어오기 전 자리)으로 나가며 걷기 속도가 돌아옴.
--   만들기에서 X로 나오면 천막 안이면 다시 제작대 앞 자리에 섬 (CameraRig.afterRelease).
-- 영역: 부지 안 StallDecor 모델 속 Part "StallZone" (골목 3D 세션 fix/stall-tent-1219 f1ebfd4: 바닥 = 땅,
--   윗면 = 지붕 시작·천 가장자리, 속성 Kind·PlotIndex·OwnerUserId). 없으면 모델 경계 상자로 대신 판정.
-- 걷기 속도: 들어올 때 값을 따로 저장해 두고 나갈 때 돌려줌. 만드는 동안 MakingClient가 0을 저장했다가 0으로 돌려놓아도
--   자리 고정 중이라 그대로 맞음.

-- 1222 사용자 결정 "들어가면 자리 고정 없애기": 꺼 둠. 천막·파라솔 아래에서도 보통처럼 걷고 카메라도 일반 그대로.
-- 만들기 X로 나올 때 카메라 복귀(1216, CameraRig.release)는 이 스크립트와 상관없이 그대로 동작 (afterRelease = nil).
-- 다시 켜려면 아래 ENABLED를 true로.
local ENABLED = false
if not ENABLED then
	return
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local Making = script.Parent:WaitForChild("Making")
local CameraRig = require(Making:WaitForChild("CameraRig"))
local Workstations = require(Making:WaitForChild("Workstations"))

local CHECK_EVERY = 0.1
local STAND_OUT = 1.8 -- 상판 앞 가장자리에서 이만큼 바깥에 섬
local DRIFT = 1.2 -- 자리에서 이만큼 밀려나면 다시 세움

local locked = false -- 제작대 앞에 세워 둔 중
local savedSpeed = nil -- 들어올 때 걷기 속도
local lastOutside = nil -- 영역 밖에서 마지막으로 서 있던 자리 (점프로 나갈 곳)
local acc = CHECK_EVERY

local function charParts()
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart"), char and char:FindFirstChildOfClass("Humanoid")
end

local function making()
	return player:GetAttribute("Making") == true or CameraRig.busy()
end

-- 내 노점 영역: { cf, size, ws } 또는 nil
local function myZone()
	local ws = Workstations.mine()
	local plot = ws and ws.Parent
	local decor = plot and plot:FindFirstChild("StallDecor")
	if not decor then
		return nil
	end
	local z = decor:FindFirstChild("StallZone", true)
	if z and z:IsA("BasePart") then
		return { cf = z.CFrame, size = z.Size, ws = ws }
	end
	local cf, size = decor:GetBoundingBox()
	local k = decor:GetAttribute("StallKey") == "parasol" and 0.8 or 0.9
	local h = size.Y * 0.85
	local bottom = cf.Position.Y - size.Y / 2
	return {
		cf = CFrame.new(cf.Position.X, bottom + h / 2, cf.Position.Z) * cf.Rotation,
		size = Vector3.new(size.X * k, h, size.Z * k),
		ws = ws,
	}
end

local function inside(zone, pos, margin)
	local v = zone.cf:PointToObjectSpace(pos)
	local m = margin or 0
	return math.abs(v.X) <= zone.size.X / 2 + m and math.abs(v.Z) <= zone.size.Z / 2 + m and v.Y >= -zone.size.Y / 2 - 4 and v.Y <= zone.size.Y / 2 + 2
end

-- 만드는 사람 자리: 작업대 프롬프트(상판 앞 가장자리 가운데, WorkstationBuilder PromptAtt) 바로 앞, 제작대를 보는 방향
local function standCFrame(ws, root)
	local fwd = ws:GetPivot():VectorToWorldSpace(Vector3.new(0, 0, 1)) -- 플레이어 쪽 (CameraRig와 같은 약속)
	fwd = Vector3.new(fwd.X, 0, fwd.Z).Unit
	local top = ws:FindFirstChild("TableTop")
	local att = top and top:FindFirstChild("PromptAtt")
	local edge
	if att and att:IsA("Attachment") then
		edge = att.WorldPosition
	else
		local cf, size = ws:GetBoundingBox()
		edge = cf.Position + fwd * (math.min(size.X, size.Z) / 2)
	end
	local p = Vector3.new(edge.X, root.Position.Y, edge.Z) + fwd * STAND_OUT
	return CFrame.lookAt(p, p - fwd)
end

local function placeAtStation(zone)
	local root = charParts()
	if root and player.Character then
		player.Character:PivotTo(standCFrame(zone.ws, root))
	end
end

local function lock(zone)
	local _, hum = charParts()
	if not hum then
		return
	end
	locked = true
	if hum.WalkSpeed > 0 then
		savedSpeed = hum.WalkSpeed
	end
	savedSpeed = savedSpeed or 16
	hum.WalkSpeed = 0
	placeAtStation(zone)
end

local function unlock()
	locked = false
	local _, hum = charParts()
	if hum and savedSpeed then
		hum.WalkSpeed = savedSpeed
	end
	savedSpeed = nil
end

-- 만들기에서 나올 때 (CameraRig.release → 캐릭터 뒤로 카메라를 놓기 전): 천막 안이면 다시 제작대 앞에 세움.
-- false를 돌려줘서 카메라는 1216처럼 캐릭터 뒤 → 제작대를 보는 방향으로 놓임
CameraRig.afterRelease = function()
	local root = charParts()
	local zone = root and myZone()
	if zone and (locked or inside(zone, root.Position)) then
		if not locked then
			lock(zone)
		else
			placeAtStation(zone)
		end
	end
	return false
end

-- 점프 = 천막 밖으로 (PC 스페이스·폰 점프 버튼 모두 JumpRequest)
local jumping = false
UserInputService.JumpRequest:Connect(function()
	if not locked or jumping or making() then
		return
	end
	if workspace.CurrentCamera.CameraType == Enum.CameraType.Scriptable then
		return -- 꾸미기 등 다른 화면 중
	end
	local root, hum = charParts()
	local zone = root and myZone()
	if not (zone and hum and hum.Health > 0) then
		unlock()
		return
	end
	jumping = true
	local target = lastOutside
	if not target or inside(zone, target, 0.5) then
		local fwd = zone.ws:GetPivot():VectorToWorldSpace(Vector3.new(0, 0, 1))
		fwd = Vector3.new(fwd.X, 0, fwd.Z).Unit
		local v = zone.cf:VectorToObjectSpace(fwd)
		local reach = math.abs(v.X) > math.abs(v.Z) and zone.size.X / 2 or zone.size.Z / 2
		target = zone.cf.Position + fwd * (reach + 2.5)
		target = Vector3.new(target.X, root.Position.Y, target.Z)
	end
	local away = Vector3.new(target.X - zone.cf.Position.X, 0, target.Z - zone.cf.Position.Z)
	if away.Magnitude > 1e-3 then
		target += away.Unit * 1.5
	end
	local face = away.Magnitude > 1e-3 and away.Unit or root.CFrame.LookVector
	unlock()
	player.Character:PivotTo(CFrame.lookAt(target, target + face))
	task.delay(0.4, function()
		jumping = false
	end)
end)

RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < CHECK_EVERY then
		return
	end
	acc = 0
	local root, hum = charParts()
	if not (root and hum) or hum.Health <= 0 then
		return
	end
	local zone = myZone()
	if not zone then
		if locked then
			unlock() -- 천막을 치웠거나 가게로 바뀜
		end
		return
	end
	local isIn = inside(zone, root.Position)
	if not locked and not isIn and not inside(zone, root.Position, 1) then
		lastOutside = root.Position
	end
	if making() then
		return -- 만드는 중: 끝나면 afterRelease
	end
	if workspace.CurrentCamera.CameraType == Enum.CameraType.Scriptable then
		return -- 꾸미기·인트로 등 다른 화면 중
	end
	if locked then
		if hum.WalkSpeed ~= 0 then
			if hum.WalkSpeed > 0 then
				savedSpeed = hum.WalkSpeed
			end
			hum.WalkSpeed = 0
		end
		-- 밀려나면(손님·물리) 다시 세움. 작업대를 옮겼으면 새 자리로
		local want = standCFrame(zone.ws, root)
		local off = Vector3.new(root.Position.X - want.Position.X, 0, root.Position.Z - want.Position.Z)
		if off.Magnitude > DRIFT and not jumping then
			player.Character:PivotTo(want)
		end
	elseif isIn and not jumping then
		lock(zone)
	end
end)

player.CharacterAdded:Connect(function()
	locked = false
	savedSpeed = nil
	lastOutside = nil
end)
