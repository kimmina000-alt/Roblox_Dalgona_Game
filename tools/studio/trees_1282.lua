-- 1282 달고나 마을 나무 교체 (2026-12-10, 사용자 "10그루로 가고 줄기는 주황 그대로, 전부 바꿔")
-- 에셋: KayKit Forest Nature Pack(CC0) 나무 10종을 팔레트로 칠한 glb (레퍼런스/trees_1282/import_1282)
--   → 사용자가 Studio 3D 가져오기로 ServerStorage.Assets.Trees1282 에 넣음 (이름 Tree1282_Cherry_1A … Pine_4B)
-- 하는 일:
--   - Workspace.DalgonaVillage.Trees 의 옛 나무(Trunk + Crown 3개 = 1그루, 40그루)를 전부 새 나무로 바꿈
--   - 옛 분홍 크라운 자리 = Cherry_1A/1B/1C, 초록 자리 = Green_1A/2D/2E·Pine_3B/3C/4A/4B 섞기
--   - 가까운 나무(NEAR 안)와 같은 종류가 겹치지 않게 고르고, 돌림·크기를 살짝 다르게 (Random 씨앗 1282 = 다시 돌려도 같음)
--   - 크기: 옛 나무 그루마다 키(줄기 밑 ~ 가장 높은 크라운 꼭대기, 14.2 / 16.5)에 1:1로 맞춤 (땅 위 보이는 키)
--     (12-10 처음엔 평균 52(×3.25)로 했다가 PM/사용자 "가게·슈퍼보다 훨씬 커서 광장을 덮음" → 옛 키 그대로)
--   - 바닥: 옛 줄기 자리에서 아래로 쏜 광선이 닿은 땅, 뿌리(glb 원점 아래 약 6%)는 땅속으로
--   - Anchored, CanCollide 는 옛 나무와 같게(켜짐)
--   - 끝나면 줄기·크라운이 다른 부품(길 표시·울타리·벤치·가로등·건물)과 겹치는 나무를 적어 돌려줌
-- 실행: Studio 편집 화면, MCP execute_luau (datamodel Edit). 처음 한 번 백업 ServerStorage.Backup_1282_Trees (옛 나무 그대로)
--   백업이 있으면 옛 나무는 백업에서 읽음 → 값만 바꿔 여러 번 다시 돌려도 됨
-- 돌린 뒤 tools/studio/edit_preview_village.lua 를 다시 돌려 편집 화면 = Play 확인 (1280 규칙)
local SS = game:GetService("ServerStorage")
local v = workspace:FindFirstChild("DalgonaVillage")
assert(v, "DalgonaVillage 없음")
local src = SS:FindFirstChild("Assets") and SS.Assets:FindFirstChild("Trees1282")
assert(src, "ServerStorage.Assets.Trees1282 없음 (사용자 3D 가져오기 먼저)")

local JITTER = 0 -- 키는 옛 나무와 1:1 (돌림만 다르게). 값을 넣으면 ±비율
local NEAR = 48 -- 이 거리 안의 나무와는 다른 종류
local ROOT_SINK = 0.06 -- 키의 6% 만큼 땅속 (glb 뿌리 깊이)
-- 겹침 검사로 줄일 나무 (번호 = 옛 나무 차례, 예: [11] = 0.75). 옛 키 1:1이면 겹침 없어 비어 있음
local SHRINK = {}

local CHERRY = { "Tree1282_Cherry_1A", "Tree1282_Cherry_1B", "Tree1282_Cherry_1C" }
local GREEN = {
	"Tree1282_Green_1A", "Tree1282_Green_2D", "Tree1282_Green_2E",
	"Tree1282_Pine_3B", "Tree1282_Pine_3C", "Tree1282_Pine_4A", "Tree1282_Pine_4B",
}

