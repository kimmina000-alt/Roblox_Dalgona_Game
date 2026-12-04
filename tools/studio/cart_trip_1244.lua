-- 묶음 1244 리어카 출장 3D (GDD 26-2·26-3, D80). Studio 명령줄(또는 MCP execute_luau)에서 한 번 돌리면 Part로 만든다.
--   서버 약속 (노트 cart-trip-1244-api.md 5장, 서버 브랜치 claude/cart-server-1244):
--   ServerStorage.Assets.Carts.Cart1 (펼친 리어카, 출장지·가게 옆 공용) + Carts.Cart1Stand (접은 모습, 예비)
--   ServerStorage.Assets.TripPlaces.School (학교 앞)
--   ServerStorage.Assets.TripCustomers.<이름> (아이 손님 = Assets.Customers 0.8배)
-- 이미 있으면 ServerStorage.Backup_1244_Cart로 옮겨 두고 새로 만든다. 장소 저장은 하지 않는다.
--
-- 공통: 기준점(WorldPivot) = 바닥 가운데, 앞 = -Z (손님 쪽), 모든 부품 Anchored.
-- Carts.Cart1 (리어카 1단계 펼친 노점, 그림체 = 파스텔 골목·가게 성장 단계와 같은 나무·민트·분홍·크림)
--   - 투명 부품 ItemSpot1~20 = 실은 달고나 자리 (1~10 앞 진열 선반 앞줄, 11~20 선반 계단 뒷줄, 바닥 가운데·앞 -Z)
--   - 속성 ToolBoard·ToolBoardSize = 윗판 (휴대 화로·손 작업대 자리, 가게 성장 단계 판과 같은 규칙)
-- 가게 옆 자리: Workspace.PlotLayout 부품 CartStandSpot (이 스크립트 밖, 편집 화면에서 넣음)
--   - 부품 DisplayShelf (속성 DisplayCase, DisplayHeight) = 앞으로 펼친 진열 선반
--   - 손님은 앞(-Z), 장사하는 사람은 뒤(+Z). 손잡이는 +X 끝, 바퀴는 가운데 앞뒤.
-- TripPlaces.School (학교 앞, 플레이어마다 복제해 마을에서 먼 곳에 놓는 Model 하나, 130×120). 투명 표시 부품:
--   - PlayerSpawn (도착, 리어카·작업대 뒤) · CartSpot (리어카 바닥 가운데, 앞 = 손님 쪽)
--   - StationSpot (= 리어카 윗판 윗면 가운데, 속성 BoardSize 12×5: 휴대 화로·손 작업대를 판에 맞춰 놓음)
--     StationSpotGround (예비: 작업대를 땅에 그대로, 리어카 왼쪽 옆)
--   - CustomerSpawn1 (교문 안) · 2 (인도 왼쪽 끝) · 3 (인도 오른쪽 끝) · QueueSpot1 (리어카 앞) ~ 8 · ExitSpot (인도 오른쪽 끝)
--   - 부품 Bell = 하교 종 소리 자리 (학교 시계 옆), 둘레 투명 벽 Bound
--   - 문방구 = 골목 Workspace.AlleyStationery 겉모습 복제 (스크립트·프롬프트 뺌)

local SS = game:GetService("ServerStorage")
local Assets = SS:WaitForChild("Assets")

local rgb = Color3.fromRGB
local C = {
	wood = rgb(214, 160, 110),
	woodLight = rgb(232, 196, 150),
	woodDark = rgb(132, 88, 56),
	mint = rgb(140, 214, 196),
	pink = rgb(255, 160, 172),
	pinkDeep = rgb(240, 110, 130),
	cream = rgb(252, 244, 228),
	tyre = rgb(72, 72, 82),
	metal = rgb(170, 172, 180),
	bulb = rgb(255, 226, 150),
}

local function part(parent, name, size, cf, color, opt)
	opt = opt or {}
	local p = Instance.new(opt.class or "Part")
	p.Name = name
	if opt.shape then
		p.Shape = opt.shape
	end
	p.Size = size
	p.CFrame = cf
	p.Color = color or C.cream
	p.Material = opt.mat or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = opt.collide ~= false
	p.CastShadow = opt.shadow ~= false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if opt.transparency then
		p.Transparency = opt.transparency
	end
	p.Parent = parent
	return p
