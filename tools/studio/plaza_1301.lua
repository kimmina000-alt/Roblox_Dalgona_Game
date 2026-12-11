-- 1301 광장 ① 흙 마당 장터 (사용자 결정 2026-12-12: 1안, 흙 마당 반지름 62, 화단 꽃 섞어 심기, 고무대야 먼 곳용 판)
-- 설계: docs/PLAZA_DESIGN_1301.md (docs/plaza-design-1301 eba7340). Studio 편집 모드 execute_luau로 실행. 장소 저장 안 함.
-- 순서:
--   1) 사용자가 레퍼런스\plaza_1301\PZ01_*.glb 4개 + 레퍼런스\rubber_basin\dalgona_rubber_basins.glb 를 Workspace에 가져옴
--   2) 이 스크립트: 가져온 것 → ServerStorage.Assets.Plaza1301 (기준점 = glb 원점 = 바닥 가운데, 앞 -Z), 원본은 Backup_1301_Plaza.Imported
--   3) 지금 광장(DalgonaVillage.Plaza, Ground.PlazaRing/Inner) → Backup_1301_Plaza.Before (처음 한 번 통째 복제)
--   4) 빼기: P89 대야 4 (±48,830)(±48,750), 바닥 원 PlazaRing·PlazaInner (흙 마당 아래라 안 보임 → 백업으로)
--   5) 옮기기: 반달 안 벤치 2 (±22,728) → 게시판 옆 (±24,813), 장날 좌판 2 (±46,734) → 노점 자리 (±42,742) (둘 다 나무를 봄)
--   6) 놓기: 흙 마당 1, 회색 블록 길 6 (부지 Entry1~6 → 마당), 네모 화단 4, 새 고무대야 8 → DalgonaVillage.Plaza.Plaza1301
--   7) 1302 광장 가운데 (사용자: "화단 보류. 광장 가운데 2번 참고해서 구현할 것" — 참고 사진 2021 경북매일 마을 입구 느티나무와 의자):
--      옛 가운데 (P89 막돌 축대·평상 2·금줄, 부품 벚나무 CenterTree) → Removed, 새 정자나무 + 낮은 막돌 턱 + 둘레 자리 (CENTER 고른 안)
--      화단 PZ01_Planter*는 보류 (PLANTERS = false면 가져오지 않아도 되고 놓지 않음)
-- 다시 돌리면 Plaza1301을 새로 놓음 (에셋·백업은 있으면 그대로 씀, 옮긴 것은 속성 Moved1301From 으로 다시 안 옮김).

local SS = game:GetService("ServerStorage")
local V = workspace:WaitForChild("DalgonaVillage")
local plaza = V:WaitForChild("Plaza")
local ground = V:FindFirstChild("Ground")
local spots = V:WaitForChild("Spots")
local out = {}
local function say(s) table.insert(out, s) end

local TREE = Vector3.new(0.09, 0, 789.97)
local YARD_R = 62
local PLANTERS = false -- 1302: 화단 보류 (파일·커밋만 남김)
-- 1302 가운데 안: 1 = 느티나무 + 낮은 막돌 턱 + 따로 놓인 벤치 6 (사진 그대로, 추천) / 2 = 느티나무 + 둘레 원형 의자 / 3 = 벚나무 + 둘레 원형 의자
local CENTER = { "PZ02_Zelkova", "PZ02_StoneRingLow", "PZ02_Benches" }

-- glb 만든 값 (_report.json): 상자 가운데 (Blender x,y), 바닥 min_z
local REPORT = {
	PZ01_PlanterL = { cx = 0, cy = 0, minz = 0 },
	PZ01_PlanterS = { cx = 0, cy = 0, minz = 0 },
	PZ01_Yard = { cx = 0.119, cy = -0.134, minz = 0 },
	PZ01_BlockSwatch = { cx = 0, cy = 0, minz = 0.02 },
	-- 1302 (레퍼런스\plaza_1302\_report_1302.json: 상자 가운데 x·y, 바닥 min z)
	PZ02_Zelkova = { cx = -0.678, cy = -0.353, minz = -0.3 },
	PZ02_Cherry = { cx = 0.292, cy = 0.835, minz = -0.3 },
	PZ02_StoneRingLow = { cx = -0.024, cy = 0.007, minz = -0.02 },
	PZ02_StoneRing = { cx = -0.01, cy = -0.002, minz = -0.022 },
	PZ02_Benches = { cx = 0.0, cy = -2.725, minz = -0.012 },
	PZ02_RingBench = { cx = 0.0, cy = -0.83, minz = -0.005 },
}
-- 꼭 가져와야 하는 것 (화단은 PLANTERS일 때만)
local NEED = { PZ01_Yard = true, PZ01_BlockSwatch = true }
if PLANTERS then NEED.PZ01_PlanterL, NEED.PZ01_PlanterS = true, true end
for _, n in ipairs(CENTER) do NEED[n] = true end
-- 고무대야 먼 곳용: Tub 상자 가운데 - 원점 (Blender x,y) (1298 basins_parts.txt). 가져오면 X가 거울처럼 뒤집히지만 대야는 거의 대칭이라 그대로 씀
local BASIN_TUB = { { 0, -0.020 }, { 0, -0.051 }, { 0, 0 }, { 0, 0 }, { 0, 0 } }

