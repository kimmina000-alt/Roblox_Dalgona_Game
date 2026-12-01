-- 노점 천막·파라솔 고정 시점 (묶음 1219, 사용자 사진 req-1219-3):
--   내 노점 천막(또는 파라솔) 아래로 걸어 들어가면 작업대·진열대를 위에서 비스듬히 내려다보는 고정 화면이 되고,
--   점프하면 천막 밖(들어오기 전 자리)으로 나가며 원래 플레이 카메라로 돌아감. 걸어서 나가도 돌아감.
-- 영역: 부지 안 StallDecor 모델(BuildService가 놓는 파라솔·천막) 속 Part "StallZone" (골목 3D 세션, 속성 Kind·PlotIndex·OwnerUserId).
--   상자 바닥 = 땅, 윗면 = 지붕·천 아래 (카메라가 이 높이 아래에 머묾). 없으면 모델 경계 상자로 대신 판정.
-- 다른 카메라와 다투지 않음: 제작(CameraRig)이 잡고 있으면 손 떼고, 제작에서 나올 때 천막 안이면 CameraRig.afterRelease로
--   바로 고정 시점으로 돌아옴 (1216 "나올 때 캐릭터 뒤로"는 천막 밖에서만). 꾸미기·인트로 등 다른 스크립트가 카메라를
--   옮기면(우리가 놓은 CFrame과 달라지면) 그동안 멈췄다가 그쪽이 Custom으로 돌려놓으면 다시 확인.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local Making = script.Parent:WaitForChild("Making")
local CameraRig = require(Making:WaitForChild("CameraRig"))
local Workstations = require(Making:WaitForChild("Workstations"))
local ViewClear = Making:FindFirstChild("ViewClear") and require(Making.ViewClear)

local FOV = 60
local PITCH = math.rad(58) -- 내려다보는 각도 (사진 3: 위에서 비스듬히)
local DIST_K = 0.58 -- 카메라 거리 = 작업대 상판 긴 변 × 이 값
local CHECK_EVERY = 0.1

local fixed = false -- 고정 시점 중
local paused = false -- 다른 스크립트가 카메라를 잡아 잠시 멈춤
local placed = nil -- 마지막으로 놓은 카메라 CFrame
local lastOutside = nil -- 영역 밖에서 마지막으로 서 있던 자리 (점프로 나갈 곳)
local acc = CHECK_EVERY

local function rootPart()
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart"), char and char:FindFirstChildOfClass("Humanoid")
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
		-- 골목 3D 세션 형식 (fix/stall-tent-1219 d3d93b4): 꾸미기 전체 상자 (바닥 = 노점 바닥, 윗면 = 천 끝).
		-- 카메라는 지붕 아래에 있어야 하니 윗면을 15% 내려서 씀 (바닥은 그대로)
		local h = z.Size.Y * 0.85
		local bottom = z.CFrame * CFrame.new(0, -z.Size.Y / 2, 0)
		return { cf = bottom * CFrame.new(0, h / 2, 0), size = Vector3.new(z.Size.X, h, z.Size.Z), ws = ws, decor = decor }
	end
	-- 대신: 모델 경계 상자 (모델 방향 기준). 천막은 벽 안쪽, 파라솔은 천 아래만 되게 조금 줄이고, 윗면은 지붕 아래로
	local cf, size = decor:GetBoundingBox()
	local key = decor:GetAttribute("StallKey")
	local k = key == "parasol" and 0.8 or 0.9
	local h = size.Y * 0.85
	local bottom = cf.Position.Y - size.Y / 2
	return {
		cf = CFrame.new(cf.Position.X, bottom + h / 2, cf.Position.Z) * cf.Rotation,
		size = Vector3.new(size.X * k, h, size.Z * k),
		ws = ws,
		decor = decor,
	}
end

local function inside(zone, pos, margin)
	local v = zone.cf:PointToObjectSpace(pos)
	local m = margin or 0
	return math.abs(v.X) <= zone.size.X / 2 + m and math.abs(v.Z) <= zone.size.Z / 2 + m and v.Y >= -zone.size.Y / 2 - 4 and v.Y <= zone.size.Y / 2
end

-- 고정 시점 자리: 작업대 앞(플레이어 쪽 +Z)에서 상판 가운데를 PITCH로 내려다봄. 지붕(영역 윗면) 아래로 높이 제한
local function fixedPose(zone)
	local ws = zone.ws
	local origin = ws:GetPivot()
	local top = ws:FindFirstChild("TableTop")
	local center, w
	if top and top:IsA("BasePart") then
		center = top.Position + Vector3.new(0, top.Size.Y / 2, 0)
		w = math.max(top.Size.X, top.Size.Z)
	else
		local cf, size = ws:GetBoundingBox()
		center = cf.Position
		w = math.max(size.X, size.Z)
	end
	local fwd = origin:VectorToWorldSpace(Vector3.new(0, 0, 1))
	fwd = Vector3.new(fwd.X, 0, fwd.Z).Unit
	local look = center - fwd * (w * 0.04)
	local d = w * DIST_K
	local up, back = d * math.sin(PITCH), d * math.cos(PITCH)
	local ceiling = zone.cf.Position.Y + zone.size.Y / 2 - 0.4
	if look.Y + up > ceiling and ceiling > look.Y + 2 then
		local s = (ceiling - look.Y) / up
		up, back = up * s, back * s
	end
	return CFrame.lookAt(look + fwd * back + Vector3.new(0, up, 0), look)