end

-- 안 보이는 표시 부품 (자리)
local function marker(parent, name, size, cf)
	local p = part(parent, name, size, cf, rgb(255, 120, 200), { collide = false, transparency = 1, shadow = false })
	p.CanQuery = false
	p.CanTouch = false
	return p
end

local function label(p, face, text, color, bg)
	local g = Instance.new("SurfaceGui")
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 50
	g.LightInfluence = 1
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = bg and 0 or 1
	t.BackgroundColor3 = bg or C.cream
	t.BorderSizePixel = 0
	t.Text = text
	t.TextScaled = true
	t.Font = Enum.Font.GothamBlack
	t.TextColor3 = color
	t.Parent = g
	g.Parent = p
	return g
end

local function cyl(parent, name, len, dia, cf, color, opt)
	opt = opt or {}
	opt.shape = Enum.PartType.Cylinder
	return part(parent, name, Vector3.new(len, dia, dia), cf, color, opt)
end

local AZ = CFrame.Angles(0, math.pi / 2, 0) -- 원기둥 축 X → Z

---------------------------------------------------------------- 리어카
local function buildCart(open)
	local m = Instance.new("Model")
	m.Name = open and "Open" or "Stand"
	local body = Instance.new("Model")
	body.Name = "Body"
	body.Parent = m

	-- 바퀴 2개 (가운데 앞뒤, 축 = Z)
	for _, z in ipairs({ -2.78, 2.78 }) do
		local w = Instance.new("Model")
		w.Name = z < 0 and "WheelFront" or "WheelBack"
		w.Parent = m
		cyl(w, "Tyre", 0.45, 2.6, CFrame.new(0, 1.3, z) * AZ, C.tyre)
		cyl(w, "Rim", 0.5, 1.9, CFrame.new(0, 1.3, z) * AZ, C.pink, { collide = false })
		cyl(w, "Hub", 0.62, 0.7, CFrame.new(0, 1.3, z) * AZ, C.cream, { collide = false })
	end
	cyl(m, "Axle", 5.4, 0.25, CFrame.new(0, 1.3, 0) * AZ, C.metal, { collide = false })

	-- 몸통 (나무 상자 + 민트 띠 + 앞 분홍 판 글씨)
	part(body, "Box", Vector3.new(12, 1.9, 5), CFrame.new(0, 2.25, 0), C.wood, { mat = Enum.Material.WoodPlanks })
	part(body, "TrimTop", Vector3.new(12.2, 0.18, 5.2), CFrame.new(0, 3.11, 0), C.mint, { collide = false })
	part(body, "TrimBottom", Vector3.new(12.2, 0.18, 5.2), CFrame.new(0, 1.39, 0), C.mint, { collide = false })
	part(body, "Chassis", Vector3.new(12.4, 0.3, 4.2), CFrame.new(0, 1.15, 0), C.woodDark, { collide = false })
	local panel = part(body, "FrontPanel", Vector3.new(4, 1.1, 0.1), CFrame.new(3.4, 2.15, -2.55), C.pink, { collide = false }) -- 가운데는 앞바퀴
	cyl(body, "FrontDot", 0.1, 0.9, CFrame.new(-3.4, 2.15, -2.55) * AZ, C.mint, { collide = false })
	label(panel, Enum.NormalId.Front, "달고나", C.cream)
	part(body, "TopBoard", Vector3.new(12, 0.2, 5), CFrame.new(0, 3.3, 0), C.woodLight, { mat = Enum.Material.Wood })

	-- 다리 4개 (바퀴와 함께 바닥에 닿음)
	for _, x in ipairs({ -5.6, 5.6 }) do
		for _, z in ipairs({ -2.1, 2.1 }) do
			part(body, "Leg", Vector3.new(0.3, 1.3, 0.3), CFrame.new(x, 0.65, z), C.metal, { collide = false })
		end
	end

	-- 손잡이 (+X 끝)
	for _, z in ipairs({ -1.8, 1.8 }) do
		cyl(m, "HandlePole", 4.2, 0.25, CFrame.new(8.1, 2.7, z), C.woodDark, { collide = false })
	end
	cyl(m, "HandleGrip", 3.9, 0.34, CFrame.new(10.1, 2.7, 0) * AZ, C.pink, { collide = false })

	if not open then
		-- 접은 모습: 뚜껑 덮고, 천막은 말아서 뒤에, 기둥은 뚜껑 위에 눕힘
		part(m, "Lid", Vector3.new(12.1, 0.25, 5.1), CFrame.new(0, 3.52, 0), C.pink, { mat = Enum.Material.Wood })
		cyl(m, "AwningRoll", 11.4, 0.8, CFrame.new(0, 4.05, 1.6), C.cream, { collide = false })
		for _, x in ipairs({ -4, 0, 4 }) do
			cyl(m, "AwningBand", 0.5, 0.86, CFrame.new(x, 4.05, 1.6), C.pinkDeep, { collide = false })
		end
		for i, z in ipairs({ -1.4, -0.8 }) do
			cyl(m, "PoleFolded" .. i, 11, 0.2, CFrame.new(0, 3.75, z), C.mint, { collide = false })
		end
		m:SetAttribute("Note", "리어카 1단계 접은 모습 (1244): 가게 옆에 세워 둠. 기준점 바닥 가운데, 앞 -Z, 손잡이 +X")
	else
		-- 펼친 모습: 기둥 4개 + 줄무늬 천막 + 앞 물결 띠 + 지붕 위 간판 + 앞으로 펼친 진열 선반
		for _, x in ipairs({ -5.8, 5.8 }) do
			for _, z in ipairs({ -2.3, 2.3 }) do
				part(m, "Pole", Vector3.new(0.25, 5.4, 0.25), CFrame.new(x, 6.1, z), C.mint, { collide = false })
			end
		end
		local canopy = Instance.new("Model")
		canopy.Name = "Canopy"
		canopy.Parent = m
		local slope = CFrame.Angles(-math.atan(0.7 / 6.4), 0, 0) -- 뒤(+Z)가 높게
		local n = 8
		local w = 13.2 / n
		for i = 1, n do
			local x = -6.6 + w * (i - 0.5)
			part(canopy, "Stripe", Vector3.new(w, 0.15, 6.5), CFrame.new(x, 8.65, -0.4) * slope, i % 2 == 1 and C.pink or C.cream, { collide = false })
		end
		part(canopy, "Valance", Vector3.new(13.2, 0.5, 0.12), CFrame.new(0, 8.05, -3.66), C.pinkDeep, { collide = false })
		for i = 1, n do
			local x = -6.6 + w * (i - 0.5)
			cyl(canopy, "Scallop", 0.1, 1.0, CFrame.new(x, 7.82, -3.6) * AZ, i % 2 == 1 and C.cream or C.pink, { collide = false })
		end
		for i = 1, 5 do
			local b = part(canopy, "Bulb", Vector3.new(0.35, 0.35, 0.35), CFrame.new(-5 + (i - 1) * 2.5, 7.25, -3.3), C.bulb, { collide = false, shape = Enum.PartType.Ball, mat = Enum.Material.Neon })
			b.CastShadow = false
		end
		local sign = part(m, "Sign", Vector3.new(5.2, 1.4, 0.25), CFrame.new(0, 9.55, -3.2), C.cream, { collide = false })
		label(sign, Enum.NormalId.Front, "달고나", C.pinkDeep)
		part(m, "SignBorder", Vector3.new(5.6, 1.8, 0.2), CFrame.new(0, 9.55, -3.1), C.pink, { collide = false })

		-- 앞으로 펼친 진열 선반 (DisplayCase: GrowthCaseService와 같은 규칙, 선반 윗면에 한 줄로 세움)
		local shelf = part(m, "DisplayShelf", Vector3.new(12, 0.2, 1.6), CFrame.new(0, 2.95, -3.3), C.woodLight, { mat = Enum.Material.Wood })
		shelf:SetAttribute("DisplayCase", true)
		shelf:SetAttribute("DisplayHeight", 2.2)
		part(m, "ShelfLip", Vector3.new(12, 0.3, 0.12), CFrame.new(0, 3.1, -4.08), C.mint, { collide = false })
		for _, x in ipairs({ -5.6, -2.8, 2.8, 5.6 }) do -- 가운데는 앞바퀴 자리
			part(m, "ShelfBrace", Vector3.new(0.18, 1.0, 0.18), CFrame.new(x, 2.55, -2.95) * CFrame.Angles(math.rad(40), 0, 0), C.woodDark, { collide = false })
		end
		-- 실은 달고나 자리 (서버 약속 ItemSpot1~20): 1~10 앞 선반 앞줄, 11~20 선반 위 계단 뒷줄 (윗판은 손 작업대 자리)
		part(m, "ShelfStep", Vector3.new(12, 0.5, 0.7), CFrame.new(0, 3.3, -2.85), C.woodLight, { mat = Enum.Material.Wood, collide = false })
		for i = 1, 20 do
			local k = (i - 1) % 10
			local cf = i <= 10 and CFrame.new(-5.4 + k * 1.2, 3.05, -3.7) or CFrame.new(-5.4 + k * 1.2, 3.55, -2.85)
			marker(m, "ItemSpot" .. i, Vector3.new(1, 0.1, 1), cf):SetAttribute("Index", i)
		end
		m:SetAttribute("ToolBoard", CFrame.new(0, 3.4, 0))
		m:SetAttribute("ToolBoardSize", Vector3.new(12, 0, 5))
		m:SetAttribute("Note", "리어카 1단계 (1244, 서버 약속 cart-trip-1244-api 5장): 출장지·가게 옆 공용. 기준점 바닥 가운데, 앞 -Z = 손님. ItemSpot1~10 = 앞 진열 선반 앞줄(y 3.05), 11~20 = 선반 계단 뒷줄(y 3.55). ToolBoard·ToolBoardSize = 윗판(12×5, 높이 3.4) = 휴대 화로·손 작업대 자리 (가게 성장 단계 판과 같은 규칙). 장사하는 사람은 뒤 +Z, 손잡이 +X")
	end
	m.WorldPivot = CFrame.new()
	local _, size = m:GetBoundingBox()
	m:SetAttribute("FootSize", size)
	m:SetAttribute("Tier", 1)
	return m
