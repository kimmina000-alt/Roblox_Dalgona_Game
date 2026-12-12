-- 묶음 1298 출장 리어카 Blender 메시 조립 (tools/blender/cart_trip.py → 레퍼런스/cart_trip/dalgona_cart.glb).
-- 사용자가 Studio 3D 가져오기로 glb를 넣으면 Workspace.Scene 아래 <이름>_Node 모델들이 생긴다. 이 스크립트를 Edit 모드에서 한 번 돌리면:
--   1. 지금 ServerStorage.Assets.Carts.Cart1 / Cart1Stand 를 ServerStorage.Backup_1298_Cart 로 옮김
--   2. 메시를 기준점(바닥 가운데, 앞 -Z = 손님, 손잡이 +X)에 맞춰 새 Cart1 / Cart1Stand 로 조립
--      - 예전 Cart1의 ItemSpot1~20·DisplayShelf(투명으로)·모델 속성(ToolBoard·ToolBoardSize·Tier) 그대로 (1244 서버 약속)
--      - 충돌 = 투명 상자 Bed (CartService가 프롬프트를 여기에 붙임), 메시는 충돌·Query 끔
--      - 파라솔 천 Fabric DoubleSided, 금속이 아닌 부품의 금속도 그림을 검정으로 (가져오기가 흰 그림을 넣어 천·기둥이 금속처럼 하늘을 비춤)
--      - 1298-2: 간판 없음 (사용자 "달고나랑 뽑기 저 판 자체 삭제"). 파라솔은 처음 높이로, 펼친 파라솔 부품
--        (Fabric·ParasolMetal·ParasolWire·Bulbs)에 속성 HideInMaking = true → 클라이언트 CartMakingHide가 출장지 만들기 화면에서 숨김
--      - 1298-3: 앞 계단은 Step으로 따로 (Board = 윗판·진열 선반, 출장 만들기 화면에서 윗판이 숨지 않게)
--      - 전구 = Neon 공 Bulbs.Bulb1..11 (glb 빛은 Roblox로 안 넘어옴; 자리 = cart_parts.txt, Blender (x,y,z) → Roblox (x,z,y))
--   3. Workspace.Scene 을 지움. 장소 저장은 하지 않는다.
-- 가져온 방향: cart_trip.py가 내보낼 때 X를 뒤집어 두어 Roblox에서 (x, z, y) 그대로. 접은 것은 Roblox x +24 옆에 옴.

local SS = game:GetService("ServerStorage")
local C = SS.Assets.Carts
local scene = workspace:FindFirstChild("Scene")
assert(scene, "Workspace.Scene 없음: dalgona_cart.glb를 먼저 가져와 주세요")

-- 전구 알 자리 (cart_parts.txt, Blender x·y·z)
local BULBS = {
	{ -2.64, 2.60, 6.90 }, { -1.32, 2.60, 6.79 }, { 0.00, 2.60, 6.83 }, { 1.32, 2.60, 7.07 }, { 2.64, 2.60, 7.46 },
	{ -3.30, 2.00, 6.84 }, { -3.30, 0.80, 6.73 }, { -3.30, -0.40, 6.97 },
	{ 3.30, 2.00, 7.55 }, { 3.30, 0.80, 7.48 }, { 3.30, -0.40, 7.75 },
}
local NOT_METAL = { Tyre = true, Fabric = true, Post = true, Wood = true, Board = true, Step = true, ParasolWire = true }
local PARASOL = { Fabric = true, ParasolMetal = true, ParasolWire = true } -- 펼친 리어카에서 만들기 화면 동안 숨길 부품
local BLACK = "rbxassetid://102025617009158" -- 검정(금속도 0) 그림, 1298에 확인

-- 가져온 메시 찾기 + 기준점 (Board: 가로 가운데, Tyre: 바닥·앞뒤 가운데)
local mesh = {}
for _, node in ipairs(scene:GetChildren()) do
	local mp = node:IsA("MeshPart") and node or node:FindFirstChildWhichIsA("MeshPart", true)
	if mp then
		mesh[mp.Name] = mp
	end
end
local function originOf(n)
	local b, t = mesh[n .. "_Board"], mesh[n .. "_Tyre"]
	assert(b and t, n .. " 메시가 없음")
	local tb = t.Position.Y - t.Size.Y / 2
	if n == "Cart1" then
		tb = mesh.Cart1_Frame.Position.Y - mesh.Cart1_Frame.Size.Y / 2
	end
	return Vector3.new(b.Position.X, tb, (mesh[n .. "_Wood"].Position.Z - 0.085)) -- Wood 가운데는 기준보다 +0.085 (뒤 미닫이 문)
end

local bk = SS:FindFirstChild("Backup_1298_Cart") or Instance.new("Folder")
bk.Name = "Backup_1298_Cart"
bk.Parent = SS
local old = { Cart1 = C:FindFirstChild("Cart1"), Cart1Stand = C:FindFirstChild("Cart1Stand") }
-- 예전 Part 리어카(1244)를 기준 자리 원본으로: 백업에 1244판이 있으면 그것을 씀
local markerSrc = bk:FindFirstChild("Cart1") or old.Cart1