-- 화단 v2 (실제 자료 조사 뒤): 벽 BrickWall·턱 Cap·흙 Soil은 그림(흰색 그대로), 잎·꽃은 한 장짜리라 DoubleSided
local TEXTURED = { BrickWall = true, Cap = true, Soil = true }
local PAL = {
	Stem = "6E8F4E", Leaf = "6F9A5A", LeafDark = "4F7A45", LeafLight = "8DB36C",
	Salvia = "C7322E", Cockscomb = "9E2342", Balsam = "E987A8", BalsamDeep = "D2557E", Yellow = "E8B84A", White = "F4EFE2",
}
-- 1302 가운데 색 (plaza_1302_center.py PAL과 같음, 귀여움 먼저: 밝은 잎·주황 원목 = DESIGN_CONCEPT 나무 #C77533)
local PAL02 = {
	Bark = { "9C8775", "Wood" }, BarkDark = { "7A6858", "Wood" }, CherryBark = { "6E4E3E", "Wood" },
	Leaf = { "7FA35E", "SmoothPlastic" }, LeafDark = { "5E8A4C", "SmoothPlastic" }, LeafLight = { "A3C27A", "SmoothPlastic" },
	Blossom = { "F4C3D0", "SmoothPlastic" }, BlossomDeep = { "E79DB3", "SmoothPlastic" },
	StoneLight = { "D2C8B6", "Slate" }, StoneMid = { "B9AE9B", "Slate" }, StoneDark = { "9F9482", "Slate" }, Grass = { "8FA86E", "Grass" },
	Wood = { "C77533", "Wood" }, WoodDark = { "9B5C2A", "Wood" }, Iron = { "4A4744", "Metal" }, Mortar = { "A59C8C", "Concrete" },
}
-- 충돌: 줄기·돌 턱·의자만 (모양 그대로 Default: 둘레 고리라 Box·Hull이면 가운데가 막힘). 잎·꽃은 끔
local SOLID02 = { Bark = true, CherryBark = true, StoneLight = true, StoneMid = true, StoneDark = true, Grass = true, Wood = true, WoodDark = true, Iron = true, Mortar = true }

---------------------------------------------------------------- 1) 에셋
local A = SS.Assets
local bk = SS:FindFirstChild("Backup_1301_Plaza")
if not bk then
	bk = Instance.new("Folder")
	bk.Name = "Backup_1301_Plaza"
	bk.Parent = SS
end
local function moveOrigin(m, origin)
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") then
			p.CFrame = CFrame.new(p.Position - origin) * (p.CFrame - p.Position)
		end
	end
	m.WorldPivot = CFrame.new()
