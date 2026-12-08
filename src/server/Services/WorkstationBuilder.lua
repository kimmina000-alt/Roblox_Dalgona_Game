-- 작업대 1개를 Part로 만든다 (Phase 1 프로토타입, Phase 6에서 Blender 모델로 교체)
-- 연탄 화로 + 철망, 구리 국자, 나무젓가락, 나무 숟가락, 설탕 그릇 2개(흰 / 노란),
-- 소다 통 + 분홍 숟가락, 검은 철판 + 설탕 원, 둥근 누름판(세운 손잡이), 모양 틀(도안은 CutterRig)
-- 클라이언트 스크립트는 아래 이름으로 부품을 찾는다. 이름을 바꾸면 Making/Station.lua도 같이 바꾼다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PROMPT_DISTANCE = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("GrowthConfig")).PromptDistance or 6 -- 기계·가구 버튼이 뜨는 거리 (2026-11-24)
local CutterRig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CutterRig"))

local Builder = {}

local ORIGIN = Vector3.new(0, 0, -14)
local TABLE_TOP = 3.5
local HANDLE_YAW = 205 -- 국자 손잡이 방향: 왼쪽 앞 (붓기는 오른쪽 철판 쪽으로 기울임)
-- 연탄 화로: 처음 크기(높이 1.88)의 1.5배. 커진 만큼 왼쪽으로 옮겨 설탕 그릇과 안 닿게
local BRAZIER_SCALE = 1.95 -- 1.5배에서 다시 1.3배 (사용자 요청 2026-11-18)
local BRAZIER_X = -4.4 -- 폭 5.1: 설탕 그릇(왼쪽 끝 x -1.57)과 안 닿게
local BRAZIER_HEIGHT = 1.88 * BRAZIER_SCALE
local GRILL_Y = TABLE_TOP + BRAZIER_HEIGHT + 0.1 -- 철망: 화로 윗면 바로 위

local WOOD = Color3.fromRGB(132, 92, 58)
local LIGHT_WOOD = Color3.fromRGB(214, 176, 120)
local COPPER = Color3.fromRGB(190, 110, 60)
local STEEL = Color3.fromRGB(196, 198, 204)
-- 금속 광택 텍스처 (금속도 0.95 · 거칠기 0.25, 사용자 승인 후 올림)
local METALNESS_MAP = "rbxassetid://75555295293901"
local ROUGHNESS_MAP = "rbxassetid://116334782975968"

local function at(x, y, z)
	return ORIGIN + Vector3.new(x, y, z)
end

local function part(parent, name, size, cf, color, material, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	p.Parent = parent
	return p
end

-- 세운 원기둥 (Cylinder의 축은 X라서 Z축으로 90도 돌린다)
local function vcyl(parent, name, d, h, pos, color, material, props)
	local cf = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90))
	local p = part(parent, name, Vector3.new(h, d, d), cf, color, material, props)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function ball(parent, name, d, pos, color, material, props)
	local p = part(parent, name, Vector3.new(d, d, d), CFrame.new(pos), color, material, props)
	p.Shape = Enum.PartType.Ball
	return p
end

local function model(parent, name)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

local function buildTable(ws)
	-- 테이블 22 × 7 (처음 16 × 5.2에서 키움: 화로 1.5배 + 왼쪽 끝에 나무젓가락 자리)
	local top = part(ws, "TableTop", Vector3.new(22, 0.6, 7), CFrame.new(at(0.5, TABLE_TOP - 0.3, 0)), WOOD, Enum.Material.WoodPlanks, { CanCollide = true })
	for _, x in ipairs({ -10.0, 11.0 }) do
		for _, z in ipairs({ -3.1, 3.1 }) do
			part(ws, "TableLeg", Vector3.new(0.5, TABLE_TOP - 0.6, 0.5), CFrame.new(at(x, (TABLE_TOP - 0.6) / 2, z)), WOOD, Enum.Material.Wood, { CanCollide = true })
		end
	end
	local att = Instance.new("Attachment")
	att.Name = "PromptAtt"
	att.Position = Vector3.new(0, 0.6, 3.5)
	att.Parent = top
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "MakePrompt"
	prompt.ActionText = "달고나 만들기"
	prompt.ObjectText = "작업대"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = att
end

-- 철망 (화로 크기에 맞춰 늘어남). 속성 GrillTopY = 국자를 올려놓는 높이 (클라이언트 Heat가 씀)
local function buildGrill(m, cx)
	local k = BRAZIER_SCALE
	for i = -2, 2 do
		part(m, "Grill", Vector3.new(2.5 * k, 0.06, 0.06), CFrame.new(at(cx, GRILL_Y, i * 0.4 * k)), Color3.fromRGB(70, 70, 72), Enum.Material.Metal)
	end
	for _, x in ipairs({ -0.6, 0.6 }) do
		part(m, "Grill", Vector3.new(0.06, 0.06, 2.0 * k), CFrame.new(at(cx + x * k, GRILL_Y, 0)), Color3.fromRGB(70, 70, 72), Enum.Material.Metal)
	end
	m:SetAttribute("GrillTopY", GRILL_Y + 0.03)
end

-- 예전 Part 화로 (메시 에셋이 없을 때)
local function buildBrazierParts(ws)
	local m = model(ws, "Brazier")
	local cx = BRAZIER_X
	vcyl(m, "Body", 2.5, 1.8, at(cx, TABLE_TOP + 0.9, 0), Color3.fromRGB(168, 96, 62), Enum.Material.Concrete)
	vcyl(m, "Band", 2.6, 0.22, at(cx, TABLE_TOP + 0.55, 0), Color3.fromRGB(60, 58, 56), Enum.Material.Metal)
	vcyl(m, "Band2", 2.6, 0.22, at(cx, TABLE_TOP + 1.55, 0), Color3.fromRGB(60, 58, 56), Enum.Material.Metal)
	local coal = vcyl(m, "Briquette", 1.9, 0.2, at(cx, TABLE_TOP + 1.8, 0), Color3.fromRGB(28, 26, 26), Enum.Material.Slate)
	local holes = { Vector3.new(0, 0, 0) }
	for i = 0, 7 do
		local a = i * math.pi / 4
		table.insert(holes, Vector3.new(math.cos(a) * 0.58, 0, math.sin(a) * 0.58))
	end
	for i, o in ipairs(holes) do
		vcyl(m, "Hole" .. i, 0.24, 0.21, at(cx, TABLE_TOP + 1.8, 0) + o, Color3.fromRGB(255, 120, 30), Enum.Material.Neon)
	end
	buildGrill(m, cx)

	local fire = Instance.new("Attachment")
	fire.Name = "FireAtt"
	fire.Position = Vector3.new(0.12, 0, 0) -- 원기둥 축(X)이 위쪽
	fire.Parent = coal
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "Flame"
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 200, 80), Color3.fromRGB(255, 70, 20))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0.05) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.25, 0.45)
	pe.Rate = 30
	pe.Speed = NumberRange.new(1.2, 2)
	pe.SpreadAngle = Vector2.new(25, 25)
	pe.EmissionDirection = Enum.NormalId.Right -- 원기둥 +X = 위
	pe.Parent = fire
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 140, 60)
	light.Range = 9
	light.Brightness = 2
	light.Parent = fire
end

-- 사용자가 만든 화로·연탄 메시(레퍼런스/dalgona_wharo.glb → ServerStorage.Assets)
-- glb 분석: 연탄과 연탄2(다 탄 연탄)는 바닥 높이가 같고, 연탄 바닥은 화로 바닥에서 화로 높이의 8.3% 위.
local COAL_BOTTOM = 0.185 / 2.2193
local COAL_BLACK = Color3.fromRGB(98, 92, 88) -- 타는 연탄 윗면: 재가 앉은 회색 (2026-11-20 사진 참고, 예전엔 검정)
local COAL_ASH = Color3.fromRGB(196, 192, 186) -- 잿더미 같은 밝은 회색

local function brazierTemplates()
	local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
	if not assets then
		return nil
	end
	local b, c, c2 = assets:FindFirstChild("BrazierMesh"), assets:FindFirstChild("CoalMesh"), assets:FindFirstChild("CoalBurntMesh")
	if b and c and c2 then
		return b, c, c2
	end
	return nil
end

-- 불씨 원판 (2026-11-20 사진 "이런 느낌": 회색 윗면에 구멍만 주황색으로 빛남).
-- 원판을 연탄 윗면보다 살짝 아래, 구멍 바닥보다는 위에 두면 메시 속에 묻혀 구멍 안에서만 보임.
-- 높이 = 연탄 가운데 + 반높이 × 비율 (연탄 메시: 윗면 0.945 · 구멍 바닥 0.81, 다 탄 연탄 메시: 윗면 0.89 · 구멍 바닥 0.73)
local EMBER_T = 0.05 -- 불씨 투명도 (새 연탄)
local EMBER_IN, EMBER_IN_BURNT = 0.877, 0.8

local function addFire(parent, offset, direction)
	local fire = Instance.new("Attachment")
	fire.Name = "FireAtt"
	fire.Position = offset
	fire.Parent = parent
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "Flame"
	pe.Color = ColorSequence.new(Color3.fromRGB(255, 200, 80), Color3.fromRGB(255, 70, 20))
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0.04) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(0.25, 0.45)
	pe.Rate = 30
	pe.Speed = NumberRange.new(1.2, 2)
	pe.SpreadAngle = Vector2.new(25, 25)
	pe.EmissionDirection = direction
	pe.Parent = fire
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 140, 60)
	light.Range = 9
	light.Brightness = 1.4
	light.Parent = fire
	return fire
end

local function buildBrazierMesh(ws, bT, cT, c2T)
	local m = model(ws, "Brazier")
	local cx = BRAZIER_X
	local s = BRAZIER_HEIGHT / bT.Size.Y
	local function clone(tpl, name)
		local p = tpl:Clone()
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.Size = tpl.Size * s
		p.Parent = m
		return p
	end
	-- 낡은 금속 화로
	local body = clone(bT, "Body")
	body.Material = Enum.Material.CorrodedMetal
	body.Color = Color3.fromRGB(104, 88, 74)
	body.CFrame = CFrame.new(at(cx, TABLE_TOP + body.Size.Y / 2, 0))
	-- 연탄 (쓸수록 연탄2처럼 낮아지고 잿빛이 됨: Builder.setCoal)
	local bottomY = TABLE_TOP + BRAZIER_HEIGHT * COAL_BOTTOM
	local coal = clone(cT, "Briquette")
	coal.Material = Enum.Material.Slate
	coal.Color = COAL_BLACK
	coal:SetAttribute("FullHeight", coal.Size.Y)
	coal:SetAttribute("BottomY", bottomY)
	coal.CFrame = CFrame.new(at(cx, 0, 0).X, bottomY + coal.Size.Y / 2, at(cx, 0, 0).Z)
	local burnt = clone(c2T, "BriquetteBurnt")
	burnt.Material = Enum.Material.Slate
	burnt.Color = COAL_ASH
	burnt.Transparency = 1
	burnt.CFrame = CFrame.new(coal.Position.X, bottomY + burnt.Size.Y / 2, coal.Position.Z)
	-- 연탄 구멍 안에서만 보이는 불씨
	local ember = vcyl(m, "Ember", coal.Size.X * 0.9, 0.02, coal.Position + Vector3.new(0, coal.Size.Y / 2 * EMBER_IN, 0), Color3.fromRGB(255, 128, 36), Enum.Material.Neon, { Transparency = EMBER_T })
	ember.CastShadow = false
	addFire(coal, Vector3.new(0, coal.Size.Y / 2 + 0.05, 0), Enum.NormalId.Top)
	buildGrill(m, cx)
end

local function buildBrazier(ws)
	local bT, cT, c2T = brazierTemplates()
	if bT then
		buildBrazierMesh(ws, bT, cT, c2T)
	else
		buildBrazierParts(ws)
	end
end

