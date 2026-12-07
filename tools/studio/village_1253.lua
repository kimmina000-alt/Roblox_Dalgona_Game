-- 달고나 마을 편집 화면 틀 만들기 (2026-12-07 묶음 1253, 사용자 마을 그림 참고).
-- Studio 편집 모드에서 이 스크립트를 실행(MCP execute_luau 또는 명령 창)하면 Workspace.DalgonaVillage를 새로 만듦
-- (있던 것은 ServerStorage.Backup_1253_Village로 옮김). 게임 기능은 서버 VillageService·StoreGrowthService가 이 안의 표시 부품을 읽음.
--   마을 기준 ORIGIN = 광장 가운데 바닥, 앞(-Z) = 마을 입구. 골목 부지·성장 시험 자리는 건드리지 않음 (골목 남쪽 z 500~1000 빈 땅).
--   그림 배치: 왼쪽 부지 1·2·3(위→아래), 오른쪽 4·5·6, 가운데 광장(벚나무·둥근 벤치), 위쪽 슈퍼·문방구(공용) 사이 계단 → 학교,
--   왼쪽 위 제작/업그레이드 구역, 오른쪽 위 확장 구역(잠김), 아래 입구 아치(스폰).
--   1255 좌우 뒤집기: 아래 좌표(부지 1~3 = -x 등)는 그대로 두고 맨 끝 mirror()가 x를 뒤집음 → 입구에서 보면 그림과 같은 쪽.
--   1255 3층 (사용자 그림 박스): 1층(y0) = 개인 부지·슈퍼·문방구·광장, 2층(y F2) = 제작/업그레이드 구역·확장 구역,
--   3층(y F3) = 학교. 계단은 광장 → 2층, 2층 → 3층 (가운데 한 줄).
--   색 = 1252 콘셉트 팔레트 (크림 회벽·낡은 베이지·골목 청록·벽돌 빨강·달고나 황금·나무 3종·콘크리트) + 그림의 벚꽃.

local ORIGIN = CFrame.new(0, 0, 740)
local ALLEY_PORTAL = Vector3.new(-128, 0, -12) -- 골목 스폰(-140,0,-24) 옆 [달고나 마을] 표지판

local ServerStorage = game:GetService("ServerStorage")
local Assets = ServerStorage:FindFirstChild("Assets")

local function hex(h)
	return Color3.fromHex(h)
end
local C = {
	cream = hex("EFE4CC"),
	beige = hex("D6C29C"),
	teal = hex("2F6E62"),
	tealLight = hex("7FB2A4"),
	red = hex("B4402F"),
	gold = hex("E2A23A"),
	walnut = hex("5A3A26"),
	wood = hex("966242"),
	woodLight = hex("D6A06E"),
	brick = hex("C4846E"),
	navy = hex("3E5C80"),
	concrete = hex("A9A39A"),
	grass = hex("8FAE72"),
	grassDark = hex("6E9A62"),
	blossom = hex("F2B8C6"),
	blossomDeep = hex("E89AB0"),
	cobble = hex("CDB894"),
	cobbleDark = hex("B9A27E"),
	ink = hex("4A2C18"),
}

local old = workspace:FindFirstChild("DalgonaVillage")
if old then
	local bk = ServerStorage:FindFirstChild("Backup_1253_Village") or Instance.new("Folder")
	bk.Name = "Backup_1253_Village"
	bk.Parent = ServerStorage
	old.Parent = bk
	old.Name = "DalgonaVillage_" .. os.time()
end

local root = Instance.new("Model")
root.Name = "DalgonaVillage"
root:SetAttribute("Note", "달고나 마을 편집 틀 (tools/studio/village_1253.lua). Sites.Site1~6 = 개인 부지 가게 자리, Spots = 리어카·간판·슈퍼·문방구·입구 표시. 옮기고 고친 뒤 장소 저장 → Play")
local groups = {}
local function group(name)
	if not groups[name] then
		local m = Instance.new((name == "Sites" or name == "Spots") and "Folder" or "Model")
		m.Name = name
		m.Parent = root
		groups[name] = m
	end
	return groups[name]
end

-- 부품 (마을 로컬 CFrame)
local function part(g, name, size, lcf, color, mat, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = ORIGIN * lcf
	p.Color = color or C.cream
	p.Material = mat or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	p.Parent = typeof(g) == "Instance" and g or group(g)
	return p
end
local function cyl(g, name, height, dia, lpos, color, mat, props)
	local p = part(g, name, Vector3.new(height, dia, dia), CFrame.new(lpos) * CFrame.Angles(0, 0, math.rad(90)), color, mat, props)
	p.Shape = Enum.PartType.Cylinder
	return p
end
local function ball(g, name, dia, lpos, color, mat)
	local p = part(g, name, Vector3.new(dia, dia, dia), CFrame.new(lpos), color, mat or Enum.Material.SmoothPlastic)
	p.Shape = Enum.PartType.Ball
	return p
end
local function label(p, face, text, color, bg, font)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 40
	sg.LightInfluence = 0.3
	local t = Instance.new("TextLabel")
	t.Name = "Text"
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = bg and 0 or 1
	t.BackgroundColor3 = bg or Color3.new(1, 1, 1)
	t.BorderSizePixel = 0
	t.TextScaled = true
	t.Font = font or Enum.Font.GothamBlack
	t.TextColor3 = color or C.ink
	t.Text = text
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.06, 0)
	pad.PaddingRight = UDim.new(0.06, 0)
	pad.PaddingTop = UDim.new(0.1, 0)
	pad.PaddingBottom = UDim.new(0.1, 0)
	pad.Parent = t
	t.Parent = sg
	sg.Parent = p
	return t
end
local function marker(g, name, size, lcf, color)
	local p = part(g, name, size, lcf, color or hex("FF5AA0"), Enum.Material.SmoothPlastic, { Transparency = 0.6, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false })
	return p
end

