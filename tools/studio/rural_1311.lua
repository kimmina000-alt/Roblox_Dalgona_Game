-- 마을 바깥 시골 풍경 1311 조립 (Studio 편집 모드, MCP execute_luau 로 실행)
-- 준비: 레퍼런스/rural/dalgona_rural.glb 를 3D 가져오기 → Workspace.Scene (Rur_* 메시 14개)
-- 하는 일: Scene 원점(= Blender 원점)을 (0.4912, 1.15, 0) 에 놓음 (마을 풀밭 가운데 x 0.49, 풀밭 위 y 1.19, Baseplate 위 y 0)
--   → Workspace.Rural1311 (ModelStreamingMode = Persistent: 스트리밍 반경 256 밖 산·읍내도 보이게), 있던 Rural1311 은 지움.
--   메시는 보기만 (충돌·터치·쿼리 끔), 금속도 그림 검정, 비닐하우스 살짝 투명, 바닥 판들은 그림자 안 냄.
local sc = workspace:FindFirstChild("Scene")
assert(sc, "Workspace.Scene 없음 (glb 먼저 가져오기)")
local old = workspace:FindFirstChild("Rural1311")
if old then
	old:Destroy()
end
sc:PivotTo(CFrame.new(0.4912, 1.15, 0) * sc:GetPivot().Rotation)
local M = Instance.new("Model")
M.Name = "Rural1311"
M:SetAttribute("Note", "1311 마을 바깥 시골 풍경 (tools/blender/rural_map.py → 레퍼런스/rural/dalgona_rural.glb, 조립 tools/studio/rural_1311.lua). 보기만, 충돌 없음")
M.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
for _, p in ipairs(sc:GetDescendants()) do
	if p:IsA("MeshPart") then
		p.Parent = M
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CollisionFidelity = Enum.CollisionFidelity.Box
		local sa = p:FindFirstChildWhichIsA("SurfaceAppearance")
		if sa then
			sa.MetalnessMap = "rbxassetid://102025617009158"
		end
		if p.Name == "Rur_Film" then
			p.Transparency = 0.15
		end
		for _, k in ipairs({ "Ground", "Paddy", "Road", "Field", "Ridge" }) do
			if p.Name:match(k) then
				p.CastShadow = false
			end
		end
	end
end
M.Parent = workspace
sc:Destroy()
return #M:GetChildren()
