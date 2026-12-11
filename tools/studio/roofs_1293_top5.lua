-- 1293 추가 (사용자 "5단계 가계에 튀어나온 부분도 각 지붕에 맞춰서 변형"): 5단계 지붕 위 초록 물결 장식판(Cube.106)
-- 편집 모드에서 실행 (여러 번 돌려도 됨). roofs_1293.lua 뒤에 돌림. 가져온 glb 필요 없음. 장소 저장 안 함.
--   원래 판 = 속성 RoofOrig (기본 지붕일 때만 보임). 새 모양은 Stage5_Roof1~4 안, 속성 Top5 = true
--   1~3번: 낮은 솟을지붕 = 4단계 옆 건물 지붕 메시(골 간격이 본 지붕과 같음) 4장 이음 + 3단계 용마루 3개 + 나무 벽 (MatGroup wood.001)
--          나무 띠(Trim에 붙은 용마루 나무)는 새 나무 벽 안에 들어감
--   4번: 난간과 같은 흰 벽·갓돌의 낮은 옥탑 (나무 받침 SignBase는 없앰)
local SS = game:GetService("ServerStorage")
local A = SS.Assets
local V3 = Vector3.new
local R = A.Roofs1293
local CREAM, LEDGE, GREEN = Color3.fromHex("E6E3D8"), Color3.fromHex("D2CEC2"), Color3.fromHex("6FAE8C")
local wood = Color3.fromHex("B87338") -- 그림 없는 나무 부품의 기본 색 (나무 색을 고르면 바뀜)
local X0, X1, ZC = -22.35, 25.6, 4.51 -- 솟을지붕 폭 (옛 나무 띠 -21.96..25.14를 덮음), 용마루 자리
local Y0, SY, HZ = 23.15, 0.8, 2.95 -- 처마 높이, 높이 배율, 처마까지 깊이
local WALL, YB = 2.25, 21.5 -- 나무 벽 반폭, 벽 바닥 (본 지붕 속)

local orig = A.Store1230_Stage5:FindFirstChild("Cube.106", true)
local bk = SS.Backup_1293_Roofs.Stage5
if not bk:FindFirstChild("Cube.106") then
	orig:Clone().Parent = bk
	for k = 1, 4 do -- 바꾸기 전 지붕 모델
		local c = R["Stage5_Roof" .. k]:Clone()
		c.Name = "Stage5_Roof" .. k .. "_beforeTop"
		c.Parent = SS.Backup_1293_Roofs
	end
end
orig:SetAttribute("RoofOrig", true)

local function add(p, m, name, group)
	p.Name = name
	p.Anchored = true
	p:SetAttribute("Top5", true)
	p:SetAttribute("MatGroup", group)
	p.Parent = m
	return p
end
local function box(m, name, a, b, color, group, class)
	local p = Instance.new(class or "Part")
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Material, p.Color = Enum.Material.SmoothPlastic, color
	p.Size, p.CFrame = b - a, CFrame.new((a + b) / 2)
	return add(p, m, name, group)
end

local s3apex = 14.44 + (15.97 - 14.44) / (5.93 - 2.24) * (5.93 - 1.785) -- 3단계 용마루 꼭대기 (나무 윗면)
local SLOPE = (14.27 - 11.93) / (5.14 - 0.09)
local SZ = HZ / (5.52 - 0.09)
local APEX = Y0 + SY * (5.52 - 0.09) * SLOPE
local EDGE = { 0.22, 0.50, 0.40 } -- 메시 옆 끝 띠 폭 (이웃 장과 겹침)