---------------------------------------------------------------- 땅
local W, ZS, ZN = 420, -205, 320 -- 마을 폭(1258: 부지 뒤 공장 부지·납품 길까지 330 → 420), 남·북 끝
local F2, F3 = 14, 28 -- 2층·3층 바닥 높이
local Z2, Z3 = 180, 244 -- 2층·3층 축대 앞면 z
part("Ground", "Grass", Vector3.new(W, 1, ZN - ZS), CFrame.new(0, -0.45, (ZS + ZN) / 2), C.grass, Enum.Material.Grass)
-- 광장 돌바닥 (가운데 큰 사각 + 둥근 광장)
part("Ground", "PlazaStone", Vector3.new(150, 0.3, 270), CFrame.new(0, 0.1, -10), C.cobble, Enum.Material.Cobblestone)
cyl("Ground", "PlazaRing", 0.32, 104, Vector3.new(0, 0.12, 0), C.cobbleDark, Enum.Material.Cobblestone)
cyl("Ground", "PlazaInner", 0.34, 92, Vector3.new(0, 0.13, 0), C.beige, Enum.Material.Cobblestone)
-- 입구 길·마을 밖 길
part("Ground", "GatePath", Vector3.new(28, 0.3, 50), CFrame.new(0, 0.1, -170), C.cobble, Enum.Material.Cobblestone)
part("Ground", "Road", Vector3.new(W, 0.2, 18), CFrame.new(0, 0.05, -197), C.concrete, Enum.Material.Asphalt)
for i = 0, 6 do
	part("Ground", "Crosswalk", Vector3.new(2.2, 0.22, 16), CFrame.new(-9 + i * 3, 0.07, -197), C.cream, Enum.Material.SmoothPlastic)
end

---------------------------------------------------------------- 둘레 담 (돌 + 나무 울타리), 입구만 열림
local function wallRun(name, a, b, y)
	y = y or 0
	a = a + Vector3.new(0, y, 0)
	b = b + Vector3.new(0, y, 0)
	local d = b - a
	local len = d.Magnitude
	local mid = (a + b) / 2
	local cf = CFrame.lookAt(mid, mid + d) -- 길이 = 로컬 Z
	part("Walls", name, Vector3.new(2.4, 2.4, len), cf * CFrame.new(0, 1.2, 0), C.concrete, Enum.Material.Slate)
	part("Walls", name .. "Rail", Vector3.new(0.5, 0.45, len), cf * CFrame.new(0, 4.4, 0), C.wood, Enum.Material.Wood)
	part("Walls", name .. "Rail2", Vector3.new(0.5, 0.45, len), cf * CFrame.new(0, 3.3, 0), C.wood, Enum.Material.Wood)
	local n = math.floor(len / 6)
	for i = 0, n do
		part("Walls", name .. "Post", Vector3.new(0.7, 3.2, 0.7), cf * CFrame.new(0, 3.9, -len / 2 + i * len / math.max(n, 1)), C.walnut, Enum.Material.Wood)
	end
end
local hx = W / 2 - 3
wallRun("WallW", Vector3.new(-hx, 0, ZS + 12), Vector3.new(-hx, 0, Z2))
wallRun("WallE", Vector3.new(hx, 0, ZS + 12), Vector3.new(hx, 0, Z2))
wallRun("WallW2", Vector3.new(-hx, 0, Z2), Vector3.new(-hx, 0, Z3), F2)
wallRun("WallE2", Vector3.new(hx, 0, Z2), Vector3.new(hx, 0, Z3), F2)
wallRun("WallW3", Vector3.new(-hx, 0, Z3), Vector3.new(-hx, 0, ZN - 3), F3)
wallRun("WallE3", Vector3.new(hx, 0, Z3), Vector3.new(hx, 0, ZN - 3), F3)
wallRun("WallN", Vector3.new(-hx, 0, ZN - 3), Vector3.new(hx, 0, ZN - 3), F3)
wallRun("WallSW", Vector3.new(-hx, 0, -152), Vector3.new(-16, 0, -152))
wallRun("WallSE", Vector3.new(16, 0, -152), Vector3.new(hx, 0, -152))

---------------------------------------------------------------- 입구 아치 + 스폰
local gz = -152
for _, sx in ipairs({ -1, 1 }) do
	part("Gate", "Pillar", Vector3.new(3.2, 15, 3.2), CFrame.new(sx * 14, 7.5, gz), C.wood, Enum.Material.Wood)
	part("Gate", "PillarBase", Vector3.new(4.4, 2, 4.4), CFrame.new(sx * 14, 1, gz), C.concrete, Enum.Material.Slate)
	local lamp = ball("Gate", "Lamp", 1.8, Vector3.new(sx * 14, 13.2, gz - 2.2), hex("FFE6A8"), Enum.Material.Neon)
	local l = Instance.new("PointLight")
	l.Color = hex("FFD08A")
	l.Range = 18
	l.Brightness = 1.4
	l.Parent = lamp
end
part("Gate", "Beam", Vector3.new(34, 2.2, 2.6), CFrame.new(0, 15.6, gz), C.walnut, Enum.Material.Wood)
local gsign = part("Gate", "GateSign", Vector3.new(22, 4.6, 0.6), CFrame.new(0, 15.6, gz - 1.6), C.cream, Enum.Material.SmoothPlastic)
label(gsign, Enum.NormalId.Front, "달고나 마을", C.red, C.cream)
local gsign2 = part("Gate", "GateSignIn", Vector3.new(22, 4.6, 0.6), CFrame.new(0, 15.6, gz + 1.6), C.cream, Enum.Material.SmoothPlastic)
label(gsign2, Enum.NormalId.Back, "달고나 마을", C.red, C.cream)
for _, sx in ipairs({ -1, 1 }) do
	ball("Gate", "Star", 2.4, Vector3.new(sx * 9.5, 15.6, gz - 2), C.gold, Enum.Material.SmoothPlastic)
