-- 1289 광장 C (사용자 확정: 정자나무 쉼터 + 버스 정류장 + 재활용 화분 + 덤 3개 "덤은 다 넣어")
-- Studio 편집 모드 execute_luau로 실행. 순서:
--   1) 사용자가 레퍼런스\plaza_1289\import\P89_*.glb 10개를 Workspace에 가져옴 (Model "Scene"마다 MeshPart <glb>_<재질>)
--   2) 이 스크립트: 가져온 것 → ServerStorage.Assets.Plaza1289.<glb> (기준점 = glb 원점, 색·재질·충돌), 원본은 Backup_1289_Plaza.Imported
--   3) 광장 옛 부품(가운데 화단·둥근 벤치·화분 6·꽃) → ServerStorage.Backup_1289_Plaza, 새 것은 DalgonaVillage.Plaza.Plaza1289
--   4) 문방구 문 앞 가로등(Streetlight1286_4, 옛 (-40,855)) → 문 옆 (-50,859), 팔은 광장(-Z) 쪽
-- 좌표표·색은 레퍼런스\plaza_1289\IMPORT_1289.md. 다시 돌리면 Plaza1289를 새로 놓음 (에셋은 있으면 그대로 씀).

local SS = game:GetService("ServerStorage")
local V = workspace:WaitForChild("DalgonaVillage")
local plaza = V:WaitForChild("Plaza")
local out = {}

-- glb 만든 값 (_report.json): 원점 = 상자 가운데에서 (−cx, 아래 −min_z, −cy) 만큼 (Roblox X = −Blender X, Z = Blender Y)
local REPORT = {
	P89_StoneRing = { cx = 0.08, cy = -0.09, minz = -0.15 },
	P89_Pyeongsang = { cx = 0, cy = 0, minz = 0 },
	P89_RubberBasin = { cx = 0, cy = 0, minz = 0 },
	P89_BusShelter = { cx = 0.53, cy = -0.02, minz = 0 },
	P89_FoamBox = { cx = 0.04, cy = 0, minz = 0 },
	P89_CanPots = { cx = 0.05, cy = 0, minz = 0 },
	P89_SmallBasin = { cx = 0, cy = 0, minz = 0 },
	P89_Geumjul = { cx = 0.01, cy = 0, minz = -0.45 },
	P89_Sabang = { cx = 0, cy = 0.76, minz = 0 },
	P89_MarketStall = { cx = -1.15, cy = 1.2, minz = 0 },
}

local PAL = {
	Red = "D9534A", RedDark = "B8423B", Wood = "C77533", WoodDark = "9B5C2A", Cream = "D9BC82", Sage = "6F8975",
	Sky = "85A1B8", Coral = "E57E6A", Rose = "BA535D", Pink = "F2B8C6", HotPink = "E46FA0", White = "FFF4E0", Yellow = "E8B84A",
	StoneLight = "D9D0C0", StoneMid = "BDB4A4", StoneDark = "A39A8C", Grass = "8FA86E", Leaf = "7FA56A", LeafLight = "A9C98A", Soil = "6B4A33",
	Foam = "F4F1EA", CanBlue = "6E8FB5", CanYellow = "E2A23A", Straw = "CDAE6E", Paper = "FFFFFF", Chalk = "FFFDF6", Mint = "A8D5C2",
	Butter = "F6DE8D", Lilac = "C9B3E6",
}

-- 충돌: 걸을 수 있는 몸체만. 꽃·잎·덤불·방석·금줄·사방치기·좌판은 끔
local SOLID = {
	P89_StoneRing = { StoneLight = "Hull", StoneMid = "Hull", StoneDark = "Hull", Grass = "Hull" },
	P89_Pyeongsang = { Wood = "Box", WoodDark = "Box" },
	P89_RubberBasin = { Red = "Hull", RedDark = "Hull" },
	P89_BusShelter = { Cream = "Box", Wood = "Default", WoodDark = "Box", StoneMid = "Box", StoneDark = "Box", Sage = "Box" },
	P89_FoamBox = { Foam = "Box" },
	P89_CanPots = { CanBlue = "Hull", CanYellow = "Hull" },
	P89_SmallBasin = { Red = "Hull", RedDark = "Hull" },
}

