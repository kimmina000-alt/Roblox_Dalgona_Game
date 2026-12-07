-- 골목 빈 가게 부지 자리 채우기 (2026-12-08 묶음 1258, 사용자 결정 Q2 "골목 빈 가게 자리 없앰").
-- 가게 부지 6칸이 달고나 마을(DalgonaVillage.Sites)로 옮겨 가서 굳힌 골목(Workspace.Alley, Baked)에 빈 땅이 남음 →
-- 작은 가게 정면·쉼터·노점으로 채움. Studio 편집 모드에서 실행(MCP execute_luau)하면 Workspace.Alley.Fill1258을 새로 만듦
-- (있던 Fill1258은 지우고 다시). 슈퍼(AlleyMarket)·문방구(AlleyStationery)·AlleyPortal·SpawnLocation·골목 끝은 안 건드림.
-- G.Plots.villageSites = false로 골목 부지를 되살리면 이 폴더(Alley.Fill1258)를 지우면 됨.
-- 빈 자리 = 옛 부지 칸 x -66 / 0 / 66, 북쪽(길 끝 z 9 → 뒤 벽 z 44, 정면이 -Z), 남쪽(길 끝 z -52 → 뒤 벽 z -92, 정면이 +Z).
-- 색 = 1252 콘셉트 팔레트 + 골목에 있던 가게(솜사탕가게 등) 모양을 따름.

local alley = workspace:WaitForChild("Alley")
local old = alley:FindFirstChild("Fill1258")
if old then
	old:Destroy()
end
local root = Instance.new("Folder")
root.Name = "Fill1258"
root:SetAttribute("Note", "골목 빈 부지 자리 장식 (tools/studio/alley_fill_1258.lua). 골목 부지를 되살리면 이 폴더를 지움")

local function hex(h)
	return Color3.fromHex(h)
end
local C = {
	cream = hex("EFE4CC"),
	beige = hex("D6C29C"),
	sage = hex("C8D2BE"),
	tealLight = hex("7FB2A4"),
	teal = hex("2F6E62"),
	red = hex("B4402F"),
	gold = hex("E2A23A"),
	walnut = hex("5A3A26"),
	wood = hex("966242"),
	woodLight = hex("D6A06E"),
	brick = hex("C4846E"),
	navy = hex("3E5C80"),
	concrete = hex("C8C4BC"),
	glass = hex("BEDCE6"),
	grass = hex("8FAE72"),
	leaf = hex("6E9A62"),
	blossom = hex("F2B8C6"),
	ink = hex("4A2C18"),
	white = hex("FAF8F2"),
}

local function part(parent, name, size, cf, color, mat, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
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
local function shape(parent, name, kind, size, cf, color, mat)
	local p = part(parent, name, size, cf, color, mat)
	p.Shape = kind
	return p
end
local function label(p, text, color)
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 40
	sg.LightInfluence = 0.3
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.TextScaled = true
	t.Font = Enum.Font.GothamBlack
	t.TextColor3 = color or C.ink
	t.Text = text
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.12, 0)
	pad.PaddingBottom = UDim.new(0.12, 0)
	pad.Parent = t
	t.Parent = sg
	sg.Parent = p
end

-- 빈 칸 기준: 정면 가운데 바닥, 앞(-Z) = 길, 로컬 +Z = 뒤 벽까지 depth
local LOTS = {
	{ name = "N_W", x = -66, north = true },
	{ name = "N_C", x = 0, north = true },
	{ name = "N_E", x = 66, north = true },
	{ name = "S_W", x = -66, north = false },
	{ name = "S_C", x = 0, north = false },
	{ name = "S_E", x = 66, north = false },
}
local WIDTH = 44
local function lotCF(lot)
	if lot.north then
		return CFrame.new(lot.x, 0, 10), 34 -- 길 끝 z 9 → 뒤 벽 z 44
	end
	return CFrame.new(lot.x, 0, -53) * CFrame.Angles(0, math.pi, 0), 39 -- 길 끝 z -52 → 뒤 벽 z -92
