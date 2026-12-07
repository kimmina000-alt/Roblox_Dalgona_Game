-- D47 대량 납품 — 출고장 상자 더미 · 롤러 · [출고!] 버튼 · 출고 연출 (클라이언트, 2026-12-01 묶음 1201)
-- 기획: docs/GAME_DESIGN_DOCUMENT.md D47 "출고 연출" (약 10초, 건너뛰기 가능).
--   ① 25개마다 출고장에 상자 하나 쌓임 (테이프 소리, 상자 앞 스티커에 도안 DalgonaLook)
--   ② 다 찬 주문이 있으면 상자 더미 위 [출고!] (주인 화면에만)
--   ③ 출고: 공장 뒷벽 셔터가 덜컹이며 말려 올라감 → 파스텔 트럭이 뒷길로 와서 삑삑 후진해 셔터 앞에 섬 → 짐칸 문 열림
--      → 상자가 롤러 타고 짐칸으로 (최대 8개만 그림) + ⑤ 포장 알바 미니미(없으면 주인 캐릭터 모습)가 2개 들어 싣기
--      → 문 닫히고 빵빵 → 트럭이 뒷길로 떠남 → 셔터 내림 → (주인) 코인이 HUD로 날아감
--   다른 플레이어도 근처면 그 가게 트럭이 보임. 트럭은 출고 때만 만들고 끝나면 지움.
--
-- 서버 (저장·부지 세션 DeliveryService, feat/delivery-1201):
--   Plot<i>.Delivery (Folder, 모두가 봄) 속성: Shape, Got, Need, Boxes(채운 상자 수), Ready(다 찬 주문이 있나),
--     ShipAt(출고 시작 서버 시각, 바뀔 때마다 연출 한 번), ShipBoxes, ShipCoins, ShipShape
--   그 안 표시 부품 (안 보임): DockDoor(셔터 문, LookVector = 뒷길 쪽), DockRoller(상자 → 셔터, 길이 = 부품 Z, LookVector = 셔터 쪽),
--     DockBoxPile(상자 더미 바닥 가운데), TruckStop(트럭 멈추는 자리, LookVector = 트럭 앞), TruckSpawn·TruckExit(뒷길 양 끝, LookVector = 가는 쪽),
--     ObjectValue BackShutter = 가게 3D의 "공장 뒤 셔터"(Role) 부품 (뒷벽 전체 그림, 36 × 27)
--   Remotes.DeliveryAction:InvokeServer("ship") → { ok, reason, coins, exp, boxes } (다 찬 주문)
--   (서버는 Factory<i> 속성 DeliveryBoxes 등과 Remotes.DeliveryShipped도 보내지만, 두 번 재생되지 않게 여기서는 Plot<i>.Delivery만 씀)
--   부지 속성 OwnerUserId = 주인
-- 3D (3D 세션 tools/blender/delivery.py, 레퍼런스/delivery/dalgona_delivery_parts.txt): ReplicatedStorage.Assets.Delivery
--   Shutter (판 Shutter_Slat01 맨 아래 ~ 08 폭 10 각 높이 1.25 + 감는 통 Shutter_Box + Shutter_Rails, 원점 = 문 아래 가운데 벽면) → DockDoor(10 × 10) 자리
--     (가게 3D 뒷벽 그림은 Shell1127.BackShutterWall 3조각으로 바뀌어 이 자리에 10 × 10 구멍이 있음, 3D 세션 2026-12-01)
--   Truck (길이 15 × 폭 7, 원점 = 바닥 가운데, 앞 = -Z, 짐칸 문 한 장 CargoDoor 위 경첩 y 8.35 z +7.3 → 바깥으로 들어 올림,
--     바퀴 Truck_Wheel_* 축 = X, 짐칸 바닥 2.6) — 두 짝 Truck_DoorL/R(바깥 세로 끝 경첩)이어도 됨
--   Box (DeliveryBox 1.6 × 1.2 × 1.6 + 앞 -Z 스티커 판 DeliveryBox_Sticker — 코드가 크기를 재서 바닥 기준으로 맞춤)
--   Roller (Roller_Frame·Roller_Rollers, 길이 12, 윗면 2.6, 원점 = 바닥 가운데, 상자는 -Z 끝으로) — DockRoller 자리에 늘 세움 (공장이 있을 때)
-- 에셋이 없으면 Part 임시 모양.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DalgonaLook = require(Shared:WaitForChild("DalgonaLook"))
local UI = require(Shared:WaitForChild("UiStyle"))
local Config = require(Shared:WaitForChild("DalgonaConfig"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local VIEW_DIST = 260 -- 이보다 먼 가게의 출고는 안 그림 (폰 성능)
local PILE_MAX = 8 -- 출고장 더미에 그리는 상자 수 최대
local FX_BOXES = 8 -- 연출에서 롤러에 태우는 상자 수 최대
local LATE = 12 -- ShipAt이 이보다 오래됐으면 (늦게 들어옴) 연출 안 함
local ROLLER_TOP = 2.6 -- 롤러 윗면 = 트럭 짐칸 바닥 (3D 기준)
local DOOR_DEG = 100

local C = {
	card = Color3.fromRGB(196, 150, 98),
	tape = Color3.fromRGB(226, 200, 150),
	shutter = Color3.fromRGB(176, 182, 190),
	mint = Color3.fromRGB(152, 226, 204),
	pink = Color3.fromRGB(255, 182, 206),
	cream = Color3.fromRGB(255, 247, 232),
	tire = Color3.fromRGB(52, 50, 56),
	glass = Color3.fromRGB(186, 222, 240),
	roller = Color3.fromRGB(150, 156, 164),
	frame = Color3.fromRGB(110, 116, 126),
}

-- 소리: 전용 소리가 정해지면 DalgonaConfig.Sounds에 deliveryShutter·deliveryBeep·deliveryHorn·deliveryTape·deliveryThump를 넣으면 그걸 씀.
-- 없으면 지금 있는 소리로 대신 (셔터 = 금속 땡을 낮게 여러 번, 테이프 = 종이 찢기, 삑 = 뽁을 높게, 빵 = 땡을 낮게 두 번, 툭 = 상자 뚜껑)
local SND = {
	shutter = { "deliveryShutter", "metalClink", 0.55 },
	beep = { "deliveryBeep", "pop", 2.2 },
	horn = { "deliveryHorn", "metalClink", 0.45 },
	tape = { "deliveryTape", "paperTear", 1.25 },
	thump = { "deliveryThump", "factoryBox", 1 },
}
local function sound(key, at, volume)
	local def = SND[key]
	local own = def and Config.Sounds[def[1]]
	local id = own or (def and def[2] and Config.Sounds[def[2]])
	if not id or id == "" then
		return
	end
	local holder = Instance.new("Attachment")
	holder.Parent = workspace.Terrain
	holder.WorldPosition = at
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.6
	s.PlaybackSpeed = (own and 1 or def[3]) * (0.95 + math.random() * 0.1)
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 10
	s.RollOffMaxDistance = 120
	s.Parent = holder
	s:Play()
	task.delay(4, function()
		holder:Destroy()
	end)
end

local function part(parent, name, size, cf, color, mat, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local function ease(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function asset(name)
	local a = ReplicatedStorage:FindFirstChild("Assets")
	local f = a and a:FindFirstChild("Delivery")
	return f and f:FindFirstChild(name)
end

-- 에셋 복제: 안 움직이는 장식으로 (고정·충돌 없음)
local function cloneStatic(src, parent)
	local c = src:Clone()
	local m = c
	if c:IsA("BasePart") then
		m = Instance.new("Model")
		c.Parent = m
		m.PrimaryPart = c
	end
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	m.Parent = parent
	return m
end

-- 바닥 높이 (표시 부품 아래로 쏴서)
local floorParams = RaycastParams.new()
floorParams.FilterType = Enum.RaycastFilterType.Exclude
local function floorY(pos, fallback)
	floorParams.FilterDescendantsInstances = { player.Character, workspace:FindFirstChild("DeliveryLocal") }
	local r = workspace:Raycast(pos + Vector3.new(0, 3, 0), Vector3.new(0, -10, 0), floorParams)
	return r and r.Position.Y or fallback
end

local function flat(v)
	v = Vector3.new(v.X, 0, v.Z)
	return v.Magnitude > 1e-4 and v.Unit or Vector3.zAxis
end

-- 부품의 세계 위아래 반 높이 (돌아가 있어도)
local function halfHeight(p)
	local cf, s = p.CFrame, p.Size / 2
	return math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
end

local localRoot = Instance.new("Folder")
localRoot.Name = "DeliveryLocal"
localRoot.Parent = workspace

---------------------------------------------------------------- 상자

local BOX_SIZE = Vector3.new(1.6, 1.2, 1.6) -- 3D 상자 크기 (에셋이 있으면 거기서 잼, 임시 상자도 같게)
local boxMeasured = false

-- 여기서 쓰는 상자 피벗 = 바닥 가운데, 앞 = -Z (3D 에셋 피벗은 가운데라 바닥으로 옮김)
local function makeBox(parent, shape, cf)
	local src = asset("Box")
	local box
	if src then
		box = cloneStatic(src, parent)
		box:PivotTo(CFrame.new())
		local bcf, size = box:GetBoundingBox()
		if not boxMeasured then
			boxMeasured = true
			BOX_SIZE = size
		end
		box.WorldPivot = CFrame.new(bcf.X, bcf.Y - size.Y / 2, bcf.Z)
		box:PivotTo(CFrame.new())
	else
		box = Instance.new("Model")
		box.Parent = parent
		local body = part(box, "DeliveryBox", BOX_SIZE, CFrame.new(0, BOX_SIZE.Y / 2, 0), C.card, Enum.Material.Cardboard)
		part(box, "Tape", Vector3.new(BOX_SIZE.X * 0.22, 0.03, BOX_SIZE.Z * 1.01), CFrame.new(0, BOX_SIZE.Y + 0.01, 0), C.tape)
		part(box, "DeliveryBox_Sticker", Vector3.new(1.2, 0.9, 0.02), CFrame.new(0, BOX_SIZE.Y * 0.45, -BOX_SIZE.Z / 2 - 0.01), Color3.new(1, 1, 1))
		box.PrimaryPart = body
		box.WorldPivot = CFrame.new()
	end
	box.Name = "DeliveryBox"
	-- 스티커 판 위에 도안 그림 (세운 달고나, 막대 없음)
	local plate = box:FindFirstChild("DeliveryBox_Sticker", true)
	if shape and shape ~= "" then
		local ok, look = pcall(DalgonaLook.build, { s = shape, g = "Good" }, { diameter = 0.72, upright = true, stick = false })
		if ok and look then
			look.Name = "Sticker"
			for _, d in ipairs(look:GetDescendants()) do
				if d:IsA("BasePart") then
					d.CastShadow = false
				end
			end
			-- 스티커 판이 없으면 앞(-Z) 면 가운데
			local at = plate and plate:IsA("BasePart") and plate.Position or Vector3.new(0, BOX_SIZE.Y * 0.5, -BOX_SIZE.Z / 2)
			-- 세운 그림의 면은 +Z → 180° 돌려 상자 앞(-Z)을 보게
			look:PivotTo(CFrame.new(at.X, at.Y, at.Z - 0.04) * CFrame.Angles(0, math.pi, 0))
			look.Parent = box
		end
	end
	box:PivotTo(cf)
	return box
end

---------------------------------------------------------------- 부지마다 (더미·롤러·셔터·버튼)

local sites = {} -- [Delivery folder] = rec

local function dock(f, name)
	local p = f:FindFirstChild(name)
	return p and p:IsA("BasePart") and p or nil
end

local function plotOf(f)
	return f.Parent
end

local function factoryReady(f)
	local lot = plotOf(f) and plotOf(f):FindFirstChild("FactoryLot")
	return lot ~= nil and lot:FindFirstChild("Building") ~= nil
end

-- 더미 자리 k: DockBoxPile 둘레 2칸 × 2줄 × 2층
local function pileCF(rec, k)
	local pile = dock(rec.f, "DockBoxPile")
	if not pile then
		return nil
	end
	local base = rec.pileBase or floorY(pile.Position, pile.Position.Y)
	rec.pileBase = base
	local col = (k - 1) % 2
	local row = math.floor((k - 1) / 2) % 2
	local layer = math.floor((k - 1) / 4)
	local r = pile.CFrame - pile.Position
	local p = Vector3.new(pile.Position.X, base, pile.Position.Z) + r:VectorToWorldSpace(Vector3.new((col - 0.5) * (BOX_SIZE.X + 0.12), layer * BOX_SIZE.Y, (row - 0.5) * (BOX_SIZE.Z + 0.12)))
	-- 상자 앞(-Z)이 공장 안쪽(셔터 반대)을 보게 = 셔터 LookVector 쪽이 상자 뒤
	local door = dock(rec.f, "DockDoor")
	local look = door and -door.CFrame.LookVector or pile.CFrame.LookVector
	return CFrame.lookAt(p, p + Vector3.new(look.X, 0, look.Z))
end

-- 롤러: DockRoller 자리 (상자는 롤러 -Z 끝 = DockRoller LookVector 쪽으로 흐름)
local function rollerFrame(rec)
	local r = dock(rec.f, "DockRoller")
	if not r then
		return nil
	end
	local y = rec.rollerBase or floorY(r.Position, r.Position.Y - r.Size.Y / 2)
	rec.rollerBase = y
	return CFrame.new(r.Position.X, y, r.Position.Z) * (r.CFrame - r.Position), r.Size.Z
end

local function buildRoller(rec)
	if rec.roller and rec.roller.Parent then
		return
	end
	local cf, len = rollerFrame(rec)
	if not cf then
		return
	end
	local src = asset("Roller")
	local m
	if src then
		m = cloneStatic(src, rec.folder)
		-- 에셋 길이(Z)를 DockRoller 길이에 맞춤 (2026-11-29: 공장 라인 끝 → 셔터, 12보다 짧음). 원점 = 바닥 가운데라 Z만 늘이고 줄임
		local _, asz = m:GetBoundingBox()
		local k = (asz.Z > 0.1) and (len / asz.Z) or 1
		if math.abs(k - 1) > 0.01 then
			local pv = m:GetPivot()
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") then
					local l = pv:ToObjectSpace(d.CFrame)
					-- 부품 축 중 모델 Z에 가까운 쪽을 늘임
					local sx, sy, sz = math.abs(l.RightVector.Z), math.abs(l.UpVector.Z), math.abs(l.LookVector.Z)
					local s = d.Size
					d.Size = Vector3.new(s.X * (1 + (k - 1) * sx), s.Y * (1 + (k - 1) * sy), s.Z * (1 + (k - 1) * sz))
					d.CFrame = pv * (CFrame.new(l.X, l.Y, l.Z * k) * l.Rotation)
				end
			end
		end
		m:PivotTo(cf)
	else
		m = Instance.new("Model")
		m.Parent = rec.folder
		for _, sx in ipairs({ -1, 1 }) do
			part(m, "Roller_Frame", Vector3.new(0.25, ROLLER_TOP - 0.2, len), cf * CFrame.new(sx * 1.6, (ROLLER_TOP - 0.2) / 2, 0), C.frame, Enum.Material.Metal)
		end
		for s = -len / 2 + 0.4, len / 2 - 0.4, 0.6 do
			local roll = part(m, "Roller_Rollers", Vector3.new(3.2, 0.36, 0.36), cf * CFrame.new(0, ROLLER_TOP - 0.18, s), C.roller, Enum.Material.Metal)
			roll.Shape = Enum.PartType.Cylinder -- 축 = X = 롤러 가로
		end
	end
	m.Name = "DeliveryRoller"
	rec.roller = m
end

-- 셔터: 3D 셔터가 있으면 BackShutter 그림 자리에 세우고 그림은 내 화면에서 숨김.
-- 없으면 BackShutter 그림 부품 자체를 올리고, 그것도 없으면 DockDoor 자리에 임시 판.
local function buildShutter(rec)
	-- 문 표시(DockDoor)가 늦게 스트리밍돼 와서 처음엔 뒷벽 판으로 만들었으면, 문이 오면 3D 셔터로 다시 만듦
	if rec.shutter and ((rec.shutter.model == nil and not (rec.shutter.whole and dock(rec.f, "DockDoor"))) or (rec.shutter.model and rec.shutter.model.Parent)) then
		return rec.shutter
	end
	local f = rec.f
	local door = dock(f, "DockDoor")
	local ref = f:FindFirstChild("BackShutter")
	local back = ref and ref:IsA("ObjectValue") and ref.Value
	local sh = { parts = {} }
	if door and door:GetAttribute("Hide") then
		-- 1258 마을: 공장 부지가 벽 없는 열린 마당이라 셔터를 안 세움 (DockDoor 자리 = 소리·연출 기준만)
		sh.height = 1
		sh.topY = door.Position.Y
		sh.at = door.Position
		rec.shutter = sh
		return sh
	end
	if door then
		-- 셔터 = DockDoor(트럭 문, 10 × 10) 자리. 원점 = 문 아래 가운데 벽면, 모델 앞 -Z = 바깥(뒷길 쪽) (3D 세션 최종)
		local out = flat(door.CFrame.LookVector)
		local bottom = door.Position - Vector3.new(0, halfHeight(door), 0)
		local src = asset("Shutter")
		local m
		local topY
		if src then
			m = cloneStatic(src, rec.folder)
			m:PivotTo(CFrame.lookAt(bottom, bottom + out))
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") and d.Name:match("^Shutter_Slat%d+") then
					table.insert(sh.parts, { p = d, cf = d.CFrame })
				elseif d:IsA("BasePart") and d.Name == "Shutter_Box" then
					topY = d.Position.Y - d.Size.Y * 0.3
				end
			end
		else
			-- 임시: 가로 판 8장 + 감는 통
			m = Instance.new("Model")
			m.Parent = rec.folder
			local H, W = door.Size.Y, door.Size.X
			local base = CFrame.lookAt(bottom, bottom + out)
			for k = 1, 8 do
				local p = part(m, "Shutter_Slat", Vector3.new(W, H / 8 * 0.92, 0.18), base * CFrame.new(0, H / 8 * (k - 0.5), 0), C.shutter, Enum.Material.Metal)
				table.insert(sh.parts, { p = p, cf = p.CFrame })
			end
			part(m, "Shutter_Box", Vector3.new(W + 0.6, 0.9, 0.9), base * CFrame.new(0, H + 0.45, 0.3), C.frame, Enum.Material.Metal)
		end
		m.Name = "DeliveryShutter"
		sh.model = m
		-- 셔터가 뒷벽 철판 전체 크기라 (2026-11-29) 철판 벽 그림(Role "공장 뒤 셔터")은 내 화면에서 숨김: 셔터가 올라가면 뚫린 문으로 보이게
		local plotM = f.Parent
		if plotM then
			for _, d in ipairs(plotM:GetDescendants()) do
				if d:IsA("BasePart") and d:GetAttribute("Role") == "공장 뒤 셔터" then
					d.LocalTransparencyModifier = 1
				end
			end
		end
		local maxTop = -math.huge
		for _, e in ipairs(sh.parts) do
			maxTop = math.max(maxTop, e.cf.Position.Y + e.p.Size.Y / 2)
		end
		sh.topY = topY or maxTop
		sh.height = math.max(sh.topY - bottom.Y, 1)
		sh.at = door.Position
	elseif back and back:IsA("BasePart") then
		-- 문 표시가 없으면: 뒷벽 그림 판 통째로 올림 (위로 갈수록 투명)
		sh.parts = { { p = back, cf = back.CFrame } }
		sh.height = halfHeight(back) * 2
		sh.topY = back.Position.Y + sh.height
		sh.whole = true
		sh.at = back.Position
	else
		return nil
	end
	rec.shutter = sh
	return sh
end

-- k 0 = 닫힘, 1 = 다 열림. 판이 위로 올라가며 맨 위 통 높이를 넘으면 숨김 + 살짝 덜컹
local function setShutter(sh, k, rattle)
	if not sh then
		return
	end
	local lift = k * (sh.height + 0.3)
	for idx, e in ipairs(sh.parts) do
		local cf = e.cf + Vector3.new(0, lift, 0)
		local shake = rattle and math.sin(os.clock() * 40 + idx) * 0.04 or 0
		e.p.CFrame = cf * CFrame.new(0, 0, shake)
		if sh.whole then
			e.p.LocalTransparencyModifier = math.clamp(k * 1.2, 0, 1)
		else
			e.p.LocalTransparencyModifier = (cf.Position.Y - e.p.Size.Y / 2 > sh.topY - 0.3) and 1 or 0
		end
	end
	if sh.whole and k <= 0 then
		sh.parts[1].p.CFrame = sh.parts[1].cf
	end
end

local function ownerOf(rec)
	local plot = plotOf(rec.f)
	return plot and plot:GetAttribute("OwnerUserId")
end

-- [출고!]: 다 찬 주문 칸을 서버에 물어서 그 칸을 출고
local function shipButton(rec, show)
	if not show then
		if rec.button then
			rec.button:Destroy()
			rec.button = nil
		end
		return
	end
	if rec.button then
		return
	end
	local cf = pileCF(rec, 1)
	if not cf then
		return
	end
	local anchor = part(rec.folder, "ShipAnchor", Vector3.new(0.2, 0.2, 0.2), cf * CFrame.new(0, BOX_SIZE.Y * 2 + 2.6, 0), Color3.new(1, 1, 1), nil, { Transparency = 1 })
	-- AlwaysOnTop = true 판은 이 게임 화면에 안 그려짐 (PromptStyle 2026-11-26) → false + 위로 띄움
	local bb = UI.new("BillboardGui", { Name = "DeliveryShip", Adornee = anchor, AlwaysOnTop = false, LightInfluence = 0, Active = true, MaxDistance = 70, Size = UDim2.fromOffset(150, 58), Parent = playerGui })
	local btn = UI.button({ Name = "Ship", Text = "출고!", Color = UI.C.green, Size = UDim2.fromScale(1, 1), TextSize = 26, Parent = bb })
	local label = btn:FindFirstChild("Label", true)
	local busy = false
	btn.Activated:Connect(function()
		local rf = Remotes:FindFirstChild("DeliveryAction")
		if busy or not rf then
			return
		end
		busy = true
		label.Text = "…"
		local ok, r = pcall(function()
			return rf:InvokeServer("ship") -- 인자 없으면 서버가 다 찬 주문을 출고 (feat/delivery-1201 18cee5a)
		end)
		busy = false
		if label.Parent then
			label.Text = "출고!"
		end
		if not (ok and type(r) == "table" and r.ok) then
			warn("[Delivery] 출고 못 함:", ok and type(r) == "table" and r.reason or r)
		end
	end)
	bb.Destroying:Once(function()
		anchor:Destroy()
	end)
	rec.button = bb
end

---------------------------------------------------------------- 채우는 중인 빈 상자 (묶음 1207)
-- [이 주문 만들기]로 주문이 시작되면 더미 다음 자리에 뚜껑 열린 빈 골판지 상자 하나. 25개가 차면(Boxes +1) 뚜껑 4장을 닫고
-- 테이프를 붙인 뒤 닫힌 상자(더미)로 바뀌고, 다음 자리에 새 빈 상자. 주문을 멈추거나(Active 0) 다 차거나 출고하면 없어짐.
-- 서버 속성(Plot<i>.Delivery: Active·Got·Need·Boxes)만 보고 그려서 다른 플레이어 화면에도 같이 보임.

-- 상자 크기를 3D 에셋에서 한 번 잼 (닫힌 상자와 같은 크기로)
local function measureBox()
	if boxMeasured then
		return
	end
	local src = asset("Box")
	if not src then
		return
	end
	local m = cloneStatic(src, nil)
	local _, size = m:GetBoundingBox()
	m:Destroy()
	boxMeasured = true
	BOX_SIZE = size
end

local FLAP_T = 0.05
local FLAP_OPEN = -1.95 -- 뚜껑이 바깥으로 젖혀진 각 (라디안, 0 = 닫힘)

-- 피벗 = 바닥 가운데, 앞 = -Z. 뚜껑 4장은 위 모서리 경첩 (앞뒤 긴 뚜껑, 좌우 짧은 뚜껑)
local function makeOpenBox(parent, cf)
	measureBox()
	local W, H, D = BOX_SIZE.X, BOX_SIZE.Y, BOX_SIZE.Z
	local m = Instance.new("Model")
	m.Name = "OpenDeliveryBox"
	local inside = Color3.fromRGB(170, 124, 78)
	local root = part(m, "Bottom", Vector3.new(W, FLAP_T, D), CFrame.new(0, FLAP_T / 2, 0), inside, Enum.Material.Cardboard)
	part(m, "WallF", Vector3.new(W, H, FLAP_T), CFrame.new(0, H / 2, -D / 2 + FLAP_T / 2), C.card, Enum.Material.Cardboard)
	part(m, "WallB", Vector3.new(W, H, FLAP_T), CFrame.new(0, H / 2, D / 2 - FLAP_T / 2), C.card, Enum.Material.Cardboard)
	part(m, "WallL", Vector3.new(FLAP_T, H, D), CFrame.new(-W / 2 + FLAP_T / 2, H / 2, 0), C.card, Enum.Material.Cardboard)
	part(m, "WallR", Vector3.new(FLAP_T, H, D), CFrame.new(W / 2 - FLAP_T / 2, H / 2, 0), C.card, Enum.Material.Cardboard)
	m.PrimaryPart = root
	m.WorldPivot = CFrame.new()
	-- 뚜껑: yaw만큼 돌린 틀에서 앞(-Z) 모서리 경첩, 닫히면 안쪽으로 반만큼 덮음. 짧은 뚜껑이 아래(먼저 닫힘)
	local flaps = {}
	for _, s in ipairs({
		{ yaw = math.pi / 2, half = W / 2, width = D, lift = 0, short = true },
		{ yaw = -math.pi / 2, half = W / 2, width = D, lift = 0, short = true },
		{ yaw = 0, half = D / 2, width = W, lift = FLAP_T, short = false },
		{ yaw = math.pi, half = D / 2, width = W, lift = FLAP_T, short = false },
	}) do
		local hinge = CFrame.Angles(0, s.yaw, 0) * CFrame.new(0, H + s.lift, -s.half)
		local p = part(m, "Flap", Vector3.new(s.width, FLAP_T, s.half), hinge * CFrame.Angles(FLAP_OPEN, 0, 0) * CFrame.new(0, FLAP_T / 2, s.half / 2), C.card, Enum.Material.Cardboard)
		table.insert(flaps, { p = p, hinge = hinge, half = s.half, short = s.short })
	end
	m.Parent = parent
	m:PivotTo(cf)
	return m, flaps
end

-- 뚜껑 닫기(짧은 것 → 긴 것) + 테이프. 끝나면 돌아옴
local function closeOpenBox(ob)
	local m, flaps = ob.model, ob.flaps
	local base = m:GetPivot()
	local function setAngle(short, a)
		for _, fl in ipairs(flaps) do
			if fl.short == short and fl.p.Parent then
				fl.p.CFrame = base * fl.hinge * CFrame.Angles(a, 0, 0) * CFrame.new(0, FLAP_T / 2, fl.half / 2)
			end
		end
	end
	for _, short in ipairs({ true, false }) do
		for t = 1, 8 do
			if not m.Parent then
				return
			end
			local k = t / 8
			setAngle(short, FLAP_OPEN * (1 - k * k * (3 - 2 * k)))
			task.wait(0.03)
		end
	end
	if not m.Parent then
		return
	end
	local top = base * CFrame.new(0, BOX_SIZE.Y + FLAP_T * 2 + 0.012, 0)
	sound("tape", top.Position, 0.5)
	-- 테이프: 앞에서 뒤로 쭉 (긴 뚜껑 이음매 위)
	local tape = part(m, "Tape", Vector3.new(BOX_SIZE.X * 0.22, 0.03, 0.05), top * CFrame.new(0, 0, -BOX_SIZE.Z / 2), C.tape)
	for t = 1, 8 do
		if not m.Parent then
			return
		end
		local len = BOX_SIZE.Z * 1.02 * t / 8
		tape.Size = Vector3.new(BOX_SIZE.X * 0.22, 0.03, len)
		tape.CFrame = top * CFrame.new(0, 0, -BOX_SIZE.Z * 0.51 + len / 2)
		task.wait(0.03)
	end
	task.wait(0.15)
end

local function syncSite(rec)
	local f = rec.f
	local has = factoryReady(f)
	if has then
		buildRoller(rec)
		buildShutter(rec)
	end
	local want = math.clamp(math.floor(tonumber(f:GetAttribute("Boxes")) or 0), 0, 9999)
	-- 빈 상자가 다 찼음 (25개 더): 뚜껑 닫고 테이프 붙이는 동안 더미는 그대로, 끝나면 그 자리에 닫힌 상자 + 다음 빈 상자
	if rec.closing then
		return
	end
	if rec.openBox and rec.shown and want > rec.shown and has and not rec.playing and rec.shapeDrawn == f:GetAttribute("Shape") then
		local ob = rec.openBox
		rec.openBox = nil
		rec.closing = true
		rec.landK = math.min(rec.shown, PILE_MAX) + 1 -- 이 자리 닫힌 상자는 떨어지지 않고 바로 놓임 (소리도 이미 남)
		task.spawn(function()
			closeOpenBox(ob)
			ob.model:Destroy()
			rec.closing = false
			syncSite(rec)
		end)
		return
	end
	local draw = (has and not rec.playing) and math.min(want, PILE_MAX) or (rec.playing and #rec.pile or 0)
	local shape = f:GetAttribute("Shape")
	if rec.shapeDrawn ~= shape and not rec.playing then
		-- 도안이 바뀌면 스티커를 다시 그리려고 더미를 새로
		for _, b in ipairs(rec.pile) do
			b:Destroy()
		end
		table.clear(rec.pile)
		rec.shapeDrawn = shape
	end
	while #rec.pile < draw do
		local k = #rec.pile + 1
		local cf = pileCF(rec, k)
		if not cf then
			break
		end
		if rec.landK == k then
			rec.landK = nil
			table.insert(rec.pile, makeBox(rec.folder, shape, cf))
			continue
		end
		local box = makeBox(rec.folder, shape, cf * CFrame.new(0, 1.2, 0))
		table.insert(rec.pile, box)
		-- 늘어남: 위에서 톡 떨어짐 + 테이프 소리 (처음 그릴 때·한꺼번에 많이 늘면 마지막 것만)
		if rec.shown and want > rec.shown and k == draw then
			sound("tape", cf.Position, 0.5)
			task.delay(0.35, function()
				sound("thump", cf.Position, 0.45)
			end)
		end
		task.spawn(function()
			for t = 1, 8 do
				if not box.Parent then
					return
				end
				box:PivotTo(cf * CFrame.new(0, 1.2 * (1 - t / 8) ^ 2, 0))
				task.wait(0.025)
			end
		end)
	end
	while #rec.pile > draw do
		table.remove(rec.pile):Destroy()
	end
	rec.landK = nil
	-- 채우는 중인 빈 상자: 주문 진행 중이고 아직 덜 찼을 때 더미 다음 자리
	local active = (tonumber(f:GetAttribute("Active")) or 0) > 0
	local got, need = tonumber(f:GetAttribute("Got")) or 0, tonumber(f:GetAttribute("Need")) or 0
	local openCF = (has and not rec.playing and active and need > 0 and got < need) and pileCF(rec, draw + 1) or nil
	if openCF then
		if not rec.openBox then
			local m, flaps = makeOpenBox(rec.folder, openCF * CFrame.new(0, 0.8, 0))
			rec.openBox = { model = m, flaps = flaps, cf = openCF }
			if rec.shown then -- 처음 그릴 때(들어왔을 때)는 조용히
				sound("thump", openCF.Position, 0.3)
			end
			task.spawn(function()
				for t = 1, 6 do
					if not m.Parent then
						return
					end
					m:PivotTo(openCF * CFrame.new(0, 0.8 * (1 - t / 6) ^ 2, 0))
					task.wait(0.025)
				end
			end)
		elseif (rec.openBox.cf.Position - openCF.Position).Magnitude > 0.01 then
			rec.openBox.cf = openCF
			rec.openBox.model:PivotTo(openCF)
		end
	elseif rec.openBox then
		rec.openBox.model:Destroy()
		rec.openBox = nil
	end
	rec.shown = want
	shipButton(rec, has and ownerOf(rec) == player.UserId and f:GetAttribute("Ready") == true and not rec.playing)
end

---------------------------------------------------------------- 트럭

-- 피벗 = 바닥 가운데, 앞 = -Z. 에셋이 없으면 민트 운전석 + 분홍 짐칸 임시 모양 (짐칸 바닥 2.6, 뒷문 z 8.6)
local function makeTruck(parent)
	local src = asset("Truck")
	local m
	if src then
		m = cloneStatic(src, parent)
		m:PivotTo(CFrame.new())
	else
		m = Instance.new("Model")
		m.Parent = parent
		local root = part(m, "Root", Vector3.new(0.2, 0.2, 0.2), CFrame.new(), C.mint, nil, { Transparency = 1 })
		m.PrimaryPart = root
		part(m, "Chassis", Vector3.new(6, 0.7, 14.6), CFrame.new(0, 1.75, 0), C.frame, Enum.Material.Metal)
		part(m, "Cab", Vector3.new(6.6, 4.4, 4.2), CFrame.new(0, 4.3, -5.2), C.mint)
		part(m, "Truck_Glass", Vector3.new(5.8, 1.6, 0.1), CFrame.new(0, 5.3, -7.32), C.glass, Enum.Material.Glass, { Transparency = 0.4 })
		part(m, "Bumper", Vector3.new(6.8, 0.7, 0.5), CFrame.new(0, 1.9, -7.4), C.cream)
		local cargo = part(m, "Cargo", Vector3.new(7, 5.8, 10.2), CFrame.new(0, 5.5, 2.1), C.pink)
		for _, face in ipairs({ Enum.NormalId.Left, Enum.NormalId.Right }) do
			local g = Instance.new("SurfaceGui")
			g.Face = face
			g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			g.PixelsPerStud = 30
			g.LightInfluence = 0.3
			g.Parent = cargo
			local t = Instance.new("TextLabel")
			t.BackgroundTransparency = 1
			t.Size = UDim2.fromScale(1, 0.4)
			t.Position = UDim2.fromScale(0, 0.5)
			t.Text = "달고나 골목"
			t.TextScaled = true
			t.FontFace = UI.F.round
			t.TextColor3 = Color3.fromRGB(150, 70, 100)
			t.Parent = g
		end
		part(m, "CargoDoor", Vector3.new(6.8, 5.5, 0.15), CFrame.new(0, 5.6, 7.3), C.cream)
		for _, sx in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -4.6, 4.4 }) do
				local w = part(m, "Truck_Wheel_" .. (z < 0 and "F" or "R") .. (sx < 0 and "L" or "R"), Vector3.new(0.96, 2.6, 2.6), CFrame.new(sx * 3.0, 1.3, z), C.tire)
				w.Shape = Enum.PartType.Cylinder
			end
		end
		m.WorldPivot = CFrame.new()
	end
	m.Name = "DeliveryTruck"
	local tr = { model = m, doors = {}, wheels = {}, spin = 0, rearZ = 7.3 }
	local pv = m:GetPivot()
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			local rel = pv:ToObjectSpace(d.CFrame)
			if d.Name == "CargoDoor" then
				-- 한 장짜리 짐칸 문: 위 모서리 경첩, 바깥(+Z)으로 들어 올림
				local hinge = CFrame.new(rel.Position.X, rel.Position.Y + d.Size.Y / 2, rel.Position.Z)
				table.insert(tr.doors, { p = d, hinge = hinge, off = hinge:ToObjectSpace(rel), lift = true })
				tr.rearZ = rel.Position.Z
			elseif d.Name == "Truck_DoorL" or d.Name == "Truck_DoorR" then
				local left = d.Name == "Truck_DoorL"
				-- 경첩 = 문 바깥 세로 끝 (L = -X 끝, R = +X 끝)
				local hingeX = rel.Position.X + (left and -1 or 1) * d.Size.X / 2
				local hinge = CFrame.new(hingeX, rel.Position.Y, rel.Position.Z)
				table.insert(tr.doors, { p = d, hinge = hinge, off = hinge:ToObjectSpace(rel), sign = left and -1 or 1 })
				tr.rearZ = rel.Position.Z
			elseif d.Name:match("^Truck_Wheel") then
				table.insert(tr.wheels, { p = d, rel = rel, r = math.max(d.Size.Y, d.Size.Z) / 2 })
			end
		end
	end
	return tr
end

local function placeTruck(tr, cf, doorK)
	local last = tr.lastPos
	tr.model:PivotTo(cf)
	-- 바퀴: 간 거리만큼 굴림 (앞으로 가면 +)
	if last then
		local d = cf.Position - last
		local fwd = d:Dot(cf.LookVector)
		tr.spin += fwd / 1.3
	end
	tr.lastPos = cf.Position
	for _, w in ipairs(tr.wheels) do
		w.p.CFrame = cf * w.rel * CFrame.Angles(-tr.spin, 0, 0)
	end
	for _, d in ipairs(tr.doors) do
		local rot = d.lift and CFrame.Angles(-math.rad(DOOR_DEG * doorK), 0, 0) or CFrame.Angles(0, math.rad(DOOR_DEG * doorK) * d.sign, 0)
		d.p.CFrame = cf * d.hinge * rot * d.off
	end
end

-- 2차 베지어: 위치와 진행 방향
local function bez(a, b, c, t)
	local u = 1 - t
	local p = a * u * u + b * 2 * u * t + c * t * t
	local v = (b - a) * 2 * u + (c - b) * 2 * t
	return p, v
end
---------------------------------------------------------------- 코인 → HUD

local function coinTarget()
	local hud = playerGui:FindFirstChild("ShopHud")
	local pill = hud and hud:FindFirstChild("Coins", true)
	if pill and pill:IsA("GuiObject") and pill.AbsoluteSize.X > 0 then
		return pill.AbsolutePosition + Vector2.new(20, pill.AbsoluteSize.Y / 2)
	end
	return Vector2.new(90, 60)
end

local function flyCoins(from3d, coins)
	local cam = workspace.CurrentCamera
	local v, onScreen = cam:WorldToViewportPoint(from3d)
	local inset = game:GetService("GuiService"):GetGuiInset()
	local start = onScreen and Vector2.new(v.X, v.Y - inset.Y) or Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)
	local gui = Instance.new("ScreenGui")
	gui.Name = "DeliveryCoins"
	gui.DisplayOrder = 60
	gui.ResetOnSpawn = false
	gui.Parent = playerGui
	local target = coinTarget()
	if coins and coins > 0 then
		local lbl = UI.text({ Text = "+" .. UI.won(coins), TextSize = 34, FontFace = UI.F.round, TextColor3 = UI.C.gold, Outline = Color3.fromRGB(150, 96, 20), TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(start.X, start.Y - 40), Size = UDim2.fromOffset(220, 44), Parent = gui })
		TweenService:Create(lbl, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(start.X, start.Y - 110), TextTransparency = 1 }):Play()
	end
	for k = 1, 8 do
		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.Size = UDim2.fromOffset(30, 30)
		holder.Position = UDim2.fromOffset(start.X, start.Y)
		holder.Parent = gui
		UI.coin(holder, 28, 2)
		local burst = start + Vector2.new(math.random(-70, 70), math.random(-90, -30))
		task.delay(k * 0.05, function()
			local t1 = TweenService:Create(holder, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(burst.X, burst.Y) })
			t1:Play()
			t1.Completed:Wait()
			local t2 = TweenService:Create(holder, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromOffset(target.X, target.Y), Size = UDim2.fromOffset(18, 18) })
			t2:Play()
			t2.Completed:Wait()
			holder:Destroy()
			UI.coinSound()
		end)
	end
	task.delay(2.5, function()
		gui:Destroy()
	end)
