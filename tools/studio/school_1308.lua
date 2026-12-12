-- 마을 3층 학교 1308 조립 (Studio 편집 모드, MCP execute_luau 로 실행)
-- 준비: 레퍼런스/school/dalgona_school.glb 를 3D 가져오기 → Workspace.Scene (Sch_* 메시 13개)
-- 하는 일:
--   1) 옛 North.School·FlagPole·Flag·SchoolYard → ServerStorage.Backup_1308_School (처음 한 번)
--   2) Scene 을 원점 (0.4912, 31.79, 1040) 으로 옮김 (tools/blender/school.py 원점 = 교사 앞면 가운데 바닥,
--      Blender (x,y,z) → Roblox (-x, z, y) 회전, 거울 없음) → North.School1308.Mesh (있던 Mesh 는 지움)
--   3) 메시는 보기만 (충돌·터치·쿼리 끔), 금속도 그림은 검정, 골대 그물 반투명
--   4) 걷기 판정 = 투명 Part North.School1308.Walk (화단 축대·계단 3곳·교사·탑·현관 기둥·국기봉·소나무 줄기·골대·교문 기둥·화분,
--      화단 앞·옆 벽 위 막 높이 5.5 = 걸어서 못 넘음)
local SS = game:GetService("ServerStorage")
local N = workspace.DalgonaVillage.North
local OX, OY, OZ = 0.4912, 31.79, 1040

local bk = SS:FindFirstChild("Backup_1308_School")
if not bk then
	bk = Instance.new("Folder")
	bk.Name = "Backup_1308_School"
	bk.Parent = SS
end
for _, n in ipairs({ "School", "FlagPole", "Flag", "SchoolYard" }) do
	local o = N:FindFirstChild(n)
	if o then
		o.Parent = bk
	end
end

local M = N:FindFirstChild("School1308")
if not M then
	M = Instance.new("Model")
	M.Name = "School1308"
	M.Parent = N
end

local sc = workspace:FindFirstChild("Scene")
if sc then
	local old = M:FindFirstChild("Mesh")
	if old then
		old:Destroy()
	end
	sc:PivotTo(CFrame.new(OX, OY, OZ) * sc:GetPivot().Rotation)
	local mesh = Instance.new("Model")
	mesh.Name = "Mesh"
	mesh.Parent = M
	for _, p in ipairs(sc:GetDescendants()) do
		if p:IsA("MeshPart") then
			p.Parent = mesh
			p.Anchored = true
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
			p.CollisionFidelity = Enum.CollisionFidelity.Box
			local sa = p:FindFirstChildWhichIsA("SurfaceAppearance")
			if sa then
				sa.MetalnessMap = "rbxassetid://102025617009158" -- 검정 = 금속 아님
			end
			if p.Name == "Sch_Net" then
				p.Transparency = 0.5
			end
			if ({ Sch_Net = 1, Sch_Yard = 1, Sch_Window = 1, Sch_Flag = 1, Sch_Clock = 1 })[p.Name] then
				p.CastShadow = false
			end
		end
	end
	sc:Destroy()
end

local old = M:FindFirstChild("Walk")
if old then
	old:Destroy()
end
local W = Instance.new("Folder")
W.Name = "Walk"
-- Blender 상자 (x0,y0,z0)-(x1,y1,z1) → 투명 Part
local function box(name, x0, y0, z0, x1, y1, z1)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Transparency = 1
	p.CanTouch = false
	p.CastShadow = false
	p.Size = Vector3.new(math.abs(x1 - x0), math.abs(z1 - z0), math.abs(y1 - y0))
	p.Position = Vector3.new(OX - (x0 + x1) / 2, OY + (z0 + z1) / 2, OZ + (y0 + y1) / 2)
	p.Parent = W
end
local YW, ZY, TX, Y0 = -10.6, -2.4, 50, -56.75
local STAIRS = { { -32, 2.6 }, { 0, 4.0 }, { 32, 2.6 } }
local TOP = ZY + 5.5
box("Terrace", -TX, YW + 4, ZY, TX, 19.2, 0)
local xs = { -TX }
for _, s in ipairs(STAIRS) do
	table.insert(xs, s[1] - s[2])
	table.insert(xs, s[1] + s[2])
end
table.insert(xs, TX)
for i = 1, #xs, 2 do
	box("TerraceFront", xs[i], YW, ZY, xs[i + 1], YW + 4, 0.62)
	box("WallBlock", xs[i], YW, 0.62, xs[i + 1], YW + 0.68, TOP)
end
for _, s in ipairs({ -1, 1 }) do
	box("WallBlock", s * TX - 0.3, YW, 0, s * TX + 0.3, 19.2, TOP)
end
for _, s in ipairs(STAIRS) do
	for k = 0, 3 do
		box("Step", s[1] - s[2], YW + k, ZY, s[1] + s[2], YW + k + 1, ZY + 0.6 * (k + 1))
	end
end
box("Building", -48.5, -0.4, 0, 48.5, 16.5, 22)
box("Tower", -6, -2, 0, 6, 16, 30)
for _, px in ipairs({ -8.2, 8.2 }) do
	box("Pillar", px - 0.45, -7.25, 0, px + 0.45, -6.35, 7.6)
end
for _, px in ipairs({ -41, -38, -35 }) do
	box("FlagPole", px - 0.2, -1.4, 0, px + 0.2, -1.0, 17)
end
for _, pp in ipairs({ { -44, -3.0 }, { -26, -2.6 }, { -14, -3.2 }, { 14, -3.0 }, { 24, -2.4 }, { 42, -3.0 }, { -52.5, 6 }, { 52.5, 8 } }) do
	box("PineTrunk", pp[1] - 0.4, pp[2] - 0.4, 0, pp[1] + 0.4, pp[2] + 0.4, 6)
end
for _, s in ipairs({ -1, 1 }) do
	local gx, gy, gw, gh, gd = s * 44, -33, 3.2, 4, 2.4
	for _, yy in ipairs({ gy - gw, gy + gw }) do
		box("GoalPost", gx - 0.15, yy - 0.15, ZY, gx + 0.15, yy + 0.15, ZY + gh)
	end
	local bx = gx + s * gd
	box("GoalBack", math.min(gx, bx), gy - gw - 0.15, ZY, math.max(gx, bx), gy + gw + 0.15, ZY + gh * 0.8)
end
for _, s in ipairs({ -1, 1 }) do
	local gx = s * 11.6
	box("GatePillar", gx - 1.6, Y0 + 0.6, ZY, gx + 1.6, Y0 + 3.4, ZY + 7.3)
end
for _, px in ipairs({ -30, -24, -18, 18, 24, 30 }) do
	box("Pot", px - 1.1, Y0 + 2.9, ZY, px + 1.1, Y0 + 5.1, ZY + 1.5)
end
W.Parent = M
return #W:GetChildren()