end
marker("Spots", "VillageSpawn", Vector3.new(8, 0.4, 8), CFrame.new(0, 0.2, -138) * CFrame.Angles(0, math.pi, 0), hex("FFD23A"))
local gp = marker("Spots", "GatePortal", Vector3.new(3, 5, 1), CFrame.new(-8, 2.5, -146), hex("FFD23A"))
gp.Transparency = 1
-- 입구 안내판 (그림의 화살표 표지)
local post = part("Gate", "GuidePost", Vector3.new(0.6, 6, 0.6), CFrame.new(-8, 3, -146.5), C.walnut, Enum.Material.Wood)
local guide = part("Gate", "GuideBoard", Vector3.new(6, 2.6, 0.4), CFrame.new(-8, 5.6, -146.5), C.cream, Enum.Material.Wood)
label(guide, Enum.NormalId.Front, "골목 · 내 가게", C.teal, C.cream)
local _ = post

---------------------------------------------------------------- 광장 가운데: 벚나무 + 둥근 벤치 + 꽃
cyl("Plaza", "BenchRing", 1.6, 22, Vector3.new(0, 0.95, 0), C.wood, Enum.Material.Wood)
cyl("Plaza", "BenchSeat", 0.4, 23, Vector3.new(0, 1.9, 0), C.woodLight, Enum.Material.Wood)
cyl("Plaza", "FlowerBed", 1.2, 16, Vector3.new(0, 2.6, 0), hex("6E5236"), Enum.Material.Ground)
for i = 0, 15 do
	local a = i / 16 * math.pi * 2
	local col = ({ hex("F28CA8"), C.gold, hex("FFF4E0"), hex("E86A6A") })[i % 4 + 1]
	ball("Plaza", "Flower", 1.3, Vector3.new(math.cos(a) * 6.6, 3.5, math.sin(a) * 6.6), col)
end
cyl("Plaza", "Trunk", 12, 2.6, Vector3.new(0, 8.6, 0), C.walnut, Enum.Material.Wood)
for i, b in ipairs({ { 0, 15.5, 0, 14 }, { 5, 14, 3, 10 }, { -5, 14, -2, 10 }, { 2, 18.5, -4, 10 }, { -3, 17.5, 5, 9 }, { 6, 17, -5, 8 }, { -7, 13.5, 5, 7 } }) do
	ball("Plaza", "Blossom" .. i, b[4], Vector3.new(b[1], b[2], b[3]), i % 2 == 0 and C.blossomDeep or C.blossom, Enum.Material.SmoothPlastic)
end
-- 광장 별 무늬 (그림 바닥 별·꽃 그림)
for _, p in ipairs({ { -28, -40 }, { 28, -40 } }) do
	cyl("Plaza", "FloorMark", 0.36, 10, Vector3.new(p[1], 0.14, p[2]), hex("E4D3AE"), Enum.Material.SmoothPlastic)
end

-- 가로등 (광장 둘레 4개 + 입구 길)
local function lamp(x, z)
	part("Plaza", "LampPost", Vector3.new(0.7, 12, 0.7), CFrame.new(x, 6, z), C.walnut, Enum.Material.Metal)
	part("Plaza", "LampBase", Vector3.new(1.6, 1, 1.6), CFrame.new(x, 0.5, z), C.walnut, Enum.Material.Metal)
	part("Plaza", "LampHood", Vector3.new(2.2, 0.5, 2.2), CFrame.new(x, 12.6, z), C.walnut, Enum.Material.Metal)
	local b = part("Plaza", "LampBulb", Vector3.new(1.4, 1.6, 1.4), CFrame.new(x, 11.6, z), hex("FFE6A8"), Enum.Material.Neon)
	local l = Instance.new("PointLight")
	l.Color = hex("FFD08A")
	l.Range = 22
	l.Brightness = 1.2
	l.Parent = b
end
for _, p in ipairs({ { -34, 30 }, { 34, 30 }, { -34, -30 }, { 34, -30 }, { -12, -110 }, { 12, -110 }, { -40, 115 }, { 40, 115 } }) do
	lamp(p[1], p[2])
end

-- 벤치 (광장 둘레)
local function bench(x, z, yaw)
	local cf = CFrame.new(x, 0, z) * CFrame.Angles(0, math.rad(yaw), 0)
	part("Plaza", "BenchSeat", Vector3.new(7, 0.5, 2.2), cf * CFrame.new(0, 1.8, 0), C.woodLight, Enum.Material.Wood)
	part("Plaza", "BenchBack", Vector3.new(7, 1.8, 0.4), cf * CFrame.new(0, 3, 1), C.woodLight, Enum.Material.Wood)
	for _, sx in ipairs({ -3, 3 }) do
		part("Plaza", "BenchLeg", Vector3.new(0.5, 1.6, 2), cf * CFrame.new(sx, 0.8, 0), C.walnut, Enum.Material.Metal)
	end
end
bench(-20, 50, 0)
bench(20, 50, 0)
bench(-56, 0, 90)
bench(56, 0, -90)
bench(-22, -62, 180)
bench(22, -62, 180)

-- 꽃 화분 (광장 네 귀)
local function planter(x, z)
	part("Plaza", "Planter", Vector3.new(6, 1.6, 6), CFrame.new(x, 0.8, z), C.wood, Enum.Material.WoodPlanks)
	part("Plaza", "PlanterSoil", Vector3.new(5.4, 0.3, 5.4), CFrame.new(x, 1.65, z), hex("6E5236"), Enum.Material.Ground)
	for i = 0, 4 do
		local col = ({ hex("F28CA8"), C.gold, hex("FFF4E0"), hex("E86A6A"), C.blossom })[i + 1]
		ball("Plaza", "Flower", 1.5, Vector3.new(x + math.cos(i * 1.26) * 1.6, 2.3, z + math.sin(i * 1.26) * 1.6), col)
	end
	ball("Plaza", "Leaf", 2.6, Vector3.new(x, 2.2, z), C.grassDark)
end
for _, p in ipairs({ { -48, 40 }, { 48, 40 }, { -48, -40 }, { 48, -40 }, { -24, -128 }, { 24, -128 } }) do
	planter(p[1], p[2])