-- 1) 에셋 만들기
local A = SS.Assets
local lib = A:FindFirstChild("Plaza1289")
if not lib then
	local imported = {}
	for _, m in ipairs(workspace:GetChildren()) do
		if m:IsA("Model") then
			local mp = m:FindFirstChildWhichIsA("MeshPart", true)
			local name = mp and mp.Name:match("^(P89_%a+)_")
			if name and REPORT[name] then imported[name] = m end
		end
	end
	for name in pairs(REPORT) do assert(imported[name], "가져온 glb 없음: " .. name) end
	lib = Instance.new("Folder")
	lib.Name = "Plaza1289"
	lib:SetAttribute("Note", "1289 광장 C (레퍼런스/plaza_1289, gen89.py). 기준점 = glb 원점(바닥 가운데), 앞 -Z. tools/studio/plaza_1289.lua")
	local bk = SS:FindFirstChild("Backup_1289_Plaza") or Instance.new("Folder")
	bk.Name = "Backup_1289_Plaza"
	bk.Parent = SS
	local impF = Instance.new("Folder")
	impF.Name = "Imported"
	impF.Parent = bk
	for name, info in pairs(REPORT) do
		local src = imported[name]
		local cf, sz = src:GetBoundingBox()
		local origin = Vector3.new(cf.X + info.cx, cf.Y - sz.Y / 2 - info.minz, cf.Z - info.cy)
		local m = Instance.new("Model")
		m.Name = name
		for _, d in ipairs(src:GetDescendants()) do
			if d:IsA("MeshPart") then
				local p = d:Clone()
				for _, c in ipairs(p:GetChildren()) do c:Destroy() end
				local mat = p.Name:sub(#name + 2)
				p.Name = mat
				p.Anchored = true
				p.Color = Color3.fromHex(PAL[mat] or "FFFFFF")
				p.Material = mat:match("^Stone") and Enum.Material.Slate or Enum.Material.SmoothPlastic
				local fid = SOLID[name] and SOLID[name][mat]
				p.CanCollide = fid ~= nil
				p.CanTouch = false
				p.CastShadow = not (name == "P89_Sabang")
				if fid then p.CollisionFidelity = Enum.CollisionFidelity[fid] end
				p.CFrame = CFrame.new(p.Position - origin) * (p.CFrame - p.Position)
				p.Parent = m
			end
		end
		m.WorldPivot = CFrame.new()
		m.Parent = lib
		src.Parent = impF
	end
	-- 버스 정류장 노선판 글씨 (뒷벽 Sky 판 앞면, 판 x -1.5~1.5 · y 4.86~5.96 · 앞면 z 1.39)
	local bus = lib.P89_BusShelter
	local board = Instance.new("Part")
	board.Name = "RouteText"
	board.Size = Vector3.new(3, 1.1, 0.02)
	board.CFrame = CFrame.new(0, 5.41, 1.37)
	board.Transparency = 1
	board.Anchored = true
	board.CanCollide = false
	board.CanQuery = false
	board.CanTouch = false
	board.Parent = bus
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Front
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 60
	g.LightInfluence = 1
	g.Parent = board
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Text = "달고나 골목"
	t.Font = Enum.Font.GothamBold
	t.TextScaled = true
	t.TextColor3 = Color3.fromHex("FFF4E0")
	t.Parent = g
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.12, 0) pad.PaddingBottom = UDim.new(0.12, 0)
	pad.PaddingLeft = UDim.new(0.06, 0) pad.PaddingRight = UDim.new(0.06, 0)
	pad.Parent = t
	lib.Parent = A
	table.insert(out, "에셋 Plaza1289 만듦")
end

-- 2) 옛 광장 부품 빼기
local bk = SS:FindFirstChild("Backup_1289_Plaza") or Instance.new("Folder")
bk.Name = "Backup_1289_Plaza"
bk.Parent = SS
local oldF = bk:FindFirstChild("PlazaParts") or Instance.new("Folder")
oldF.Name = "PlazaParts"
oldF.Parent = bk
local POTS = { Vector2.new(48, 830), Vector2.new(-48, 830), Vector2.new(48, 750), Vector2.new(-48, 750), Vector2.new(18, 612), Vector2.new(-18, 612) }
local CENTER = Vector2.new(0, 790)
local moved = {}
for _, c in ipairs(plaza:GetChildren()) do
	if c:IsA("BasePart") then
		local p2 = Vector2.new(c.Position.X, c.Position.Z)
		local go = false
		if c.Name == "FlowerBed" or c.Name == "BenchRing" or c.Name == "Planter" or c.Name == "PlanterSoil" or c.Name == "Leaf" then
			go = true
		elseif c.Name == "BenchSeat" and (p2 - CENTER).Magnitude < 1 then
			go = true
		elseif c.Name == "Flower" then
			if (p2 - CENTER).Magnitude < 12.5 then go = true end
			for _, q in ipairs(POTS) do if (p2 - q).Magnitude < 5 then go = true end end
		end
		if go then
			moved[c.Name] = (moved[c.Name] or 0) + 1
			c.Parent = oldF
		end
	end
end
local mt = {}
for k, n in pairs(moved) do table.insert(mt, k .. "=" .. n) end
table.sort(mt)
table.insert(out, "뺌: " .. table.concat(mt, " "))

