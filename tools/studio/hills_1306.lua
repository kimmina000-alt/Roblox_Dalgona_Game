-- 1306 사용자 "개인부지 주변으로 로블록스 스튜디오에서 지형 만져서 언덕 만들기. 언덕으로 자연스럽게 벽 세워."
-- 달고나 마을(Workspace.DalgonaVillage, 바닥 x ±234 · z 533~1059) 둘레에 Terrain 풀 언덕을 칠함.
--   ① 바깥 언덕: 마을 울타리(x ±231, 남 z 587, 북 z 1056) 바로 밖에서 시작해 완만하게 올라가는 언덕 (동·서 높이 약 30, 북 약 55, 남 = 길 너머 약 22)
--      → 밖(회색 바닥)이 안 보이고, 사람이 못 넘어감 (가장 높은 곳까지 경사 약 25~30°, 꼭대기 뒤는 평평한 풀밭)
--   ② 안쪽 낮은 둔덕: 사용자가 동그라미 친 빈 풀밭 (남동·남서 모서리, 부지 3·6 옆) 높이 약 6, 울타리 쪽으로 바깥 언덕과 이어짐
--   막으면 안 되는 곳은 0으로 둠: 부지·뒷마당·트럭 길(부지 1·2·4·5 = x ±214~226 / 부지 3·6 = z 589~601),
--      입구 길·광장·손님 자리(Spots.CustomerSpawn/Exit), 리어카 자리(Spots.Cart<i>), 정문·스폰(0,589~601), 남쪽 찻길(z 533~551).
-- 나무: 마을 Trees의 나무를 복제해 언덕 위에 몇 그루 (DalgonaVillage.Hills1306).
-- 실행: Studio 편집 화면 MCP execute_luau / Command Bar.  MODE = "paint" | "clear"
--   paint: 칠하기 전 영역을 ServerStorage.Backup_1306_Hills(TerrainRegion)에 저장. clear: 그 백업으로 되돌리고 나무 폴더 지움.
-- 휴대폰: 물 없음, 칸 4스터드, 칠한 칸 약 7만 개(작음). Terrain.Decoration(풀잎)은 끔 추천 (휴대폰 부담·지금 다른 곳에 Terrain 없음).
local MODE = "paint"

local T = workspace.Terrain
local SS = game:GetService("ServerStorage")
local V = workspace:WaitForChild("DalgonaVillage")
local RES = 4
local REGION = Region3.new(Vector3.new(-336, -4, 420), Vector3.new(336, 76, 1172)):ExpandToGrid(RES)
local RMIN = REGION.CFrame.Position - REGION.Size / 2 -- Region3에는 Min/Max가 없음
local RMAX = REGION.CFrame.Position + REGION.Size / 2

if MODE == "clear" then
	local bk = SS:FindFirstChild("Backup_1306_Hills")
	assert(bk and bk:FindFirstChild("Region"), "백업 없음")
	T:FillBlock(REGION.CFrame, REGION.Size, Enum.Material.Air)
	T:PasteRegion(bk.Region, Vector3int16.new(RMIN.X / RES, RMIN.Y / RES, RMIN.Z / RES), true) -- 칸 단위 위치
	local h = V:FindFirstChild("Hills1306"); if h then h:Destroy() end
	if bk:GetAttribute("Decoration") ~= nil then T.Decoration = bk:GetAttribute("Decoration") end
	for _, t in ipairs(V.Trees:GetChildren()) do
		local o = t:GetAttribute("Pivot1306")
		if o then t:PivotTo(o); t:SetAttribute("Pivot1306", nil) end
	end
	return "되돌림 (Terrain 영역 백업으로, 나무 지움)"
end

-- 백업 (처음 한 번)
local bk = SS:FindFirstChild("Backup_1306_Hills")
if not bk then
	bk = Instance.new("Folder"); bk.Name = "Backup_1306_Hills"
	local reg = T:CopyRegion(Region3int16.new(Vector3int16.new(RMIN.X / RES, RMIN.Y / RES, RMIN.Z / RES), Vector3int16.new(RMAX.X / RES - 1, RMAX.Y / RES - 1, RMAX.Z / RES - 1)))
	reg.Name = "Region"; reg.Parent = bk
	bk:SetAttribute("Decoration", T.Decoration)
	bk:SetAttribute("Note", "1306 언덕 칠하기 전 Terrain 영역 (x -336~336, y -4~76, z 420~1172). tools/studio/hills_1306.lua MODE=clear로 되돌림")
	bk.Parent = SS