-- 가져온 나무 찾기 (Model 이든 MeshPart 든)
local assets = {}
for _, d in ipairs(src:GetDescendants()) do
	local n = d.Name
	if n:match("^Tree1282_") and not assets[n] and (d:IsA("Model") or d:IsA("BasePart")) then
		assets[n] = d
	end
end
local missing = {}
for _, n in ipairs(CHERRY) do if not assets[n] then table.insert(missing, n) end end
for _, n in ipairs(GREEN) do if not assets[n] then table.insert(missing, n) end end
assert(#missing == 0, "에셋 없음: " .. table.concat(missing, ", "))

-- 백업 (처음 한 번)
local backup = SS:FindFirstChild("Backup_1282_Trees")
if not backup then
	backup = Instance.new("Folder")
	backup.Name = "Backup_1282_Trees"
	v.Trees:Clone().Parent = backup
	backup.Parent = SS
end
local old = backup:FindFirstChild("Trees")
assert(old, "백업 안 Trees 없음")

-- 옛 나무 자리 읽기 (Trunk 하나 + 뒤따르는 Crown 들)
local spots, cur = {}, nil
for _, c in ipairs(old:GetChildren()) do
	if c:IsA("BasePart") and c.Name == "Trunk" then
		cur = { trunk = c, oldH = 0 }
		table.insert(spots, cur)
	elseif cur and c:IsA("BasePart") and c.Name == "Crown" then
		cur.oldH = math.max(cur.oldH, c.Position.Y + c.Size.Y / 2 - (cur.trunk.Position.Y - cur.trunk.Size.X / 2))
		if cur.cherry ~= nil then continue end
		cur.cherry = c.Color.R > c.Color.G
	end
end
assert(#spots > 0, "옛 나무 없음")

-- 비우기 (옛 부품·전에 돌린 새 나무 모두)
for _, c in ipairs(v.Trees:GetChildren()) do
	c:Destroy()
end

-- 땅 높이: 옛 줄기 위에서 아래로 광선 (나무 제외)
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
rp.FilterDescendantsInstances = { v.Trees }
local function groundAt(trunk)
	local p = trunk.Position
	local hit = workspace:Raycast(Vector3.new(p.X, p.Y + 20, p.Z), Vector3.new(0, -60, 0), rp)
	if hit then return hit.Position.Y end
	return p.Y - trunk.Size.X / 2
end

-- 에셋 원래 키 (평균 → 크기 비율)
local function bboxOf(inst)
	if inst:IsA("Model") then
		local cf, sz = inst:GetBoundingBox()
		return cf, sz
	end
	return inst.CFrame, inst.Size
end
local baseH, sumH, cnt = {}, 0, 0
for n, a in pairs(assets) do
	local _, sz = bboxOf(a)
	baseH[n] = sz.Y
	sumH += sz.Y
	cnt += 1
end
local avgH = sumH / cnt

-- 종류 고르기: 가까운 나무와 다르게, 덜 쓴 것 먼저
local rng = Random.new(1282)
local used = {}
local function pick(pool, pos, placed)
	local bad = {}
	for _, q in ipairs(placed) do
		if (q.pos - pos).Magnitude < NEAR then bad[q.name] = true end
	end
	local best, bestN
	for _, n in ipairs(pool) do
		local u = (used[n] or 0) + rng:NextNumber() * 0.5
		if not bad[n] and (not bestN or u < bestN) then best, bestN = n, u end
	end
	if not best then -- 다 겹치면 덜 쓴 것
		for _, n in ipairs(pool) do
			local u = (used[n] or 0) + rng:NextNumber() * 0.5
			if not bestN or u < bestN then best, bestN = n, u end
		end
	end
	used[best] = (used[best] or 0) + 1
	return best
end

local placed = {}
for i, s in ipairs(spots) do
	local tp = s.trunk.Position
	local gy = groundAt(s.trunk)
	local pos = Vector3.new(tp.X, gy, tp.Z)
	local name = pick(s.cherry and CHERRY or GREEN, Vector3.new(tp.X, 0, tp.Z), placed)
	local a = assets[name]

	local m
	if a:IsA("Model") then
		m = a:Clone()
	else
		m = Instance.new("Model")
		local p = a:Clone()
		p.Parent = m
		m.PrimaryPart = p
	end
	m.Name = string.format("Tree%02d_%s", i, (name:gsub("^Tree1282_", "")))
	m:SetAttribute("Kind", s.cherry and "Cherry" or "Green")
	m:SetAttribute("Variant", name)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = true
			d.CanQuery = true
			d.CanTouch = true
			d.CastShadow = true
		end
	end

	local h = baseH[name] * (1 - ROOT_SINK) -- 땅 위 보이는 키
	local wantH = s.oldH * (1 + rng:NextNumber(-JITTER, JITTER)) * (SHRINK[i] or 1)
	m:ScaleTo(m:GetScale() * wantH / h)
	-- 원점(줄기 밑동)을 옛 줄기 자리에, 돌림은 아무렇게
	local yaw = math.rad(rng:NextNumber(0, 360))
	m:PivotTo(CFrame.new(pos) * CFrame.Angles(0, yaw, 0))
	-- 뿌리만 땅속: 상자 아랫면을 땅 - 키×ROOT_SINK 에
	local cf, sz = m:GetBoundingBox()
	local bottom = cf.Y - sz.Y / 2
	m:PivotTo(m:GetPivot() + Vector3.new(0, (gy - sz.Y * ROOT_SINK) - bottom, 0))
	m.Parent = v.Trees
	table.insert(placed, { pos = Vector3.new(tp.X, 0, tp.Z), name = name, model = m, h = sz.Y, gy = gy })
end

-- 겹침 검사: 줄기 기둥(밑동 둘레 4×4, 땅+1 ~ 키 30%)과 크라운(상자 위 60%)에 닿는 나무 밖 부품
local op = OverlapParams.new()
op.FilterType = Enum.RaycastFilterType.Exclude
op.FilterDescendantsInstances = { v.Trees, workspace.Terrain }
local report = {}
for _, q in ipairs(placed) do
	local hits = {}
	local function add(list, where)
		for _, p in ipairs(list) do
			-- 바닥 판(윗면이 땅+0.6 아래)은 빼고
			if p.Position.Y + p.Size.Y / 2 > q.gy + 0.6 and p.Transparency < 1 then
				hits[where .. ":" .. p:GetFullName():gsub("^Workspace%.", "")] = true
			end
		end
	end
	local base = Vector3.new(q.pos.X, q.gy, q.pos.Z)
	local trunkH = q.h * 0.3
	add(workspace:GetPartBoundsInBox(CFrame.new(base + Vector3.new(0, 1 + trunkH / 2, 0)), Vector3.new(4, trunkH, 4), op), "줄기")
	local cf, sz = q.model:GetBoundingBox()
	local crownSz = Vector3.new(sz.X * 0.8, sz.Y * 0.6, sz.Z * 0.8)
	add(workspace:GetPartBoundsInBox(CFrame.new(cf.X, cf.Y + sz.Y * 0.2, cf.Z), crownSz, op), "잎")
	local names = {}
	for k in pairs(hits) do table.insert(names, k) end
	if #names > 0 then
		table.sort(names)
		table.insert(report, q.model.Name .. string.format(" (%.0f,%.0f): ", q.pos.X, q.pos.Z) .. table.concat(names, ", ", 1, math.min(#names, 6)))
	end
end

v:SetAttribute("Trees1282", true)
local counts = {}
for n, k in pairs(used) do table.insert(counts, n:gsub("^Tree1282_", "") .. "=" .. k) end
table.sort(counts)
return string.format("나무 %d그루 (%s)\n겹침 %d그루:\n%s", #placed, table.concat(counts, " "), #report, table.concat(report, "\n"))