end
local lib = A:FindFirstChild("Plaza1301")
-- (1301 에셋을 1302 전에 이미 만들었으면 CENTER가 없으니 ServerStorage.Assets.Plaza1301을 지우고 다시 가져와 돌림)
if lib then for _, n in ipairs(CENTER) do assert(lib:FindFirstChild(n), "Assets.Plaza1301에 " .. n .. " 없음: 지우고 glb를 다시 가져와 돌리기") end end
if not lib then
	local imp = bk:FindFirstChild("Imported") or Instance.new("Folder")
	imp.Name = "Imported"
	imp.Parent = bk
	lib = Instance.new("Folder")
	lib.Name = "Plaza1301"
	lib:SetAttribute("Note", "1301 광장 흙 마당 장터. tools/blender/plaza_1301.py, tools/studio/plaza_1301.lua. 기준점 = 바닥 가운데, 앞 -Z")
	local found, basinSrc = {}, nil
	for _, m in ipairs(workspace:GetChildren()) do
		if m:IsA("Model") then
			local mp = m:FindFirstChildWhichIsA("MeshPart", true)
			local name = mp and mp.Name:match("^(PZ01_%a+)_")
			if name == nil and mp then name = mp.Name:match("^(PZ02_%a+)_") end
			if name and REPORT[name] then
				found[name] = m
			elseif m:FindFirstChild("Basin1_Far_Tub", true) then
				basinSrc = m
			end
		end
	end
	for name in pairs(NEED) do assert(found[name], "가져온 glb 없음: " .. name) end
	assert(basinSrc, "가져온 고무대야 glb 없음 (Basin1_Far_Tub)")
	for name, info in pairs(REPORT) do
		local src = found[name]
		if not src then continue end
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
				p.CanTouch = false
				if TEXTURED[mat] then
					p.Color = Color3.new(1, 1, 1)
				elseif PAL[mat] then
					p.Color = Color3.fromHex(PAL[mat])
					p.DoubleSided = true
					p.CastShadow = mat ~= "Yellow" and mat ~= "White"
				end
				p.Material = Enum.Material.SmoothPlastic
				p.CanCollide = mat == "BrickWall" or mat == "Cap"
				if p.CanCollide then p.CollisionFidelity = Enum.CollisionFidelity.Box end
				if name:find("^PZ02_") then
					local c = PAL02[mat]
					if c then
						p.Color = Color3.fromHex(c[1])
						p.Material = Enum.Material[c[2]]
					end
					p.CanCollide = SOLID02[mat] == true
					p.CollisionFidelity = Enum.CollisionFidelity.Default
					p.DoubleSided = false
					p.CastShadow = true
				end
				if name == "PZ01_Yard" or name == "PZ01_BlockSwatch" then
					p.CanCollide = false
					p.CastShadow = false
					p.Color = Color3.new(1, 1, 1)
				end
				p.Parent = m
			end
		end
		moveOrigin(m, origin)
		m.Parent = lib
		src.Parent = imp
	end
	-- 고무대야 먼 곳용 5개: Basin<k>_Far_Tub/Soil/Plant → Model RubberBasin<k>
	for k = 1, 5 do
		local tub = basinSrc:FindFirstChild("Basin" .. k .. "_Far_Tub", true)
		assert(tub, "Basin" .. k .. "_Far_Tub 없음")
		local off = BASIN_TUB[k]
		local origin = Vector3.new(tub.Position.X + off[1], tub.Position.Y - tub.Size.Y / 2, tub.Position.Z - off[2])
		local m = Instance.new("Model")
		m.Name = "RubberBasin" .. k
		for _, part in ipairs({ "Tub", "Soil", "Plant" }) do
			local s = basinSrc:FindFirstChild("Basin" .. k .. "_Far_" .. part, true)
			if s then
				local p = s:Clone()
				p.Name = part
				p.Anchored = true
				p.CanTouch = false
				p.CanCollide = part == "Tub"
				if part == "Tub" then p.CollisionFidelity = Enum.CollisionFidelity.Box end
				-- 3D 세션 안내: 가져온 SurfaceAppearance의 MetalnessMap이 흰 그림이면 하늘을 비춰 회색 → 검정 그림으로 (대야는 금속 아님)
				for _, sa in ipairs(p:GetDescendants()) do
					if sa:IsA("SurfaceAppearance") then sa.MetalnessMap = "rbxassetid://102025617009158" end
				end
				if part == "Plant" then
					p.DoubleSided = true
					p.CastShadow = true
				end
				p.Parent = m
			end
		end
		moveOrigin(m, origin)
		m.Parent = lib
	end
	basinSrc.Parent = imp
	lib.Parent = A
	say("에셋 Plaza1301 만듦")
end

---------------------------------------------------------------- 2) 백업
if not bk:FindFirstChild("Before") then
	local f = Instance.new("Folder")
	f.Name = "Before"
	plaza:Clone().Parent = f
	if ground then
		for _, n in ipairs({ "PlazaStone", "PlazaRing", "PlazaInner" }) do
			local g = ground:FindFirstChild(n)
			if g then g:Clone().Parent = f end
		end
	end
	f.Parent = bk
	say("백업 Backup_1301_Plaza.Before")