for k = 1, 3 do
	local m = R["Stage5_Roof" .. k]
	for _, d in ipairs(m:GetChildren()) do
		if d:GetAttribute("Top5") then
			d:Destroy()
		end
	end
	-- 지붕면: n장을 띠만큼 겹쳐 폭에 맞춤
	local src = R["Stage4_Roof" .. k]
	local f = src["Roof" .. k .. "_AnnexF"]
	local w0, e, n = f.Size.X, EDGE[k], 4
	local sx = (X1 - X0) / (w0 + (n - 1) * (w0 - e))
	for side, nm in pairs({ [-1] = "AnnexF", [1] = "AnnexB" }) do
		local s = src["Roof" .. k .. "_" .. nm]
		for i = 0, n - 1 do
			local p = s:Clone()
			p.Size = V3(s.Size.X * sx, s.Size.Y * SY, s.Size.Z * SZ)
			p.CFrame = CFrame.new(X0 + sx * (w0 / 2 + i * (w0 - e)), Y0 + SY * (s.Position.Y - 11.93), ZC + SZ * (s.Position.Z - 5.52))
			p.CanCollide = true
			add(p, m, "Top_" .. nm, "roof")
		end
	end
	-- 용마루
	local c = R["Stage3_Roof" .. k]["Roof" .. k .. "_Cap"]
	local L = (X1 - X0 + 0.1) / 3
	for i = 0, 2 do
		local p = c:Clone()
		p.Size = V3(c.Size.X, c.Size.Y, L)
		p.CFrame = CFrame.new(X0 - 0.05 + L * (i + 0.5), APEX + (c.Position.Y - s3apex) - 0.06, ZC) * CFrame.Angles(0, math.rad(90), 0)
		p.CanCollide = false
		add(p, m, "Top_Cap", "roof")
	end
	-- 나무 벽 + 지붕 속(세모) + 처마 밑 널
	local a, b = X0 + 0.35, X1 - 0.35
	local slope = (APEX - Y0) / HZ
	local yw = APEX - slope * WALL
	box(m, "Top_Wall", V3(a, YB, ZC - WALL), V3(b, yw - 0.02, ZC + WALL), wood, "wood.001")
	for _, sg in ipairs({ -1, 1 }) do
		local p = box(m, "Top_Gable", V3(a, yw - 0.02, 0), V3(b, APEX - 0.03, WALL), wood, "wood.001", "WedgePart")
		-- WedgePart: 높은 쪽 = +Z(뒤)
		p.CFrame = CFrame.new((a + b) / 2, p.Position.Y, ZC + sg * WALL / 2) * CFrame.Angles(0, sg > 0 and math.pi or 0, 0)
		local dir = V3(0, -slope, sg).Unit
		local len = HZ / dir.Z * sg
		local q = box(m, "Top_Eave", V3(0, 0, 0), V3(1, 1, 1), wood, "wood.001")
		q.Size = V3(X1 - X0 - 0.06, 0.16, len)
		local up = V3(0, math.abs(dir.Z), sg * math.abs(dir.Y))
		q.CFrame = CFrame.fromMatrix(V3((X0 + X1) / 2, APEX, ZC) + dir * len / 2 - up * 0.08, V3(1, 0, 0), up)
	end
end

-- 4번: 낮은 옥탑
local m = R.Stage5_Roof4
for _, d in ipairs(m:GetChildren()) do
	if d:GetAttribute("Top5") or d.Name == "SignBase" then
		d:Destroy()
	end
end
local function ring(name, x0, x1, z0, z1, y0, y1, t, color)
	box(m, name, V3(x0, y0, z0), V3(x1, y1, z0 + t), color).CanCollide = name == "Top_Wall"
	box(m, name, V3(x0, y0, z1 - t), V3(x1, y1, z1), color).CanCollide = name == "Top_Wall"
	box(m, name, V3(x0, y0, z0 + t), V3(x0 + t, y1, z1 - t), color).CanCollide = name == "Top_Wall"
	box(m, name, V3(x1 - t, y0, z0 + t), V3(x1, y1, z1 - t), color).CanCollide = name == "Top_Wall"
end
local hx0, hx1, hz0, hz1, yd, yt = -13, 20, 5.2, 13.2, 21.4, 25.2
ring("Top_Wall", hx0, hx1, hz0, hz1, yd, yt, 0.6, CREAM)
ring("Top_Coping", hx0 - 0.15, hx1 + 0.15, hz0 - 0.15, hz1 + 0.15, yt, yt + 0.28, 0.9, LEDGE)
box(m, "Top_Deck", V3(hx0 + 0.6, yt - 0.75, hz0 + 0.6), V3(hx1 - 0.6, yt - 0.45, hz1 - 0.6), GREEN, "roof")
return "ok apex " .. APEX
