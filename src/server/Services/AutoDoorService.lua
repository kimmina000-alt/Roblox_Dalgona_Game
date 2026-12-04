-- 미닫이 자동문 (2026-12-01 사용자 "사람 다가가면 문이 옆으로 밀리면서 열리게", 새 슈퍼 Workspace.AlleyMarket_New1130)
--   Workspace 안 속성 AutoDoor = true인 Model(또는 Folder)이 문 한 짝. 안의 부품을 모두 같이 움직임.
--     DoorSlide (Vector3, 월드 방향) = 열렸을 때 옮겨 가는 거리 (새 슈퍼: 오른쪽 문이 왼쪽 문 앞으로 8.24)
--     DoorRange (숫자, 기본 10) = 문 가운데에서 이 거리 안에 사람(캐릭터)이 있으면 열림. 모두 나가면 1초 뒤 닫힘
--   부품은 Anchored 그대로 CFrame만 Tween (서버에서 움직여 모두에게 같게 보임). 열리면 문 부품 충돌을 꺼서 걸리지 않게 함.
--
-- 여닫이 문 (1230 3차 사용자: 5단계 문·4·5단계 창문·슈퍼 앞 나무 문). 속성 DoorKind가 있는 Model / BasePart / Folder가 문 한 짝
--   (DoorKind가 있으면 위 미닫이 DoorSlide보다 먼저. 나중에 생긴 것(가게 성장 단계 복제 등)도 DescendantAdded로 붙음)
--     DoorKind = "auto"  : 사람이 DoorRange(기본 8) 안에 오면 열리고, 모두 멀어지면 1초 뒤 닫힘
--                "click"·"window" : 문짝을 클릭(탭)하면 열리고 다시 누르면 닫힘. 같은 DoorGroup(문자열, 없으면 같은 부모)끼리 같이 여닫음 (양쪽 창문)
--     Hinge   = "+X" / "-X" / "+Z" / "-Z" : 문짝 자기 축(부품이면 부품 CFrame, 모델이면 GetBoundingBox 방향)에서 경첩이 붙은 가장자리
--               또는 Vector3 = 문짝 기준 로컬 경첩 위치. 회전축은 문짝 위쪽(UpVector)
--     OpenDir = "+Z" / "-Z" / "+X" / "-X" : 열릴 때 손잡이 쪽 끝이 가는 방향(문짝 로컬). 숫자면 회전 부호(+1 / -1). 없으면 "-Z"(앞쪽)
--     OpenAngle = 열리는 각도(도, 기본 90)
--     (1243 사용자 "가게 문: 캐릭터가 들어가면 안쪽으로 나오면 바깥쪽으로 문 열리게") DoorKind "auto"는 다가온 사람 반대쪽으로 열림
--       (밖에서 오면 안쪽, 안에서 나가면 바깥쪽). 닫혀 있을 때 방향을 정함. 속성 SwingAway = false면 예전처럼 OpenDir 쪽으로만
--     (1243 사용자 "창문: 가게 주인만") "click"·"window"는 문짝 위쪽 어딘가에 속성 OwnerUserId(가게 성장 폴더·가게 부지)가 있으면
--       그 사람만 누를 수 있음. 없으면 누구나
--   3D 세션 방식(1230 3차, 우선): 문짝 Model의 WorldPivot = 경첩, HingeAxis(Vector3), OpenDir(Vector3 = 손잡이 쪽이 가는 방향)는
--     단계 모델(속성 FootSize가 있는 위 Model) 기준, HingeSpace = "World"면 월드 기준. 회전 부호는 OpenDir 쪽으로 가는 쪽을 고름

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local AutoDoor = {}

local OPEN_TIME = 0.45
local CLOSE_DELAY = 1.0

local doors = {}

-- 닫힌 채 고정할 미닫이 (1230 3차 사용자 "오른쪽문 안 열리게 고정": 골목 슈퍼 Mk_Look의 오른쪽 자동문 문.001).
-- 속성 DoorLocked = true여도 고정. 왼쪽 나무 문(문)만 열림 (1231부터 미닫이, 아래 SLIDE_INSTEAD)
-- 이름 = 부모 이름. Studio에서 가져온 문 이름이 한글 글자가 아니라 역슬래시 + "ubb38.001" 글자 그대로라 둘 다 (1230 시험에서 확인)
local LITERAL = string.char(92) .. "ubb38.001" -- 역슬래시 + ubb38.001
local LOCKED = { [utf8.char(0xBB38) .. ".001"] = "Mk_Look", [LITERAL] = "Mk_Look" }