end

---------------------------------------------------------------- 싣는 사람 (⑤ 포장 알바 미니미, 없으면 주인 캐릭터 모습)

local function porter(rec, ownerId, parent)
	local plot = plotOf(rec.f)
	local lot = plot and plot:FindFirstChild("FactoryLot")
	local staff = lot and lot:FindFirstChild("Staff")
	local m = staff and staff:FindFirstChild("Staff_pack")
	if m and m:IsA("Model") then
		return { model = m, home = m:GetPivot(), borrowed = true }
	end
	-- 알바가 없으면 주인 캐릭터 모습을 잠깐 복제 (내 화면에만, 진짜 캐릭터는 그대로)
	local owner = Players:GetPlayerByUserId(ownerId or 0)
	local ch = owner and owner.Character
	if not ch then
		return nil
	end
	local was = ch.Archivable
	ch.Archivable = true
	local ok, copy = pcall(function()
		return ch:Clone()
	end)
	ch.Archivable = was
	if not (ok and copy) then
		return nil
	end
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
		end
	end
	local hum = copy:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	copy.Name = "DeliveryPorter"
	copy.Parent = parent
	return { model = copy, borrowed = false }
end

-- 사람 발이 pos 높이에 닿게, look 쪽을 봄
local function standAt(m, pos, look)
	local cf, size = m:GetBoundingBox()
	local pv = m:GetPivot()
	local footOff = pv.Position.Y - (cf.Position.Y - size.Y / 2)
	local p = Vector3.new(pos.X, pos.Y + footOff, pos.Z)
	m:PivotTo(CFrame.lookAt(p, p + flat(look)))