end

---------------------------------------------------------------- 학교 앞
local function tree(parent, pos, crown)
	local t = Instance.new("Model")
	t.Name = "Tree"
	t.Parent = parent
	part(t, "Trunk", Vector3.new(0.9, 4.5, 0.9), CFrame.new(pos + Vector3.new(0, 2.25, 0)), C.woodDark, { mat = Enum.Material.Wood })
	part(t, "Crown", Vector3.new(5.5, 5.5, 5.5), CFrame.new(pos + Vector3.new(0, 6.3, 0)), crown, { shape = Enum.PartType.Ball, collide = false })
	part(t, "Crown2", Vector3.new(3.8, 3.8, 3.8), CFrame.new(pos + Vector3.new(1.6, 5.3, -0.8)), crown, { shape = Enum.PartType.Ball, collide = false })
	return t
end

local function lamp(parent, pos)
	local l = Instance.new("Model")
	l.Name = "StreetLamp"
	l.Parent = parent
	part(l, "Pole", Vector3.new(0.4, 9, 0.4), CFrame.new(pos + Vector3.new(0, 4.5, 0)), C.mint, { collide = false })
	local h = part(l, "Head", Vector3.new(1.2, 1.2, 1.2), CFrame.new(pos + Vector3.new(0, 9.4, 0)), C.bulb, { shape = Enum.PartType.Ball, mat = Enum.Material.Neon, collide = false })
	h.CastShadow = false
	return l