local function locked(m)
	if m:GetAttribute("DoorLocked") then
		return true
	end
	local parentName = LOCKED[m.Name]
	return parentName ~= nil and m.Parent ~= nil and m.Parent.Name == parentName
end

-- 여닫이 대신 미닫이로 열 문 (1231 사용자 사진 44 "슈퍼 문 미닫이로 변경"): 골목 슈퍼 왼쪽 나무 문(문)이 오른쪽 고정 문 쪽으로
-- 옆으로 밀림. 3D 표시(DoorKind "auto", OpenDir)는 그대로 두고 여기서 미닫이로 바꿔 씀. 문종 소리(DoorOpen)도 그대로
local LITERAL_LEFT = string.char(92) .. "ubb38"
local SLIDE_INSTEAD = { [utf8.char(0xBB38)] = "Mk_Look", [LITERAL_LEFT] = "Mk_Look" }

local function slideInstead(m)
	local parentName = SLIDE_INSTEAD[m.Name]
	return parentName ~= nil and m.Parent ~= nil and m.Parent.Name == parentName
end

-- 미는 거리·방향: 같은 부모 안 고정 문(문.001) 쪽으로 문 폭만큼, 고정 문과 부딪히지 않게 가게 안쪽(OpenDir, 기본 -Z)으로 문 두께만큼 비켜서
local INWARD = { ["+X"] = Vector3.xAxis, ["-X"] = -Vector3.xAxis, ["+Z"] = Vector3.zAxis, ["-Z"] = -Vector3.zAxis }
local function slideFor(m)
	if not m:IsA("Model") then
		return nil
	end
	local cf, size = m:GetBoundingBox()
	local dir = 1
	for _, sib in ipairs(m.Parent:GetChildren()) do
		if sib ~= m and sib:IsA("Model") and locked(sib) then
			local scf = sib:GetBoundingBox()
			dir = (scf.Position - cf.Position):Dot(cf.RightVector) >= 0 and 1 or -1
			break
		end
	end
	local inward = cf:VectorToWorldSpace(INWARD[tostring(m:GetAttribute("OpenDir") or "-Z")] or -Vector3.zAxis)
	return cf.RightVector * dir * size.X * 0.95 + inward * (size.Z + 0.1)
end

local function add(m, slideOverride)
	if m:GetAttribute("DoorKind") and not slideOverride then
		return -- 여닫이 문은 아래 addSwing
	end
	if locked(m) then
		return
	end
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
	local slide = slideOverride or m:GetAttribute("DoorSlide")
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

---------------------------------------------------------------- 여닫이 문
local RunService = game:GetService("RunService")
local ownerOf -- 아래에서 정의
local swings = {}
local swingSet = {}
local SWING_TIME = 0.5

local AXES = {
	["+X"] = Vector3.new(1, 0, 0),
	["-X"] = Vector3.new(-1, 0, 0),
	["+Z"] = Vector3.new(0, 0, 1),
	["-Z"] = Vector3.new(0, 0, -1),
}