end

-- 줄 깃발 (가로등 사이)
local function bunting(a, b)
	local n = math.floor((b - a).Magnitude / 2.2)
	for i = 1, n - 1 do
		local t = i / n
		local p = a:Lerp(b, t) - Vector3.new(0, math.sin(t * math.pi) * 1.6, 0)
		local col = ({ C.red, C.gold, C.teal, C.cream })[i % 4 + 1]
		part("Plaza", "Flag", Vector3.new(0.9, 1.1, 0.12), CFrame.lookAt(p, p + (b - a).Unit:Cross(Vector3.yAxis)) * CFrame.Angles(0, 0, math.rad(45)), col, Enum.Material.Fabric, { CanCollide = false, CastShadow = false })
	end
end
bunting(Vector3.new(-34, 11.2, 30), Vector3.new(34, 11.2, 30))
bunting(Vector3.new(-34, 11.2, -30), Vector3.new(34, 11.2, -30))

---------------------------------------------------------------- 개인 부지 6칸 (왼쪽 1·2·3 위→아래, 오른쪽 4·5·6)
local PLOT_Z = { 82, 0, -82 }
local PAD_DEPTH, PAD_WIDTH = 52, 78
local PAD_X = 112 -- 부지 가운데 |x|
local SITE_X = 113 -- 가게 자리(5단계 깊이 33) 가운데 |x|
local function plotCF(i)
	local left = i <= 3
	local z = PLOT_Z[(i - 1) % 3 + 1]
	local sx = left and -1 or 1
	-- 앞(-Z 로컬) = 광장 쪽
	return CFrame.lookAt(Vector3.new(sx * PAD_X, 0, z), Vector3.new(0, 0, z)), sx, z