-- 연탄 남은 양 (1 = 새 연탄, 0 = 다 탐). 높이는 연탄 → 연탄2 높이로, 색은 검정 → 잿빛으로.
-- 서버에서 부르면 모두에게 보인다. 작업대 속성 "CoalLeft"에도 남김.
local function applyCoal(b, left)
	local coal = b and b:FindFirstChild("Briquette")
	local burnt = b and b:FindFirstChild("BriquetteBurnt")
	if not (coal and burnt and coal:GetAttribute("FullHeight")) then
		return
	end
	local full, small = coal:GetAttribute("FullHeight"), burnt.Size.Y
	local bottomY = coal:GetAttribute("BottomY")
	local h = small + (full - small) * left
	local useBurnt = left < 0.25
	local color = COAL_ASH:Lerp(COAL_BLACK, left)
	coal.Size = Vector3.new(coal.Size.X, h, coal.Size.Z)
	coal.CFrame = CFrame.new(coal.Position.X, bottomY + h / 2, coal.Position.Z)
	coal.Color = color
	coal.Transparency = useBurnt and 1 or 0
	burnt.Color = color
	burnt.Transparency = useBurnt and 0 or 1
	local top = bottomY + (useBurnt and small or h)
	local fire = coal:FindFirstChild("FireAtt")
	if fire then
		fire.Position = Vector3.new(0, top - coal.Position.Y + 0.05, 0)
		local light = fire:FindFirstChildOfClass("PointLight")
		if light then
			light.Brightness = 0.6 + 0.8 * left
		end
	end
	local ember = b:FindFirstChild("Ember")
	if ember then
		local y = useBurnt and burnt.Position.Y + small / 2 * EMBER_IN_BURNT or coal.Position.Y + h / 2 * EMBER_IN
		ember.CFrame = CFrame.new(coal.Position.X, y, coal.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
		ember.Transparency = EMBER_T + (0.85 - EMBER_T) * (1 - left)
	end
end

function Builder.setCoal(ws, left)
	left = math.clamp(left, 0, 1)
	ws:SetAttribute("CoalLeft", left)
	if ws:GetAttribute("Burner") then
		return -- 가스 버너: 연탄은 숨긴 채로 (applyCoal이 다시 보이게 하지 않게)
	end
	applyCoal(ws:FindFirstChild("Brazier"), left)
end

-- 화구 ② (2026-11-24 사용자: Lv3(G.Burner2Level)부터 화구 2개, ②는 화로 알바 자리). 작업대 속성 CoalLeft2
function Builder.setCoal2(ws, left)
	left = math.clamp(left, 0, 1)
	ws:SetAttribute("CoalLeft2", left)
	applyCoal(ws:FindFirstChild("Brazier2"), left)
end

local function buildLadle(ws)
	local m = model(ws, "Ladle")
	local center = at(BRAZIER_X, GRILL_Y + 0.03 + 0.6 + 0.225, 0)
	local bowl = vcyl(m, "Bowl", 1.7, 0.45, center, COPPER, Enum.Material.Metal)
	vcyl(m, "Inner", 1.5, 0.02, center + Vector3.new(0, 0.226, 0), Color3.fromRGB(120, 62, 32), Enum.Material.Metal)
	vcyl(m, "Contents", 1.42, 0.05, center + Vector3.new(0, 0.25, 0), Color3.fromRGB(250, 250, 250), Enum.Material.Sand, { Transparency = 1 })
	local base = CFrame.new(center) * CFrame.Angles(0, math.rad(HANDLE_YAW), 0)
	part(m, "Handle", Vector3.new(3.4, 0.12, 0.22), base * CFrame.new(0.85 + 1.6, 0.42, 0) * CFrame.Angles(0, 0, math.rad(14)), COPPER, Enum.Material.Metal)
	part(m, "Grip", Vector3.new(1.1, 0.2, 0.3), base * CFrame.new(0.85 + 3.0, 0.78, 0) * CFrame.Angles(0, 0, math.rad(14)), Color3.fromRGB(80, 50, 30), Enum.Material.Wood)
	m.PrimaryPart = bowl
	Builder.attachLadleMesh(m)
end

-- 사용자가 만든 국자 메시(레퍼런스/dalgona_gukja.glb → ServerStorage.Assets.LadleMesh)가 있으면 그걸 쓴다.
-- 게임 코드는 그대로 투명한 원기둥 "Bowl"(피벗, 크기 = 판정용 그릇)을 기준으로 움직이고, 메시는 Bowl에 맞춰 붙는다.
-- glb 분석: 그릇 지름 = 메시 X 크기, 그릇 중심은 경계 상자 중심에서 길이의 28.7%만큼 끝쪽 (1229에 화면으로 다시 맞춤).
-- Roblox로 가져오면 앞뒤가 뒤집혀서 그릇이 -Z 끝, 손잡이가 +Z 쪽이 된다.
-- 2026-12-02 (묶음 1229): Play 붓기 화면에서 메시를 옮겨 보며 맞춘 그릇 중심 28.7% (예전 30.5%면 반죽이 손잡이 반대쪽으로 밀려 보임).
-- 클라이언트 Station도 같은 값으로 맞춤
local MESH_BOWL_Z = 0.287
function Builder.attachLadleMesh(m)
	local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
	local tpl = assets and assets:FindFirstChild("LadleMesh")
	if not tpl then
		return false
	end
	local bowl = m:FindFirstChild("Bowl")
	local old = m:FindFirstChild("Mesh")
	if old then
		old:Destroy()
	end
	for _, name in ipairs({ "Inner", "Handle", "Grip" }) do
		local p = m:FindFirstChild(name)
		if p then
			p:Destroy()
		end
	end
	bowl.Transparency = 1
	local mesh = tpl:Clone()
	mesh.Name = "Mesh"
	mesh.Anchored = true
	mesh.CanCollide = false
	mesh.CastShadow = true
	-- 광택은 템플릿 안의 SurfaceAppearance "CopperShine"(금속도 0.95 · 거칠기 0.25 텍스처)이 낸다. 아래 색·재질은 그게 없을 때 대신 쓰는 값.
	mesh.Color = Color3.fromRGB(196, 116, 58)
	mesh.Material = Enum.Material.Metal
	local scale = bowl.Size.Y / tpl.Size.X -- 그릇 지름을 판정용 원기둥과 같게
	mesh.Size = tpl.Size * scale
	local center = bowl.Position
	local handleDir = (CFrame.Angles(0, math.rad(HANDLE_YAW), 0)).RightVector -- 손잡이 = 왼쪽 앞
	local frame = CFrame.lookAt(center, center - handleDir) -- +Z = 손잡이 쪽
	local rimAboveBowlTop = 0.08 -- 내용물(원기둥 윗면)이 그릇 가장자리보다 조금 아래에 보이게
	local dy = bowl.Size.X / 2 + rimAboveBowlTop - mesh.Size.Y / 2
	mesh.CFrame = frame * CFrame.new(0, dy, mesh.Size.Z * MESH_BOWL_Z)
	mesh.Parent = m
	return true
end

local function buildChopsticks(ws)
	local m = model(ws, "Chopsticks")
	-- 테이블 왼쪽 끝에 세로로 눕혀 둠 (제작 화면 왼쪽에 보이고, 고르기 연출이 여기서 시작)
	local cf = CFrame.new(at(-8.2, TABLE_TOP + 0.04, 0.3))
	local s1 = part(m, "Stick1", Vector3.new(0.07, 0.07, 2.6), cf, LIGHT_WOOD, Enum.Material.Wood)
	part(m, "Stick2", Vector3.new(0.07, 0.07, 2.6), cf * CFrame.new(0.13, 0, 0), LIGHT_WOOD, Enum.Material.Wood)
	m.PrimaryPart = s1
	Builder.attachWrappedChopsticks(m)
end

-- 사용자가 만든 나무젓가락·포장지 메시(dalgona_joggalack.glb → ReplicatedStorage.Assets.Chopsticks)가 있으면
-- 테이블 위에는 포장된 나무젓가락(포장지1 + 포장지2)을 눕혀 두고, Stick1/Stick2는 보이지 않는 판정용으로만 쓴다.
-- 실제로 젓는 젓가락은 제작 시작 때 고른 한 짝 (클라이언트 Station:useChopstick).
function Builder.attachWrappedChopsticks(m)
	local assets = game:GetService("ReplicatedStorage"):FindFirstChild("Assets")
	local cs = assets and assets:FindFirstChild("Chopsticks")
	if not cs then
		return false
	end
	local s1 = m:FindFirstChild("Stick1")
	s1.Transparency = 1
	m:FindFirstChild("Stick2").Transparency = 1
	for _, p in ipairs(m:GetChildren()) do
		if p.Name:sub(1, 7) == "Wrapped" then
			p:Destroy()
		end
	end
	-- 메시 길이(Y) = 테이블 위 젓가락 방향, 두께(Z) = 위
	local d = s1.CFrame.LookVector
	local up = Vector3.yAxis
	local rot = CFrame.fromMatrix(Vector3.zero, d:Cross(up), d, up)
	local base = CFrame.new(s1.Position.X, TABLE_TOP + cs.Wrap1.Size.Z / 2, s1.Position.Z) * rot
	for _, name in ipairs({ "Wrap1", "Wrap2" }) do
		local p = cs[name]:Clone()
		p.Name = "Wrapped" .. name:sub(5)
		p.CFrame = base * CFrame.new(p:GetAttribute("Offset"))
		p.Parent = m
	end
	return true
end

-- Claude가 Blender 스크립트(tools/blender/props.py → 레퍼런스/dalgona_props.glb)로 만든 소품 메시.
-- ServerStorage.Assets에 있으면 Part 대신 보이고, 게임용 부품(Scoop·Heap·Bowl 등)은 투명하게 남겨 둔다.
-- center = Blender에서 기준점(그릇 바닥 가운데 / 숟가락 머리 가운데) → 메시 경계 상자 가운데 (x, y, z)
-- Roblox: 메시 = 기준 CFrame * (x, z, -y) * 180° 회전 (glb는 앞뒤가 뒤집혀 들어옴)
local PROP_CENTER = {
	SugarBowlMesh = Vector3.new(0, 0, 0.2273),
	SugarHeapMesh = Vector3.new(0, 0, 0.2313),
	SodaCanMesh = Vector3.new(0, 0, 0.3189),
	SodaLabelMesh = Vector3.new(0, 0, 0.31),
	SodaPowderMesh = Vector3.new(0, 0, 0.5297),
	WoodSpoonMesh = Vector3.new(0, -0.9401, 0.1765),
	TinSpoonMesh = Vector3.new(0, -0.6423, 0.1083),
}

local function propTemplate(name)
	local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
	return assets and assets:FindFirstChild(name)
end

local function hideParts(m, keep)
	for _, p in ipairs(m:GetChildren()) do
		if p:IsA("BasePart") and not p:IsA("MeshPart") and not (keep and keep[p.Name]) then
			p.Transparency = 1
			p.CastShadow = false
		end
	end
end

-- 반환: 붙인 메시 (템플릿이 없으면 nil)
local function attachProp(m, tplName, refCF, color, material, shine, scale)
	local tpl = propTemplate(tplName)
	if not tpl then
		return nil
	end
	local old = m:FindFirstChild(tplName)
	if old then
		old:Destroy()
	end
	local mesh = tpl:Clone()
	mesh.Name = tplName
	mesh.Anchored = true
	mesh.CanCollide = false
	mesh.CanQuery = false
	mesh.CanTouch = false
	mesh.Color = color
	mesh.Material = material
	for _, c in ipairs(mesh:GetChildren()) do
		if c:IsA("SurfaceAppearance") then
			c:Destroy()
		end
	end
	if shine then
		local sa = Instance.new("SurfaceAppearance")
		sa.Name = "MetalShine"
		sa.Color = shine
		sa.MetalnessMap = METALNESS_MAP
		sa.RoughnessMap = ROUGHNESS_MAP
		sa.Parent = mesh
	end
	local c = (PROP_CENTER[tplName] or Vector3.zero) * (scale or 1)
	if scale then
		mesh.Size = tpl.Size * scale
	end
	mesh.CFrame = refCF * CFrame.new(c.X, c.Z, -c.Y) * CFrame.Angles(0, math.pi, 0)
	mesh.Parent = m
	return mesh
end

local function buildSugarBowl(ws, name, x, sugarColor)
	local m = model(ws, name)
	local pos = at(x, TABLE_TOP + 0.35, 1.3)
	local bowl = vcyl(m, "Bowl", 1.4, 0.7, pos, Color3.fromRGB(238, 238, 242), Enum.Material.SmoothPlastic)
	vcyl(m, "Stripe", 1.42, 0.08, pos + Vector3.new(0, 0.2, 0), Color3.fromRGB(70, 110, 190), Enum.Material.SmoothPlastic)
	vcyl(m, "Sugar", 1.22, 0.05, pos + Vector3.new(0, 0.34, 0), sugarColor, Enum.Material.Sand)
	m.PrimaryPart = bowl
	Builder.attachSugarBowlMesh(m, sugarColor)
end

-- 양은 그릇 + 설탕 더미 (레퍼런스 사진의 납작한 노점 그릇)
function Builder.attachSugarBowlMesh(m, sugarColor)
	local bowl = m:FindFirstChild("Bowl")
	local sugar = m:FindFirstChild("Sugar")
	if not bowl or not propTemplate("SugarBowlMesh") then
		return false
	end
	local base = CFrame.new(bowl.Position - Vector3.new(0, bowl.Size.X / 2, 0))
	hideParts(m)
	attachProp(m, "SugarBowlMesh", base, Color3.fromRGB(214, 196, 140), Enum.Material.Metal, Color3.fromRGB(232, 214, 160))
	attachProp(m, "SugarHeapMesh", base, sugarColor or (sugar and sugar.Color) or Color3.fromRGB(252, 252, 252), Enum.Material.Sand)
	return true
end

local function buildWoodSpoon(ws)
	local m = model(ws, "WoodSpoon")
	local cf = CFrame.new(at(-0.8, TABLE_TOP + 0.5, 1.3)) -- 양은 그릇 설탕 위에 얹힘
	local scoop = vcyl(m, "Scoop", 0.62, 0.1, cf.Position, LIGHT_WOOD, Enum.Material.Wood)
	ball(m, "Heap", 0.5, cf.Position + Vector3.new(0, 0.1, 0), Color3.fromRGB(252, 252, 252), Enum.Material.Sand)
	part(m, "Handle", Vector3.new(0.13, 0.07, 1.8), cf * CFrame.new(0, 0.28, 1.15) * CFrame.Angles(math.rad(18), 0, 0), LIGHT_WOOD, Enum.Material.Wood)
	local att = Instance.new("Attachment")
	att.Name = "PourAtt"
	att.Parent = scoop
	m.PrimaryPart = scoop
	-- 설탕 숟가락: 쇠숟가락 (소다 티스푼 메시를 1.5배로 = 머리 0.6 × 0.78, 손잡이 약 2)
	Builder.attachSpoonMesh(m, "TinSpoonMesh", 0, 1.5, "SteelSpoonMesh")
end

-- 숟가락 메시(쇠): 머리 가운데 = Scoop 자리, 손잡이는 yaw 방향으로 (0 = 플레이어 쪽 +Z). 설탕 더미(Heap)는 그대로 보임
function Builder.attachSpoonMesh(m, tplName, yaw, scale, newName)
	local scoop = m:FindFirstChild("Scoop")
	if not scoop or not propTemplate(tplName) then
		return false
	end
	hideParts(m, { Heap = true })
	for _, name in ipairs({ "WoodSpoonMesh", "SteelSpoonMesh", newName or tplName }) do
		local old = m:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	local ref = CFrame.new(scoop.Position + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, math.rad(yaw), 0)
	local mesh = attachProp(m, tplName, ref, Color3.fromRGB(205, 207, 212), Enum.Material.Metal, Color3.fromRGB(214, 216, 222), scale)
	if mesh and newName then
		mesh.Name = newName
	end
	return true
end

local function buildSoda(ws)
	local tub = model(ws, "SodaTub")
	local pos = at(-1.0, TABLE_TOP + 0.3, -1.5)
	local b = vcyl(tub, "Tub", 0.95, 0.6, pos, Color3.fromRGB(245, 225, 150), Enum.Material.SmoothPlastic)
	vcyl(tub, "Soda", 0.82, 0.04, pos + Vector3.new(0, 0.3, 0), Color3.fromRGB(250, 250, 250), Enum.Material.Sand)
	tub.PrimaryPart = b

	local m = model(ws, "SodaSpoon")
	local pink = Color3.fromRGB(255, 120, 170)
	local cf = CFrame.new(pos + Vector3.new(0, 0.36, 0))
	local scoop = vcyl(m, "Scoop", 0.42, 0.08, cf.Position, pink, Enum.Material.SmoothPlastic)
	ball(m, "Heap", 0.3, cf.Position + Vector3.new(0, 0.07, 0), Color3.fromRGB(250, 250, 250), Enum.Material.Sand)
	part(m, "Handle", Vector3.new(0.11, 0.06, 1.3), cf * CFrame.new(0.55, 0.15, 0.55) * CFrame.Angles(math.rad(12), math.rad(45), 0), pink, Enum.Material.SmoothPlastic)
	local att = Instance.new("Attachment")
	att.Name = "PourAtt"
	att.Parent = scoop
	m.PrimaryPart = scoop
	Builder.attachSodaMeshes(tub, m)
end

-- 소다 깡통(빨간 띠) + 소다 가루 + 쇠 티스푼 (분홍 플라스틱 통·숟가락 대신)
function Builder.attachSodaMeshes(tub, spoon)
	local b = tub:FindFirstChild("Tub")
	if not b or not propTemplate("SodaCanMesh") then
		return false
	end
	local base = CFrame.new(b.Position - Vector3.new(0, b.Size.X / 2, 0))
	hideParts(tub)
	attachProp(tub, "SodaCanMesh", base, Color3.fromRGB(200, 202, 206), Enum.Material.Metal, Color3.fromRGB(214, 216, 222))
	attachProp(tub, "SodaLabelMesh", base, Color3.fromRGB(210, 40, 46), Enum.Material.SmoothPlastic)
	attachProp(tub, "SodaPowderMesh", base, Color3.fromRGB(250, 250, 250), Enum.Material.Sand)
	Builder.attachSpoonMesh(spoon, "TinSpoonMesh", 45)
	return true
end

local function buildPlate(ws)
	local plate = part(ws, "IronPlate", Vector3.new(4.2, 0.15, 4.2), CFrame.new(at(3.6, TABLE_TOP + 0.075, 0)), Color3.fromRGB(32, 32, 34), Enum.Material.Metal)
	plate:SetAttribute("TopY", TABLE_TOP + 0.15)
	vcyl(ws, "SugarRing", 2.9, 0.02, at(3.6, TABLE_TOP + 0.16, 0), Color3.fromRGB(246, 244, 238), Enum.Material.Sand, { Transparency = 0.05 })
	vcyl(ws, "SugarRingInner", 2.3, 0.022, at(3.6, TABLE_TOP + 0.16, 0), Color3.fromRGB(226, 222, 214), Enum.Material.Sand, { Transparency = 0.3 })
end

local function buildPresser(ws)
	local m = model(ws, "Presser")
	local pos = at(7.1, TABLE_TOP + 0.06, -1.35)
	local disc = vcyl(m, "Disc", 2.2, 0.1, pos, STEEL, Enum.Material.Metal, { Reflectance = 0.15 })
	vcyl(m, "Handle", 0.32, 1.0, pos + Vector3.new(0, 0.55, 0), LIGHT_WOOD, Enum.Material.Wood)
	ball(m, "Knob", 0.5, pos + Vector3.new(0, 1.1, 0), LIGHT_WOOD, Enum.Material.Wood)
	m.PrimaryPart = disc
	Builder.attachPresserMesh(m)
end

-- 사용자가 만든 누름판 메시(dalgona_nulumpan.glb → ServerStorage.Assets.PresserMesh), 금속 재질.
-- 판정용 원판 Disc(지름 2.2)는 투명하게 두고 메시를 원판 지름에 맞춰 붙인다 (메시 맨 아래 = 원판 아랫면).
function Builder.attachPresserMesh(m)
	local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
	local tpl = assets and assets:FindFirstChild("PresserMesh")
	if not tpl then
		return false
	end
	local disc = m:FindFirstChild("Disc")
	for _, name in ipairs({ "Mesh", "Handle", "Knob" }) do
		local p = m:FindFirstChild(name)
		if p then
			p:Destroy()
		end
	end
	disc.Transparency = 1
	local mesh = tpl:Clone()
	mesh.Name = "Mesh"
	mesh.Anchored = true
	mesh.CanCollide = false
	mesh.Size = tpl.Size * (disc.Size.Y / tpl.Size.X)
	mesh.Material = Enum.Material.Metal
	-- 2026-11-20 "누름판 메탈 너무 밝아 살짝 어둡게"
	mesh.Color = Color3.fromRGB(158, 161, 168)
	local sa = Instance.new("SurfaceAppearance")
	sa.Name = "SteelShine"
	sa.Color = Color3.fromRGB(166, 169, 176)
	sa.MetalnessMap = METALNESS_MAP
	sa.RoughnessMap = ROUGHNESS_MAP
	sa.Parent = mesh
	local bottom = disc.Position.Y - disc.Size.X / 2
	mesh.CFrame = CFrame.new(disc.Position.X, bottom + mesh.Size.Y / 2, disc.Position.Z)
	mesh.Parent = m
	return true
end

-- 모양 틀: 투명한 Root만 만들고, 도안(메시 + 각인용 Wire)은 공용 CutterRig가 끼운다.
-- 손님이 고른 도안은 클라이언트가 같은 CutterRig로 바꿔 끼운다. 처음 놓여 있는 건 별.
function Builder.buildCutter(ws)
	local old = ws:FindFirstChild("StarCutter")
	if old then
		old:Destroy() -- 예전 별 전용 틀 (Studio에 저장된 작업대)
	end
	local m = ws:FindFirstChild("Cutter")
	if m then
		m:Destroy()
	end
	m = model(ws, "Cutter")
	local center = at(7.1, TABLE_TOP + 0.14, 0.6) -- 손잡이가 플레이어 쪽(+Z)으로 뻗어도 테이블 안에 들어오게
	local root = part(m, "Root", Vector3.new(0.1, 0.1, 0.1), CFrame.new(center), STEEL, Enum.Material.Metal, { Transparency = 1 })
	m.PrimaryPart = root
	CutterRig.apply(m, "Star")
	return m
end

-- 화로·국자만 다시 만들기 (화로 크기를 바꿨을 때 Studio에서 한 번 부름. 철망 높이가 바뀌어 국자도 같이)
function Builder.rebuildBrazier(ws)
	for _, name in ipairs({ "Brazier", "Ladle" }) do
		local old = ws:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	buildBrazier(ws)
	buildLadle(ws)
	Builder.setCoal(ws, ws:GetAttribute("CoalLeft") or 1)
end

-- ── 국자 여러 개 (MACHINE_ERAS 1단계: Lv3·5·8에 하나씩, 최대 4개) ──
-- 첫 국자(Ladle)는 플레이어 손 미니게임용 그대로. 2~4번째는 알바생이 알아서 만드는 국자로, 화로 철망 위
-- 플레이어 국자 둘레(오른쪽 뒤 · 왼쪽 뒤 · 오른쪽 앞)에 손잡이가 바깥을 보게 놓인다 (참고 사진: 큰 화로 둘레에 국자 여러 개).
-- 젓가락이 저절로 젓고 설탕 → 녹음 → 부풂 → 비움을 되풀이하는 움직임은 클라이언트 Making/HelperLadles가 그림.
-- 작업대 속성 LadleCount(1~4)로 정함. 성장 시스템이 생기면 레벨에 맞춰 이 속성을 바꾸면 됨.
local HELPER_SLOTS = { Vector3.new(1.55, 0, -1.2), Vector3.new(-1.55, 0, -1.2), Vector3.new(1.55, 0, 1.2) }
function Builder.setLadleCount(ws, n)
	n = math.clamp(math.floor(n or 1), 1, 4)
	ws:SetAttribute("LadleCount", n)
	for _, c in ipairs(ws:GetChildren()) do
		if c.Name:sub(1, 11) == "HelperLadle" then
			c:Destroy()
		end
	end
	local ladle = ws:FindFirstChild("Ladle")
	local bowl = ladle and ladle:FindFirstChild("Bowl")
	local mesh = ladle and ladle:FindFirstChild("Mesh")
	local contents = ladle and ladle:FindFirstChild("Contents")
	if not (bowl and mesh and contents) then
		return
	end
	-- 플레이어 국자의 메시·내용물 자리 (손잡이 방향 기준 틀)를 그대로 옮겨 씀
	-- 작업대를 돌려 놓았으면(가게 작업대 180°, 2026-11-21) 자리·손잡이 방향도 같이 돎
	local wpv = ws:GetPivot()
	local wr = wpv - wpv.Position
	local hd0 = wr:VectorToWorldSpace((CFrame.Angles(0, math.rad(HANDLE_YAW), 0)).RightVector)
	local c0 = bowl.Position
	local frame0 = CFrame.lookAt(c0, c0 - hd0)
	local meshRel = frame0:ToObjectSpace(mesh.CFrame)
	local contentsRel = CFrame.new(c0):ToObjectSpace(contents.CFrame)
	for k = 2, n do
		local off = wr:VectorToWorldSpace(HELPER_SLOTS[k - 1])
		local c = c0 + off
		-- 알바생 국자는 철망 위에 내려놓음 (플레이어 국자는 들고 있는 높이)
		local brazier = ws:FindFirstChild("Brazier")
		local grillY = brazier and brazier:GetAttribute("GrillTopY")
		if grillY then
			c = Vector3.new(c.X, grillY + bowl.Size.X / 2 + 0.02, c.Z)
		end
		local hd = Vector3.new(off.X, 0, off.Z).Unit -- 손잡이는 화로 바깥쪽
		local m = Instance.new("Model")
		m.Name = "HelperLadle" .. k
		local frame = CFrame.lookAt(c, c - hd)
		local mm = mesh:Clone()
		mm.CFrame = frame * meshRel
		mm.Parent = m
		local cc = contents:Clone()
		cc.Name = "Contents"
		cc.CFrame = CFrame.new(c) * contentsRel
		cc.Transparency = 0
		cc.Color = Color3.fromRGB(250, 250, 250)
		cc.Material = Enum.Material.Sand
		cc:SetAttribute("BaseThick", cc.Size.X)
		cc.Parent = m
		-- 알바생 나무젓가락 (클라이언트가 국자 안에서 원을 그리며 움직임)
		local stick = Instance.new("Part")
		stick.Name = "Stick"
		stick.Shape = Enum.PartType.Cylinder
		stick.Size = Vector3.new(2.6, 0.07, 0.07)
		stick.Color = Color3.fromRGB(224, 196, 150)
		stick.Material = Enum.Material.Wood
		stick.Anchored = true
		stick.CanCollide = false
		stick.CanQuery = false
		stick.CanTouch = false
		stick.CFrame = CFrame.new(c + Vector3.new(0, 1.2, 0)) * CFrame.Angles(0, 0, math.rad(90))
		stick.Parent = m
		m:SetAttribute("Phase", (k - 1) * 0.31)
		m:SetAttribute("Center", c)
		m:SetAttribute("BowlR", bowl.Size.Y / 2)
		m.Parent = ws
	end
end

function Builder.watchLadles(ws)
	Builder.setLadleCount(ws, ws:GetAttribute("LadleCount") or 1)
	ws:GetAttributeChangedSignal("LadleCount"):Connect(function()
		local n = ws:GetAttribute("LadleCount") or 1
		local have = 1
		for _, c in ipairs(ws:GetChildren()) do
			if c.Name:sub(1, 11) == "HelperLadle" then
				have += 1
			end
		end
		if have ~= n then
			Builder.setLadleCount(ws, n)
		end
	end)
end

function Builder.build(parent)
	local ws = Instance.new("Model")
	ws.Name = "DalgonaWorkstation"
	buildTable(ws)
	buildBrazier(ws)
	buildLadle(ws)
	buildChopsticks(ws)
	buildSugarBowl(ws, "SugarBowlWhite", -0.8, Color3.fromRGB(252, 252, 252))
	buildSugarBowl(ws, "SugarBowlBrown", 0.8, Color3.fromRGB(214, 168, 92))
	buildWoodSpoon(ws)
	buildSoda(ws)
	buildPlate(ws)
	buildPresser(ws)
	Builder.buildCutter(ws)
	Builder.setCoal(ws, 1)
	ws.WorldPivot = CFrame.new(ORIGIN)
	ws.Parent = parent or workspace
	return ws
end

-- 화로를 테이블 속으로 내림 (2026-11-21 사용자: "연탄 화로 높이가 높으니까 테이블 아래로 내리자").
-- 화로·국자·알바생 국자를 같이 내리고, 높이로 저장된 속성(GrillTopY, 연탄 BottomY)도 맞춤. 여러 번 불러도 한 번만 내려감
-- (속성 BrazierDrop = 지금 내려간 양). 클라이언트 CameraRig도 BrazierDrop만큼 녹이기 화면을 내림
Builder.BRAZIER_DROP = 2.4 -- 철망이 테이블 윗면 위 약 1.4에 오게 (원래 약 3.8)
function Builder.lowerBrazier(ws, drop)
	drop = drop or Builder.BRAZIER_DROP
	-- 버너(묶음 1243)는 언제나 테이블 위에 서므로 내린 양이 따로 정해져 있음 (BurnerDrop). 부른 값은 BrazierDropBase에 남김
	ws:SetAttribute("BrazierDropBase", drop)
	local bd = ws:GetAttribute("BurnerDrop")
	if type(bd) == "number" then
		drop = bd
	end
	local d = drop - (ws:GetAttribute("BrazierDrop") or 0)
	if math.abs(d) < 1e-3 then
		return
	end
	local down = Vector3.new(0, -d, 0)
	for _, c in ipairs(ws:GetChildren()) do
		if c.Name == "Brazier" or c.Name == "Ladle" or c.Name:sub(1, 11) == "HelperLadle" then
			c:PivotTo(c:GetPivot() + down)
		end
	end
	local b = ws:FindFirstChild("Brazier")
	if b then
		local g = b:GetAttribute("GrillTopY")
		if type(g) == "number" then
			b:SetAttribute("GrillTopY", g - d)
		end
		for _, p in ipairs(b:GetDescendants()) do
			local by = p:GetAttribute("BottomY")
			if type(by) == "number" then
				p:SetAttribute("BottomY", by - d)
			end
		end
	end
	for _, c in ipairs(ws:GetChildren()) do
		if c.Name:sub(1, 11) == "HelperLadle" then
			local ctr = c:GetAttribute("Center")
			if typeof(ctr) == "Vector3" then
				c:SetAttribute("Center", ctr + down)
			end
		end
	end
	ws:SetAttribute("BrazierDrop", drop)
end

-- ── 가스 버너 (묶음 1243, 사용자: "연탄화로 레벨업하면 해당 버너로 업그레이드. 하얀색 동그라미 버튼 돌리면
-- 녹색 동그라미 속 안쪽에 불 붙어서 붉어지게. 위에 국자 올리고 연탄화로랑 역할은 동일") ──
-- 화로 업그레이드 Lv5(G.hasBurner)인 플레이어 작업대만. 에셋 ServerStorage.Assets[BURNER_ASSETS]가 없으면 예전 화로 그대로.
-- 버너는 Brazier 모델 안(이름 Burner)에 넣어 lowerBrazier·ViewScale·Toon이 그대로 같이 움직이게 하고,
-- 화로 몸통·연탄·불씨·철망은 투명하게 숨김(속성 BurnerT에 원래 값). 연탄 파티클·불빛은 끔.
--   Burner.BurnerKnob = 돌리는 손잡이 (에셋에 손잡이 부품이 없으면 주황 원기둥을 만듦, 아래 BURNER_ROLES)
--   Burner.BurnerGlow = 그릇 안 불빛 판 (Neon, 처음엔 투명 = 불 꺼짐). 안에 PointLight BurnerLight
--   클라이언트 Making/Station·BurnerLight가 손잡이 돌리기·불 켜기를 그림
-- 높이: 버너 바닥 = 테이블 윗면(TableTop, 없으면 HandTable). 그만큼 화로를 덜 내림(속성 BurnerDrop) → GrillTopY = 버너 윗면,
-- 국자·알바 국자·CameraRig(BrazierDrop)도 같이 따라 올라감. 작업대 속성 Burner = true
local BURNER_ASSETS = { "GasBurner", "BurnerMesh", "Burner" }
local BURNER_WIDTH = 2.3 -- 버너 그릇(윗부분) 지름: 국자 그릇(지름 1.7)보다 조금 넓게
local BURNER_KNOB_DIR = Vector3.new(0.45, 0, 1).Unit -- 작업대 기준 손잡이 방향: 앞(+Z), 국자 손잡이(왼쪽 앞)와 안 겹치게 조금 오른쪽
local BURNER_CAN_DIR = Vector3.new(-0.6, 0, -0.8).Unit -- 부탄 캔: 작업대 기준 뒤 왼쪽 (손잡이 반대편)
-- 1250 (사용자 사진 72ad16b0 "2단계 화로 회전"): 캔이 몸체에 끼워진 에셋은 캔이 작업대 왼쪽(국자 손잡이 쪽)으로 뻗게.
-- 예전(1248)엔 손잡이를 앞으로 돌려 캔이 앞(화면 아래)으로 뻗었음 → 위에서 볼 때 시계 방향 90°
local BURNER_CAN_SIDE = Vector3.new(-1, 0, 0)
local BURNER_HIDE = { Body = true, WornBody = true, Briquette = true, BriquetteBurnt = true, Ember = true, Grill = true, Band = true, Band2 = true, HoleFloor = true }

local function burnerTemplate()
	local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
	if not assets then
		return nil
	end
	for _, n in ipairs(BURNER_ASSETS) do
		local t = assets:FindFirstChild(n)
		if t and (t:IsA("Model") or t:IsA("BasePart")) then
			return t
		end
	end
	return nil
end
Builder.burnerTemplate = burnerTemplate

-- 부품 찾기 (PM 2026-12-05 정한 순서): ① 이름 Knob·Bowl·Body·Can → ② 1202 store.glb 원래 이름 → ③ 이름에 들어간 낱말·속성 BurnerRole.
-- 손잡이를 끝내 못 찾으면 makeBurner가 주황 손잡이를 만들어 붙임. 이름은 대소문자 무시.
-- Studio GasBurner (2026-12-05 가져옴) 원래 이름: 몸체 Cylinder · 몸체 옆 밸브와 손잡이 Cylinder2 (사진 71 흰 동그라미, 몸체 메시의
-- 두 번째 재질이라 나뉨) · 그릇 Cylinder.005 · 따로 선 부탄 캔 Cylinder.010 · 캔 위 꼭지 Cylinder.012 (손잡이 아님: 캔 꼭대기에 있음)
local BURNER_ROLES = {
	knob = { names = { "knob", "cylinder2" }, words = { "knob", "손잡이" } },
	bowl = { names = { "bowl", "cylinder.005" }, words = { "bowl", "그릇" } },
	body = { names = { "body", "cylinder" }, words = { "body", "몸체" } },
	can = { names = { "can", "cylinder.010" }, words = { "can", "캔" } },
	cap = { names = { "cap", "cylinder.012" }, words = { "cap", "뚜껑" } },
}
local function findRole(root, role, skip)
	local r = BURNER_ROLES[role]
	local parts = {}
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") and not (skip and skip(d)) then
			table.insert(parts, d)
		end
	end
	for _, name in ipairs(r.names) do
		for _, d in ipairs(parts) do
			if d.Name:lower() == name then
				return d
			end
		end
	end
	for _, d in ipairs(parts) do
		if d:GetAttribute("BurnerRole") == role then
			return d
		end
	end
	for _, w in ipairs(r.words) do
		for _, d in ipairs(parts) do
			if d.Name:lower():find(w, 1, true) then
				return d
			end
		end
	end
	return nil
end

local function tableSurface(ws)
	local top = ws:FindFirstChild("TableTop") or ws:FindFirstChild("HandTable")
	if top and top:IsA("BasePart") then
		return top.Position.Y + top.Size.Y / 2
	end
	return nil
end

local function hideBrazierLook(b, hide)
	for _, p in ipairs(b:GetDescendants()) do
		if p:IsA("BasePart") and (BURNER_HIDE[p.Name] or p.Name:sub(1, 4) == "Hole") then
			if hide then
				if p:GetAttribute("BurnerT") == nil then
					p:SetAttribute("BurnerT", p.Transparency)
				end
				p.Transparency = 1
			elseif p:GetAttribute("BurnerT") ~= nil then
				p.Transparency = p:GetAttribute("BurnerT")
				p:SetAttribute("BurnerT", nil)
			end
		elseif p:IsA("ParticleEmitter") or p:IsA("PointLight") then
			if hide then
				if p:GetAttribute("BurnerOn") == nil then
					p:SetAttribute("BurnerOn", p.Enabled)
				end
				p.Enabled = false
			elseif p:GetAttribute("BurnerOn") ~= nil then
				p.Enabled = p:GetAttribute("BurnerOn")
				p:SetAttribute("BurnerOn", nil)
			end
		end
	end
end

-- 에셋을 복제해 그릇(없으면 몸체·전체) 지름을 BURNER_WIDTH로 맞추고, 그릇 가운데를 (x, z)에, 바닥을 bottomY에 놓음.
-- 방향: 손잡이 부품이 있으면 손잡이가 BURNER_KNOB_DIR(앞)을 보게, 없고 부탄 캔이 있으면 캔이 뒤(손님 쪽)로 가게
local function makeBurner(tpl, ws, x, bottomY, z)
	local m = Instance.new("Model")
	m.Name = "Burner"
	local c = tpl:Clone()
	c.Parent = m
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
		elseif d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end
	if c:IsA("BasePart") then
		c.Anchored = true
	end
	local function flat(p)
		return math.max(p.Size.X, p.Size.Z)
	end
	local ref = findRole(m, "bowl") or findRole(m, "body")
	local _, size = m:GetBoundingBox()
	local k = BURNER_WIDTH / math.max(ref and flat(ref) or math.max(size.X, size.Z), 0.01)
	if c:IsA("Model") then
		c:ScaleTo(c:GetScale() * k)
	else
		c.Size = c.Size * k
	end
	local bowl = findRole(m, "bowl")
	local body = findRole(m, "body") or bowl
	local can = findRole(m, "can")
	-- 캔 꼭대기에 얹힌 부품은 이름이 Knob이어도 캔 꼭지(뚜껑)로 봄 (Studio GasBurner 2026-12-05: 캔 위 Cylinder.012가 Knob으로 이름 바뀜,
	-- 진짜 돌리는 손잡이는 몸체 옆 Cylinder2) → 손잡이 후보에서 빼고 캔과 같이 옮김
	-- 1248 새 GasBurner(1206 store.glb, 사용자 "버너에 가스 착용된 모습"): 캔이 몸체 옆에 끼워져 있고 꼭지 부품이 없음
	-- → 캔 위에 "얹힌" 부품(바닥이 캔 윗면 근처 이상)만 꼭지로 봄. 몸체 옆 손잡이가 캔 근처여도 손잡이 후보에서 안 빠짐
	local onCan = {}
	if can then
		local canTop = can.Position.Y + can.Size.Y / 2
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") and d ~= can then
				local dx = Vector3.new(d.Position.X - can.Position.X, 0, d.Position.Z - can.Position.Z).Magnitude
				if dx < flat(can) / 2 and d.Position.Y - d.Size.Y / 2 >= canTop - 0.05 then
					onCan[d] = true
				end
			end
		end
	end
	local knob = findRole(m, "knob", function(d)
		return onCan[d] == true
	end)
	local wr = ws:GetPivot().Rotation
	local want = wr:VectorToWorldSpace(BURNER_KNOB_DIR)
	local function center()
		if body then
			return body.Position
		end
		return (m:GetBoundingBox()).Position
	end
	-- 돌리기: from(지금 방향)이 to(원하는 방향)가 되게 몸체 가운데를 축으로
	local function turn(from, to)
		local v = Vector3.new(from.X, 0, from.Z)
		if v.Magnitude < 1e-3 then
			return
		end
		local a = math.atan2(v.X, v.Z) - math.atan2(to.X, to.Z)
		local o = center()
		m:PivotTo(CFrame.new(o) * CFrame.Angles(0, -a, 0) * CFrame.new(o):Inverse() * m:GetPivot())
	end
	-- 캔이 몸체에 끼워진 에셋(틈 0.5 미만)인지 먼저 봄
	local canFit = false
	if can and body and can ~= body then
		local d = Vector3.new(can.Position.X - body.Position.X, 0, can.Position.Z - body.Position.Z).Magnitude
		canFit = d - flat(body) / 2 - flat(can) / 2 <= 0.5
	end
	if canFit then
		turn(can.Position - center(), wr:VectorToWorldSpace(BURNER_CAN_SIDE))
	elseif knob then
		turn(knob.Position - center(), want)
	elseif can then
		local back = wr:VectorToWorldSpace(Vector3.new(0, 0, -1))
		turn(can.Position - center(), back)
	end
	-- 부탄 캔(+꼭지)은 예전 에셋에서 몸체와 멀리 떨어져 있어(크기 맞춘 뒤 약 3.5) 탁자 밖으로 나감 → 몸체 뒤 왼쪽에 붙여 세움.
	-- 1248 새 에셋은 캔이 몸체에 끼워져 있음(틈 0.5 미만) → 그대로 둠
	local canGap = math.huge
	if can and body and can ~= body then
		local d = Vector3.new(can.Position.X - body.Position.X, 0, can.Position.Z - body.Position.Z).Magnitude
		canGap = d - flat(body) / 2 - flat(can) / 2
	end
	if can and body and can ~= body and canGap > 0.5 then
		local cap = findRole(m, "cap")
		if cap then
			onCan[cap] = true
		end
		local dir = wr:VectorToWorldSpace(BURNER_CAN_DIR)
		local o = center()
		-- 바닥도 몸체 바닥에 맞춤 (에셋에서는 캔이 조금 떠 있음)
		local canAt = Vector3.new(o.X, body.Position.Y - body.Size.Y / 2 + can.Size.Y / 2, o.Z) + dir * (flat(body) / 2 + flat(can) / 2 + 0.15)
		local mv = canAt - can.Position
		can.CFrame += mv
		for p in pairs(onCan) do
			p.CFrame += mv
		end
	end
	local cf, sz = m:GetBoundingBox()
	local o = center()
	m:PivotTo(m:GetPivot() + Vector3.new(x - o.X, bottomY - (cf.Position.Y - sz.Y / 2), z - o.Z))
	cf, sz = m:GetBoundingBox()
	local topY = (bowl and bowl.Position.Y + bowl.Size.Y / 2) or (cf.Position.Y + sz.Y / 2)
	if not knob then
		-- 손잡이가 따로 없음: 몸체 앞 옆면에 주황 손잡이 (사진의 하얀 동그라미)
		local bb = body or bowl
		local r = bb and flat(bb) / 2 or BURNER_WIDTH / 2
		local hy = bb and (bb.Position.Y - bb.Size.Y * 0.1) or (bottomY + sz.Y * 0.28)
		local pos = Vector3.new(x, hy, z) + want * (r + 0.1)
		knob = Instance.new("Part")
		knob.Shape = Enum.PartType.Cylinder
		knob.Size = Vector3.new(0.3, 0.42, 0.42)
		knob.CFrame = CFrame.lookAt(pos, pos + want) * CFrame.Angles(0, math.rad(90), 0) -- 원기둥 축(X) = 바깥쪽
		knob.Color = Color3.fromRGB(240, 120, 40)
		knob.Material = Enum.Material.SmoothPlastic
		knob.Anchored = true
		knob.CanCollide = false
		knob.Parent = m
	end
	knob.Name = "BurnerKnob"
	-- 손잡이 제자리 = 몸체 기준 상대 위치 (클라 Station:knobRestCF). 클라는 내 화면 줄이기(ViewScale)로 몸체 크기·자리가 바뀌므로
	-- 절대 CFrame을 기억하면 줄인 값을 원래 크기로 잘못 알고 한 번 더 줄여 손잡이가 몸체 속으로 들어감 (1243 시험 16-17)
	local kb = body or bowl
	if kb and kb ~= knob then
		knob:SetAttribute("RestRel", kb.CFrame:ToObjectSpace(knob.CFrame))
		knob:SetAttribute("RestBodyX", kb.Size.X)
		knob:SetAttribute("RestBody", kb.Name)
	end
	-- 그릇 안 불빛 판: 그릇 부품이 있으면 그 안쪽 (윗면에서 높이의 35% 아래), 없으면 윗면에서 조금 아래
	local gd, gy
	if bowl then
		gd = flat(bowl) * 0.72
		gy = bowl.Position.Y + bowl.Size.Y * 0.15
	else
		gd = BURNER_WIDTH * 0.6
		gy = topY - sz.Y * 0.2
	end
	local glow = Instance.new("Part")
	glow.Name = "BurnerGlow"
	glow.Shape = Enum.PartType.Cylinder
	glow.Size = Vector3.new(0.04, gd, gd)
	local gx, gz = x, z
	if bowl then
		gx, gz = bowl.Position.X, bowl.Position.Z
	end
	glow.CFrame = CFrame.new(gx, gy, gz) * CFrame.Angles(0, 0, math.rad(90))
	glow.Color = Color3.fromRGB(255, 70, 30)
	glow.Material = Enum.Material.Neon
	glow.Transparency = 1
	glow.Anchored = true
	glow.CanCollide = false
	glow.CanTouch = false
	glow.CanQuery = false
	glow.CastShadow = false
	glow.Parent = m
	local light = Instance.new("PointLight")
	light.Name = "BurnerLight"
	light.Color = Color3.fromRGB(255, 110, 50)
	light.Range = 7
	light.Brightness = 0
	light.Enabled = false
	light.Parent = glow
	return m, topY
end

local function moveLadles(ws, dy)
	if math.abs(dy) < 1e-4 then
		return
	end
	local up = Vector3.new(0, dy, 0)
	for _, c in ipairs(ws:GetChildren()) do
		if c.Name == "Ladle" or c.Name:sub(1, 11) == "HelperLadle" then
			c:PivotTo(c:GetPivot() + up)
			local ctr = c:GetAttribute("Center")
			if typeof(ctr) == "Vector3" then
				c:SetAttribute("Center", ctr + up)
			end
		end
	end
end

-- ㅁ자 테이블 B (1252 사용자 "테이블 막으면서 경계선 보여서 안 예쁨. A> 연탄 화로용 ㄷ자 / B> 버너 놓는 ㅁ자"):
-- 버너일 때는 ㄷ자 몸통 HandTable을 숨기고(Transparency 1, 속성 TableBOrigT) 처음부터 통짜인 HandTableB를 같은 자리·크기로 보임.
-- 모양 = ServerStorage.Assets.HandTableB (tools/blender/table_b.py → 레퍼런스/table/dalgona_table_b.glb, 메시 크기 HandTable과 같음).
-- 에셋이 없으면 같은 치수의 Part(윗판 1장 + 다리 8개, 모두 이름 HandTableB)로 세움. 색·재질·속성은 HandTable을 따름
local TABLE_B_HALF = Vector3.new(2.34165, 0.8204, 1.576) -- HandTable 메시 공간 반 크기 (Size 16 × 3.48 × 10.2)
local TABLE_B_LEGS = {
	{ 1.9127, 2.2484, -1.4741, -1.1383 }, { -2.2536, -1.9178, -1.4741, -1.1383 },
	{ 1.9127, 2.2484, 1.1632, 1.4990 }, { -2.2536, -1.9178, 1.1632, 1.4990 },
	{ 0.8636, 1.1994, 1.1632, 1.4990 }, { -1.2251, -0.8893, 1.1632, 1.4990 },
	{ 0.8636, 1.1994, -0.3461, -0.0103 }, { -1.2251, -0.8893, -0.3461, -0.0103 },
}
local function tableBAsset()
	local a = game:GetService("ServerStorage"):FindFirstChild("Assets")
	local t = a and a:FindFirstChild("HandTableB")
	if t and t:IsA("Model") then
		t = t:FindFirstChildWhichIsA("MeshPart", true)
	end
	return t and t:IsA("BasePart") and t or nil
end
local function styleLike(p, src)
	p.Anchored = true
	p.Color = src.Color
	p.Material = src.Material
	p.MaterialVariant = src.MaterialVariant
	p.CanCollide = src.CanCollide
	p.CanQuery = src.CanQuery
	p.CanTouch = false
	p.CastShadow = src.CastShadow
	p.Transparency = 0
	for k, v in pairs(src:GetAttributes()) do
		if k ~= "TableBOrigT" and k ~= "Note" then
			p:SetAttribute(k, v)
		end
	end
	p:SetAttribute("OrigT", 0)
end
local function setTableB(ws, on)
	local hand = ws:FindFirstChild("HandTable")
	local old = {}
	for _, c in ipairs(ws:GetChildren()) do
		if c.Name == "HandTableB" then
			table.insert(old, c)
		end
	end
	if not on or not (hand and hand:IsA("BasePart")) then
		for _, c in ipairs(old) do
			c:Destroy()
		end
		if hand and hand:GetAttribute("TableBOrigT") ~= nil then
			hand.Transparency = hand:GetAttribute("TableBOrigT")
			hand:SetAttribute("TableBOrigT", nil)
		end
		return false
	end
	if hand:GetAttribute("TableBOrigT") == nil then
		hand:SetAttribute("TableBOrigT", hand.Transparency)
	end
	if #old > 0 then
		hand.Transparency = 1
		return true
	end
	local scale = Vector3.new(hand.Size.X / (TABLE_B_HALF.X * 2), hand.Size.Y / (TABLE_B_HALF.Y * 2), hand.Size.Z / (TABLE_B_HALF.Z * 2))
	local src = tableBAsset()
	if src then
		local b = src:Clone()
		b:ClearAllChildren()
		b.Name = "HandTableB"
		b.Size = hand.Size
		b.CFrame = hand.CFrame
		styleLike(b, hand)
		b.Parent = ws
	else
		local function piece(x0, x1, y0, y1, z0, z1)
			local p = Instance.new("Part")
			p.Name = "HandTableB"
			p.Size = Vector3.new((x1 - x0) * scale.X, (y1 - y0) * scale.Y, (z1 - z0) * scale.Z)
			p.CFrame = hand.CFrame * CFrame.new((x0 + x1) / 2 * scale.X, (y0 + y1) / 2 * scale.Y, (z0 + z1) / 2 * scale.Z)
			p.TopSurface = Enum.SurfaceType.Smooth
			p.BottomSurface = Enum.SurfaceType.Smooth
			styleLike(p, hand)
			p.Parent = ws
		end
		piece(-TABLE_B_HALF.X, TABLE_B_HALF.X, 0.456, TABLE_B_HALF.Y, -TABLE_B_HALF.Z, TABLE_B_HALF.Z)
		for _, l in ipairs(TABLE_B_LEGS) do
			piece(l[1], l[2], -TABLE_B_HALF.Y, 0.456, l[3], l[4])
		end
	end
	hand.Transparency = 1
	return true
end
Builder.setTableB = setTableB

-- 버너 작업대는 ㅁ자 테이블 (1250 사용자 사진 67e062be: "2단계 화로(가스 버너) 쓸 때는 공중에 떠 있는 모습이라 ㄷ자 테이블 → 일반 ㅁ 테이블").
-- 왼쪽·오른쪽 판 사이 화로 홈을 같은 두께 나무 판(TableTopMid, 보이는 판)으로 메움. 홈 바닥에 있던 젓가락 통은 판 위로 올림(속성 BurnerCupMove에 옮긴 양).
-- 연탄 화로로 되돌리면 판을 지우고 젓가락 통을 내림
local function fillNotch(ws, on)
	local mid = ws:FindFirstChild("TableTopMid")
	local cup = ws:FindFirstChild("ChopstickCup")
	local move = cup and cup:GetAttribute("BurnerCupMove")
	-- 홈 바닥 꾸미기(Stage1Decor 은박지 Foil)는 판 아래 땅바닥에 남아 테이블 다리 사이로 보이므로 판을 깔면 숨김 (속성 NotchT에 원래 값)
	local decor = ws:FindFirstChild("Stage1Decor")
	if not on then
		setTableB(ws, false)
		if mid then
			mid:Destroy()
		end
		for _, p in ipairs(decor and decor:GetDescendants() or {}) do
			if p:IsA("BasePart") and p:GetAttribute("NotchT") ~= nil then
				p.Transparency = p:GetAttribute("NotchT")
				p:SetAttribute("NotchT", nil)
			end
		end
		if cup and typeof(move) == "Vector3" then
			cup:PivotTo(cup:GetPivot() - move)
			cup:SetAttribute("BurnerCupMove", nil)
		end
		return
	end
	local L, R = ws:FindFirstChild("TableTopLeft"), ws:FindFirstChild("TableTopRight")
	if not (L and R and L:IsA("BasePart") and R:IsA("BasePart")) then
		return -- ㄷ자 카운터가 아님 (예전 배치는 홈이 없음)
	end
	-- 왼쪽 판 기준: 오른쪽 판이 떨어진 축(X 또는 Z)으로 두 판 사이를 메움
	local rp = L.CFrame:PointToObjectSpace(R.Position)
	local size, at
	if math.abs(rp.X) >= math.abs(rp.Z) then
		local gap = math.abs(rp.X) - L.Size.X / 2 - R.Size.X / 2
		if gap <= 0.05 then
			return
		end
		local s = rp.X > 0 and 1 or -1
		size = Vector3.new(gap, L.Size.Y, L.Size.Z)
		at = L.CFrame * CFrame.new(s * (L.Size.X / 2 + gap / 2), 0, 0)
	else
		local gap = math.abs(rp.Z) - L.Size.Z / 2 - R.Size.Z / 2
		if gap <= 0.05 then
			return
		end
		local s = rp.Z > 0 and 1 or -1
		size = Vector3.new(L.Size.X, L.Size.Y, gap)
		at = L.CFrame * CFrame.new(0, 0, s * (L.Size.Z / 2 + gap / 2))
	end
	if not mid then
		mid = L:Clone()
		mid:ClearAllChildren()
		mid.Name = "TableTopMid"
		mid:SetAttribute("OrigColor", L:GetAttribute("OrigColor"))
		mid.Parent = ws
	end
	mid.Size = size
	mid.CFrame = at
	-- 1252: 보이는 테이블은 통짜 ㅁ자 HandTableB(setTableB)로 바꾸고, 메운 판은 투명하게 자리·충돌·젓가락 통 높이용으로만 둠
	-- (예전엔 이 판을 보이게 해서 ㄷ자 테이블과 경계선이 보였음). HandTableB를 못 만들면 예전처럼 판을 보임
	local shownB = setTableB(ws, true)
	mid.Transparency = shownB and 1 or 0
	mid:SetAttribute("OrigT", mid.Transparency)
	local top = at.Position.Y + size.Y / 2
	for _, p in ipairs(decor and decor:GetDescendants() or {}) do
		if p:IsA("BasePart") and p.Name == "Foil" and p:GetAttribute("NotchT") == nil then
			local q = at:PointToObjectSpace(p.Position)
			if math.abs(q.X) <= size.X / 2 and math.abs(q.Z) <= size.Z / 2 and p.Position.Y < top - 0.05 then
				p:SetAttribute("NotchT", p.Transparency)
				p.Transparency = 1
			end
		end
	end
	-- 젓가락 통이 홈 안(판 윗면 아래)에 있으면 바닥을 판 윗면에 맞춰 올리고, 판 가장자리에 걸치면 판 안쪽으로 들임
	-- (속성 BurnerCupMove에 옮긴 양, 화로로 되돌리면 그만큼 되돌림)
	if cup and cup:IsA("Model") and typeof(move) ~= "Vector3" then
		-- 바닥은 부품마다 세계 높이로 잼 (모델 경계 상자는 통이 누운 방향 기준이라 높이 축이 세계 위가 아님)
		local bottom = math.huge
		for _, p in ipairs(cup:GetDescendants()) do
			if p:IsA("BasePart") then
				local r, h = p.CFrame, p.Size / 2
				local ey = math.abs(r.RightVector.Y) * h.X + math.abs(r.UpVector.Y) * h.Y + math.abs(r.LookVector.Y) * h.Z
				bottom = math.min(bottom, p.Position.Y - ey)
			end
		end
		-- 들임 기준 = 통 몸통(Cup, 원기둥) 가운데·반지름. 비스듬한 젓가락까지 넣으면 버너 손잡이 쪽으로 너무 들어감
		local body = cup:FindFirstChild("Cup")
		local ccf = body and body:IsA("BasePart") and body.CFrame or cup:GetPivot()
		local c = at:PointToObjectSpace(ccf.Position)
		if bottom < math.huge and math.abs(c.X) <= size.X / 2 and math.abs(c.Z) <= size.Z / 2 and bottom < top - 0.05 then
			local r = (body and body:IsA("BasePart") and math.min(body.Size.X, body.Size.Y, body.Size.Z) or 1) / 2 + 0.05
			local function inside(v, half)
				local lim = math.max(half - r, 0)
				return math.clamp(v, -lim, lim) - v
			end
			local d = at:VectorToWorldSpace(Vector3.new(inside(c.X, size.X / 2), 0, inside(c.Z, size.Z / 2)))
			d = Vector3.new(d.X, top - bottom, d.Z)
			cup:PivotTo(cup:GetPivot() + d)
			cup:SetAttribute("BurnerCupMove", d)
		end
	end
end
Builder.fillNotch = fillNotch

-- on = true: 에셋이 있으면 버너로 (true 돌려줌), 없으면 화로 그대로 (false). on = false: 화로로 되돌림
function Builder.setBurner(ws, on)
	local b = ws:FindFirstChild("Brazier")
	if not b then
		return false
	end
	local have = b:FindFirstChild("Burner")
	if on and have then
		fillNotch(ws, true)
		return true
	end
	if not on and not have then
		return false
	end
	local base = ws:GetAttribute("BrazierDropBase") or ws:GetAttribute("BrazierDrop") or 0
	local cur = ws:GetAttribute("BrazierDrop") or 0
	local grill = b:GetAttribute("GrillTopY")
	if on then
		local tpl = burnerTemplate()
		local surface = tableSurface(ws)
		local body = b:FindFirstChild("Body")
		if not (tpl and surface and body and type(grill) == "number") then
			return false
		end
		-- 지금 화로 높이(cur만큼 내림)에서 몸통 바닥에 버너를 세운 다음, 바닥이 테이블 윗면에 오게 BurnerDrop을 정함
		local bodyBottom = body.Position.Y - body.Size.Y / 2
		local burner, topY = makeBurner(tpl, ws, body.Position.X, bodyBottom, body.Position.Z)
		hideBrazierLook(b, true)
		burner.Parent = b
		b:SetAttribute("GrillDeltaNoBurner", grill - (topY + 0.02)) -- 되돌릴 때: 화로 철망 = 버너 윗면 + 이 값
		b:SetAttribute("GrillTopY", topY + 0.02)
		moveLadles(ws, topY + 0.02 - grill)
		ws:SetAttribute("Burner", true)
		ws:SetAttribute("BurnerDrop", cur - (surface - bodyBottom))
		ws:SetAttribute("BrazierDrop", cur)
		Builder.lowerBrazier(ws, base)
		fillNotch(ws, true)
		return true
	end
	-- 되돌리기
	local delta = b:GetAttribute("GrillDeltaNoBurner")
	have:Destroy()
	hideBrazierLook(b, false)
	fillNotch(ws, false)
	ws:SetAttribute("Burner", nil)
	if type(delta) == "number" and type(grill) == "number" then
		b:SetAttribute("GrillTopY", grill + delta)
		moveLadles(ws, delta)
	end
	b:SetAttribute("GrillDeltaNoBurner", nil)
	ws:SetAttribute("BurnerDrop", nil)
	Builder.lowerBrazier(ws, base)
	Builder.setCoal(ws, ws:GetAttribute("CoalLeft") or 1)
	return false
end

-- 노점 배치 (2026-11-21 사용자: "연탄화로는 땅 위에 테이블 옆에", "테이블 길이를 줄여", "나무젓가락 소다통 옆으로")
--   ① 화로(+국자)를 같은 자리에서 바닥까지 내림 → 철망이 테이블 윗면과 비슷한 높이
--   ② 테이블 왼쪽(화로가 있던 부분)을 잘라 냄: 새 왼쪽 끝 = 화로 오른쪽 끝 + 0.3. 다리·식탁보도 맞춤
--   ③ 젓가락 통은 바닥 화로 앞 왼쪽, 젓던 젓가락 내려놓는 자리는 테이블 왼쪽 끝(화로 옆)
-- 꾸미기(StallDecor.dress) 뒤 틀(WorkstationTemplate)에 한 번 함 (속성 StreetLayout)
local function isFlatX(p)
	local r = p.CFrame.RightVector
	return math.abs(r.X) > 0.999
end
function Builder.streetLayout(ws)
	if ws:GetAttribute("StreetLayout") then
		return
	end
	local top = ws:FindFirstChild("TableTop")
	local b = ws:FindFirstChild("Brazier")
	if not (top and b) then
		return
	end
	-- ① 바닥 = 테이블 다리 아래끝
	local floorY = math.huge
	for _, p in ipairs(ws:GetChildren()) do
		if p.Name == "TableLeg" and p:IsA("BasePart") then
			floorY = math.min(floorY, p.Position.Y - p.Size.Y / 2)
		end
	end
	if floorY == math.huge then
		floorY = top.Position.Y - top.Size.Y / 2 - 2.9
	end
	local bcf, bsize = b:GetBoundingBox()
	local bottom = bcf.Position.Y - bsize.Y / 2
	Builder.lowerBrazier(ws, (ws:GetAttribute("BrazierDrop") or 0) + (bottom - floorY) - 0.02)
	-- 화로 밑에 깔려 있던 것(은박지 등)도 바닥으로
	local surface = top.Position.Y + top.Size.Y / 2
	local reach = math.max(bsize.X, bsize.Z) / 2 + 0.6
	for _, p in ipairs(ws:GetDescendants()) do
		if p:IsA("BasePart") and not p:IsDescendantOf(b) and p.Name ~= "TableTop" and p.Name ~= "TableLeg" then
			local flat = Vector3.new(p.Position.X - bcf.Position.X, 0, p.Position.Z - bcf.Position.Z)
			if flat.Magnitude < reach and math.abs(p.Position.Y - surface) < 0.3 and p.Size.Y < 0.2 then
				p.Position -= Vector3.new(0, surface - floorY - 0.01, 0)
			end
		end
	end
	-- ② 테이블 자르기
	local tableLeft = top.Position.X - top.Size.X / 2
	local newLeft = bcf.Position.X + bsize.X / 2 + 0.3
	local cut = newLeft - tableLeft
	local topY = top.Position.Y
	if cut > 0.5 and cut < top.Size.X - 4 then
		for _, p in ipairs(ws:GetDescendants()) do
			if p:IsA("BasePart") and not p:IsDescendantOf(b) and isFlatX(p) then
				local left = p.Position.X - p.Size.X / 2
				if p.Name == "TableLeg" and p.Position.X < newLeft + 1 then
					p.Position += Vector3.new(cut, 0, 0)
				elseif math.abs(left - tableLeft) < 0.8 and p.Size.X > cut + 1 and math.abs(p.Position.Y - topY) < 1.2 then
					-- 테이블 길이만큼 깔린 것 (윗면·식탁보·가장자리): 왼쪽을 잘라 냄
					p.Size -= Vector3.new(cut, 0, 0)
					p.Position += Vector3.new(cut / 2, 0, 0)
				end
			end
		end
	end
	-- ③ 젓가락 통 → 바닥, 화로 앞 왼쪽 (2026-11-21 사용자 그림 "나무젓가락 위치 이동 바닥에 둬". 처음엔 소다 통 옆이었음)
	local cup = ws:FindFirstChild("ChopstickCup")
	if cup then
		local ccf, csz = cup:GetBoundingBox()
		local tx = bcf.Position.X - bsize.X * 0.3
		local tz = bcf.Position.Z + bsize.Z / 2 + 0.6
		cup:PivotTo(cup:GetPivot() + Vector3.new(tx - ccf.Position.X, floorY - (ccf.Position.Y - csz.Y / 2), tz - ccf.Position.Z))
	end
	-- 젓던 젓가락을 내려놓는 자리(Chopsticks)는 화로 옆 = 잘린 테이블 왼쪽 끝 (철판 위에 놓이지 않게)
	local chop = ws:FindFirstChild("Chopsticks")
	if chop then
		local cp = chop:GetPivot().Position
		chop:PivotTo(chop:GetPivot() + Vector3.new(newLeft + 0.7 - cp.X, 0, 0))
	end
	ws:SetAttribute("StreetLayout", true)
end

-- 새 작업대 배치 (2026-11-21 사용자 그림, 미리 보기): 위에서 본 ㄷ자 카운터. 플레이어는 앞(+Z)에 서서 만듦
--   뒷줄: 왼쪽 비닐 통·빵끈 통 / 가운데 반죽 붓고 누르는 철판 / 오른쪽 모양 틀·누름판
--   앞줄: 왼쪽 포장대 / 가운데 앞이 트인 홈에 연탄 화로(바닥) / 오른쪽 소다·설탕 그릇 둘
--   나무젓가락 통은 화로 홈 앞 왼쪽 모서리 바닥
-- 값은 테이블 가운데 기준 (x 오른쪽, z 앞 = 플레이어 쪽), 단위 stud
local V3 = {
	W = 16, D = 10.2, -- 카운터 폭·깊이
	notch = { x0 = -2.9, x1 = 2.7, z0 = -0.4 }, -- 화로가 들어가는 홈 (앞으로 트임)
	plate = Vector2.new(0, -2.8),
	-- 2026-11-21 사용자 수정: 누름판·모양 틀 자리 바꿈, 비닐·빵끈은 더 아래(앞)로, 틀 접시는 비닐·빵끈 있던 자리로
	cutter = Vector2.new(4.4, -0.5), -- 2026-11-21 사용자: 모양 틀은 누름판 아래(앞)로
	presser = Vector2.new(4.4, -3.4),
	-- 포장 공간(비닐 통·빵끈 통·매트)은 앞쪽으로 0.7 옮겨 모양 틀 접시와 사이를 띄움 (2026-11-21 사용자)
	bagBox = Vector2.new(-6.9, -0.4),
	tieCup = Vector2.new(-4.7, -0.4),
	tray = Vector2.new(-5.1, -3.5), -- 2026-11-21 사용자: 설탕 뿌린 철판 쪽으로 살짝
	trayYaw = 15, -- 접시는 가로로 놓고 살짝 사선 (2026-11-21 사용자: "살짝 사선으로, 자연스럽게")
	cutterYaw = 40, -- 모양 틀도 사선 (2026-11-21 사용자: 반대 방향 40°). 찍을 때는 Stamp가 속성 RestYaw만큼 되돌려 똑바로 찍음
	mat = Vector2.new(-5.5, 3.1),
	soda = Vector2.new(4.2, 1.7),
	sugarW = Vector2.new(4.3, 3.6),
	sugarB = Vector2.new(6.5, 3.6),
	brazier = Vector2.new(-0.1, 2.3),
	cup = Vector2.new(-1.9, 4.9), -- 나무젓가락 통: 화로 홈 앞 왼쪽 바닥 (2026-11-21 사용자 그림). 통을 높여 젓가락이 더 가려지게
	chopRest = Vector2.new(-2.75, -1.6), -- 쓴 젓가락 내려놓는 자리: 포장 매트에서 떨어진 철판 왼쪽 (매트 위 달고나와 겹쳐 보였음)
	stickBox = Vector2.new(2.65, -2.25), -- 달고나 막대: 네모 통에 눕혀서, 철판 오른쪽·누름판 왼쪽 (2026-11-21 사용자 그림). 꺼낼 막대도 이 통 위에
}
Builder.V3 = V3
local function bboxOf(o)
	if o:IsA("Model") then
		local cf, size = o:GetBoundingBox()
		return cf.Position, size
	end
	return o.Position, o.Size
end
-- 새 배치 마무리 (2026-11-21 사용자): 모양 틀 살짝 사선, 나무젓가락 통은 테이블 위로,
-- 빵끈·달고나 막대는 캔 대신 네모 통에 눕혀서 수납
local function flatBox(floor, rim, items, wallName, w, l, tableY, rng)
	local c = floor.Position
	local cf = CFrame.new(c.X, tableY + 0.03, c.Z)
	floor.Shape = Enum.PartType.Block
	floor.Size = Vector3.new(w, 0.06, l)
	floor.CFrame = cf
	if rim then
		rim:Destroy()
	end
	local H, T = 0.26, 0.05
	for _, e in ipairs({ { 0, -(l - T) / 2, w, T }, { 0, (l - T) / 2, w, T }, { -(w - T) / 2, 0, T, l }, { (w - T) / 2, 0, T, l } }) do
		local wall = floor:Clone()
		wall:ClearAllChildren()
		wall.Name = wallName
		wall.Size = Vector3.new(e[3], H, e[4])
		wall.CFrame = cf * CFrame.new(e[1], H / 2 - 0.03, e[2])
		wall.Parent = floor.Parent
	end
	-- 눕히기: 길이 축(Y)은 통의 긴 쪽(Z)으로, 가장 얇은 축은 위로. 폭 방향으로 나란히, 넘치면 한 겹 더
	local n = #items
	local s1 = n > 0 and items[1].Size or Vector3.one
	local perRow = math.max(1, math.min(n, math.floor((w - 0.16) / (math.max(math.min(s1.X, s1.Z) == s1.X and s1.Z or s1.X, 0.05) + 0.015))))
	for i, p in ipairs(items) do
		local s = p.Size
		local thinX = s.X <= s.Z
		local thin = thinX and s.X or s.Z
		local across = thinX and s.Z or s.X
		local row, layer = (i - 1) % perRow, math.floor((i - 1) / perRow)
		local step = (w - 0.16 - across) / math.max(perRow - 1, 1)
		local x = -(w - 0.16 - across) / 2 + row * step + rng:NextNumber(-0.02, 0.02)
		local y = 0.06 + thin / 2 + layer * thin * 1.1 + 0.002
		local z = rng:NextNumber(-0.06, 0.06)
		local at = cf * CFrame.new(x, y, z) * CFrame.Angles(0, rng:NextNumber(-0.06, 0.06), 0)
		if p.Material == Enum.Material.Wood then
			-- 나무는 결이 부품 X축을 따라감 → 길이 축을 X로 (2026-11-22 "막대 결이 옆으로")
			p.Size = Vector3.new(s.Y, thin, across)
			p.CFrame = CFrame.fromMatrix(at.Position, at.LookVector * -1, Vector3.yAxis)
		elseif thinX then
			p.CFrame = CFrame.fromMatrix(at.Position, Vector3.yAxis, at.LookVector * -1)
		else
			p.CFrame = CFrame.fromMatrix(at.Position, at.RightVector, at.LookVector * -1)
		end
	end
end

local function tidyCounter(ws, decor, pack, tableY)
	-- 모양 틀: 제자리에서 살짝 돌림. 찍을 때 똑바로 되돌리게 각도를 남김
	local cutter = ws:FindFirstChild("Cutter")
	if cutter then
		local pv = cutter:GetPivot()
		local wsRot = ws:GetPivot() - ws:GetPivot().Position
		cutter:SetAttribute("StraightRot", wsRot:Inverse() * (pv - pv.Position)) -- 똑바로 놓인 자세 (작업대 기준)
		cutter:PivotTo(CFrame.new(pv.Position) * CFrame.Angles(0, math.rad(V3.cutterYaw), 0) * (pv - pv.Position))
		cutter:SetAttribute("RestYaw", V3.cutterYaw)
	end
	-- 나무젓가락 통: 통만 높여서 꽂힌 젓가락이 그만큼 더 가려지게 (젓가락은 그대로)
	local cup = ws:FindFirstChild("ChopstickCup")
	if cup then
		local RAISE = 0.9 -- 통 아래쪽은 땅에 묻혀 있어서 넉넉히
		local body = cup:FindFirstChild("Cup")
		if body then
			body.Size += Vector3.new(RAISE, 0, 0) -- 원기둥을 눕혀 세운 것이라 높이 = X
			body.Position += Vector3.new(0, RAISE / 2, 0)
		end
		local rim = cup:FindFirstChild("Rim")
		if rim then
			rim.Position += Vector3.new(0, RAISE, 0)
			local label = cup:FindFirstChild("Label")
			if label then
				label.Position = Vector3.new(label.Position.X, rim.Position.Y - 0.45, label.Position.Z) -- 빨간 띠는 보이는 쪽 가운데
			end
		end
	end
	local rng = Random.new(5)
	-- 빵끈 통 → 네모 통 (Pack은 TieCup 자리를, Supplies는 CupTie를 씀: 이름 그대로)
	local tieCup = pack and pack:FindFirstChild("TieCup")
	if tieCup then
		local ties = {}
		for _, c in ipairs(pack:GetChildren()) do
			if c.Name == "CupTie" then
				table.insert(ties, c)
			end
		end
		flatBox(tieCup, pack:FindFirstChild("TieCupRim"), ties, "TieBoxWall", 1.25, 1.05, tableY, rng)
	end
	-- 달고나 막대 캔 → 네모 통
	local stickCup = decor and decor:FindFirstChild("StickCup")
	if stickCup then
		local sticks = {}
		for _, c in ipairs(decor:GetChildren()) do
			if c.Name == "CupPopsicle" then
				table.insert(sticks, c)
			end
		end
		flatBox(stickCup, decor:FindFirstChild("StickCupRim"), sticks, "StickBoxWall", 0.85, 1.75, tableY, rng)
		-- 클라이언트 Stick이 꺼낼 막대를 이 통 맨 위에 올려 둠 (쌓인 막대 윗면 높이)
		local topY = tableY + 0.06
		for _, c in ipairs(sticks) do
			topY = math.max(topY, c.Position.Y + 0.02)
		end
		stickCup:SetAttribute("StackUp", topY - stickCup.Position.Y) -- 통 바닥 판 기준 높이 (작업대를 옮겨도 맞게)
	end
end

-- Studio에 저장해 둔 새 배치 작업대(사용자가 편집 모드에서 물건 자리를 직접 옮김, 2026-11-21)를 쓸 때:
-- 모양 틀을 돌려 놓았으면 그만큼을 RestYaw로 다시 계산 (찍을 때 Stamp가 똑바로 되돌림)
function Builder.syncCounter(ws)
	ws:SetAttribute("CounterLayout", true)
	local cutter = ws:FindFirstChild("Cutter")
	local straight = cutter and cutter:GetAttribute("StraightRot")
	if typeof(straight) == "CFrame" then
		local wsRot = ws:GetPivot() - ws:GetPivot().Position
		local pv = cutter:GetPivot()
		-- 지금 자세 = (세로축 θ 회전) × 똑바른 자세 → θ = 지금 × 똑바른 자세⁻¹ 의 세로축 각도
		local q = (pv - pv.Position) * (wsRot * straight):Inverse()
		local _, yaw = q:ToEulerAnglesYXZ()
		cutter:SetAttribute("RestYaw", math.deg(yaw))
	end
end

function Builder.counterLayout(ws)
	local top = ws:FindFirstChild("TableTop")
	if not top then
		return
	end
	local center = Vector3.new(top.Position.X, top.Position.Y, top.Position.Z)
	local thick = top.Size.Y
	local function at(v)
		return Vector3.new(center.X + v.X, 0, center.Z + v.Y)
	end
	-- 옮길 무리: 기준 물건 → 같이 움직일 것들 (옮기기 전에 거리를 다 재 두고 한 번에 옮김)
	local moves = {}
	local function plan(anchor, target, extras)
		if not anchor then
			return nil
		end
		local p = bboxOf(anchor)
		local t = at(target)
		local d = Vector3.new(t.X - p.X, 0, t.Z - p.Z)
		table.insert(moves, { list = { anchor, table.unpack(extras or {}) }, d = d })
		return d
	end
	local pack = ws:FindFirstChild("PackArea")
	local function packGroup(names)
		local list = {}
		for _, c in ipairs(pack and pack:GetChildren() or {}) do
			if table.find(names, c.Name) then
				table.insert(list, c)
			end
		end
		return list
	end
	local plateD = plan(ws:FindFirstChild("IronPlate"), V3.plate, { ws:FindFirstChild("SugarRing"), ws:FindFirstChild("SugarRingInner") })
	local cutterD = plan(ws:FindFirstChild("Cutter"), V3.cutter)
	plan(ws:FindFirstChild("Presser"), V3.presser)
	plan(ws:FindFirstChild("SugarBowlWhite"), V3.sugarW, { ws:FindFirstChild("WoodSpoon") })
	plan(ws:FindFirstChild("SugarBowlBrown"), V3.sugarB)
	plan(ws:FindFirstChild("SodaTub"), V3.soda, { ws:FindFirstChild("SodaSpoon") })
	local brazierD = plan(ws:FindFirstChild("Brazier"), V3.brazier, { ws:FindFirstChild("Ladle") })
	plan(ws:FindFirstChild("ChopstickCup"), V3.cup)
	plan(ws:FindFirstChild("Chopsticks"), V3.chopRest)
	if pack then
		local mat = pack:FindFirstChild("Mat")
		plan(mat, V3.mat)
		local box = packGroup({ "BagBox", "BagBoxWall", "BagSheet", "BagTop" })
		plan(pack:FindFirstChild("BagBox"), V3.bagBox, box)
		local tie = packGroup({ "TieCup", "TieCupRim", "CupTie" })
		plan(pack:FindFirstChild("TieCup"), V3.tieCup, tie)
	end
	-- 1단계 꾸미기: 진열용 계단(Show*)은 뺌, 은박지는 화로와, 틀 쟁반은 틀과, 나머지는 철판과 같이
	local decor = ws:FindFirstChild("Stage1Decor")
	if decor then
		-- 모양 틀 담긴 접시(Tray·TrayRim·TrayCutter)는 V3.tray 자리로 통째로
		local trayList = {}
		for _, c in ipairs(decor:GetChildren()) do
			if c.Name:sub(1, 4) == "Tray" then
				table.insert(trayList, c)
			end
		end
		plan(decor:FindFirstChild("Tray"), V3.tray, trayList)
		local stickList = {}
		for _, c in ipairs(decor:GetChildren()) do
			if c.Name:sub(1, 8) == "StickCup" or c.Name == "CupPopsicle" then
				table.insert(stickList, c)
			end
		end
		plan(decor:FindFirstChild("StickCup"), V3.stickBox, stickList)
		for _, c in ipairs(decor:GetChildren()) do
			if c.Name:sub(1, 4) == "Show" then
				-- 진열 계단은 뺌
				c:Destroy()
			elseif c.Name:sub(1, 8) == "StickCup" or c.Name == "CupPopsicle" then
				-- 막대 통은 위에서 V3.stickBox 자리로 통째로 옮김
			elseif c.Name == "Foil" and brazierD then
				table.insert(moves, { list = { c }, d = brazierD })
			elseif c.Name:sub(1, 4) == "Tray" then
				-- 위에서 접시와 같이 옮김
			elseif plateD then
				table.insert(moves, { list = { c }, d = plateD })
			end
		end
	end
	local seen = {}
	for _, mv in ipairs(moves) do
		for _, o in ipairs(mv.list) do
			if o and not seen[o] then
				seen[o] = true
				o:PivotTo(o:GetPivot() + mv.d)
			end
		end
	end
	-- 모양 틀 접시는 90° 돌려 놓음 (길쭉한 쪽이 좌우로 → 앞의 비닐·빵끈 통과 안 겹침, 2026-11-21 사용자) + 살짝 사선
	local trayPart = decor and decor:FindFirstChild("Tray")
	if trayPart then
		local c = trayPart.Position
		local turn = CFrame.new(c) * CFrame.Angles(0, math.rad(90 + V3.trayYaw), 0) * CFrame.new(-c)
		for _, o in ipairs(decor:GetChildren()) do
			if o.Name:sub(1, 4) == "Tray" then
				o:PivotTo(turn * o:GetPivot())
			end
		end
	end
	tidyCounter(ws, decor, pack, center.Y + thick / 2)
	-- 카운터: 뒷줄 판 + 앞 왼쪽·오른쪽 판 (가운데 앞은 화로 홈). 식탁보(Stains)·예전 다리는 다시 만듦
	local stains = ws:FindFirstChild("Stains")
	if stains then
		stains:Destroy()
	end
	local legTpl
	for _, c in ipairs(ws:GetChildren()) do
		if c.Name == "TableLeg" and c:IsA("BasePart") then
			legTpl = legTpl or c:Clone()
			c:Destroy()
		end
	end
	local n = V3.notch
	local W, D = V3.W, V3.D
	local function slab(name, x0, x1, z0, z1)
		local p
		if name == "TableTop" then
			p = top
		else
			p = top:Clone()
			p:ClearAllChildren()
			p.Name = name
			p.Parent = ws
		end
		p.Size = Vector3.new(x1 - x0, thick, z1 - z0)
		p.CFrame = CFrame.new(center.X + (x0 + x1) / 2, center.Y, center.Z + (z0 + z1) / 2)
		return p
	end
	-- 안내(E)는 뒷줄 판 앞 가장자리에 붙어 있으므로 자리를 다시 맞춤
	local att = top:FindFirstChild("PromptAtt")
	slab("TableTop", -W / 2, W / 2, -D / 2, n.z0)
	slab("TableTopLeft", -W / 2, n.x0, n.z0, D / 2)
	slab("TableTopRight", n.x1, W / 2, n.z0, D / 2)
	if att then
		att.Position = Vector3.new(0, thick / 2, top.Size.Z / 2)
	end
	if legTpl then
		local inset = 0.3
		for _, pt in ipairs({ { -W / 2 + inset, -D / 2 + inset }, { W / 2 - inset, -D / 2 + inset }, { -W / 2 + inset, D / 2 - inset }, { W / 2 - inset, D / 2 - inset }, { n.x0 - inset, D / 2 - inset }, { n.x1 + inset, D / 2 - inset } }) do
			local leg = legTpl:Clone()
			leg.CFrame = CFrame.new(center.X + pt[1], legTpl.Position.Y, center.Z + pt[2])
			leg.Parent = ws
		end
	end
	ws:SetAttribute("CounterLayout", true)
end

-- ── 도구에 따른 노점 작업대 모습 (D77, GDD 25-1·25-6, 묶음 1214) ──
-- 도구가 없는 새 계정 = "낡은" 작업대: 낡은 화로(Assets.WornBrazierMesh, 없으면 지금 화로)·어두운 국자·그을린 철판·바랜 탁상,
-- 노점 옆 쓰레기 더미(Assets.JunkPile, 없으면 건너뜀). 누름판을 사면 원래 모습으로 (GDD 25-6에 정해진 게 없어 PM 기본안).
-- 누름판(Presser)은 누름판을 산 뒤, 모양틀(Cutter·틀 쟁반 Stage1Decor.Tray*)은 모양틀 묶음을 산 뒤에만 보임.
-- 서버에서 바꾸므로 모두에게 보임. 원래 값은 부품 속성 Orig*에 두고 되돌림. 같은 상태로 다시 불러도 아무것도 안 함
local WORN_PLATE = Color3.fromRGB(70, 66, 62) -- 그을린 철
local WORN_WOOD = Color3.fromRGB(150, 140, 128) -- 바랜 나무 쪽으로
local WORN_WOOD_MIX = 0.45
local WORN_LADLE = Color3.fromRGB(150, 96, 64) -- 국자 CopperShine (214, 132, 72) → 어둡게 (3D 세션 노트)
local WOOD_PARTS = { TableTop = true, TableTopLeft = true, TableTopRight = true, TableTopMid = true, TableLeg = true, HandTable = true, HandTableB = true }

local function setColor(p, worn, wornColor)
	if p:GetAttribute("OrigColor") == nil then
		p:SetAttribute("OrigColor", p.Color)
	end
	local orig = p:GetAttribute("OrigColor")
	p.Color = worn and wornColor(orig) or orig
end

local function setShown(root, shown)
	if not root then
		return
	end
	local list = root:IsA("BasePart") and { root } or root:GetDescendants()
	for _, p in ipairs(list) do
		if p:IsA("BasePart") then
			if p:GetAttribute("OrigT") == nil then
				p:SetAttribute("OrigT", p.Transparency)
			end
			p.Transparency = shown and p:GetAttribute("OrigT") or 1
		elseif p:IsA("Decal") or p:IsA("Texture") then
			if p:GetAttribute("OrigT") == nil then
				p:SetAttribute("OrigT", p.Transparency)
			end
			p.Transparency = shown and p:GetAttribute("OrigT") or 1
		end
	end
end

local function wornBrazier(ws, worn)
	if ws:GetAttribute("Burner") then
		return -- 가스 버너를 쓰는 동안 화로 몸통은 숨김 (Builder.setBurner)
	end
	local b = ws:FindFirstChild("Brazier")
	local body = b and b:FindFirstChild("Body")
	if not (body and body:IsA("BasePart")) then
		return
	end
	local old = b:FindFirstChild("WornBody")
	local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
	local tpl = assets and assets:FindFirstChild("WornBrazierMesh")
	if worn and tpl and tpl:IsA("BasePart") then
		if not old then
			local base = assets:FindFirstChild("BrazierMesh")
			local k = (base and base:IsA("BasePart") and base.Size.Y > 0) and (body.Size.Y / base.Size.Y) or (body.Size.Y / math.max(tpl.Size.Y, 0.01))
			old = tpl:Clone()
			old.Name = "WornBody"
			old.Anchored = true
			old.CanCollide = false
			old.Size = tpl.Size * k
			old.CFrame = body.CFrame
			old.Parent = b
		end
		setShown(body, false)
	else
		if old then
			old:Destroy()
		end
		setShown(body, true)
	end
end

local function wornLadle(ws, worn)
	local ladle = ws:FindFirstChild("Ladle")
	local mesh = ladle and ladle:FindFirstChild("Mesh")
	if not mesh then
		return
	end
	local sa = mesh:FindFirstChildWhichIsA("SurfaceAppearance")
	if sa then
		if sa:GetAttribute("OrigColor") == nil then
			local ok, c = pcall(function()
				return sa.Color
			end)
			if ok then
				sa:SetAttribute("OrigColor", c)
			end
		end
		local orig = sa:GetAttribute("OrigColor")
		if orig then
			pcall(function()
				sa.Color = worn and WORN_LADLE or orig
			end)
		end
	end
	if mesh:IsA("BasePart") then
		setColor(mesh, worn, function(c)
			return c:Lerp(WORN_LADLE, 0.6)
		end)
	end
end

local function junkPile(ws, worn)
	local old = ws:FindFirstChild("JunkPile")
	if not worn then
		if old then
			old:Destroy()
		end
		return
	end
	if old then
		return
	end
	local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
	local tpl = assets and assets:FindFirstChild("JunkPile")
	local plot = ws.Parent
	if not (tpl and plot and plot:IsA("Model")) then
		return
	end
	-- 노점 작업대 끝(부지 로컬 +X, 진열 테이블 반대쪽) 바로 옆 바닥. 작업대 자식이라 내 화면 1/2 크기(ViewScale)도 같이 따라감
	local pcf = plot:GetPivot()
	local cf, size = ws:GetBoundingBox()
	local lc = pcf:PointToObjectSpace(cf.Position)
	local half = (pcf - pcf.Position):VectorToObjectSpace(cf:VectorToWorldSpace(size / 2))
	half = Vector3.new(math.abs(half.X), math.abs(half.Y), math.abs(half.Z))
	local m = tpl:Clone()
	m.Name = "JunkPile"
	local jcf, jsize = m:IsA("Model") and m:GetBoundingBox() or m.CFrame, m:IsA("Model") and select(2, m:GetBoundingBox()) or m.Size
	local pos = pcf * Vector3.new(lc.X + half.X + jsize.X / 2 + 0.6, lc.Y - half.Y + jsize.Y / 2, lc.Z)
	local target = CFrame.new(pos) * (pcf - pcf.Position)
	for _, d in ipairs(m:IsA("Model") and m:GetDescendants() or { m }) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
		end
	end
	if m:IsA("Model") then
		m:PivotTo(target * jcf:ToObjectSpace(m:GetPivot()))
	else
		m.CFrame = target
	end
	m.Parent = ws
end

function Builder.applyTools(ws, hasPresser, hasCutters)
	local key = (hasPresser and "P" or "p") .. (hasCutters and "C" or "c")
	if ws:GetAttribute("ToolsLook") == key then
		return
	end
	ws:SetAttribute("ToolsLook", key)
	local worn = not hasPresser
	ws:SetAttribute("Worn", worn)
	wornBrazier(ws, worn)
	wornLadle(ws, worn)
	local plate = ws:FindFirstChild("IronPlate")
	if plate and plate:IsA("BasePart") then
		setColor(plate, worn, function()
			return WORN_PLATE
		end)
	end
	for _, c in ipairs(ws:GetChildren()) do
		if c:IsA("BasePart") and WOOD_PARTS[c.Name] then
			setColor(c, worn, function(o)
				return o:Lerp(WORN_WOOD, WORN_WOOD_MIX)
			end)
		end
	end
	junkPile(ws, worn)
	setShown(ws:FindFirstChild("Presser"), hasPresser)
	setShown(ws:FindFirstChild("Cutter"), hasCutters)
	local decor = ws:FindFirstChild("Stage1Decor")
	if decor then
		for _, c in ipairs(decor:GetChildren()) do
			if c.Name == "Tray" or c.Name == "TrayCutter" or c.Name == "TrayRim" then
				setShown(c, hasCutters)
			end
		end
	end
end

return Builder