local function leafParts(leaf)
	local list = {}
	if leaf:IsA("BasePart") then
		table.insert(list, leaf)
	end
	for _, d in ipairs(leaf:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(list, d)
		end
	end
	return list
end

-- 문짝 기준 틀과 크기
local function leafFrame(leaf, parts)
	if leaf:IsA("BasePart") then
		return leaf.CFrame, leaf.Size
	elseif leaf:IsA("Model") then
		return leaf:GetBoundingBox()
	end
	-- Folder: 가장 큰 부품 방향으로 상자
	local big, bigV
	for _, p in ipairs(parts) do
		local v = p.Size.X * p.Size.Y * p.Size.Z
		if not bigV or v > bigV then
			big, bigV = p, v
		end
	end
	local rot = big.CFrame.Rotation
	local mn, mx
	for _, p in ipairs(parts) do
		local c = (rot:Inverse() * p.CFrame)
		local h = p.Size / 2
		local e = Vector3.new(
			math.abs(c.RightVector.X) * h.X + math.abs(c.UpVector.X) * h.Y + math.abs(c.LookVector.X) * h.Z,
			math.abs(c.RightVector.Y) * h.X + math.abs(c.UpVector.Y) * h.Y + math.abs(c.LookVector.Y) * h.Z,
			math.abs(c.RightVector.Z) * h.X + math.abs(c.UpVector.Z) * h.Y + math.abs(c.LookVector.Z) * h.Z
		)
		local lo, hi = c.Position - e, c.Position + e
		mn = mn and mn:Min(lo) or lo
		mx = mx and mx:Max(hi) or hi
	end
	return rot + rot * ((mn + mx) / 2), mx - mn
end

-- 문짝을 감싼 단계 모델(가게 성장 Stage<n>, 속성 FootSize) 틀. 없으면 월드
local function ownerFrame(leaf)
	local a = leaf.Parent
	while a and a ~= workspace do
		if a:IsA("Model") and a:GetAttribute("FootSize") then
			return a:GetPivot()
		end
		a = a.Parent
	end
	return CFrame.new()
end

-- 문짝 위쪽에서 가게 주인 (가게 성장 폴더 StoreGrowth·가게 부지 Plot<n>의 속성 OwnerUserId). 없으면 nil
function ownerOf(leaf)
	local a = leaf.Parent
	while a and a ~= workspace do
		local o = a:GetAttribute("OwnerUserId")
		if type(o) == "number" then
			return o
		end
		a = a.Parent
	end
	return nil
end

local function addSwing(leaf)
	if swingSet[leaf] then
		return
	end
	local kind = leaf:GetAttribute("DoorKind")
	if kind == "window" then
		kind = "click" -- 3D 세션 표시: 창문 = 클릭으로 여닫음
	end
	if kind ~= "auto" and kind ~= "click" then
		return
	end
	local parts = leafParts(leaf)
	if #parts == 0 then
		return
	end
	local cf, size = leafFrame(leaf, parts)
	local angle = math.rad(tonumber(leaf:GetAttribute("OpenAngle")) or 90)
	local pivotPos, axis, free, want
	local hingeAxis = leaf:GetAttribute("HingeAxis")
	local dirAttr = leaf:GetAttribute("OpenDir")
	if leaf:IsA("Model") and (typeof(hingeAxis) == "Vector3" or leaf:GetAttribute("HingeSpace")) then
		-- 3D 세션 방식 (1230 3차): 문짝 Model의 기준점(WorldPivot) = 경첩, HingeAxis·OpenDir는 단계 모델 기준(HingeSpace "World"면 월드)
		local frame = leaf:GetAttribute("HingeSpace") == "World" and CFrame.new() or ownerFrame(leaf)
		pivotPos = leaf:GetPivot().Position
		axis = frame:VectorToWorldSpace(typeof(hingeAxis) == "Vector3" and hingeAxis or Vector3.yAxis).Unit
		local d = cf.Position - pivotPos
		free = d - axis * d:Dot(axis)
		want = typeof(dirAttr) == "Vector3" and frame:VectorToWorldSpace(dirAttr) or nil
	else
		-- 문자열 방식: Hinge "+X"…(문짝 자기 축의 가장자리) 또는 Vector3(문짝 로컬), OpenDir "+Z"… 또는 숫자
		local hinge = leaf:GetAttribute("Hinge")
		local hingeLocal
		if typeof(hinge) == "Vector3" then
			hingeLocal = hinge
		else
			local ax = AXES[tostring(hinge or "-X")] or AXES["-X"]
			hingeLocal = ax * (size / 2)
		end
		hingeLocal = Vector3.new(hingeLocal.X, 0, hingeLocal.Z)
		pivotPos = cf * hingeLocal
		axis = cf.UpVector
		free = cf:VectorToWorldSpace(-hingeLocal * 2)
		if type(dirAttr) ~= "number" then
			want = cf:VectorToWorldSpace(AXES[tostring(dirAttr or "-Z")] or AXES["-Z"])
		end
	end
	if free.Magnitude < 1e-3 then
		free = cf.RightVector * size.X
	end
	local sign
	if type(dirAttr) == "number" then
		sign = dirAttr >= 0 and 1 or -1
	elseif want then
		local a = CFrame.fromAxisAngle(axis, angle) * free
		local b = CFrame.fromAxisAngle(axis, -angle) * free
		sign = (a - free):Dot(want) >= (b - free):Dot(want) and 1 or -1
	else
		sign = 1
	end
	local homes = {}
	for _, p in ipairs(parts) do
		p.Anchored = true
		homes[p] = { cf = p.CFrame, collide = p.CanCollide }
	end
	local door = {
		leaf = leaf,
		kind = kind,
		free = free,
		absAngle = angle,
		swingAway = kind == "auto" and leaf:GetAttribute("SwingAway") ~= false,
		parts = parts,
		homes = homes,
		pivotPos = pivotPos,
		axis = axis,
		angle = angle * sign,
		alpha = 0,
		target = 0,
		center = cf.Position,
		range = tonumber(leaf:GetAttribute("DoorRange")) or 8,
		lastNear = 0,
		group = leaf:GetAttribute("DoorGroup"),
	}
	swingSet[leaf] = door
	table.insert(swings, door)
	if kind == "click" then
		for _, p in ipairs(parts) do
			local cd = Instance.new("ClickDetector")
			cd.Name = "DoorClick"
			cd.MaxActivationDistance = 24
			cd.Parent = p
			cd.MouseClick:Connect(function(player)
				local owner = ownerOf(leaf)
				if owner and player.UserId ~= owner then
					return -- 가게 주인만 (1243)
				end
				local open = door.target < 0.5
				for _, o in ipairs(swings) do
					local same = (door.group ~= nil and o.group == door.group)
						or (door.group == nil and o.group == nil and o.leaf.Parent == door.leaf.Parent)
					if o.kind == "click" and (o == door or same) then
						o.target = open and 1 or 0
					end
				end
			end)
		end
	end
end

local function swingStep(door, dt)
	if door.alpha == door.target then
		return
	end
	local step = dt / SWING_TIME
	if door.target > door.alpha then
		door.alpha = math.min(door.target, door.alpha + step)
	else
		door.alpha = math.max(door.target, door.alpha - step)
	end
	local a = door.alpha
	local eased = 1 - (1 - a) * (1 - a) -- 빨리 열리고 천천히 멈춤
	local m = CFrame.new(door.pivotPos) * CFrame.fromAxisAngle(door.axis, door.angle * eased) * CFrame.new(-door.pivotPos)
	for _, p in ipairs(door.parts) do
		local h = door.homes[p]
		if p.Parent then
			p.CFrame = m * h.cf
			p.CanCollide = a <= 0 and h.collide or false
		end
	end
	local open = door.target >= 0.5
	if door.leaf:GetAttribute("DoorOpen") ~= open then
		door.leaf:SetAttribute("DoorOpen", open)
	end
end

-- 범위 안 가장 가까운 사람 위치 (없으면 nil)
local function nearAny(pos, range)
	local best, bestD
	for _, plr in ipairs(Players:GetPlayers()) do
		local char = plr.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local d = root and (root.Position - pos).Magnitude
		if d and d <= range and (not bestD or d < bestD) then
			best, bestD = root.Position, d
		end
	end
	return best
end

-- 다가온 사람 반대쪽으로 열리게 회전 방향을 고름 (닫혀 있을 때만, 1243)
local function aimAway(door, who)
	if not (door.swingAway and who) or door.alpha > 0 then
		return
	end
	local to = who - door.pivotPos
	local best, bestScore
	for _, s in ipairs({ 1, -1 }) do
		local moved = CFrame.fromAxisAngle(door.axis, door.absAngle * s) * door.free - door.free
		local score = moved:Dot(to)
		if not bestScore or score < bestScore then
			best, bestScore = s, score
		end
	end
	door.angle = door.absAngle * best
end

local function startSwings()
	workspace.DescendantAdded:Connect(function(d)
		if d:GetAttribute("DoorKind") then
			task.defer(function()
				if d.Parent then
					if slideInstead(d) then
						add(d, slideFor(d))
					else
						addSwing(d)
					end
				end
			end)
		end
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		local check = acc >= 0.15
		if check then
			acc = 0
		end
		local now = os.clock()
		for i = #swings, 1, -1 do
			local door = swings[i]
			if not door.leaf:IsDescendantOf(workspace) then
				swingSet[door.leaf] = nil
				table.remove(swings, i)
			else
				if check and door.kind == "auto" then
					local who = nearAny(door.center, door.range)
					if who then
						if door.target == 0 then
							aimAway(door, who)
						end
						door.lastNear = now
						door.target = 1
					elseif door.target > 0 and now - door.lastNear >= CLOSE_DELAY then
						door.target = 0
					end
				end
				swingStep(door, dt)
			end
		end
	end)
end

function AutoDoor.init()
	for _, d in ipairs(workspace:GetDescendants()) do
		if (d:IsA("Model") or d:IsA("Folder")) and d:GetAttribute("AutoDoor") then
			add(d)
		end
	end
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:GetAttribute("DoorKind") then
			if slideInstead(d) then
				add(d, slideFor(d))
			else
				addSwing(d)
			end
		end
	end
	startSwings()
	print(string.format("[AutoDoor] 자동문 %d짝, 여닫이 %d짝", #doors, #swings))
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