end
local sites = group("Sites")
for i = 1, 6 do
	local pcf, sx, z = plotCF(i)
	local g = Instance.new("Model")
	g.Name = "Plot" .. i
	g.Parent = group("Plots")
	-- 바닥 (벽돌 길 + 나무 데크 테두리)
	part(g, "Pad", Vector3.new(PAD_WIDTH, 0.4, PAD_DEPTH), pcf * CFrame.new(0, 0.2, 0), C.brick, Enum.Material.Brick)
	part(g, "PadEdge", Vector3.new(PAD_WIDTH, 0.5, 1.2), pcf * CFrame.new(0, 0.25, -PAD_DEPTH / 2 + 0.6), C.walnut, Enum.Material.Wood)
	-- 뒤·옆 나무 울타리 (앞 = 광장은 열림)
	local function fence(lcf, len)
		part(g, "FenceRail", Vector3.new(len, 0.45, 0.45), pcf * lcf * CFrame.new(0, 2.6, 0), C.wood, Enum.Material.Wood)
		part(g, "FenceRail", Vector3.new(len, 0.45, 0.45), pcf * lcf * CFrame.new(0, 1.5, 0), C.wood, Enum.Material.Wood)
		local n = math.floor(len / 4)
		for k = 0, n do
			part(g, "FencePost", Vector3.new(0.6, 3.4, 0.6), pcf * lcf * CFrame.new(-len / 2 + k * len / math.max(n, 1), 1.7, 0), C.walnut, Enum.Material.Wood)
		end
	end
	-- 1258: 뒤 울타리 없앰(가게 뒤 공장 부지로 이어짐), 옆 울타리는 납품 길 앞(로컬 z 78)까지
	fence(CFrame.new(-PAD_WIDTH / 2 + 0.5, 0, 30) * CFrame.Angles(0, math.pi / 2, 0), 96)
	fence(CFrame.new(PAD_WIDTH / 2 - 0.5, 0, 30) * CFrame.Angles(0, math.pi / 2, 0), 96)
	-- 가게 자리 (5단계 땅 크기, 바닥 = 이 부품 아래면, 앞 -Z = 광장)
	local siteCF = pcf * CFrame.new(0, 0, (SITE_X - PAD_X) * 1 + 3)
	local site = part(sites, "Site" .. i, Vector3.new(61, 0.4, 33), siteCF * CFrame.new(0, 0.6, 0), hex("FF5AA0"), Enum.Material.SmoothPlastic, { Transparency = 0.75, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false })
	site:SetAttribute("Note", "가게 자리 " .. i .. " (바닥 가운데, 앞 -Z = 광장). 게임에선 안 보임")
	-- 리어카 자리 (가게 옆, 리어카 길이가 앞뒤로)
	local cartCF = siteCF * CFrame.new(-(61 / 2 + 4.2), 0, -4) * CFrame.Angles(0, math.pi / 2, 0)
	marker("Spots", "Cart" .. i, Vector3.new(16.5, 0.4, 6.2), cartCF * CFrame.new(0, 0.6, 0), hex("5AC8FF"))
	-- 부지 간판 (앞 오른쪽 귀퉁이, 광장 쪽을 봄)
	local signCF = pcf * CFrame.new(PAD_WIDTH / 2 - 4, 0, -PAD_DEPTH / 2 + 2)
	part(g, "SignPost", Vector3.new(0.7, 7, 0.7), signCF * CFrame.new(-2.6, 3.5, 0), C.walnut, Enum.Material.Wood)
	part(g, "SignPost", Vector3.new(0.7, 7, 0.7), signCF * CFrame.new(2.6, 3.5, 0), C.walnut, Enum.Material.Wood)
	local board = part("Spots", "Sign" .. i, Vector3.new(7, 3.6, 0.4), signCF * CFrame.new(0, 6, 0), C.cream, Enum.Material.Wood)
	local t = label(board, Enum.NormalId.Front, tostring(i) .. "  달고나 가게", C.ink, C.cream)
	t.Size = UDim2.fromScale(1, 0.55)
	local o = label(board, Enum.NormalId.Front, "빈 부지", C.teal, nil, Enum.Font.GothamBold)
	o.Name = "OwnerLabel"
	o.Parent.Name = "OwnerGui"
	o.Position = UDim2.fromScale(0, 0.5)
	o.Size = UDim2.fromScale(1, 0.5)
	ball(g, "NumberBadge", 2, (signCF * CFrame.new(-3.3, 7.6, -0.3)).Position, C.red)
	local _ = sx, z
	-------------------------------------------------- 1258 가게 뒤: 공장 부지·납품 자리·트럭 길 + 자리 표시 (노트 1258-spots.md A)
	-- pcf 로컬: -Z = 광장, +Z = 마을 바깥. 가게 자리 뒷면 = 로컬 z 20.5
	part(g, "BackYard", Vector3.new(PAD_WIDTH, 0.36, 52), pcf * CFrame.new(0, 0.18, 52), C.concrete, Enum.Material.Concrete)
	part(g, "TruckRoad", Vector3.new(82, 0.3, 12), pcf * CFrame.new(0, 0.15, 84), hex("5E5A55"), Enum.Material.Asphalt)
	for k = -3, 3 do
		part(g, "RoadLine", Vector3.new(4, 0.32, 0.4), pcf * CFrame.new(k * 11, 0.17, 84), C.gold, Enum.Material.SmoothPlastic)
	end
	part(g, "DockPad", Vector3.new(12, 0.4, 8), pcf * CFrame.new(0, 0.2, 72), hex("B9A27E"), Enum.Material.Concrete)
	for _, dx in ipairs({ -6, 6 }) do
		part(g, "DockStripe", Vector3.new(0.6, 0.42, 8), pcf * CFrame.new(dx, 0.21, 72), C.gold, Enum.Material.SmoothPlastic)
	end
	local hidden = { Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }
	local function spot(name, size, lcf)
		local p = part("Spots", name, size, pcf * lcf, hex("FF5AA0"), Enum.Material.SmoothPlastic, hidden)
		return p
	end
	local turn = CFrame.Angles(0, math.pi, 0) -- 가게(+Z 로컬)를 봄
	local side = CFrame.Angles(0, math.pi / 2, 0) -- 로컬 -X를 봄
	spot("Entry" .. i, Vector3.new(4, 0.2, 4), CFrame.new(0, 0.1, -22) * turn)
	spot("CustomerSpawn" .. i, Vector3.new(4, 0.2, 4), CFrame.new(30, 0.1, -40) * turn)
	spot("CustomerExit" .. i, Vector3.new(4, 0.2, 4), CFrame.new(-30, 0.1, -40) * turn)
	spot("FactoryLot" .. i, Vector3.new(28, 0.2, 44), CFrame.new(0, 0.1, 44))
	spot("FactoryDoor" .. i, Vector3.new(7.4, 0.2, 2), CFrame.new(0, 0.1, 22))
	spot("DeliveryDock" .. i, Vector3.new(12, 0.2, 8), CFrame.new(0, 0.1, 72))
	-- 1258 납품 문·롤러·상자 더미 (DeliveryService). 공장 부지는 벽 없는 열린 마당이라 셔터 문은 숨김(Hide)
	local door = spot("DockDoor" .. i, Vector3.new(10, 10, 0.4), CFrame.new(0, 5, 66) * turn) -- 공장 부지 뒤 끝, 앞 = 트럭 쪽
	door:SetAttribute("Hide", true)
	spot("DockRoller" .. i, Vector3.new(4, 0.3, 10), CFrame.new(10, 0.15, 63) * turn) -- 공장 부지 안 → 납품 자리 쪽으로
	spot("DockBoxPile" .. i, Vector3.new(4, 0.2, 4), CFrame.new(-10, 0.1, 69)) -- 납품 자리 옆 바닥
	spot("TruckSpawn" .. i, Vector3.new(4, 0.2, 4), CFrame.new(32, 0.1, 84) * side)
	spot("TruckExit" .. i, Vector3.new(4, 0.2, 4), CFrame.new(-32, 0.1, 84) * side)
	for k, st in ipairs({ 2, 3, 4 }) do
		spot("MachineSlot" .. i .. "_" .. st, Vector3.new(9, 0.2, 9), CFrame.new(27, 0.1, 18 + k * 12) * side)
	end
	-- 부지 앞 작은 파라솔 테이블 (그림처럼)
	local tcf = pcf * CFrame.new(-PAD_WIDTH / 2 + 7, 0, -PAD_DEPTH / 2 + 6)
	-- 세운 원기둥 (cyl은 높이가 위로): 탁자 윗판·다리·파라솔 기둥·갓
	cyl(g, "TableTop", 0.3, 4.4, (tcf * CFrame.new(0, 2.6, 0)).Position, C.woodLight, Enum.Material.Wood)
	cyl(g, "TableLeg", 2.5, 0.4, (tcf * CFrame.new(0, 1.3, 0)).Position, C.walnut, Enum.Material.Wood)
	cyl(g, "ParasolPole", 6, 0.3, (tcf * CFrame.new(0, 5.6, 0)).Position, C.cream, Enum.Material.Wood)
	cyl(g, "Parasol", 0.5, 8, (tcf * CFrame.new(0, 8.6, 0)).Position, i % 2 == 0 and C.red or C.cream, Enum.Material.Fabric)
	ball(g, "ParasolTop", 1, (tcf * CFrame.new(0, 9, 0)).Position, C.red)
end

---------------------------------------------------------------- 위쪽: 공용 슈퍼·문방구 자리, 계단, 학교, 업그레이드 구역, 확장 구역
local NZ = 128 -- 공용 가게 앞줄
marker("Spots", "MarketSpot", Vector3.new(44, 0.4, 44), CFrame.new(-42, 0.2, NZ + 23) * CFrame.Angles(0, 0, 0), hex("FFD23A"))
marker("Spots", "StationerySpot", Vector3.new(34, 0.4, 30), CFrame.new(42, 0.2, NZ + 16), hex("FFD23A"))
-- 공용 시설 안내판
local pub = part("North", "PublicSign", Vector3.new(15, 1.6, 0.4), CFrame.new(0, 8.6, NZ + 1.6), C.cream, Enum.Material.Wood)
label(pub, Enum.NormalId.Front, "공용 시설 (모든 플레이어 이용)", C.ink, C.cream)

