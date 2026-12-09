-- 1287 달고나 마을 나무 배치 (2026-12-10, 사용자 "배치안1로 하고 2는 그대로 해.")
-- 기준: 기획 노트 1287-seoul-landscape.md 자리표 (안 1), 서울 조경 원칙
--   벚 KayKit 12 = 광장 양옆 벚꽃길 (03·04·23·24·33~40), 초록 KayKit 10 = 입구 잔디 바깥·학교 둘레,
--   C 가을 Pal 6 = 입구 잔디 안쪽, C 가을 Orig 4 = 입구 정자나무 21·22(키 21) + 2층 계단 옆 15·16,
--   B 소나무 Orig 2 (19·20) / Pal 2 (07·08), F Low Poly Tree Pack Pine1 4 (09~12, 키 13)
-- 자리 = 옛 나무 자리 (Backup_1282_Trees 의 줄기 자리, 차례 = Tree01~40)
-- 키 = 자리표 값 = 나무 상자 높이 (KayKit 은 1282 처럼 뿌리 6% 땅속, 나머지는 2%)
-- 에셋: ServerStorage.Assets.Trees1282 (KayKit) + Assets.Trees1284 (C_PolyAutumn, B_PolyPine, F_LowPolyTreePack)
-- 처음 한 번 백업 ServerStorage.Backup_1287_Trees (지금 나무 그대로). 다시 돌려도 같은 결과 (Random 1287)
-- 돌린 뒤 tools/studio/edit_preview_village.lua 를 다시 돌려 편집 화면 = Play
local SS = game:GetService("ServerStorage")
local v = workspace:FindFirstChild("DalgonaVillage")
assert(v, "DalgonaVillage 없음")
local A = SS.Assets
local K = A:FindFirstChild("Trees1282")
local T = A:FindFirstChild("Trees1284")
assert(K and T, "Trees1282 / Trees1284 에셋 없음")

local CHERRY = { "Tree1282_Cherry_1A", "Tree1282_Cherry_1B", "Tree1282_Cherry_1C" }
local GREEN = { "Tree1282_Green_1A", "Tree1282_Green_2D", "Tree1282_Green_2E" } -- 그늘목 (둥근 잎)
local ONE = {
	AO = "C_PolyAutumn.Tree1284_PolyAutumn_Green_Autumn_Orig",
	AP = "C_PolyAutumn.Tree1284_PolyAutumn_Green_Autumn_Pal",
	BO = "B_PolyPine.Tree1284_PolyPine_Pine_Single_Orig",
	BP = "B_PolyPine.Tree1284_PolyPine_Pine_Single_Pal",
	F = "F_LowPolyTreePack.Pine1",
}
-- 자리표 (안 1): 종류, 키
local PLAN = {
	[1] = { "G", 15.2 }, [2] = { "G", 15.2 }, [3] = { "C", 17.6 }, [4] = { "C", 17.6 },
	[5] = { "AP", 16 }, [6] = { "AP", 16 }, [7] = { "BP", 15 }, [8] = { "BP", 15 },
	[9] = { "F", 13 }, [10] = { "F", 13 }, [11] = { "F", 13 }, [12] = { "F", 13 },
	[13] = { "G", 15.2 }, [14] = { "G", 15.2 }, [15] = { "AO", 16 }, [16] = { "AO", 16 },
	[17] = { "G", 15.2 }, [18] = { "G", 15.2 }, [19] = { "BO", 15 }, [20] = { "BO", 15 },
	[21] = { "AO", 21 }, [22] = { "AO", 21 }, [23] = { "C", 17.6 }, [24] = { "C", 17.6 },
	[25] = { "AP", 16 }, [26] = { "AP", 16 }, [27] = { "G", 15.2 }, [28] = { "AP", 16 },
	[29] = { "G", 15.2 }, [30] = { "G", 15.2 }, [31] = { "AP", 16 }, [32] = { "G", 15.2 },
	[33] = { "C", 17.6 }, [34] = { "C", 17.6 }, [35] = { "C", 17.6 }, [36] = { "C", 17.6 },
	[37] = { "C", 17.6 }, [38] = { "C", 17.6 }, [39] = { "C", 17.6 }, [40] = { "C", 17.6 },
}
local NEAR = 48

local function find(root, path)
	local x = root
	for s in path:gmatch("[^%.]+") do
		x = x and x:FindFirstChild(s)
	end
	return x
end
local assets = {}
for _, n in ipairs(CHERRY) do assets[n] = K:FindFirstChild(n, true) end
for _, n in ipairs(GREEN) do assets[n] = K:FindFirstChild(n, true) end
for k, p in pairs(ONE) do assets[k] = find(T, p) end
for n, a in pairs(assets) do assert(a, "에셋 없음: " .. n) end

-- 백업 (처음 한 번)
if not SS:FindFirstChild("Backup_1287_Trees") then
	local b = Instance.new("Folder")
	b.Name = "Backup_1287_Trees"
	v.Trees:Clone().Parent = b
	b.Parent = SS