end

---------------------------------------------------------------- 출고 연출

local skipGui = nil
local function skipButton(on, onSkip)
	if skipGui then
		skipGui:Destroy()
		skipGui = nil
	end
	if not on then
		return
	end
	skipGui = Instance.new("ScreenGui")
	skipGui.Name = "DeliverySkip"
	skipGui.DisplayOrder = 55
	skipGui.ResetOnSpawn = false
	skipGui.Parent = playerGui
	local b = UI.button({ Name = "Skip", Text = "건너뛰기 ▶▶", Color = UI.C.cream, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -16), Size = UDim2.fromOffset(150, 46), TextSize = 19, Parent = skipGui })
	b:FindFirstChild("Label", true).TextColor3 = UI.C.ink
	b.Activated:Once(onSkip)
end

-- 시간표 (초): 셔터 0~1.6 · 트럭 뒷길로 0.4~3.2 · 후진 3.2~5.4 · 문 5.4~6 · 상자 5.8~ · 일꾼 6~10.4
--   · 문 닫힘 10.6 · 빵빵 11 · 떠남 11.1~13.4 · 셔터 내림 11.6~12.8   (건너뛰면 바로 끝)
local T = { shutterUp = 1.6, arrive = 0.4, back = 3.2, stop = 5.4, doorOpen = 5.4, boxes = 5.8, porter = 6, doorClose = 10.6, horn = 11, leave = 11.1, gone = 13.4, shutterDown = 11.6, endAt = 13.6 }