local res = {}
for _, n in ipairs({ "Cart1", "Cart1Stand" }) do
	local o = originOf(n)
	local m = Instance.new("Model")
	m.Name = n
	for name, mp in pairs(mesh) do
		if name:sub(1, #n + 1) == n .. "_" and not name:sub(#n + 2):find("_") then
			local p = mp:Clone()
			p.Name = name:sub(#n + 2)
			p.CFrame = mp.CFrame - o
			p.Anchored = true
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
			p.CollisionFidelity = Enum.CollisionFidelity.Box
			p.CastShadow = p.Name:sub(1, 4) ~= "Sign"
			pcall(function()
				p.DoubleSided = (p.Name == "Fabric")
			end)
			local sa = p:FindFirstChildOfClass("SurfaceAppearance")
			if sa and NOT_METAL[p.Name] then
				sa.MetalnessMap = BLACK
			end
			if n == "Cart1" and PARASOL[p.Name] then
				p:SetAttribute("HideInMaking", true)
			end
			p.Parent = m
		end
	end
	local bed = Instance.new("Part")
	bed.Name = "Bed"
	bed.Size = Vector3.new(12, 2.1, 5)
	bed.CFrame = CFrame.new(0, 2.35, 0)
	bed.Transparency = 1
	bed.Anchored = true
	bed.CanCollide = true
	bed.CanTouch = false
	bed.Parent = m
	if n == "Cart1" and markerSrc then
		for _, c in ipairs(markerSrc:GetChildren()) do
			if c.Name:match("^ItemSpot%d+$") then
				c:Clone().Parent = m
			end
		end
		local ds = markerSrc:FindFirstChild("DisplayShelf", true)
		if ds then
			ds = ds:Clone()
			ds.Transparency = 1
			ds.CanCollide = false
			ds.CanQuery = false
			ds.CanTouch = false
			for _, k in ipairs(ds:GetChildren()) do
				k:Destroy()
			end
			ds.Parent = m
		end
		local bf = Instance.new("Folder")
		bf.Name = "Bulbs"
		bf:SetAttribute("HideInMaking", true)
		bf.Parent = m
		for i, b in ipairs(BULBS) do
			local p = Instance.new("Part")
			p.Name = "Bulb" .. i
			p.Shape = Enum.PartType.Ball
			p.Size = Vector3.new(0.34, 0.34, 0.34)
			p.CFrame = CFrame.new(b[1], b[3], b[2])
			p.Material = Enum.Material.Neon
			p.Color = Color3.fromRGB(255, 214, 140)
			p.Anchored = true
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
			p.CastShadow = false
			p.Parent = bf
		end
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 200, 130)
		light.Range = 12
		light.Brightness = 1.2
		light.Parent = bf.Bulb3
	end
	local src = (n == "Cart1") and markerSrc or (bk:FindFirstChild("Cart1Stand") or old.Cart1Stand)
	if src then
		for k, v in pairs(src:GetAttributes()) do
			m:SetAttribute(k, v)
		end
	end
	m.WorldPivot = CFrame.new()
	local _, size = m:GetBoundingBox()
	m:SetAttribute("FootSize", size)
	m:SetAttribute("Note", (n == "Cart1")
		and "리어카 1단계 (1298 Blender 메시 tools/blender/cart_trip.py + tools/studio/cart_1298.lua, 1244 서버 약속 그대로): 출장지·가게 옆 공용. 기준점 바닥 가운데, 앞 -Z = 손님, 손잡이 +X. ItemSpot1~10 = 앞 진열 선반 앞줄(y 3.05), 11~20 = 계단 뒷줄(y 3.55). ToolBoard·ToolBoardSize = 윗판(12×5, 높이 3.4). 충돌 = Bed. 전구 = Bulbs(Neon). 파라솔(Fabric·ParasolMetal·ParasolWire·Bulbs, 속성 HideInMaking)은 출장지 만들기 화면에서 내 화면만 숨김 (CartMakingHide). 간판 없음 (1298-2)"
		or "리어카 1단계 접은 모습 (1298 Blender 메시, 가벼운 판): 가게 옆·마을. 기준점 바닥 가운데, 앞 -Z, 손잡이 +X. 충돌 = Bed")
	-- 백업: 1244판이 아직 백업에 없을 때만 옮기고, 있으면 지금 것(1298 앞판)은 지움
	if old[n] then
		if bk:FindFirstChild(n) then
			old[n]:Destroy()
		else
			old[n].Parent = bk
		end
	end
	m.Parent = C
	table.insert(res, ("%s %d개 부품, 크기 %s"):format(n, #m:GetDescendants(), tostring(size)))
end
scene:Destroy()
return table.concat(res, "\n")