-- 2층·3층 단 (돌 축대 + 풀 윗면). 마을 폭 전체, 앞면 = 축대
local function terrace(name, y0, y1, z0)
	local h = y1 - y0
	part("North", name, Vector3.new(W, h, ZN - z0), CFrame.new(0, y0 + h / 2, (z0 + ZN) / 2), C.concrete, Enum.Material.Slate)
	part("North", name .. "Top", Vector3.new(W, 0.3, ZN - z0), CFrame.new(0, y1 + 0.1, (z0 + ZN) / 2), C.grass, Enum.Material.Grass)
	-- 축대 위 난간 (가운데 계단 자리만 열림)
	for _, sx in ipairs({ -1, 1 }) do
		local x0, x1 = sx * 10, sx * (W / 2 - 3)
		local len = math.abs(x1 - x0)
		local cx = (x0 + x1) / 2
		part("North", name .. "Rail", Vector3.new(len, 0.45, 0.45), CFrame.new(cx, y1 + 3, z0 + 0.8), C.wood, Enum.Material.Wood)
		part("North", name .. "Rail", Vector3.new(len, 0.45, 0.45), CFrame.new(cx, y1 + 1.9, z0 + 0.8), C.wood, Enum.Material.Wood)
		local n = math.floor(len / 6)
		for k = 0, n do
			part("North", name .. "RailPost", Vector3.new(0.7, 3.4, 0.7), CFrame.new(x0 + sx * k * len / n, y1 + 1.7, z0 + 0.8), C.walnut, Enum.Material.Wood)
		end
	end
	-- 축대 윗돌 띠
	part("North", name .. "Coping", Vector3.new(W, 0.8, 1.6), CFrame.new(0, y1 - 0.4, z0 + 0.2), C.beige, Enum.Material.Slate)
end
terrace("Floor2", 0, F2, Z2)
terrace("Floor3", F2, F3, Z3)
part("North", "Floor2Path", Vector3.new(18, 0.3, Z3 - Z2), CFrame.new(0, F2 + 0.2, (Z2 + Z3) / 2), C.cobble, Enum.Material.Cobblestone)
part("North", "SchoolYard", Vector3.new(100, 0.3, 40), CFrame.new(0, F3 + 0.2, Z3 + 22), C.beige, Enum.Material.Concrete)

-- 계단 두 줄: 광장(NZ+4) → 2층(Z2), 2층 마당(Z2+10) → 3층(Z3)
local function stairs(name, z0, z1, ya, yb)
	local steps = 16
	local run = (z1 - z0) / steps
	for k = 0, steps - 1 do
		local h = (k + 1) * (yb - ya) / steps
		part("North", name .. "Step", Vector3.new(16, h, run), CFrame.new(0, ya + h / 2, z0 + (k + 0.5) * run), C.concrete, Enum.Material.Concrete)
	end
	for _, sx in ipairs({ -1, 1 }) do
		part("North", name .. "Side", Vector3.new(1.6, 3, (z1 - z0) + 2), CFrame.new(sx * 8.8, (ya + yb) / 2 + 0.3, (z0 + z1) / 2) * CFrame.Angles(-math.atan2(yb - ya, z1 - z0), 0, 0), C.concrete, Enum.Material.Slate) -- 난간: +Z 끝이 위로
		part("North", name .. "Post", Vector3.new(2.2, 6, 2.2), CFrame.new(sx * 9, ya + 3, z0), C.brick, Enum.Material.Brick)
	end
end
stairs("Stair1", NZ + 4, Z2, 0, F2)
stairs("Stair2", Z2 + 10, Z3, F2, F3)
local HILL_Y, HZ0 = F3, Z3 -- 학교 자리 (3층)
-- 학교 (출장 학교 앞의 학교 건물 복제, 겉모습만)
local schoolSrc = Assets and Assets:FindFirstChild("TripPlaces") and Assets.TripPlaces:FindFirstChild("School")
local sb = schoolSrc and schoolSrc:FindFirstChild("SchoolBuilding")
if sb then
	local m = sb:Clone()
	m.Name = "School"
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	local cf, size = m:GetBoundingBox()
	local bottom = Vector3.new(cf.X, cf.Y - size.Y / 2, cf.Z)
	-- 학교 앞(-Z)이 마을(남쪽)을 보게 (원본 학교 앞도 -Z)
	m:PivotTo((ORIGIN * CFrame.new(0, HILL_Y + 0.3, HZ0 + 62)) * (CFrame.new(bottom):Inverse() * m:GetPivot()))
	m.Parent = group("North")
end
-- 국기 기둥
part("North", "FlagPole", Vector3.new(0.5, 22, 0.5), CFrame.new(28, HILL_Y + 11, HZ0 + 30), hex("E8E8E8"), Enum.Material.Metal)
local flag = part("North", "Flag", Vector3.new(5, 3.4, 0.1), CFrame.new(30.6, HILL_Y + 20, HZ0 + 30), hex("FAFAFA"), Enum.Material.Fabric)
local _2 = flag

-- 제작/업그레이드 구역 (왼쪽 위, 공장 건물 복제, 겉모습만)
local UZ = Vector3.new(-112, F2, 212)
part("North", "UpgradeYard", Vector3.new(70, 0.3, 58), CFrame.new(UZ.X, F2 + 0.2, UZ.Z), C.beige, Enum.Material.Concrete)
local fac = Assets and Assets:FindFirstChild("Factory")
if fac then
	local m = fac:Clone()
	m.Name = "UpgradeFactory"
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
		elseif d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end
	local cf, size = m:GetBoundingBox()
	local bottom = Vector3.new(cf.X, cf.Y - size.Y / 2, cf.Z)
	m:PivotTo((ORIGIN * CFrame.new(UZ.X, F2 + 0.35, UZ.Z + 4)) * (CFrame.new(bottom):Inverse() * m:GetPivot()))
	m.Parent = group("North")