end

local function enter(zone)
	local cam = workspace.CurrentCamera
	fixed, paused = true, false
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = FOV
	placed = fixedPose(zone)
	cam.CFrame = placed
	if ViewClear then
		ViewClear.start(zone.ws) -- 지붕·천·기둥이 작업대를 가리면 내 화면에서만 숨김
	end
end

-- 플레이 카메라로: 캐릭터 뒤에서 보게 놓고 Custom (CameraRig.release와 같은 자리)
local function leave()
	local wasPaused = paused
	fixed, paused, placed = false, false, nil
	if ViewClear and not CameraRig.busy() then
		ViewClear.stop()
	end
	if wasPaused or CameraRig.busy() then
		return -- 지금 카메라는 다른 스크립트 것
	end
	local cam = workspace.CurrentCamera
	local root, hum = rootPart()
	cam.FieldOfView = 70
	if hum then
		cam.CameraSubject = hum
	end
	if root then
		local fwd = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
		fwd = fwd.Magnitude > 1e-3 and fwd.Unit or Vector3.new(0, 0, -1)
		local head = root.Position + Vector3.new(0, 1.5, 0)
		cam.CFrame = CFrame.lookAt(head - fwd * 11 + Vector3.new(0, 3.5, 0), head)
		cam.Focus = CFrame.new(head)
	end
	cam.CameraType = Enum.CameraType.Custom
end

-- 제작에서 나올 때 (CameraRig.release): 천막 안이면 바로 고정 시점
CameraRig.afterRelease = function()
	local root = rootPart()
	local zone = root and myZone()
	if zone and inside(zone, root.Position) then
		enter(zone)
		return true
	end
	if fixed then
		fixed, paused, placed = false, false, nil
	end
	return false
end

-- 점프 = 천막 밖으로 (PC 스페이스·폰 점프 버튼 모두 JumpRequest)
local jumping = false
UserInputService.JumpRequest:Connect(function()
	if not fixed or paused or jumping or CameraRig.busy() then
		return
	end
	local root, hum = rootPart()
	local zone = root and myZone()
	if not (zone and hum and hum.Health > 0) then
		return
	end
	jumping = true
	-- 나갈 곳: 들어오기 전 자리 (없으면 작업대 앞쪽 영역 끝 밖). 영역 가운데에서 1.5 더 멀리
	local target = lastOutside
	if not target or inside(zone, target, 0.5) then
		local fwd = zone.ws:GetPivot():VectorToWorldSpace(Vector3.new(0, 0, 1))
		local v = zone.cf:VectorToObjectSpace(Vector3.new(fwd.X, 0, fwd.Z).Unit)
		local reach = math.abs(v.X) > math.abs(v.Z) and zone.size.X / 2 or zone.size.Z / 2
		target = zone.cf.Position + Vector3.new(fwd.X, 0, fwd.Z).Unit * (reach + 2.5)
		target = Vector3.new(target.X, root.Position.Y, target.Z)
	end
	local away = Vector3.new(target.X - zone.cf.Position.X, 0, target.Z - zone.cf.Position.Z)
	if away.Magnitude > 1e-3 then
		target += away.Unit * 1.5
	end
	local face = away.Magnitude > 1e-3 and away.Unit or root.CFrame.LookVector
	player.Character:PivotTo(CFrame.lookAt(target, target + face))
	leave()
	task.delay(0.3, function()
		jumping = false
	end)
end)

RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < CHECK_EVERY then
		return
	end
	acc = 0
	local cam = workspace.CurrentCamera
	local root, hum = rootPart()
	if not (root and hum) or hum.Health <= 0 then
		if fixed then
			leave()
		end
		return
	end
	local zone = myZone()
	local isIn = zone ~= nil and inside(zone, root.Position)
	if not isIn and zone and not inside(zone, root.Position, 1) then
		lastOutside = root.Position
	end
	if CameraRig.busy() then
		return -- 만드는 중: 제작 카메라 것 (끝나면 afterRelease)
	end
	if fixed then
		if not isIn then
			leave()
			return
		end
		if paused then
			-- 다른 스크립트가 Custom으로 돌려놓으면 다시 고정
			if cam.CameraType == Enum.CameraType.Custom then
				enter(zone)
			end
			return
		end
		-- 다른 스크립트가 카메라를 옮겼으면 그동안 손 뗌
		if cam.CameraType ~= Enum.CameraType.Scriptable or (placed and (cam.CFrame.Position - placed.Position).Magnitude > 0.05) then
			paused = true
			if ViewClear then
				ViewClear.stop()
			end
			return
		end
		-- 작업대·천막이 옮겨졌으면(꾸미기·성장) 따라감
		local p = fixedPose(zone)
		if (p.Position - placed.Position).Magnitude > 0.05 then
			placed = p
			cam.CFrame = p
		end
	elseif isIn and cam.CameraType == Enum.CameraType.Custom then
		enter(zone)
	end
end)

player.CharacterAdded:Connect(function()
	if fixed then
		fixed, paused, placed = false, false, nil
		if ViewClear and not CameraRig.busy() then
			ViewClear.stop()
		end
	end
	lastOutside = nil
end)