end
local removed = bk:FindFirstChild("Removed") or Instance.new("Folder")
removed.Name = "Removed"
removed.Parent = bk

---------------------------------------------------------------- 3) 빼기
local function xz(v) return Vector2.new(v.X, v.Z) end
local function posOf(x)
	if x:IsA("Model") then return x:GetPivot().Position end
	return x.Position
end
local p89 = plaza:FindFirstChild("Plaza1289")
local gone = 0
if p89 then
	for _, m in ipairs(p89:GetChildren()) do
		if m.Name:find("RubberBasin") then
			local q = xz(posOf(m))
			for _, t in ipairs({ Vector2.new(48, 830), Vector2.new(-48, 830), Vector2.new(48, 750), Vector2.new(-48, 750) }) do
				if (q - t).Magnitude < 3 then
					m.Parent = removed
					gone += 1
					break
				end
			end
		end
	end
end
-- 1302: 옛 가운데 (P89 막돌 축대·평상·금줄, 부품 벚나무 CenterTree, 나무 둘레 12 안의 줄기·꽃 덩어리)
if p89 then
	for _, m in ipairs(p89:GetChildren()) do
		if m.Name:find("StoneRing") or m.Name:find("Pyeongsang") or m.Name:find("Geumjul") then
			m.Parent = removed
			gone += 1
		end
	end
end
for _, c in ipairs(plaza:GetChildren()) do
	if c.Name == "CenterTree" or ((c:IsA("BasePart") or c:IsA("Model")) and (c.Name == "Trunk" or c.Name:find("^Blossom")) and (xz(posOf(c)) - xz(TREE)).Magnitude < 12) then
		c.Parent = removed
		gone += 1
	end
end
if ground then
	for _, n in ipairs({ "PlazaRing", "PlazaInner" }) do
		local g = ground:FindFirstChild(n)
		if g then
			g.Parent = removed
			gone += 1
		end
	end
end
say("뺌 " .. gone)

---------------------------------------------------------------- 4) 옮기기 (벤치 2, 좌판 2)
local function moveGroup(items, from, to, look)
	-- items: 한 무리 (Part·Model). from 가운데에서 to로, 앞(-Z)이 look을 보게 (원래 돌림은 버리고 새로)
	local m = Instance.new("Model")
	local parents = {}
	for _, it in ipairs(items) do
		parents[it] = it.Parent
		it.Parent = m
	end
	local cf = m:GetBoundingBox()
	local base = Vector3.new(from.X, 0, from.Y)
	local r = select(2, cf:ToEulerAnglesYXZ())
	m.WorldPivot = CFrame.new(base) * CFrame.Angles(0, r, 0)
	local dst = Vector3.new(to.X, 0, to.Y)
	local face = (Vector3.new(look.X, 0, look.Y) - dst).Unit
	-- 원래 무리의 앞 방향을 유지할 수 없으니: 원래 무리가 나무를 보던 각도 차이를 그대로 옮김
	local was = (Vector3.new(TREE.X, 0, TREE.Z) - base).Unit
	local turn = math.atan2(-face.X, -face.Z) - math.atan2(-was.X, -was.Z)
	m:PivotTo(CFrame.new(dst) * CFrame.Angles(0, turn, 0) * (CFrame.new(base):Inverse() * m.WorldPivot))
	for _, it in ipairs(items) do
		it.Parent = parents[it]
		if it:IsA("BasePart") or it:IsA("Model") then it:SetAttribute("Moved1301From", Vector3.new(from.X, 0, from.Y)) end
	end
	m:Destroy()
end
local function near(root, at, r, pat)
	local list = {}
	for _, c in ipairs(root:GetChildren()) do
		if (c:IsA("BasePart") or c:IsA("Model")) and c.Name:find(pat) and not c:GetAttribute("Moved1301From") then
			if (xz(posOf(c)) - at).Magnitude < r then table.insert(list, c) end
		end
	end
	return list