end
local usign = part("North", "UpgradeSign", Vector3.new(18, 3.4, 0.5), CFrame.new(UZ.X, F2 + 8, UZ.Z - 26), C.cream, Enum.Material.Wood)
label(usign, Enum.NormalId.Front, "⚙ 제작 / 업그레이드 구역", C.teal, C.cream)
part("North", "UpgradeSignPost", Vector3.new(0.7, 6.5, 0.7), CFrame.new(UZ.X - 7, F2 + 3.25, UZ.Z - 26), C.walnut, Enum.Material.Wood)
part("North", "UpgradeSignPost", Vector3.new(0.7, 6.5, 0.7), CFrame.new(UZ.X + 7, F2 + 3.25, UZ.Z - 26), C.walnut, Enum.Material.Wood)

-- 확장 구역 (오른쪽 위, 잠김: 노랑·검정 띠 울타리 + 자물쇠 표지)
local EZ = Vector3.new(112, F2, 212)
part("North", "ExpansionDirt", Vector3.new(66, 0.3, 54), CFrame.new(EZ.X, F2 + 0.2, EZ.Z), hex("B79C74"), Enum.Material.Ground)
local function tape(a, b)
	a = a + Vector3.new(0, F2, 0)
	b = b + Vector3.new(0, F2, 0)
	local d = b - a
	local mid = (a + b) / 2
	local cf = CFrame.lookAt(mid, mid + d)
	local len = d.Magnitude
	local n = math.floor(len / 3)
	for k = 0, n - 1 do
		part("North", "Barrier", Vector3.new(0.4, 1.2, len / n), cf * CFrame.new(0, 2.6, -len / 2 + (k + 0.5) * len / n), k % 2 == 0 and C.gold or hex("2B2B2B"), Enum.Material.SmoothPlastic)
	end
	for k = 0, math.floor(len / 9) do
		part("North", "BarrierPost", Vector3.new(0.6, 3.6, 0.6), cf * CFrame.new(0, 1.8, -len / 2 + k * len / math.max(1, math.floor(len / 9))), hex("E8E8E8"), Enum.Material.Metal)
	end
end
local ex, ez = 33, 27
tape(Vector3.new(EZ.X - ex, 0, EZ.Z - ez), Vector3.new(EZ.X + ex, 0, EZ.Z - ez))
tape(Vector3.new(EZ.X - ex, 0, EZ.Z - ez), Vector3.new(EZ.X - ex, 0, EZ.Z + ez))
tape(Vector3.new(EZ.X + ex, 0, EZ.Z - ez), Vector3.new(EZ.X + ex, 0, EZ.Z + ez))
tape(Vector3.new(EZ.X - ex, 0, EZ.Z + ez), Vector3.new(EZ.X + ex, 0, EZ.Z + ez))
local esign = part("North", "ExpansionSign", Vector3.new(16, 4.4, 0.5), CFrame.new(EZ.X, F2 + 6.5, EZ.Z - ez - 0.5), C.cream, Enum.Material.Wood)
label(esign, Enum.NormalId.Front, "🔒 확장 구역 (추후 콘텐츠)", C.ink, C.cream)
part("North", "ExpansionSignPost", Vector3.new(0.7, 5, 0.7), CFrame.new(EZ.X - 6, F2 + 2.5, EZ.Z - ez - 0.5), C.walnut, Enum.Material.Wood)
part("North", "ExpansionSignPost", Vector3.new(0.7, 5, 0.7), CFrame.new(EZ.X + 6, F2 + 2.5, EZ.Z - ez - 0.5), C.walnut, Enum.Material.Wood)
for _, p in ipairs({ { 100, 219 }, { 122, 204 } }) do
	part("North", "Crate", Vector3.new(4, 4, 4), CFrame.new(p[1], F2 + 2, p[2]) * CFrame.Angles(0, math.rad(p[1]), 0), C.wood, Enum.Material.WoodPlanks)
end

---------------------------------------------------------------- 둘레 나무 (벚나무·초록 나무)
local function tree(x, z, pink, s)
	s = s or 1
	local y = z >= Z3 and F3 or (z >= Z2 and F2 or 0) -- 선 단 높이
	cyl("Trees", "Trunk", 8 * s, 1.6 * s, Vector3.new(x, y + 4 * s, z), C.walnut, Enum.Material.Wood)
	local col1 = pink and C.blossom or C.grassDark
	local col2 = pink and C.blossomDeep or hex("7FA56A")
	ball("Trees", "Crown", 9 * s, Vector3.new(x, y + 10 * s, z), col1)
	ball("Trees", "Crown", 6.5 * s, Vector3.new(x + 3 * s, y + 9 * s, z + 2 * s), col2)
	ball("Trees", "Crown", 6 * s, Vector3.new(x - 2.5 * s, y + 12 * s, z - 1.5 * s), col1)
end
for _, t in ipairs({
	{ -150, -140, true }, { 150, -140, true }, { -80, 40, false }, { 80, 40, false }, { -80, -40, true }, { 80, -40, true },
	{ -152, 130, true }, { 152, 130, false }, { -70, 270, true }, { 70, 270, true }, { -150, 228, false }, { 150, 228, false },
	{ -150, 290, true }, { 150, 290, true }, { -45, 196, true }, { 45, 196, false }, { -110, 300, false }, { 110, 300, false },
	{ -60, -140, false }, { 60, -140, false }, { -42, -160, true }, { 42, -160, true }, { -75, 100, true }, { 75, 100, true },
	{ -75, -100, false }, { 75, -100, false },
}) do
	tree(t[1], t[2], t[3], t[3] and 1.1 or 0.95)
end

