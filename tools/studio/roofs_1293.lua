-- 1293 지붕 (사용자 "추천하는 걸로 변경하고 4가지 지붕 스타일 개인 부지 가게에도 적용할 수 있도록 해")
-- 편집 모드에서 실행 (여러 번 돌려도 됨). 장소 저장 안 함. DATA = tools/studio/roofs_1293_data.lua 내용.
--   1) 개인 부지 가게 템플릿 3·4·5단계의 원래 지붕 부품(윗면 + 나무 테두리)에 속성 RoofOrig = true (1단계 작업대·2단계 파라솔은 지붕 없음)
--   2) ServerStorage.Assets.Roofs1293.Stage<n>_Roof<k>: 피벗 = 단계 모델과 같은 바닥 가운데, 앞 -Z
--      k 1~3 = 가져온 메시(경사면마다 하나, MatGroup "roof") + 원래 나무 테두리 복제(MatGroup "wood.001" 그대로, 나무 색을 따라감)
--      k 4   = Part 옥상: 바닥판만 MatGroup "roof", 난간·물탱크는 칠하지 않음 (속성 RoofPart)
--   3) 마을 슈퍼(1 회색)·문방구(2 파랑): 윗면 부품만 새 메시로 (에셋 + 편집 미리보기). 원래 부품은 Backup_1293_Roofs
-- 2026-12-11: 가져온 원본(Backup_1293_Roofs.Imported)은 다 놓은 뒤 지움. 1~3번·마을 지붕을 새로 만들려면 glb를 다시 가져온다.
-- 메시는 레퍼런스/roofs_1293/dalgona_roofs_1293.glb (tools/blender/roofs_1293.py)를 가져온 뒤에 있으면 놓고, 없으면 4번만 만듦.
local DATA = DATA or require(script.roofs_1293_data) -- execute_luau로 돌릴 때는 위에 DATA 표를 붙여 넣음

local SS = game:GetService("ServerStorage")
local A = SS.Assets
local V3 = Vector3.new
local HEX = { Color3.fromHex("BDB6A8"), Color3.fromHex("6F93B5"), Color3.fromHex("D9756A"), Color3.fromHex("6FAE8C") }
local CREAM, LEDGE, TANK, TANK2 = Color3.fromHex("E6E3D8"), Color3.fromHex("D2CEC2"), Color3.fromHex("E8C45E"), Color3.fromHex("CFA945")
local ORIG = {
	[3] = { ["Cube.036"] = 1, ["Cube.0362"] = 1, ["Cube.0372"] = 1, ["Cube.03722"] = 1 },
	[4] = { ["Cube.0552"] = 1, ["Cube.05522"] = 1, ["Cube.054"] = 1, ["Cube.0542"] = 1 },
	[5] = { ["Cube.103"] = 1, ["Cube.1032"] = 1, ["Cube.104"] = 1, ["Cube.1042"] = 1 },
}

local backup = SS:FindFirstChild("Backup_1293_Roofs")
if not backup then
	backup = Instance.new("Folder")
	backup.Name = "Backup_1293_Roofs"
	for n = 3, 5 do
		local f = Instance.new("Model")
		f.Name = "Stage" .. n
		for _, d in ipairs(A["Store1230_Stage" .. n]:GetDescendants()) do
			if d:IsA("MeshPart") and ORIG[n][d.Name] then
				d:Clone().Parent = f
			end
		end
		f.Parent = backup
	end
	backup.Parent = SS
end

-- 1) 원래 지붕 표시
local marked = {}
for n = 3, 5 do
	marked[n] = {}
	for _, d in ipairs(A["Store1230_Stage" .. n]:GetDescendants()) do
		if d:IsA("MeshPart") and ORIG[n][d.Name] then
			d:SetAttribute("RoofOrig", true)
			table.insert(marked[n], d)
		end
	end
end

-- 가져온 메시 찾기 (이름 R1293_<건물>_<번호>_<부분>)
local store = backup:FindFirstChild("Imported")
local src = {}
local function collect(root)
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("MeshPart") then
			local key = d.Name:match("^R1293_%w+_%d_%w+") or (d.Parent and d.Parent.Name:match("^R1293_%w+_%d_%w+"))
			if key then
				src[key] = src[key] or d
			end
		end
	end
end
if not store then
	for _, c in ipairs(workspace:GetChildren()) do
		if c:IsA("Model") and not c:FindFirstChildOfClass("Humanoid") then
			for _, d in ipairs(c:GetDescendants()) do
				if d.Name:match("^R1293_") then
					c.Name = "Imported"
					c.Parent = backup
					store = c
					break
				end
			end
		end
		if store then
			break
		end
	end
end
if store then
	collect(store)
end