end

---------------------------------------------------------------- 높이 함수
local X_IN, Z_S, Z_N = 234, 532, 1059 -- 안쪽 사각형 (마을 바닥 + 남쪽 찻길까지)
local function smooth(a, b, t) t = math.clamp((t - a) / (b - a), 0, 1); return t * t * (3 - 2 * t) end
local spots = V.Spots
local KEEP = {} -- 비워 둘 원: {pos, r}
for _, s in ipairs(spots:GetChildren()) do
	if s:IsA("BasePart") then
		local n = s.Name
		if n:find("^Cart%d") then table.insert(KEEP, { Vector2.new(s.Position.X, s.Position.Z), 12 }) end
		if n:find("^Customer") or n:find("^Entry") then table.insert(KEEP, { Vector2.new(s.Position.X, s.Position.Z), 10 }) end
		if n:find("^Truck") then table.insert(KEEP, { Vector2.new(s.Position.X, s.Position.Z), 12 }) end
	end
end
local function keepFactor(x, z)
	local f = 1
	for _, k in ipairs(KEEP) do
		local d = (Vector2.new(x, z) - k[1]).Magnitude
		f = math.min(f, smooth(k[2], k[2] + 8, d))
	end
	return f
end

local function outerH(x, z)
	local dx = math.abs(x) - X_IN
	local dzN = z - Z_N
	local dzS = Z_S - z
	local d = math.max(dx, dzN, dzS)
	if d <= 0 then return 0 end
	-- 쪽마다 높이: 북 55 (3층 학교 y 28 뒤), 동·서 30, 남 22. 모서리는 섞임
	local wN = smooth(-40, 20, dzN)
	local wS = smooth(-40, 20, dzS)
	local top = 30 + wN * 25 - wS * 8
	local rise = smooth(0, 62, d) -- 62스터드에 걸쳐 올라감 (경사 약 25~30°)
	local h = 2 + (top - 2) * rise
	h += (math.noise(x / 46, z / 46, 0.3) * 7 + math.noise(x / 19, z / 19, 1.7) * 2.5) * smooth(4, 30, d) -- 울퉁불퉁 (발치는 매끈)
	return h
end

-- 안쪽 둔덕: 남동·남서 빈 풀밭 (부지 3·6 옆). x 112~222, z 596~694
local function innerH(x, z)
	local ax = math.abs(x)
	if ax < 108 or z > 698 or z < 590 then return 0 end
	local cx, cz, rx, rz = 172, 640, 62, 52
	local e = ((ax - cx) / rx) ^ 2 + ((z - cz) / rz) ^ 2
	local h = 0
	if e < 1 then h = 6.5 * (0.5 + 0.5 * math.cos(math.pi * math.sqrt(e))) end
	-- 울타리 쪽(바깥 언덕)으로 이어지는 낮은 턱
	h = math.max(h, 4 * smooth(200, 230, ax) * smooth(698, 670, z))
	h += math.noise(x / 23, z / 23, 4.1) * 1.2 * math.min(h, 1)
	h *= smooth(108, 124, ax) * smooth(698, 684, z) -- 부지 3·6 · 트럭 길 쪽 가장자리 매끈하게 0
	return h * keepFactor(x, z)
end

local GROUND = 1.2 -- 마을 풀 바닥(Ground.Grass) 윗면
local function height(x, z)
	local ho = outerH(x, z)
	if ho > 0 then return GROUND + ho end
	local hi = innerH(x, z)
	if hi > 0.3 then return GROUND + hi end
	return nil -- 칠 안 함 (마을 바닥 그대로)
end

