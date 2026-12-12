-- 마을 학교 계단 (사용자 사진, 2026-12-13): tools/blender/school_stairs.py → 레퍼런스/school_stairs/dalgona_school_stairs.glb
-- 사용: Studio 편집 화면에서 glb를 가져와 Workspace.Scene(S1_*, S2_* MeshPart)이 생긴 뒤 이 코드를 Command Bar / MCP로 실행.
--   1) 예전 Part 계단 (DalgonaVillage.North.Stair1*·Stair2*) → ServerStorage.Backup_1307_Stairs
--   2) 메시를 DalgonaVillage.North.SchoolStairs.Flight1/2 에 놓음 (보기만, 충돌 끔)
--   3) 밟는 판정 = 투명 Part (단 16개·비탈길·옆벽+난간·가운데 난간)
-- 치수는 school_stairs.py와 같아야 함 (RISE_N, LANDING, X_*, RAIL_H, WALL_H).
local SS = game:GetService("ServerStorage")
local V = workspace.DalgonaVillage
local N = V.North
local scene = workspace:FindFirstChild("Scene")
assert(scene and scene:FindFirstChild("S1_Concrete", true), "Workspace.Scene (가져온 계단 glb)가 없음")

local RISE_N, LANDING = 16, 6.0
local X_STEP0, X_STEP1, X_RAMP0, X_RAMP1 = -8.6, 2.6, 2.6, 8.6
local W_IN, W_OUT, X_MID = 8.6, 9.6, -3.0
local RAIL_H, WALL_H, WALL_RAIL = 2.8, 1.1, 2.2
local BLOCK_H = 5.5 -- 난간·옆벽 판정 높이 (단 코 위): 보이는 난간(2.8)보다 높아야 사람이 넘어 올라가지 못함
local BLACK = "rbxassetid://102025617009158" -- 금속 아님 (가져오기가 흰 금속 그림을 넣는 때가 있음)

-- 계단 자리 (예전 Part 계단과 같은 곳: 첫 단 앞 바닥 가운데)
local FLIGHTS = {
	{ pre = "S1_", name = "Flight1", origin = Vector3.new(0.4912, 1.14, 871.2), H = 14, R = 48 },
	{ pre = "S2_", name = "Flight2", origin = Vector3.new(0.4912, 15.14, 929.2), H = 14, R = 54 },
}

-- 1) 예전 계단 백업
local bk = SS:FindFirstChild("Backup_1307_Stairs")
if not bk then
	bk = Instance.new("Folder")
	bk.Name = "Backup_1307_Stairs"
	bk:SetAttribute("From", "Workspace.DalgonaVillage.North")
	bk.Parent = SS
end
for _, c in ipairs(N:GetChildren()) do
	if c.Name:match("^Stair[12]") then
		c.Parent = bk
	end
end
local old = N:FindFirstChild("SchoolStairs")
if old then old:Destroy() end
local root = Instance.new("Model")
root.Name = "SchoolStairs"

local function slab(parent, name, a, b, w, h, x)
	-- a, b = (z, y) 로컬 두 점: 윗변이 a→b 선, 아래로 h 두께, 폭 w, 가운데 x
	local d = b - a
	local L = d.Magnitude
	local ang = math.atan2(d.Y, d.X)
	local mid = (a + b) / 2
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Transparency = 1
	p.CanTouch = false
	p.CastShadow = false
	p.Size = Vector3.new(w, h, L)
	-- 로컬: +Z = 올라가는 쪽. X축으로 -ang 돌리면 +Z가 위로 기욺
	p.CFrame = CFrame.new(x, mid.Y, mid.X) * CFrame.Angles(-ang, 0, 0) * CFrame.new(0, -h / 2, 0)
	p.Parent = parent
	return p
end

for _, f in ipairs(FLIGHTS) do
	local m = Instance.new("Model")
	m.Name = f.name
	m.Parent = root
	local H, R = f.H, f.R
	local T = (R - LANDING) / (RISE_N - 1)
	local r = H / RISE_N
	local O = CFrame.new(f.origin)
	-- 가져온 메시: Concrete 상자 = x ±9.6, y 0..H+WALL_H, z 0..R → 그 바닥 앞 가운데를 기준으로 옮김
	local con = scene:FindFirstChild(f.pre .. "Concrete", true)
	local srcOrigin = con.Position - Vector3.new(0, con.Size.Y / 2, con.Size.Z / 2)
	local vis = Instance.new("Model")
	vis.Name = "Mesh"
	vis.Parent = m
	for _, mp in ipairs(scene:GetDescendants()) do
		if mp:IsA("MeshPart") and mp.Name:sub(1, 3) == f.pre then
			local rel = mp.Position - srcOrigin
			mp.Anchored = true
			mp.CanCollide = false
			mp.CanTouch = false
			mp.CanQuery = false
			mp.CollisionFidelity = Enum.CollisionFidelity.Box
			mp.CFrame = O * CFrame.new(rel) * (mp.CFrame - mp.Position)
			mp.Name = mp.Name:sub(4)
			local sa = mp:FindFirstChildOfClass("SurfaceAppearance")
			if sa and mp.Name ~= "Steel" then
				sa.MetalnessMap = BLACK
			end
			mp.Parent = vis
		end
	end
	-- 3) 밟는 판정
	local walk = Instance.new("Folder")
	walk.Name = "Walk"
	walk.Parent = m
	local fronts, z = {}, 0
	for k = 1, RISE_N do
		local d = (k == 8) and LANDING or ((k == RISE_N) and (R - z) or T)
		fronts[k] = { z, k * r }
		local p = Instance.new("Part")
		p.Name = "Step" .. k
		p.Anchored = true
		p.Transparency = 1
		p.CanTouch = false
		p.CastShadow = false
		p.Size = Vector3.new(X_STEP1 - X_STEP0, k * r, d)
		p.CFrame = O * CFrame.new((X_STEP0 + X_STEP1) / 2, k * r / 2, z + d / 2)
		p.Parent = walk
		z += d
	end
	local function W(name, a, b, w, h, x)
		local p = slab(walk, name, a, b, w, h, x)
		p.CFrame = O * p.CFrame
	end
	W("Ramp", Vector2.new(0, 0), Vector2.new(R, H), X_RAMP1 - X_RAMP0, 2, (X_RAMP0 + X_RAMP1) / 2)
	for i, x in ipairs({ -(W_IN + W_OUT) / 2, (W_IN + W_OUT) / 2 }) do
		local top = WALL_H + BLOCK_H
		W("Wall" .. i, Vector2.new(0, top), Vector2.new(R, H + top), W_OUT - W_IN, top + 2, x)
	end
	local nose = {
		Vector2.new(0, r), Vector2.new(fronts[8][1], fronts[8][2]), Vector2.new(fronts[9][1] - T, fronts[8][2]),
		Vector2.new(fronts[16][1], fronts[16][2]), Vector2.new(math.min(fronts[16][1] + T * 0.6, R - 0.3), fronts[16][2]),
	}
	for i = 1, #nose - 1 do
		local up = Vector2.new(0, BLOCK_H)
		W("MidRail" .. i, nose[i] + up, nose[i + 1] + up, 0.35, BLOCK_H, X_MID)
	end
end
root.Parent = N
scene:Destroy()
return "ok"
