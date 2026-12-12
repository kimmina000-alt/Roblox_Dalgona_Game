-- 마을 개인 부지 돌담 1310 (사용자: 경계 후보 1번 돌담, 앞쪽은 열어 둠). Studio 편집 모드, MCP execute_luau 로 실행
-- 준비: 레퍼런스/village_walls/dalgona_wall_stone.glb 를 3D 가져오기 → Workspace.Scene.W1_Stone (14 스터드 한 토막, X 방향)
-- 하는 일:
--   1) Plot1~6 의 나무 울타리(FenceRail·FencePost) → ServerStorage.Backup_1310_Fence.Plot<i>
--   2) 부지 바닥(Plot<i>.Pad) 기준 로컬 (앞 -Z = 광장): 양옆 x ±38.5 (z -26 ~ 77.2), 뒤 z 77.2 는 x ±16 ~ ±38.5
--      (가운데 32칸 = 납품 트럭 후진 길, 트럭 길 TruckRoad 는 z 78~90) → DalgonaVillage.StoneWalls1310.Walls<i>
--      한 줄을 14 스터드 안팎 토막으로 나눠 이어 붙임 (토막 길이에 맞춰 X 늘림), 메시는 보기만 (충돌 끔)
--   3) 걷기 판정 = 줄마다 투명 Part WallBlock (높이 5.5: 걸어서 못 넘음, 점프로는 넘음)
local SS = game:GetService("ServerStorage")
local V = workspace.DalgonaVillage
local src = workspace.Scene:FindFirstChild("W1_Stone", true)
local H, T = src.Size.Y, src.Size.Z
local sa = src:FindFirstChildWhichIsA("SurfaceAppearance")
if sa then
	sa.MetalnessMap = "rbxassetid://102025617009158"
end
src.Anchored = true
src.CanCollide = false
src.CanTouch = false
src.CanQuery = false
src.CollisionFidelity = Enum.CollisionFidelity.Box
local bk = SS:FindFirstChild("Backup_1310_Fence") or Instance.new("Folder", SS)
bk.Name = "Backup_1310_Fence"
local root = V:FindFirstChild("StoneWalls1310")
if root then
	root:Destroy()
end
root = Instance.new("Model")
root.Name = "StoneWalls1310"
local tmpl = src:Clone()
tmpl.Name = "WallStone"
local LINES = { { -38.5, -26, -38.5, 77.2 }, { 38.5, -26, 38.5, 77.2 }, { -38.5, 77.2, -16, 77.2 }, { 16, 77.2, 38.5, 77.2 } }
for i = 1, 6 do
	local plot = V.Plots["Plot" .. i]
	local f = bk:FindFirstChild(plot.Name) or Instance.new("Folder", bk)
	f.Name = plot.Name
	for _, c in ipairs(plot:GetChildren()) do
		if c.Name == "FenceRail" or c.Name == "FencePost" then
			c.Parent = f
		end
	end
	local F = plot.Pad.CFrame * CFrame.new(0, -0.2, 0)
	local g = Instance.new("Model")
	g.Name = "Walls" .. i
	g.Parent = root
	local w = Instance.new("Folder")
	w.Name = "Walk"
	w.Parent = g
	for _, L in ipairs(LINES) do
		local a, b = Vector3.new(L[1], 0, L[2]), Vector3.new(L[3], 0, L[4])
		local len = (b - a).Magnitude
		local d = (b - a).Unit
		local n = math.max(1, math.floor(len / 14 + 0.5))
		local l = len / n
		for k = 0, n - 1 do
			local m = tmpl:Clone()
			m.Size = Vector3.new(l + 0.3, H, T)
			m.CFrame = F * CFrame.fromMatrix(a + d * ((k + 0.5) * l) + Vector3.new(0, H / 2, 0), d, Vector3.yAxis)
			m.Parent = g
		end
		local bp = Instance.new("Part")
		bp.Name = "WallBlock"
		bp.Anchored = true
		bp.Transparency = 1
		bp.CanTouch = false
		bp.CastShadow = false
		bp.Size = Vector3.new(len + T, 5.5, T)
		bp.CFrame = F * CFrame.fromMatrix((a + b) / 2 + Vector3.new(0, 2.75, 0), d, Vector3.yAxis)
		bp.Parent = w
	end
end
root.Parent = V
workspace.Scene:Destroy()