local function meshes(b, k, pivot, parent, group)
	local n = 0
	for _, e in ipairs(DATA) do
		if e.b == b and e.k == k then
			local s = src[e.name]
			if s then
				local p = s:Clone()
				p:ClearAllChildren()
				p.Name = "Roof" .. k .. "_" .. e.part
				p.Anchored, p.CanCollide = true, e.part ~= "Cap"
				p.CollisionFidelity = Enum.CollisionFidelity.Hull
				p.TextureID = ""
				p.Material, p.Color = Enum.Material.SmoothPlastic, HEX[k]
				p.CastShadow = true
				p.Size = e.s
				p.CFrame = pivot * CFrame.new(e.c)
				if group then
					p:SetAttribute("MatGroup", "roof")
				end
				p:SetAttribute("Roof1293", k)
				p.Parent = parent
				n += 1
			end
		end
	end
	return n
end

-- 2) 개인 부지 가게 지붕
local old = A:FindFirstChild("Roofs1293")
local R = Instance.new("Folder")
R.Name = "Roofs1293"

local function box(m, name, a, b, color, o)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide = true, not (o and o.nocol)
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Material, p.Color = Enum.Material.SmoothPlastic, color
	p.Size = V3(math.abs(b.X - a.X), math.abs(b.Y - a.Y), math.abs(b.Z - a.Z))
	p.CFrame = CFrame.new((a + b) / 2)
	if o and o.roof then
		p:SetAttribute("MatGroup", "roof")
	end
	p:SetAttribute("RoofPart", name)
	p.Parent = m
	return p
end
-- 네모 띠 (x0..x1, z0..z1 바깥 크기, 두께 t)
local function ring(m, name, x0, x1, z0, z1, y0, y1, t, color, o)
	box(m, name, V3(x0, y0, z0), V3(x1, y1, z0 + t), color, o)
	box(m, name, V3(x0, y0, z1 - t), V3(x1, y1, z1), color, o)
	box(m, name, V3(x0, y0, z0 + t), V3(x0 + t, y1, z1 - t), color, o)
	box(m, name, V3(x1 - t, y0, z0 + t), V3(x1, y1, z1 - t), color, o)
end
-- 옥상 한 채: y0 = 천장, yd = 초록 바닥, yt = 난간 위
local function flat(m, x0, x1, z0, z1, y0, yd, yt)
	ring(m, "Parapet", x0, x1, z0, z1, y0, yt, 0.6, CREAM)
	ring(m, "Coping", x0 - 0.15, x1 + 0.15, z0 - 0.15, z1 + 0.15, yt, yt + 0.28, 0.9, LEDGE, { nocol = true })
	ring(m, "Ledge", x0 - 0.12, x1 + 0.12, z0 - 0.12, z1 + 0.12, y0, y0 + 0.35, 0.4, LEDGE, { nocol = true })
	box(m, "Ceiling", V3(x0 + 0.6, y0, z0 + 0.6), V3(x1 - 0.6, y0 + 0.3, z1 - 0.6), CREAM)
	box(m, "Deck", V3(x0 + 0.6, yd - 0.3, z0 + 0.6), V3(x1 - 0.6, yd, z1 - 0.6), HEX[4], { roof = true })
end
local function cyl(m, name, x, z, y0, y1, d, color, o)
	local p = box(m, name, V3(-1, -1, -1), V3(1, 1, 1), color, o)
	p.Shape = Enum.PartType.Cylinder
	p.Size = V3(y1 - y0, d, d)
	p.CFrame = CFrame.new(x, (y0 + y1) / 2, z) * CFrame.Angles(0, 0, math.rad(90))
	return p
end
local function tank(m, x, z, y, d, h)
	for _, q in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
		local cx, cz = x + q[1] * d * 0.28, z + q[2] * d * 0.28
		box(m, "TankFoot", V3(cx - 0.3, y, cz - 0.3), V3(cx + 0.3, y + 0.5, cz + 0.3), LEDGE, { nocol = true })
	end
	cyl(m, "Tank", x, z, y + 0.5, y + 0.5 + h, d, TANK)
	for _, f in ipairs({ 0.04, 0.36, 0.68 }) do
		cyl(m, "TankRib", x, z, y + 0.5 + h * f, y + 0.5 + h * f + 0.16, d + 0.16, TANK2, { nocol = true })
	end
	cyl(m, "TankLid", x, z, y + 0.5 + h, y + 0.62 + h, d + 0.2, TANK2, { nocol = true })
	cyl(m, "TankLid", x, z, y + 0.62 + h, y + 0.85 + h, d * 0.42, TANK2, { nocol = true })
end