-- 3) 놓기 (좌표표 그대로, 돌림 = Y축 °)
local PLACE = {
	{ "P89_StoneRing", 0.09, 0, 789.97, 0 },
	{ "P89_Pyeongsang", 15.5, 0, 790, 90 }, { "P89_Pyeongsang", -15.5, 0, 790, -90 },
	{ "P89_RubberBasin", 48, 0, 830, 0 }, { "P89_RubberBasin", -48, 0, 830, 0 },
	{ "P89_RubberBasin", 48, 0, 750, 0 }, { "P89_RubberBasin", -48, 0, 750, 0 },
	{ "P89_RubberBasin", 18, 0, 612, 0 }, { "P89_RubberBasin", -18, 0, 612, 0 },
	{ "P89_BusShelter", 26, 0, 557, 0 },
	{ "P89_SmallBasin", 33.5, 0, 558, 0 }, { "P89_SmallBasin", 82, 0, 868, 0 },
	{ "P89_FoamBox", 36.0, 0, 561.5, 0 }, { "P89_FoamBox", 80, 0, 712, 90 },
	{ "P89_FoamBox", -80, 0, 712, -90 }, { "P89_FoamBox", -82, 0, 868, 0 },
	{ "P89_CanPots", 33.0, 0, 554.5, 0 }, { "P89_CanPots", 80, 0, 716.5, 90 },
	{ "P89_CanPots", -80, 0, 707.5, -90 }, { "P89_CanPots", -79, 0, 868, 0 },
	{ "P89_Geumjul", 0.09, 4.0, 789.97, 0 },
	{ "P89_Sabang", 0, 0.12, 660, 0 },
	-- 좌판: 표 (±40,724)는 손님 길(Spots CustomerExit3 (34,720)·CustomerSpawn6 (-34,720)) 바로 옆이라 6·10 바깥쪽으로, 여전히 광장 가운데를 봄
	{ "P89_MarketStall", 46, 0, 734, 140 }, { "P89_MarketStall", -46, 0, 734, 220 },
}
local old = plaza:FindFirstChild("Plaza1289")
if old then old:Destroy() end
local F = Instance.new("Model")
F.Name = "Plaza1289"
F:SetAttribute("Note", "1289 광장 C. tools/studio/plaza_1289.lua, 에셋 ServerStorage.Assets.Plaza1289")
-- 바닥 높이: 광장 돌 0.25 · 안쪽 0.3 · 풀 0.05라 y 0이면 조금 묻힘 → 축대·금줄 말고는 실제 바닥 위에 (사방치기는 +0.02)
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { V:FindFirstChild("Ground") or V }
for i, r in ipairs(PLACE) do
	local m = lib[r[1]]:Clone()
	m.Name = string.format("%02d_%s", i, r[1]:sub(5))
	local y = r[3]
	if r[1] ~= "P89_StoneRing" and r[1] ~= "P89_Geumjul" then
		local hit = workspace:Raycast(Vector3.new(r[2], 20, r[4]), Vector3.new(0, -40, 0), rp)
		y = (hit and hit.Position.Y or 0) + (r[1] == "P89_Sabang" and 0.02 or 0)
	end
	m:PivotTo(CFrame.new(r[2], y, r[4]) * CFrame.Angles(0, math.rad(r[5]), 0))
	m.Parent = F
end
F.Parent = plaza
table.insert(out, "놓음 " .. #PLACE)

-- 4) 문방구 문 앞 가로등 → 문 옆
local lamp = plaza:FindFirstChild("Streetlight1286_4")
if lamp then
	lamp:SetAttribute("Moved1289From", Vector3.new(-40, 0, 855))
	lamp:PivotTo(CFrame.lookAt(Vector3.new(-50, 0, 859), Vector3.new(-50, 0, 800)))
	table.insert(out, "가로등4 → (-50,859)")
end

-- 5) 겹침 검사 (땅·광장 바닥·같은 모델 빼고)
local ex = { F }
for _, n in ipairs({ "Ground" }) do if V:FindFirstChild(n) then table.insert(ex, V[n]) end end
local op = OverlapParams.new()
op.FilterType = Enum.RaycastFilterType.Exclude
op.FilterDescendantsInstances = ex
local hits = {}
for _, m in ipairs(F:GetChildren()) do
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") and p.CanCollide then
			for _, b in ipairs(workspace:GetPartsInPart(p, op)) do
				local top = b
				while top.Parent and top.Parent ~= workspace and top.Parent ~= V and top.Parent ~= plaza do top = top.Parent end
				hits[m.Name .. " ↔ " .. top:GetFullName()] = true
			end
		end
	end
end
local ht = {}
for k in pairs(hits) do table.insert(ht, k) end
table.sort(ht)
table.insert(out, "겹침 " .. #ht .. (#ht > 0 and (":\n  " .. table.concat(ht, "\n  ")) or ""))
return table.concat(out, "\n")