---------------------------------------------------------------- 골목 쪽 [달고나 마을] 표지 (게임에서 누르면 마을 입구로)
local ap = Instance.new("Part")
ap.Name = "AlleyPortal"
ap.Anchored = true
ap.Size = Vector3.new(6, 3, 0.5)
ap.CFrame = CFrame.new(ALLEY_PORTAL + Vector3.new(0, 6, 0)) * CFrame.Angles(0, math.rad(-90), 0)
ap.Color = C.cream
ap.Material = Enum.Material.Wood
label(ap, Enum.NormalId.Front, "→ 달고나 마을", C.red, C.cream)
label(ap, Enum.NormalId.Back, "→ 달고나 마을", C.red, C.cream)
ap.Parent = group("Spots")
local app = part("Spots", "AlleyPortalPost", Vector3.new(0.6, 6, 0.6), CFrame.new(0, 3, 0), C.walnut, Enum.Material.Wood)
app.CFrame = CFrame.new(ALLEY_PORTAL + Vector3.new(0, 3, 0))

---------------------------------------------------------------- 편집 화면 미리보기 (게임 시작 때 VillageService가 지움)
local function preview(src, name, spotName, frontNames)
	local spot = groups.Spots:FindFirstChild(spotName)
	if not (src and spot) then
		return
	end
	local m = src:Clone()
	m.Name = name
	m:SetAttribute("EditPreview", true)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end
	for k in pairs(m:GetAttributes()) do
		if k ~= "EditPreview" then
			m:SetAttribute(k, nil)
		end
	end
	local cf = m:GetBoundingBox()
	local front
	for _, n in ipairs(frontNames) do
		local p = m:FindFirstChild(n, true)
		if p and p:IsA("BasePart") then
			front = p.Position - cf.Position
			break
		end
	end
	front = front and Vector3.new(front.X, 0, front.Z) or m:GetPivot().LookVector
	-- 1255: 기준점 축 4방향 중 가장 가까운 쪽으로 (VillageService.placeCopy와 같게)
	local lf = m:GetPivot():VectorToObjectSpace(front)
	local la = math.floor(math.atan2(lf.X, lf.Z) / (math.pi / 2) + 0.5) * (math.pi / 2)
	front = m:GetPivot():VectorToWorldSpace(Vector3.new(math.sin(la), 0, math.cos(la)))
	local spotCF = spot.CFrame - spot.CFrame.UpVector * (spot.Size.Y / 2)
	local want = Vector3.new(spotCF.LookVector.X, 0, spotCF.LookVector.Z).Unit
	local rot = CFrame.Angles(0, math.atan2(want.X, want.Z) - math.atan2(front.X, front.Z), 0)
	local center = CFrame.new(cf.Position)
	m:PivotTo(center * rot * center:Inverse() * m:GetPivot())
	local cf2, size2 = m:GetBoundingBox()
	m:PivotTo(m:GetPivot() + (spotCF.Position - Vector3.new(cf2.X, cf2.Y - size2.Y / 2, cf2.Z)))
	m.Parent = root
end
preview(workspace:FindFirstChild("AlleyMarket"), "PreviewMarket", "MarketSpot", { "MarketDoor", "Mk_Pt_Door", "MarketCounter" })
preview(workspace:FindFirstChild("AlleyStationery"), "PreviewStationery", "StationerySpot", { "StationeryDoor", "Mk_Pt_Door", "Door", "St_Counter" })
for i = 1, 6 do
	local s5 = Assets and Assets:FindFirstChild(i % 3 == 0 and "Store1230_Stage5" or (i % 3 == 1 and "Store1230_Stage4" or "Store1230_Stage3"))
	local site = groups.Sites:FindFirstChild("Site" .. i)
	if s5 and site then
		local m = s5:Clone()
		m.Name = "PreviewStore" .. i
		m:SetAttribute("EditPreview", true)
		m:PivotTo(site.CFrame - site.CFrame.UpVector * (site.Size.Y / 2))
		m.Parent = root
	end
	local cs = groups.Spots:FindFirstChild("Cart" .. i)
	local cart = Assets and Assets:FindFirstChild("Carts") and Assets.Carts:FindFirstChild("Cart1Stand")
	if cs and cart then
		local m = cart:Clone()
		m.Name = "PreviewCart" .. i
		m:SetAttribute("EditPreview", true)
		m:PivotTo(cs.CFrame - cs.CFrame.UpVector * (cs.Size.Y / 2))
		m.Parent = root
	end
end

---------------------------------------------------------------- 1255 좌우 뒤집기 (사용자 "그림대로 뒤집기")
-- 위 좌표는 1253 그대로 두고, 마지막에 마을 가운데 줄(x = ORIGIN.X)을 거울로 뒤집음:
-- 입구에서 볼 때 부지 1~3·슈퍼·제작/업그레이드 구역이 왼쪽, 4~6·문방구·확장 구역이 오른쪽.
-- 부품은 자리·방향을 거울로(글씨 면은 그대로 읽힘), 복제 모델(학교·공장·미리보기)은 통째로 기준점만 옮김. 골목 쪽 AlleyPortal은 그대로.
local function mirrorCF(cf)
	local l = ORIGIN:ToObjectSpace(cf)
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = l:GetComponents()
	return ORIGIN * CFrame.new(-x, y, z, r00, -r01, -r02, -r10, r11, r12, -r20, r21, r22)
end
local function mirror(container)
	for _, c in ipairs(container:GetChildren()) do
		if c:IsA("BasePart") then
			if not c.Name:match("^AlleyPortal") then
				c.CFrame = mirrorCF(c.CFrame)
			end
		elseif c:IsA("Model") and (c.Name == "School" or c.Name == "UpgradeFactory" or c:GetAttribute("EditPreview")) then
			c:PivotTo(mirrorCF(c:GetPivot()))
		else
			mirror(c)
		end
	end
end
mirror(root)
root:SetAttribute("Mirrored", true)

root.WorldPivot = ORIGIN
root.Parent = workspace
local n = 0
for _, d in ipairs(root:GetDescendants()) do
	if d:IsA("BasePart") then
		n += 1
	end
end
return string.format("DalgonaVillage 부품 %d개, 기준 (%.0f, %.0f, %.0f)", n, ORIGIN.X, ORIGIN.Y, ORIGIN.Z)