local FLAT = {
	[3] = function(m)
		flat(m, -9.2, 5.6, -4.95, 8.9, 13.1, 15.4, 15.95)
		tank(m, 3.2, 6.4, 15.4, 2.6, 2.4)
		-- 옆 칸: 벽이 기운 채라 경사 그대로 두고 초록 칠 (나무 테두리 복제 위에)
		local q = { V3(9.60, 11.08, 0), V3(7.17, 11.65, 0), V3(4.75, 12.80, 0) }
		for i = 1, 2 do
			local a, b = q[i], q[i + 1]
			local dir = (b - a).Unit
			local p = box(m, "AnnexDeck", V3(0, 0, 0), V3(1, 1, 1), HEX[4], { roof = true })
			p.Size = V3((b - a).Magnitude + 0.06, 0.25, 10.86)
			local up = V3(-dir.Y, dir.X, 0)
			if up.Y < 0 then
				up = -up
			end
			p.CFrame = CFrame.fromMatrix((a + b) / 2 + up * 0.125 + V3(0, 0, 3.23), dir * -1, up)
		end
	end,
	[4] = function(m)
		flat(m, -6.4, 17.1, -7.7, 10.5, 13.05, 17.4, 18.0)
		flat(m, -17.3, -6.0, 0.5, 10.5, 12.2, 13.2, 13.75)
		tank(m, 13.2, 6.6, 17.4, 3.2, 2.9)
	end,
	[5] = function(m)
		flat(m, -17.2, 28.7, -7.03, 15.75, 16.45, 21.45, 22.1)
		flat(m, -29.8, -16.9, -6.4, 15.9, 15.8, 22.1, 22.75)
		-- 초록 큰 간판판(Cube.106) 아래 나무 받침 (원래 지붕 용마루에 붙어 있던 것)
		box(m, "SignBase", V3(-21.96, 21.4, 4.14), V3(25.14, 24.42, 4.88), Color3.fromHex("B87338")):SetAttribute("MatGroup", "wood.001") -- 나무 색을 따라감
		tank(m, 21.6, -1.2, 21.45, 3.8, 3.3)
	end,
}

local report = {}
for n = 3, 5 do
	for k = 1, 4 do
		local m = Instance.new("Model")
		m.Name = string.format("Stage%d_Roof%d", n, k)
		local cnt = 0
		if k == 4 then
			FLAT[n](m)
			if n == 3 then
				for _, d in ipairs(marked[3]) do
					if d.Name == "Cube.0372" then
						local c = d:Clone()
						c:SetAttribute("RoofOrig", nil)
						c.Name = "Trim"
						c.Parent = m
					end
				end
			end
			cnt = #m:GetChildren()
		else
			cnt = meshes("Stage" .. n, k, CFrame.new(), m, true)
			if cnt > 0 then
				for _, d in ipairs(marked[n]) do
					if d:GetAttribute("MatGroup") == "wood.001" then
						local c = d:Clone()
						c:SetAttribute("RoofOrig", nil)
						c.Name = "Trim"
						c.Parent = m
					end
				end
			end
		end
		m.WorldPivot = CFrame.new()
		m:SetAttribute("Stage", n)
		m:SetAttribute("Roof", k)
		local prev = old and old:FindFirstChild(m.Name)
		if cnt > 0 then
			m.Parent = R
		elseif prev then -- 가져온 메시가 없으면 이미 만든 지붕을 그대로 둠
			prev.Parent = R
		end
		table.insert(report, m.Name .. "=" .. cnt)
	end
end
if old then
	old:Destroy()
end
R.Parent = A

-- 3) 마을 슈퍼·문방구 (메시가 있을 때만)
local function village(model, b, k, tops, keep)
	local holder = Instance.new("Model")
	holder.Name = "Roof1293"
	holder:SetAttribute("Roof1293", k)
	local n = meshes(b, k, model:GetPivot(), holder, false)
	if n == 0 then
		return n -- 가져온 메시가 없으면 지금 지붕을 그대로 둠
	end
	local prev = model:FindFirstChild("Roof1293")
	if prev then
		prev:Destroy()
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("MeshPart") and tops[d.Name] and not d:GetAttribute("Roof1293") then
			if keep then
				d:SetAttribute("From1293", d.Parent:GetFullName())
				d.Parent = backup
			else
				d:Destroy()
			end
		end
	end
	local pv = model:GetPivot()
	holder.Parent = model
	if not model.PrimaryPart then
		model.WorldPivot = pv
	end
	return n
end
local MT, ST = { ["Cube.286"] = 1, ["Cube.2672"] = 1 }, { ["Cube.1642"] = 1 }
table.insert(report, "market " .. village(A.VillageMarket1259, "Market", 1, MT, true))
table.insert(report, "stationery " .. village(A.VillageStationery1260, "Stationery", 2, ST, true))
local ep = workspace.DalgonaVillage:FindFirstChild("EditPreview")
if ep then
	for name, q in pairs({ VillageMarket = { "Market", 1, MT }, VillageStationery = { "Stationery", 2, ST } }) do
		local v = ep:FindFirstChild(name)
		local bl = v and v:FindFirstChild("Building")
		if bl then
			table.insert(report, "preview " .. name .. " " .. village(bl, q[1], q[2], q[3], false))
		end
	end
end
print("[1293] " .. table.concat(report, ", "))
return table.concat(report, ", ")