end

-- 작은 가게 정면 (폭 w, 깊이 d, 로컬 x 가운데 cx)
local function shop(m, base, cx, w, d, body, accent, sign)
	local cf = base * CFrame.new(cx, 0, 0)
	local h = 11
	part(m, "Base", Vector3.new(w + 0.2, 1, d), cf * CFrame.new(0, 0.5, d / 2), C.concrete, Enum.Material.Concrete)
	part(m, "Body", Vector3.new(w, h, d), cf * CFrame.new(0, 1 + h / 2, d / 2), body, Enum.Material.Plaster)
	part(m, "Roof", Vector3.new(w + 1, 0.6, d + 1), cf * CFrame.new(0, 1 + h + 0.3, d / 2), hex("A5A493"), Enum.Material.SmoothPlastic)
	part(m, "RoofLip", Vector3.new(w + 1, 1, 0.4), cf * CFrame.new(0, 1 + h + 0.1, -0.3), accent)
	part(m, "SignFrame", Vector3.new(w - 4.6, 3.1, 0.2), cf * CFrame.new(0, 9.4, -0.1), C.wood, Enum.Material.Wood)
	local s = part(m, "Sign", Vector3.new(w - 5.2, 2.6, 0.3), cf * CFrame.new(0, 9.4, -0.25), C.cream, Enum.Material.Wood)
	label(s, sign, C.ink)
	local n = math.max(3, math.floor((w - 2) / 4.4))
	local aw = (w - 2) / n
	for k = 1, n do
		part(m, "Awning", Vector3.new(aw, 0.2, 3.2), cf * CFrame.new(-(w - 2) / 2 + (k - 0.5) * aw, 7.2, -1.7) * CFrame.Angles(math.rad(-12), 0, 0), k % 2 == 0 and accent or C.white, Enum.Material.Fabric)
	end
	part(m, "AwningEdge", Vector3.new(w - 2, 0.5, 0.2), cf * CFrame.new(0, 6.6, -3.3), accent, Enum.Material.Fabric)
	part(m, "Door", Vector3.new(4, 6.4, 0.2), cf * CFrame.new(-w / 4, 4.2, -0.1), C.glass, Enum.Material.Glass, { Transparency = 0.2 })
	part(m, "DoorFrame", Vector3.new(4.4, 0.3, 0.2), cf * CFrame.new(-w / 4, 7.5, -0.15), C.wood, Enum.Material.Wood)
	part(m, "Window", Vector3.new(w / 2 - 2, 3.6, 0.2), cf * CFrame.new(w / 4, 4.9, -0.1), C.glass, Enum.Material.Glass, { Transparency = 0.2 })
	part(m, "WindowSill", Vector3.new(w / 2 - 1.4, 0.3, 0.6), cf * CFrame.new(w / 4, 2.95, -0.4), C.wood, Enum.Material.Wood)
	for k, col in ipairs({ C.gold, accent, C.blossom }) do
		part(m, "Crate", Vector3.new(1.9, 1.2, 1.4), cf * CFrame.new(w / 4 - 2.4 + (k - 1) * 2.2, 0.6, -1.2), col)
	end
	part(m, "RoofBox", Vector3.new(3, 2, 2.2), cf * CFrame.new(w / 4, 1 + h + 1.6, d * 0.6), C.white)
end

local function tree(m, cf, pink)
	shape(m, "Trunk", Enum.PartType.Cylinder, Vector3.new(7, 1.4, 1.4), cf * CFrame.new(0, 3.5, 0) * CFrame.Angles(0, 0, math.rad(90)), C.walnut, Enum.Material.Wood)
	local a, b = pink and C.blossom or C.leaf, pink and hex("E89AB0") or hex("7FA56A")
	shape(m, "Crown", Enum.PartType.Ball, Vector3.new(8, 8, 8), cf * CFrame.new(0, 9, 0), a)
	shape(m, "Crown", Enum.PartType.Ball, Vector3.new(5.6, 5.6, 5.6), cf * CFrame.new(2.6, 8, 1.6), b)
	shape(m, "Crown", Enum.PartType.Ball, Vector3.new(5.2, 5.2, 5.2), cf * CFrame.new(-2.2, 10.6, -1.2), a)