end
for _, s in ipairs({ 1, -1 }) do
	local from, to = Vector2.new(22 * s, 728), Vector2.new(24 * s, 813)
	local b = near(plaza, from, 5, "Bench")
	if #b > 0 then
		moveGroup(b, from, to, Vector2.new(TREE.X, TREE.Z))
		say(("벤치 (%d,728) → (%d,813) 부품 %d"):format(22 * s, 24 * s, #b))
	else
		say(("벤치 (%d,728) 못 찾음 (이미 옮겼거나 이름 다름)"):format(22 * s))
	end
	if p89 then
		local st = near(p89, Vector2.new(46 * s, 734), 3, "MarketStall")
		if #st > 0 then
			moveGroup(st, Vector2.new(46 * s, 734), Vector2.new(42 * s, 742), Vector2.new(TREE.X, TREE.Z))
			say(("좌판 (%d,734) → (%d,742)"):format(46 * s, 42 * s))
		end
	end
end

---------------------------------------------------------------- 5) 놓기
local old = plaza:FindFirstChild("Plaza1301")
if old then old:Destroy() end
local F = Instance.new("Model")
F.Name = "Plaza1301"
F:SetAttribute("Note", "1301 흙 마당 장터. tools/studio/plaza_1301.lua, 에셋 ServerStorage.Assets.Plaza1301")
F.Parent = plaza

local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { ground or V }
local function groundY(x, z)
	local hit = workspace:Raycast(Vector3.new(x, 40, z), Vector3.new(0, -80, 0), rp)
	return hit and hit.Position.Y or 0
end

-- 흙 마당: 돌바닥 위 (판 두께 0.1)
local yardY = groundY(TREE.X + 30, TREE.Z) + 0.01
local yard = lib.PZ01_Yard:Clone()
yard.Name = "DirtYard"
yard:PivotTo(CFrame.new(TREE.X, yardY, TREE.Z))
yard.Parent = F
local yardTop = yardY + 0.1

-- 블록 길: Entry → 마당 가장자리 안쪽 2. 부지 1·2·4·5는 x 방향, 3·6은 노점 2·3 사이 (±30.5,735.5)를 향해 비스듬히
local blockTex = lib.PZ01_BlockSwatch:FindFirstChild("Block")
local texId = blockTex and blockTex.TextureID or ""
local function pathPart(a, b, w, y)
	local d = b - a
	local p = Instance.new("Part")
	p.Name = "BlockPath"
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = Color3.fromHex("BAB6AE")
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Size = Vector3.new(w, 0.1, d.Magnitude)
	p.CFrame = CFrame.lookAt(Vector3.new((a.X + b.X) / 2, y - 0.05, (a.Y + b.Y) / 2), Vector3.new(b.X, y - 0.05, b.Y))
	if texId ~= "" then
		local t = Instance.new("Texture")
		t.Face = Enum.NormalId.Top
		t.Texture = texId
		t.StudsPerTileU, t.StudsPerTileV = 8, 8
		t.Parent = p
	end
	return p
end
local paths = 0
for i = 1, 6 do
	local e = spots:FindFirstChild("Entry" .. i)
	if e then
		local a = xz(e.Position)
		local target = (i == 3 or i == 6) and Vector2.new(30.5 * math.sign(a.X), 735.5) or Vector2.new(0, a.Y)
		local dir = (target - a).Unit
		-- 원 (나무, R-2)와 만나는 곳까지
		local c = xz(TREE)
		local f = a - c
		local bq = f:Dot(dir)
		local cq = f:Dot(f) - (YARD_R - 2) ^ 2
		local t = -bq - math.sqrt(math.max(bq * bq - cq, 0))
		local b = a + dir * t
		-- 8 스터드 마디마다 땅 높이 (평평하면 한 장)
		local L = (b - a).Magnitude
		local n = math.max(1, math.ceil(L / 8))
		local ys, lo, hi = {}, math.huge, -math.huge
		for k = 0, n do
			local q = a + dir * (L * k / n)
			local y = groundY(q.X, q.Y)
			ys[k] = y
			lo, hi = math.min(lo, y), math.max(hi, y)
		end
		local folder = Instance.new("Model")
		folder.Name = "BlockPath" .. i
		folder.Parent = F
		if hi - lo < 0.05 then
			pathPart(a, b, 10, math.min(hi + 0.06, yardTop - 0.02)).Parent = folder
		else
			for k = 0, n - 1 do
				local q0, q1 = a + dir * (L * k / n), a + dir * (L * (k + 1) / n + 0.05)
				pathPart(q0, q1, 10, math.max(ys[k], ys[k + 1]) + 0.06).Parent = folder
			end
		end
		paths += 1
	end
end
say("블록 길 " .. paths)

local PLACE = {
	-- 1302 가운데: 나무 줄기 가운데 = TREE, 돌림 0 → 둘레 자리의 빈 북쪽이 게시판 (0,805) 쪽 (glb 앞 -Z = 노점 쪽)
	{ CENTER[2], TREE.X, TREE.Z, 0 }, { CENTER[1], TREE.X, TREE.Z, 0 }, { CENTER[3], TREE.X, TREE.Z, 0 },
	{ "RubberBasin1", 70, 788, 0 }, { "RubberBasin5", 70, 795, 0 },
	{ "RubberBasin4", -70, 788, 0 }, { "RubberBasin3", -70, 795, 0 },
	{ "RubberBasin3", 9, 812, 0 }, { "RubberBasin2", -9, 812, 0 },
	{ "RubberBasin2", 57, 838, 0 }, { "RubberBasin4", -57, 838, 0 },
}
if PLANTERS then
	for _, r in ipairs({ { "PZ01_PlanterL", 64, 849, 0 }, { "PZ01_PlanterL", -64, 849, 0 }, { "PZ01_PlanterS", 26, 707, 180 }, { "PZ01_PlanterS", -26, 707, 180 } }) do
		table.insert(PLACE, r)
	end
end
for i, r in ipairs(PLACE) do
	local m = lib[r[1]]:Clone()
	m.Name = string.format("%02d_%s", i, (r[1]:gsub("^PZ0%d_", "")))
	local inYard = (Vector2.new(r[2], r[3]) - xz(TREE)).Magnitude < YARD_R
	local y = inYard and yardTop or groundY(r[2], r[3])
	-- 대야는 나무 쪽으로 돌려 앞모습이 광장을 보게 (화단은 표 돌림 그대로)
	local cf = CFrame.new(r[2], y, r[3]) * CFrame.Angles(0, math.rad(r[4]), 0)
	if r[1]:find("^RubberBasin") then
		cf = CFrame.lookAt(Vector3.new(r[2], y, r[3]), Vector3.new(TREE.X, y, TREE.Z))
	end
	m:PivotTo(cf)
	m.Parent = F
end
say("놓음 " .. #PLACE)

-- 1302 벤치에 앉는 자리 (Seat, 안 보임): plaza_1302_center.py benches2(R=14.8) 각도·앉는 높이 1.65 그대로.
-- glb 가져오면 Roblox X = −Blender X, Z = Blender Y → 벤치 가운데 (−cos a·R, sin a·R), 앞(밖) = 같은 방향
if CENTER[3] == "PZ02_Benches" then
	local bm = F:FindFirstChild(string.format("%02d_%s", 3, "Benches"))
	local seats = 0
	if bm then
		local base = bm:GetPivot()
		for _, adeg in ipairs({ -150, -110, -70, -30, 30, 150 }) do
			local a = math.rad(adeg)
			local out = Vector3.new(-math.cos(a), 0, math.sin(a))
			local c = out * 14.8 + out * 0.05 + Vector3.new(0, 1.65 + 0.08 + 0.15, 0)
			local st = Instance.new("Seat")
			st.Name = "BenchSeat1302"
			st.Size = Vector3.new(5.2, 0.3, 1.6)
			st.Transparency = 1
			st.Anchored = true
			st.CanCollide = false
			st.CastShadow = false
			st.CFrame = base * CFrame.lookAt(c, c + out)
			st.Parent = bm
			seats += 1
		end
	end
	say("벤치 앉는 자리 " .. seats)
end

---------------------------------------------------------------- 6) 검사: 삼각형 어림·파트 수·겹침
local parts, tris = 0, 0
for _, d in ipairs(F:GetDescendants()) do
	if d:IsA("BasePart") then parts += 1 end
end
say("Plaza1301 파트 " .. parts)
local op = OverlapParams.new()
op.FilterType = Enum.RaycastFilterType.Exclude
op.FilterDescendantsInstances = { F, ground or V, removed }
local hits = {}
for _, m in ipairs(F:GetChildren()) do
	if m.Name ~= "DirtYard" and not m.Name:find("^BlockPath") then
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
end
local ht = {}
for k in pairs(hits) do table.insert(ht, k) end
table.sort(ht)
say("겹침 " .. #ht .. (#ht > 0 and (":\n  " .. table.concat(ht, "\n  ")) or ""))
return table.concat(out, "\n")