---------------------------------------------------------------- 칠하기 (WriteVoxels, 칸마다 비율로 매끈한 윗면)
local size = REGION.Size / RES
local nx, ny, nz = size.X, size.Y, size.Z
local y0 = RMIN.Y
local cnt = 0
local ZCH = 24
for z1 = 1, nz, ZCH do
	local z2 = math.min(nz, z1 + ZCH - 1)
	local mats, occ = {}, {}
	for ix = 1, nx do
		mats[ix], occ[ix] = {}, {}
		for iy = 1, ny do
			mats[ix][iy], occ[ix][iy] = {}, {}
		end
	end
	for ix = 1, nx do
		local x = RMIN.X + (ix - 0.5) * RES
		for iz = z1, z2 do
			local z = RMIN.Z + (iz - 0.5) * RES
			local h = height(x, z)
			for iy = 1, ny do
				local yb = y0 + (iy - 1) * RES
				local o = 0
				if h then o = math.clamp((h - yb) / RES, 0, 1) end
				mats[ix][iy][iz - z1 + 1] = o > 0 and Enum.Material.Grass or Enum.Material.Air
				occ[ix][iy][iz - z1 + 1] = o
				if o > 0 then cnt += 1 end
			end
		end
	end
	local r = Region3.new(Vector3.new(RMIN.X, RMIN.Y, RMIN.Z + (z1 - 1) * RES), Vector3.new(RMAX.X, RMAX.Y, RMIN.Z + z2 * RES))
	T:WriteVoxels(r, RES, mats, occ)
	task.wait()
end
T.Decoration = false -- 휴대폰: 풀잎 끔 (사용자 결정 전 미리보기 값)

---------------------------------------------------------------- 나무 (마을 Trees에서 복제)
local old = V:FindFirstChild("Hills1306"); if old then old:Destroy() end
local hills = Instance.new("Model"); hills.Name = "Hills1306"
hills:SetAttribute("Note", "1306 언덕 위 나무 (tools/studio/hills_1306.lua)")
local src = {}
for _, t in ipairs(V.Trees:GetChildren()) do if t:IsA("Model") then table.insert(src, t) end end
local spots2 = {
	{ 262, 640 }, { 270, 720 }, { 258, 800 }, { 274, 880 }, { 262, 960 }, { 268, 1030 },
	{ -262, 680 }, { -270, 760 }, { -258, 840 }, { -274, 920 }, { -262, 1000 },
	{ -150, 1090 }, { -40, 1100 }, { 70, 1092 }, { 170, 1086 },
	{ -170, 505 }, { -60, 500 }, { 60, 506 }, { 175, 500 },
	{ 175, 628 }, { 150, 655 }, { -170, 632 }, { -145, 660 },
}
local rp = RaycastParams.new(); rp.FilterType = Enum.RaycastFilterType.Include; rp.FilterDescendantsInstances = { T }
for i, p in ipairs(spots2) do
	local s = src[(i * 7) % #src + 1]
	local c = s:Clone()
	local hit = workspace:Raycast(Vector3.new(p[1], 120, p[2]), Vector3.new(0, -200, 0), rp)
	if hit then
		local cf, sz = c:GetBoundingBox()
		local base = c:GetPivot().Position.Y - (cf.Y - sz.Y / 2)
		c:PivotTo(CFrame.new(p[1], hit.Position.Y - 0.6 + base, p[2]) * CFrame.Angles(0, math.rad((i * 53) % 360), 0))
		for _, d in ipairs(c:GetDescendants()) do if d:IsA("BasePart") then d.Anchored = true end end
		c.Parent = hills
	else
		c:Destroy()
	end
end
hills.Parent = V
-- 둔덕 위에 원래 있던 마을 나무는 땅 높이로 올림 (원래 자리 = 속성 Pivot1306, clear 때 되돌림)
local lifted = 0
for _, t in ipairs(V.Trees:GetChildren()) do
	if t:IsA("Model") or t:IsA("BasePart") then
		local p = t:GetPivot()
		local hit = workspace:Raycast(Vector3.new(p.X, 120, p.Z), Vector3.new(0, -200, 0), rp)
		if hit and hit.Position.Y > GROUND + 0.3 then
			if t:GetAttribute("Pivot1306") == nil then t:SetAttribute("Pivot1306", p) end
			local orig = t:GetAttribute("Pivot1306")
			t:PivotTo(orig + Vector3.new(0, hit.Position.Y - GROUND - 0.3, 0))
			lifted += 1
		end
	end
end
return ("언덕 칠함: 칸 %d개, 나무 %d그루, 백업 %s"):format(cnt, #hills:GetChildren(), bk:GetFullName())