end
local function bench(m, cf)
	part(m, "BenchSeat", Vector3.new(6, 0.5, 2), cf * CFrame.new(0, 1.7, 0), C.woodLight, Enum.Material.Wood)
	part(m, "BenchBack", Vector3.new(6, 1.6, 0.4), cf * CFrame.new(0, 2.9, 0.9), C.woodLight, Enum.Material.Wood)
	for _, sx in ipairs({ -2.6, 2.6 }) do
		part(m, "BenchLeg", Vector3.new(0.5, 1.5, 1.8), cf * CFrame.new(sx, 0.75, 0), C.walnut, Enum.Material.Metal)
	end
end
local function planter(m, cf)
	part(m, "Planter", Vector3.new(5, 1.4, 5), cf * CFrame.new(0, 0.7, 0), C.wood, Enum.Material.WoodPlanks)
	part(m, "PlanterSoil", Vector3.new(4.4, 0.3, 4.4), cf * CFrame.new(0, 1.45, 0), hex("6E5236"), Enum.Material.Ground)
	for k = 0, 4 do
		local col = ({ hex("F28CA8"), C.gold, C.white, hex("E86A6A"), C.blossom })[k + 1]
		shape(m, "Flower", Enum.PartType.Ball, Vector3.new(1.3, 1.3, 1.3), cf * CFrame.new(math.cos(k * 1.26) * 1.4, 2.1, math.sin(k * 1.26) * 1.4), col)
	end
	shape(m, "Leaf", Enum.PartType.Ball, Vector3.new(2.2, 2.2, 2.2), cf * CFrame.new(0, 2, 0), C.leaf)
end
local function backWall(m, base, d)
	part(m, "BackWall", Vector3.new(WIDTH + 2, 12, 1.2), base * CFrame.new(0, 6, d), C.brick, Enum.Material.Brick)
	part(m, "BackWallCap", Vector3.new(WIDTH + 2.3, 0.4, 1.6), base * CFrame.new(0, 12.2, d), C.concrete, Enum.Material.Concrete)
end
-- 노점 (평상 + 줄무늬 천막 + 상자)
local function stall(m, cf, stripe, sign)
	part(m, "StallTable", Vector3.new(7, 0.4, 3.4), cf * CFrame.new(0, 2.8, 0), C.woodLight, Enum.Material.WoodPlanks)
	for _, p in ipairs({ { -3.2, -1.5 }, { 3.2, -1.5 }, { -3.2, 1.5 }, { 3.2, 1.5 } }) do
		part(m, "StallLeg", Vector3.new(0.35, 2.6, 0.35), cf * CFrame.new(p[1], 1.3, p[2]), C.walnut, Enum.Material.Wood)
		part(m, "StallPole", Vector3.new(0.3, 4.6, 0.3), cf * CFrame.new(p[1], 5.3, p[2]), C.walnut, Enum.Material.Wood)
	end
	for k = 0, 4 do
		part(m, "StallCanopy", Vector3.new(1.6, 0.2, 4.4), cf * CFrame.new(-3.2 + k * 1.6, 7.7, 0) * CFrame.Angles(math.rad(-8), 0, 0), k % 2 == 0 and stripe or C.white, Enum.Material.Fabric)
	end
	local s = part(m, "StallSign", Vector3.new(5, 1.2, 0.2), cf * CFrame.new(0, 7, -2.3), C.cream, Enum.Material.Wood)
	label(s, sign, C.red)
	for k, col in ipairs({ C.gold, hex("F0AAAA"), C.tealLight }) do
		part(m, "StallGoods", Vector3.new(1.6, 0.8, 1.2), cf * CFrame.new(-2.4 + (k - 1) * 2.4, 3.4, -0.4), col)
	end
	part(m, "StallCrate", Vector3.new(2, 1.4, 1.6), cf * CFrame.new(4.6, 0.7, 0.8), C.wood, Enum.Material.WoodPlanks)