local function play(rec, info)
	local f = rec.f
	local mine = info.owner == player.UserId
	local spawnP, exitP, stopP = dock(f, "TruckSpawn"), dock(f, "TruckExit"), dock(f, "TruckStop")
	local rollCF, rollLen = rollerFrame(rec)
	local cam = workspace.CurrentCamera
	local far = stopP and (cam.CFrame.Position - stopP.Position).Magnitude > VIEW_DIST
	if rec.playing or not (spawnP and exitP and stopP and rollCF and factoryReady(f)) or far then
		if mine then
			flyCoins(stopP and stopP.Position or (cam.CFrame.Position + cam.CFrame.LookVector * 10), info.coins)
		end
		return
	end
	rec.playing = true
	shipButton(rec, false)
	if rec.openBox then -- 출고 중엔 빈 상자 없음
		rec.openBox.model:Destroy()
		rec.openBox = nil
	end
	local stage = Instance.new("Folder")
	stage.Name = "ShipFx"
	stage.Parent = rec.folder
	local sh = buildShutter(rec)
	local truck = makeTruck(stage)

	-- 길: 뒷길 선(스폰 → 출구) 위에서 멈춤 자리와 가장 가까운 점
	local ground = stopP.Position.Y - stopP.Size.Y / 2
	local sp = Vector3.new(spawnP.Position.X, ground, spawnP.Position.Z)
	local ex = Vector3.new(exitP.Position.X, ground, exitP.Position.Z)
	local roadDir = flat(ex - sp)
	local S = Vector3.new(stopP.Position.X, ground, stopP.Position.Z)
	local onRoad = sp + roadDir * (S - sp):Dot(roadDir)
	local stopLook = flat(stopP.CFrame.LookVector)
	local A = onRoad + roadDir * 12 -- 후진 시작점 (멈춤 자리를 지나서)
	local K = S + stopLook * 9 -- 후진 곡선 손잡이
	local B = onRoad + roadDir * 14 -- 떠날 때 다시 뒷길로
	local stopCF = CFrame.lookAt(S, S + stopLook)

	-- 상자 길: 더미 → 롤러 시작(-Z 반대 끝) → 롤러 끝(셔터) → 짐칸 안
	local top = Vector3.new(0, ROLLER_TOP, 0)
	local rollStart = (rollCF * CFrame.new(0, 0, rollLen / 2)).Position + top
	local rollEnd = (rollCF * CFrame.new(0, 0, -rollLen / 2)).Position + top
	local inTruck1 = (stopCF * CFrame.new(0, ROLLER_TOP, truck.rearZ - 0.9)).Position
	local inTruck2 = (stopCF * CFrame.new(0, ROLLER_TOP, truck.rearZ - 5.5)).Position
	local boxLook = flat(rollEnd - rollStart)
	local path = { rollStart, rollEnd, inTruck1, inTruck2 }
	local segLen, total = {}, 0
	for k = 1, #path - 1 do
		segLen[k] = (path[k + 1] - path[k]).Magnitude
		total += segLen[k]
	end
	local function along(t)
		local d = math.clamp(t, 0, 1) * total
		for k = 1, #path - 1 do
			if d <= segLen[k] or k == #path - 1 then
				local p = path[k]:Lerp(path[k + 1], math.clamp(d / math.max(segLen[k], 1e-3), 0, 1))
				return CFrame.lookAt(p, p - boxLook) -- 상자 앞(-Z) = 스티커가 공장 안쪽(보는 사람)을 봄
			end
			d -= segLen[k]
		end
		return CFrame.new(path[#path])
	end

	local skipped = false
	local conn = nil
	local carrier = nil
	local live = {}
	local coinsDone = false
	local function coinsNow()
		if mine and not coinsDone then
			coinsDone = true
			flyCoins(rollStart, info.coins)
		end
	end
	local function cleanup()
		if conn then
			conn:Disconnect()
		end
		setShutter(sh, 0, false)
		if carrier then
			if carrier.borrowed then
				if carrier.model.Parent then
					carrier.model:PivotTo(carrier.home)
				end
			else
				carrier.model:Destroy()
			end
		end
		stage:Destroy()
		for _, b in ipairs(rec.pile) do
			b:Destroy()
		end
		table.clear(rec.pile)
		rec.shown = nil -- 다시 그릴 때 테이프 소리 안 나게
		rec.playing = false
		if mine then
			skipButton(false)
		end
		coinsNow()
		syncSite(rec)
	end
	if mine then
		skipButton(true, function()
			skipped = true
		end)
	end

	local nBox = math.clamp(math.floor(tonumber(info.boxes) or #rec.pile), 1, FX_BOXES)
	local BOX_TRAVEL = 2.2
	local nextBox, lastBeep, lastRattle, honked, doorShut = 1, -1, -1, false, false
	local pileLeft = table.clone(rec.pile)
	local t0 = os.clock()
	local fadeDone = false
	placeTruck(truck, CFrame.lookAt(sp, sp + roadDir), 0)

	conn = RunService.Heartbeat:Connect(function()
		local t = os.clock() - t0
		if skipped or t > T.endAt or not f.Parent then
			conn:Disconnect()
			conn = nil
			task.defer(cleanup)
			return
		end
		-- 셔터
		if t < T.shutterUp then
			setShutter(sh, ease(t / T.shutterUp), true)
			if t - lastRattle > 0.28 then
				lastRattle = t
				sound("shutter", sh and sh.at or S, 0.35)
			end
		elseif t < T.shutterDown then
			setShutter(sh, 1, false)
		else
			local k = (t - T.shutterDown) / 1.2
			setShutter(sh, 1 - ease(k), k < 1)
			if k < 1 and t - lastRattle > 0.3 then
				lastRattle = t
				sound("shutter", sh and sh.at or S, 0.3)
			end
		end
		-- 트럭: 뒷길로 옴 → 지나서 섬 → 삑삑 후진(곡선) → 멈춤 → 앞으로 나가 뒷길 → 출구 쪽으로 사라짐
		local doorK = 0
		if t >= T.doorOpen and t < T.doorClose then
			doorK = ease((t - T.doorOpen) / 0.6)
		elseif t >= T.doorClose then
			doorK = 1 - ease((t - T.doorClose) / 0.4)
		end
		if t < T.arrive then
			placeTruck(truck, CFrame.lookAt(sp, sp + roadDir), 0)
		elseif t < T.back then
			local k = ease((t - T.arrive) / (T.back - T.arrive))
			local p = sp:Lerp(A, k)
			placeTruck(truck, CFrame.lookAt(p, p + roadDir), 0)
		elseif t < T.stop then
			local k = ease((t - T.back) / (T.stop - T.back))
			local p, v = bez(A, K, S, k)
			local front = -flat(v) -- 뒤로 가니 앞은 진행 반대
			if k < 0.02 then
				front = roadDir
			end
			placeTruck(truck, CFrame.lookAt(p, p + front), 0)
			if t - lastBeep > 0.5 then
				lastBeep = t
				sound("beep", p, 0.4)
			end
		elseif t < T.leave then
			placeTruck(truck, stopCF, doorK)
		else
			local k = (t - T.leave) / (T.gone - T.leave)
			if k < 0.45 then
				local p, v = bez(S, S + stopLook * 7, B, ease(k / 0.45))
				placeTruck(truck, CFrame.lookAt(p, p + flat(v)), 0)
			else
				local kk = (k - 0.45) / 0.55
				local p = B:Lerp(ex, kk * kk)
				placeTruck(truck, CFrame.lookAt(p, p + roadDir), 0)
				if kk > 0.7 and not fadeDone then
					fadeDone = true
					for _, d in ipairs(truck.model:GetDescendants()) do
						if d:IsA("BasePart") then
							d.LocalTransparencyModifier = 0.6
						end
					end
				end
			end
		end
		if not doorShut and t > T.doorClose + 0.35 then
			doorShut = true
			sound("thump", S, 0.5)
		end
		if not honked and t > T.horn then
			honked = true
			sound("horn", S, 0.6)
			task.delay(0.28, function()
				sound("horn", S, 0.6)
			end)
			coinsNow()
		end
		-- 상자: 차례로 더미에서 롤러로 → 짐칸
		while nextBox <= nBox and t >= T.boxes + (nextBox - 1) * 0.5 do
			local b = makeBox(stage, info.shape, along(0))
			table.insert(live, { box = b, t0 = T.boxes + (nextBox - 1) * 0.5 })
			local old = table.remove(pileLeft)
			if old then
				old.Parent = nil
			end
			nextBox += 1
		end
		for _, e in ipairs(live) do
			if e.box.Parent then
				local k = (t - e.t0) / BOX_TRAVEL
				if k >= 1 then
					e.box:Destroy()
				else
					e.box:PivotTo(along(k))
				end
			end
		end
		-- 싣는 사람: 상자 2개를 들고 더미 → 짐칸 뒤를 오감 (한 번 2.2초)
		if t >= T.porter and carrier == nil then
			local pile0 = pileCF(rec, 1)
			carrier = porter(rec, info.owner, stage) or false
			if carrier and pile0 then
				carrier.from = pile0.Position + flat(rollStart - pile0.Position) * -2.2
				carrier.to = (stopCF * CFrame.new(2.6, 0, truck.rearZ + 1.4)).Position
				carrier.to = Vector3.new(carrier.to.X, carrier.from.Y, carrier.to.Z)
			elseif carrier then
				carrier = false
			end
		end
		if carrier and t >= T.porter and t < T.doorClose then
			local cyc = (t - T.porter) / 2.2
			local trip = math.floor(cyc)
			local ph = cyc - trip
			if trip < 2 then
				local out = ph < 0.5
				local k = out and ease(ph / 0.5) or ease((ph - 0.5) / 0.5)
				local a, b = carrier.from, carrier.to
				local pos = out and a:Lerp(b, k) or b:Lerp(a, k)
				pos += Vector3.new(0, math.abs(math.sin(k * math.pi * 4)) * 0.12, 0) -- 걷는 들썩임
				standAt(carrier.model, pos, out and (b - a) or (a - b))
				if out then
					if not carrier.held then
						carrier.held = makeBox(stage, info.shape, CFrame.new(pos))
					end
					carrier.held:PivotTo(carrier.model:GetPivot() * CFrame.new(0, -0.2, -1.4))
				elseif carrier.held then
					sound("thump", b, 0.35)
					carrier.held:Destroy()
					carrier.held = nil
				end
			else
				standAt(carrier.model, carrier.from, carrier.to - carrier.from)
			end
		end
	end)
end

---------------------------------------------------------------- 연결

local function watchFolder(f)
	if sites[f] or not (f:IsA("Folder") and f.Name == "Delivery") then
		return
	end
	local rec = { f = f, pile = {}, shown = nil }
	rec.folder = Instance.new("Folder")
	rec.folder.Name = (plotOf(f) and plotOf(f).Name or "Plot") .. "_Delivery"
	rec.folder.Parent = localRoot
	sites[f] = rec
	task.defer(syncSite, rec)
	for _, a in ipairs({ "Boxes", "Shape", "Ready", "Active", "Got", "Need" }) do
		f:GetAttributeChangedSignal(a):Connect(function()
			syncSite(rec)
		end)
	end
	-- 스트리밍: 표시 부품(DockDoor·DockRoller·DockBoxPile)이 폴더보다 늦게 오면 그때 다시 그림
	-- (2026-11-29 2인 시험: Player2 화면에 자기 가게 셔터·롤러가 안 생기고, 상자 수가 바뀌어야 생김)
	f.ChildAdded:Connect(function(c)
		if c.Name == "DockDoor" or c.Name == "DockRoller" or c.Name == "DockBoxPile" then
			task.defer(syncSite, rec)
		end
	end)
	local plot = plotOf(f)
	if plot then
		plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
			syncSite(rec)
		end)
	end
	f:GetAttributeChangedSignal("ShipAt"):Connect(function()
		local at = tonumber(f:GetAttribute("ShipAt")) or 0
		if workspace:GetServerTimeNow() - at > LATE then
			return
		end
		play(rec, {
			boxes = f:GetAttribute("ShipBoxes"),
			coins = f:GetAttribute("ShipCoins"),
			shape = f:GetAttribute("ShipShape"),
			owner = ownerOf(rec),
		})
	end)
	f.Destroying:Once(function()
		if rec.shutter and rec.shutter.hidden then
			rec.shutter.hidden.LocalTransparencyModifier = 0
		end
		if rec.button then
			rec.button:Destroy()
		end
		rec.folder:Destroy()
		sites[f] = nil
	end)
end

task.spawn(function()
	local plots = workspace:WaitForChild("ShopPlots")
	for _, d in ipairs(plots:GetDescendants()) do
		if d.Name == "Delivery" and d.Parent and d.Parent.Parent == plots then
			watchFolder(d)
		end
	end
	plots.DescendantAdded:Connect(function(d)
		if d.Name == "Delivery" and d.Parent and d.Parent.Parent == plots then
			watchFolder(d)
		elseif d.Name == "Building" and d.Parent and d.Parent.Name == "FactoryLot" then
			-- 공장이 생기면(해금·스트리밍) 롤러·셔터·더미를 다시
			local f = d.Parent.Parent and d.Parent.Parent:FindFirstChild("Delivery")
			if f and sites[f] then
				task.delay(1, syncSite, sites[f])
			end
		end
	end)
end)

-- Studio 시험: 클라이언트에서 _G.DeliveryFxTest(plotIndex, boxes, shape) → 서버 없이 내 화면에서 한 번 (코인 +1234)
if RunService:IsStudio() then
	_G.DeliveryFxTest = function(plotIndex, boxes, shape)
		local plots = workspace:FindFirstChild("ShopPlots")
		local plot = plots and plots:FindFirstChild("Plot" .. tostring(plotIndex or 1))
		local f = plot and plot:FindFirstChild("Delivery")
		local rec = f and sites[f]
		if rec then
			play(rec, { boxes = boxes or 8, shape = shape or "Star", coins = 1234, owner = player.UserId })
			return true
		end
		return false
	end
end