end
local old = SS.Backup_1282_Trees.Trees
local spots = {}
for _, c in ipairs(old:GetChildren()) do
	if c:IsA("BasePart") and c.Name == "Trunk" then table.insert(spots, c) end
end
assert(#spots == 40, "옛 자리 40 아님: " .. #spots)

for _, c in ipairs(v.Trees:GetChildren()) do c:Destroy() end

local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
rp.FilterDescendantsInstances = { v.Trees }
local function groundAt(p)
	local hit = workspace:Raycast(Vector3.new(p.X, p.Y + 20, p.Z), Vector3.new(0, -60, 0), rp)
	return hit and hit.Position.Y or p.Y
end

local rng = Random.new(1287)
local used, placed = {}, {}
local function pick(pool, pos)
	local bad = {}
	for _, q in ipairs(placed) do
		if (q.pos - pos).Magnitude < NEAR then bad[q.name] = true end
	end
	local best, bestN
	for pass = 1, 2 do
		for _, n in ipairs(pool) do
			local u = (used[n] or 0) + rng:NextNumber() * 0.5
			if (pass == 2 or not bad[n]) and (not bestN or u < bestN) then best, bestN = n, u end
		end
		if best then break end
	end
	used[best] = (used[best] or 0) + 1
	return best
end

local LABEL = { AO = "Autumn_Orig", AP = "Autumn_Pal", BO = "PolyPine_Orig", BP = "PolyPine_Pal", F = "BlockPine" }
for i, trunk in ipairs(spots) do
	local kind, H = PLAN[i][1], PLAN[i][2]
	local tp = trunk.Position
	local flat = Vector3.new(tp.X, 0, tp.Z)
	local name = (kind == "C" and pick(CHERRY, flat)) or (kind == "G" and pick(GREEN, flat)) or kind
	if kind ~= "C" and kind ~= "G" then used[name] = (used[name] or 0) + 1 end
	local m = assets[name]:Clone()
	local kay = kind == "C" or kind == "G"
	m.Name = string.format("Tree%02d_%s", i, kay and (name:gsub("^Tree1282_", "")) or LABEL[kind])
	m:SetAttribute("Kind", kind == "C" and "Cherry" or "Green")
	m:SetAttribute("Variant", kay and name or ONE[kind])
	m:SetAttribute("Plan1287", kind)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = true
			d.CanQuery = true
			d.CanTouch = true
			d.CastShadow = true
			if d:IsA("MeshPart") then d.CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition end
		end
	end
	local _, sz0 = m:GetBoundingBox()
	m:ScaleTo(m:GetScale() * H / sz0.Y)
	local gy = groundAt(tp)
	m:PivotTo(CFrame.new(tp.X, gy, tp.Z) * CFrame.Angles(0, math.rad(rng:NextNumber(0, 360)), 0))
	local cf, sz = m:GetBoundingBox()
	local sink = kay and 0.06 or 0.02
	m:PivotTo(m:GetPivot() + Vector3.new(0, (gy - sz.Y * sink) - (cf.Y - sz.Y / 2), 0))
	m.Parent = v.Trees
	table.insert(placed, { pos = flat, name = name, model = m, h = sz.Y, gy = gy })
end

-- 겹침 검사 (1282 와 같음)
local op = OverlapParams.new()
op.FilterType = Enum.RaycastFilterType.Exclude
op.FilterDescendantsInstances = { v.Trees, workspace.Terrain }
local report = {}
for _, q in ipairs(placed) do
	local hits = {}
	local function add(list, where)
		for _, p in ipairs(list) do
			if p.Position.Y + p.Size.Y / 2 > q.gy + 0.6 and p.Transparency < 1 then
				hits[where .. ":" .. p:GetFullName():gsub("^Workspace%.", "")] = true
			end
		end
	end
	local base = Vector3.new(q.pos.X, q.gy, q.pos.Z)
	local trunkH = q.h * 0.3
	add(workspace:GetPartBoundsInBox(CFrame.new(base + Vector3.new(0, 1 + trunkH / 2, 0)), Vector3.new(4, trunkH, 4), op), "줄기")
	local cf, sz = q.model:GetBoundingBox()
	add(workspace:GetPartBoundsInBox(CFrame.new(cf.X, cf.Y + sz.Y * 0.2, cf.Z), Vector3.new(sz.X * 0.8, sz.Y * 0.6, sz.Z * 0.8), op), "잎")
	local names = {}
	for k in pairs(hits) do table.insert(names, k) end
	if #names > 0 then
		table.sort(names)
		table.insert(report, q.model.Name .. string.format(" (%.0f,%.0f): ", q.pos.X, q.pos.Z) .. table.concat(names, ", ", 1, math.min(#names, 6)))
	end
end

v:SetAttribute("Trees1287", true)
local counts = {}
for n, k in pairs(used) do table.insert(counts, (n:gsub("^Tree1282_", "")) .. "=" .. k) end
table.sort(counts)
return string.format("나무 %d그루 (%s)\n겹침 %d그루:\n%s", #placed, table.concat(counts, " "), #report, table.concat(report, "\n"))