end

local function strip(m)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("LuaSourceContainer") or d:IsA("ProximityPrompt") or d:IsA("ClickDetector") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	for _, d in ipairs(m:GetDescendants()) do
		for k in pairs(d:GetAttributes()) do
			if k == "LayoutKey" then
				d:SetAttribute(k, nil)
			end
		end
	end
end

local function buildSchool()
	local m = Instance.new("Model")
	m.Name = "School"
	local ground = Instance.new("Model")
	ground.Name = "Ground"
	ground.Parent = m

	-- 땅 (z -60 ~ 60): 맞은편 집 · 차도 · 인도 · 학교 담 · 운동장 · 학교 건물
	part(ground, "Grass", Vector3.new(130, 1, 120), CFrame.new(0, -0.5, 0), rgb(168, 214, 140), { mat = Enum.Material.Grass })
	part(ground, "Road", Vector3.new(130, 0.1, 18), CFrame.new(0, 0.05, -36), rgb(120, 124, 136))
	part(ground, "SchoolZone", Vector3.new(50, 0.1, 18), CFrame.new(0, 0.06, -36), rgb(214, 104, 100))
	-- 글씨판: 윗면 캔버스 가로 = 부품 Z → Z를 길게 두고 -90° 돌려 차도 따라 인도에서 바로 읽힘
	local zoneText = part(ground, "SchoolZoneText", Vector3.new(4, 0.05, 14), CFrame.new(-17, 0.12, -40) * CFrame.Angles(0, -math.pi / 2, 0), rgb(214, 104, 100), { collide = false, transparency = 1 })
	label(zoneText, Enum.NormalId.Top, "어린이 보호구역", C.cream)
	for i = -6, 6 do
		if math.abs(i) > 4 then
			part(ground, "LaneDash", Vector3.new(3, 0.1, 0.3), CFrame.new(i * 9, 0.12, -36), rgb(255, 214, 90), { collide = false })
		end
	end
	for i = 0, 6 do
		part(ground, "Crosswalk", Vector3.new(1.2, 0.1, 16), CFrame.new(-7.2 + i * 2.4, 0.14, -36), C.cream, { collide = false })
	end
	part(ground, "Curb", Vector3.new(130, 0.4, 0.6), CFrame.new(0, 0.2, -26.8), rgb(214, 210, 204))
	part(ground, "CurbFar", Vector3.new(130, 0.4, 0.6), CFrame.new(0, 0.2, -45.2), rgb(214, 210, 204))
	part(ground, "Sidewalk", Vector3.new(130, 0.3, 20), CFrame.new(0, 0.15, -16.5), rgb(238, 218, 200), { mat = Enum.Material.Concrete })
	part(ground, "SidewalkFar", Vector3.new(130, 0.3, 6), CFrame.new(0, 0.15, -48.5), rgb(238, 218, 200), { mat = Enum.Material.Concrete })
	part(ground, "Yard", Vector3.new(96, 0.1, 40), CFrame.new(-14, 0.05, 18), rgb(232, 208, 160), { mat = Enum.Material.Sand })
	part(ground, "YardPath", Vector3.new(8, 0.12, 40), CFrame.new(0, 0.08, 18), rgb(238, 218, 200), { mat = Enum.Material.Concrete })

	-- 맞은편 파스텔 집 3채 + 울타리
	local far = Instance.new("Model")
	far.Name = "FarHouses"
	far.Parent = m
	for i, info in ipairs({ { -40, rgb(255, 214, 214) }, { 0, rgb(214, 236, 200) }, { 40, rgb(206, 220, 246) } }) do
		local x = info[1]
		part(far, "House" .. i, Vector3.new(20, 12, 8), CFrame.new(x, 6, -56), info[2])
		part(far, "Roof" .. i, Vector3.new(21, 1, 9), CFrame.new(x, 12.5, -56), C.pinkDeep)
		for _, dx in ipairs({ -6, 6 }) do
			part(far, "Window", Vector3.new(3.5, 3, 0.2), CFrame.new(x + dx, 7, -51.95), rgb(190, 222, 240), { collide = false })
		end
		part(far, "Door", Vector3.new(3, 5, 0.2), CFrame.new(x, 2.5, -51.95), C.woodDark, { collide = false })
	end
	part(far, "Hedge", Vector3.new(130, 1.6, 1.2), CFrame.new(0, 0.8, -51.2), rgb(120, 186, 110))

	-- 학교 담과 교문 (교문 = x -8 ~ 8, 담 위 분홍 갓돌)
	local wall = Instance.new("Model")
	wall.Name = "SchoolWall"
	wall.Parent = m
	for _, seg in ipairs({ { -63, -10 }, { 10, 27 } }) do
		local a, b = seg[1], seg[2]
		local cx, len = (a + b) / 2, b - a
		part(wall, "Wall", Vector3.new(len, 3.2, 1), CFrame.new(cx, 1.6, -5.5), C.cream)
		part(wall, "Coping", Vector3.new(len + 0.4, 0.3, 1.3), CFrame.new(cx, 3.35, -5.5), C.pink)
		for x = a + 3, b - 3, 6 do
			cyl(wall, "Dot", 0.1, 1.2, CFrame.new(x, 1.8, -6.05) * AZ, (math.floor(x) % 12 == 0) and C.mint or rgb(255, 226, 120), { collide = false })
		end
	end
	for _, x in ipairs({ -9.5, 9.5 }) do
		part(wall, "GatePillar", Vector3.new(2.2, 6, 2.2), CFrame.new(x, 3, -5.5), rgb(206, 132, 112), { mat = Enum.Material.Brick })
		part(wall, "PillarCap", Vector3.new(2.6, 0.4, 2.6), CFrame.new(x, 6.2, -5.5), C.cream)
	end
	local arch = part(wall, "GateSign", Vector3.new(21.2, 1.8, 0.8), CFrame.new(0, 7.3, -5.5), C.cream)
	label(arch, Enum.NormalId.Front, "골목초등학교", C.pinkDeep)
	part(wall, "SlideGate", Vector3.new(7, 2.6, 0.2), CFrame.new(14, 1.4, -4.6), C.mint, { collide = false })

	-- 학교 건물 (3층, 시계·종)
	local school = Instance.new("Model")
	school.Name = "SchoolBuilding"
	school.Parent = m
	part(school, "Block", Vector3.new(84, 22, 14), CFrame.new(-10, 11, 46), C.cream)
	part(school, "RoofBand", Vector3.new(85, 1, 15), CFrame.new(-10, 22.5, 46), C.pink)
	for f, y in ipairs({ 4.5, 11, 17.5 }) do
		for i = 0, 9 do
			local x = -46 + i * 8
			if not (f == 1 and (x == -6 or x == 2)) then
				part(school, "Window", Vector3.new(5, 3.6, 0.2), CFrame.new(x, y, 38.9), rgb(190, 222, 240), { collide = false })
			end
		end
	end
	part(school, "Entrance", Vector3.new(8, 5, 0.3), CFrame.new(0, 2.5, 38.85), C.mint)
	part(school, "EntranceRoof", Vector3.new(10, 0.4, 3), CFrame.new(0, 5.4, 37.5), C.pink)
	part(school, "Gable", Vector3.new(12, 6, 2), CFrame.new(0, 25.5, 39.5), C.cream)
	local clock = cyl(school, "Clock", 0.3, 4, CFrame.new(0, 25.5, 38.4) * AZ, rgb(255, 255, 255), { collide = false })
	part(school, "ClockRim", Vector3.new(0.2, 4.5, 4.5), CFrame.new(0, 25.5, 38.45) * AZ, C.pinkDeep, { collide = false, shape = Enum.PartType.Cylinder })
	part(school, "HandHour", Vector3.new(0.25, 1.2, 0.1), CFrame.new(0, 25.9, 38.2), rgb(70, 70, 80), { collide = false })
	part(school, "HandMinute", Vector3.new(1.6, 0.2, 0.1), CFrame.new(0.7, 25.5, 38.2), rgb(70, 70, 80), { collide = false })
	local bell = cyl(school, "Bell", 0.9, 1.1, CFrame.new(5.2, 24.8, 38.3) * CFrame.Angles(0, 0, math.pi / 2), rgb(240, 200, 90), { collide = false, mat = Enum.Material.Metal })
	bell.Name = "Bell"
	bell.Parent = m -- 서버가 찾기 쉽게 맨 위
	clock.Parent = school

	-- 나무·가로등·표지판·의자
	local deco = Instance.new("Model")
	deco.Name = "Deco"
	deco.Parent = m
	for _, p in ipairs({ { -45, 10, rgb(255, 196, 214) }, { -25, 28, rgb(150, 206, 130) }, { 25, 10, rgb(150, 206, 130) }, { -55, 30, rgb(150, 206, 130) }, { 18, 30, rgb(255, 196, 214) } }) do
		tree(deco, Vector3.new(p[1], 0, p[2]), p[3])
	end
	tree(deco, Vector3.new(-56, 0.3, -12), rgb(255, 196, 214))
	for _, x in ipairs({ -48, 14, 48 }) do
		lamp(deco, Vector3.new(x, 0.3, -25.5))
	end
	local signPole = part(deco, "ZonePole", Vector3.new(0.3, 6, 0.3), CFrame.new(12, 3.3, -25), C.metal, { collide = false })
	local zone = part(deco, "ZoneSign", Vector3.new(3, 2.2, 0.15), CFrame.new(12, 6.4, -25.1), rgb(255, 214, 70), { collide = false })
	label(zone, Enum.NormalId.Front, "어린이\n보호구역", rgb(60, 60, 70))
	signPole.Name = "ZonePole"
	local bench = Instance.new("Model")
	bench.Name = "Bench"
	bench.Parent = deco
	part(bench, "Seat", Vector3.new(5, 0.3, 1.6), CFrame.new(-42, 1.7, -8.5), C.wood, { mat = Enum.Material.Wood })
	part(bench, "Back", Vector3.new(5, 1.4, 0.25), CFrame.new(-42, 2.6, -7.8), C.wood, { mat = Enum.Material.Wood })
	for _, dx in ipairs({ -2, 2 }) do
		part(bench, "Leg", Vector3.new(0.3, 1.4, 1.4), CFrame.new(-42 + dx, 0.85, -8.5), C.mint)
	end

	-- 문방구 (골목 문구사 겉모습 복제, 앞을 -Z = 인도 쪽으로)
	local src = workspace:FindFirstChild("AlleyStationery")
	if src then
		local s = src:Clone()
		s.Name = "Stationery"
		strip(s)
		local cf = s:GetBoundingBox()
		local c = CFrame.new(cf.Position)
		s:PivotTo(c * CFrame.Angles(0, math.pi, 0) * c:Inverse() * s:GetPivot()) -- 골목에서는 앞이 +Z
		local size
		cf, size = s:GetBoundingBox()
		local want = Vector3.new(45, size.Y / 2, -8 + size.Z / 2)
		s:PivotTo(s:GetPivot() + (want - cf.Position))
		s.Parent = m
	end

	-- 자리 표시 (투명, 서버 약속 cart-trip-1244-api 5장)
	marker(m, "PlayerSpawn", Vector3.new(4, 1, 4), CFrame.new(-27.5, 0.8, -10.5)):SetAttribute("Note", "도착 자리 (리어카·작업대 뒤, 앞 -Z)")
	marker(m, "CartSpot", Vector3.new(12, 0.2, 5), CFrame.new(-22, 0.3, -16)):SetAttribute("Note", "리어카 바닥 가운데, 앞(LookVector) = -Z = 손님 쪽")
	local station = marker(m, "StationSpot", Vector3.new(12, 0.1, 5), CFrame.new(-22, 0.3 + 3.4, -16))
	station:SetAttribute("BoardSize", Vector3.new(12, 0, 5))
	station:SetAttribute("Note", "손 작업대 자리 = 리어카 윗판 윗면 가운데 (CartSpot + (0, 3.4, 0)), 판 12×5 (속성 BoardSize). 앞 -Z = 손님 쪽. 가게 성장 단계 판처럼 테이블을 숨기고(HideTable) 판 크기에 맞춰 줄여 놓음. 땅에 놓으려면 StationSpotGround")
	marker(m, "StationSpotGround", Vector3.new(8, 0.2, 5.5), CFrame.new(-33.5, 0.3, -16)):SetAttribute("Note", "예비: 손 작업대를 땅에 그대로 놓을 때 (리어카 왼쪽 옆, 바닥 가운데, 앞 -Z)")
	local qpos = { Vector3.new(-22, 0.3, -21.6) }
	for i = 2, 8 do
		table.insert(qpos, Vector3.new(-22 - (i - 1) * 3.4, 0.3, -22.5))
	end
	for i, p in ipairs(qpos) do
		local look = (i == 1) and Vector3.new(-22, 0.3, -16) or qpos[i - 1]
		marker(m, "QueueSpot" .. i, Vector3.new(2, 0.2, 2), CFrame.lookAt(p, Vector3.new(look.X, p.Y, look.Z))):SetAttribute("Index", i)
	end
	local spawns = {
		{ Vector3.new(0, 0.3, -2), Vector3.new(0, 0.3, -12), "교문 안 (하교 아이)" },
		{ Vector3.new(-62, 0.3, -18), Vector3.new(-22, 0.3, -18), "인도 왼쪽 끝" },
		{ Vector3.new(62, 0.3, -18), Vector3.new(-22, 0.3, -18), "인도 오른쪽 끝" },
	}
	for i, v in ipairs(spawns) do
		marker(m, "CustomerSpawn" .. i, Vector3.new(2, 0.2, 2), CFrame.lookAt(v[1], v[2])):SetAttribute("Note", v[3])
	end
	marker(m, "ExitSpot", Vector3.new(2, 0.2, 2), CFrame.lookAt(Vector3.new(62, 0.3, -14), Vector3.new(70, 0.3, -14))):SetAttribute("Note", "떠나는 곳 (인도 오른쪽 끝)")

	-- 둘레 투명 벽
	local bound = Instance.new("Folder")
	bound.Name = "Bound"
	bound.Parent = m
	for _, b in ipairs({ { Vector3.new(130, 16, 1), Vector3.new(0, 8, -60.5) }, { Vector3.new(130, 16, 1), Vector3.new(0, 8, 60.5) }, { Vector3.new(1, 16, 120), Vector3.new(-65.5, 8, 0) }, { Vector3.new(1, 16, 120), Vector3.new(65.5, 8, 0) } }) do
		local w = part(bound, "Wall", b[1], CFrame.new(b[2]), C.cream, { transparency = 1, shadow = false })
		w.CanQuery = false
	end

	m.WorldPivot = CFrame.new()
	m:SetAttribute("Place", "school")
	m:SetAttribute("FootSize", Vector3.new(130, 30, 120))
	m:SetAttribute("Note", "출장 장소 학교 앞 (1244, 서버 약속 cart-trip-1244-api 5장). 기준점 바닥 가운데, 앞 -Z. PlayerSpawn · CartSpot · StationSpot · CustomerSpawn1~3 · QueueSpot1~8 · ExitSpot · Bell(하교 종)")
	return m