end
local function pyeongsang(m, cf)
	part(m, "Top", Vector3.new(8, 0.4, 5), cf * CFrame.new(0, 1.6, 0), hex("C49668"), Enum.Material.WoodPlanks)
	for _, p in ipairs({ { -3.6, -2.2 }, { 3.6, -2.2 }, { -3.6, 2.2 }, { 3.6, 2.2 } }) do
		part(m, "Leg", Vector3.new(0.4, 1.4, 0.4), cf * CFrame.new(p[1], 0.7, p[2]), C.wood, Enum.Material.Wood)
	end
end

local SHOPS = {
	N_W = { { "꽃집", C.sage, hex("E89AB0") }, { "사진관", C.cream, C.navy } },
	N_E = { { "세탁소", hex("D9E4EA"), C.tealLight }, { "만화방", C.beige, C.red } },
	S_W = { { "철물점", C.beige, C.teal }, { "떡볶이", C.cream, C.red } },
	S_E = { { "붕어빵", hex("F4E8D2"), C.gold }, { "양품점", C.sage, hex("9C3426") } },
}

for _, lot in ipairs(LOTS) do
	local m = Instance.new("Model")
	m.Name = "Lot_" .. lot.name
	local base, d = lotCF(lot)
	local shops = SHOPS[lot.name]
	if shops then
		-- 작은 가게 두 채 (사이 1)
		local w = (WIDTH - 1) / 2
		for k, s in ipairs(shops) do
			shop(m, base, (k == 1 and -1 or 1) * (w / 2 + 0.5), w, d, s[2], s[3], s[1])
		end
		-- 가게 사이 화분
		planter(m, base * CFrame.new(0, 0, -2.2))
	elseif lot.north then
		-- 북쪽 가운데: 쉼터 (풀밭·벚나무·벤치·평상·화분)
		part(m, "Lawn", Vector3.new(WIDTH, 0.4, d), base * CFrame.new(0, 0.2, d / 2), C.grass, Enum.Material.Grass)
		part(m, "LawnEdge", Vector3.new(WIDTH, 0.6, 0.8), base * CFrame.new(0, 0.3, 0.4), C.concrete, Enum.Material.Concrete)
		backWall(m, base, d)
		tree(m, base * CFrame.new(-10, 0.4, 20), true)
		tree(m, base * CFrame.new(12, 0.4, 24), false)
		bench(m, base * CFrame.new(-8, 0.4, 6))
		bench(m, base * CFrame.new(8, 0.4, 6))
		pyeongsang(m, base * CFrame.new(2, 0.4, 16))
		planter(m, base * CFrame.new(-18, 0.4, 4))
		planter(m, base * CFrame.new(18, 0.4, 4))
	else
		-- 남쪽 가운데: 노점 거리 (노점 두 개·평상·나무)
		part(m, "Yard", Vector3.new(WIDTH, 0.3, d), base * CFrame.new(0, 0.15, d / 2), hex("B9A27E"), Enum.Material.Cobblestone)
		backWall(m, base, d)
		stall(m, base * CFrame.new(-10, 0.3, 6), C.red, "호떡")
		stall(m, base * CFrame.new(10, 0.3, 6), C.teal, "뻥튀기")
		pyeongsang(m, base * CFrame.new(0, 0.3, 20))
		tree(m, base * CFrame.new(-15, 0.3, 30), false)
		tree(m, base * CFrame.new(15, 0.3, 30), true)
		planter(m, base * CFrame.new(0, 0.3, 4))
	end
	m.Parent = root
end

root.Parent = alley
local n = 0
for _, x in ipairs(root:GetDescendants()) do
	if x:IsA("BasePart") then
		n += 1
	end
end
return "Alley.Fill1258 부품 " .. n .. "개"