end

---------------------------------------------------------------- 아이 손님 (Assets.Customers 0.8배, 기준점 = 발 가운데)
local function buildKids()
	local f = Instance.new("Folder")
	f.Name = "TripCustomers"
	for _, c in ipairs(Assets.Customers:GetChildren()) do
		if c:IsA("Model") then
			local k = c:Clone()
			local cf, sz = k:GetBoundingBox()
			k.WorldPivot = CFrame.new(cf.Position.X, cf.Position.Y - sz.Y / 2, cf.Position.Z)
			k:ScaleTo(0.8)
			k:PivotTo(CFrame.new())
			k:SetAttribute("CustomerType", (c.Name:gsub("^Customer_", "")))
			k:SetAttribute("RigScale", 0.8)
			k:SetAttribute("Kid", true)
			k:SetAttribute("Note", "학교 앞 아이 손님 (1244): Assets.Customers 복제 0.8배, 기준점 = 발 가운데(바닥), 앞 -Z. CustomerRig 값은 RigScale(0.8)을 곱해 씀")
			k.Parent = f
		end
	end
	return f
end

---------------------------------------------------------------- 넣기 (있으면 백업)
local backup = SS:FindFirstChild("Backup_1244_Cart")
local function keep(inst)
	if not inst then
		return
	end
	if not backup then
		backup = Instance.new("Folder")
		backup.Name = "Backup_1244_Cart"
		backup.Parent = SS
	end
	inst.Name = inst.Name .. "_" .. os.date("!%m%d%H%M")
	inst.Parent = backup
end
local function folder(name)
	local f = Assets:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = Assets
	end
	return f
end
local carts, places = folder("Carts"), folder("TripPlaces")
keep(carts:FindFirstChild("Cart1"))
keep(carts:FindFirstChild("Cart1Stand"))
keep(places:FindFirstChild("School"))
keep(Assets:FindFirstChild("TripCustomers"))

local open = buildCart(true)
open.Name = "Cart1"
open.Parent = carts
local stand = buildCart(false)
stand.Name = "Cart1Stand"
stand:SetAttribute("Note", "리어카 1단계 접은 모습 (예비, 서버는 Cart1 하나를 씀)")
stand.Parent = carts
buildSchool().Parent = places
buildKids().Parent = Assets

local n = 0
for _, d in ipairs(places.School:GetDescendants()) do
	if d:IsA("BasePart") then
		n += 1
	end
end
return ("Carts.Cart1 %d desc, TripPlaces.School %d parts, TripCustomers %d"):format(#carts.Cart1:GetDescendants(), n, #Assets.TripCustomers:GetChildren())
