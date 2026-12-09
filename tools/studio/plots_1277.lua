-- 1277 사용자 "학교 반대쪽 개인 부지 두 개를 네모 자리로, 입구는 화살표 쪽(광장), 공장은 다른 부지처럼 뒤쪽, 광장은 가운데로"
-- 편집 화면 Workspace.DalgonaVillage에 한 번 돌림 (village_1253.lua로 마을을 다시 만들면 이것도 다시 돌림).
--  1) 부지 3·6 (입구 문 쪽 맨 위 두 칸): 부지 통째로(가게 판·공장 뒤뜰·트럭 길·자리 표시·미리보기) 90° 돌려
--     가게 판 가운데 = (±64, 680), 앞 = +Z(광장), 공장 = 가게 뒤(-Z, 입구 문 쪽), 트럭 길 = 맨 뒤 담 옆
--  2) 부지 1·2·4·5: +Z로 8칸 (부지 한 칸 깊이 116 > 담~2·5 사이 110)
--  3) 광장 가운데 무리(z 670~850: 벚꽃·둥근 벤치·가로등·깃발 줄·벤치·화분, 바닥 PlazaRing/Inner) +Z로 50 (z 740 → 790)
--  4) 부지 간판(Spots.Sign<i>, Plots.Plot<i>.SignPost·NumberBadge)은 지움 (1277-2)
-- 이미 돌렸으면(DalgonaVillage 속성 Layout1277) 아무것도 안 함. 바꾸기 전 통째 백업 = ServerStorage.Backup_1277_Plots
local v = workspace:FindFirstChild("DalgonaVillage")
assert(v, "DalgonaVillage 없음")
if v:GetAttribute("Layout1277") then
	return "already"
end

local SS = game:GetService("ServerStorage")
if not SS:FindFirstChild("Backup_1277_Plots") then
	local b = v:Clone()
	b.Name = "Backup_1277_Plots"
	b.Parent = SS
end

local ROT = {
	[3] = CFrame.new(64, 0, 680) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.new(-112, 0, -658),
	[6] = CFrame.new(-64, 0, 680) * CFrame.Angles(0, -math.pi / 2, 0) * CFrame.new(112, 0, -658),
}
local SHIFT = CFrame.new(0, 0, 8)
local function xf(i)
	return ROT[i] or ((i == 1 or i == 2 or i == 4 or i == 5) and SHIFT) or nil
end

local function move(obj, t)
	if obj:IsA("Model") then
		obj:PivotTo(t * obj:GetPivot())
	elseif obj:IsA("BasePart") then
		obj.CFrame = t * obj.CFrame
	elseif obj:IsA("Folder") then
		for _, c in ipairs(obj:GetChildren()) do
			move(c, t)
		end
	end
end

local moved = 0
for i = 1, 6 do
	local t = xf(i)
	local site = v.Sites:FindFirstChild("Site" .. i)
	if site then
		move(site, t)
		moved += 1
	end
	local plot = v.Plots:FindFirstChild("Plot" .. i)
	if plot then
		for _, c in ipairs(plot:GetChildren()) do
			if c.Name == "SignPost" or c.Name == "NumberBadge" then
				c:Destroy()
			end
		end
		move(plot, t)
		moved += 1
	end
	for _, n in ipairs({ "PreviewStore" .. i, "PreviewCart" .. i }) do
		local m = v:FindFirstChild(n)
		if m then
			move(m, t)
			moved += 1
		end
	end
end
-- 자리 표시: 이름 끝 번호(MachineSlot<i>_<n>은 가운데 번호)
for _, s in ipairs(v.Spots:GetChildren()) do
	local i = tonumber(s.Name:match("^MachineSlot(%d)_%d$") or s.Name:match("^%a+(%d)$") or "")
	if i and s.Name:match("^Sign%d$") then
		s:Destroy()
	elseif i and i >= 1 and i <= 6 and not s.Name:match("Portal") then
		move(s, xf(i))
		moved += 1
	end
end

-- 광장 가운데 무리 +50
local PLAZA = CFrame.new(0, 0, 50)
for _, c in ipairs(v.Plaza:GetDescendants()) do
	if c:IsA("BasePart") and c.Position.Z >= 670 and c.Position.Z <= 850 then
		c.CFrame = PLAZA * c.CFrame
		moved += 1
	end
end
-- 입구 문 쪽 화분 2개(x ±24, z 612)는 새 부지 3·6 공장 뒤뜰 모서리에 걸려서 입구 길 안쪽으로 6칸
for _, c in ipairs(v.Plaza:GetDescendants()) do
	if c:IsA("BasePart") and c.Position.Z < 650 and math.abs(c.Position.X) >= 19 and math.abs(c.Position.X) <= 29 then
		c.CFrame = CFrame.new(c.Position.X > 0 and -6 or 6, 0, 0) * c.CFrame
	end
end
for _, n in ipairs({ "PlazaRing", "PlazaInner" }) do
	local g = v.Ground:FindFirstChild(n)
	if g then
		g.CFrame = PLAZA * g.CFrame
	end
end

-- 5) 나무 (Trees = 나무마다 Trunk + Crown 3개, 낱 부품 4개씩 차례로)
--    - 새 부지 3·6 자리에 걸리는 나무(|x| 50~90, z 590~710)는 옛 부지 3·6 자리 바깥 빈 땅으로 옮김
--    - 부지 1·2·4·5 줄 사이 광장 가장자리 나무(|x| 70~90, z 760~850)는 부지와 같이 +8
--    - 빈 땅 (x ±105~205, z 590~706): 사용자 "잔디와 나무" → 바닥은 원래 잔디(Ground.Grass), 한쪽에 나무 6그루가 되게 복제해서 채움
local kids = v.Trees:GetChildren()
local trees = {}
local cur
for _, c in ipairs(kids) do
	if c:IsA("BasePart") and c.Name == "Trunk" then
		cur = { c }
		table.insert(trees, cur)
	elseif cur and c:IsA("BasePart") then
		table.insert(cur, c)
	end
end
local function moveTree(tr, to)
	local base = tr[1].Position
	for _, p in ipairs(tr) do
		p.CFrame = CFrame.new(to.X - base.X, 0, to.Z - base.Z) * p.CFrame
		p.Anchored = true
	end
end
local FREE = {
	{ 125, 615 }, { 185, 625 }, { 140, 655 }, { 190, 668 }, { 118, 695 }, { 165, 698 },
}
local used = { [1] = 0, [-1] = 0 }
local function nextSpot(s)
	used[s] += 1
	local f = FREE[used[s]]
	return f and Vector3.new(s * f[1], 0, f[2])
end
local relocated, shifted, cloned = 0, 0, 0
local sample = nil
for _, tr in ipairs(trees) do
	local p = tr[1].Position
	local ax = math.abs(p.X)
	local s = p.X >= 0 and 1 or -1
	if ax >= 50 and ax <= 90 and p.Z >= 590 and p.Z <= 710 then
		local to = nextSpot(s)
		if to then
			moveTree(tr, to)
			relocated += 1
		end
	elseif ax >= 70 and ax <= 90 and p.Z >= 760 and p.Z <= 850 then
		moveTree(tr, p + Vector3.new(0, 0, 8))
		shifted += 1
	end
	sample = sample or tr
end
for _, s in ipairs({ 1, -1 }) do
	while used[s] < #FREE do
		local to = nextSpot(s)
		local copy = {}
		for _, part in ipairs(sample) do
			local c = part:Clone()
			c.Parent = v.Trees
			table.insert(copy, c)
		end
		moveTree(copy, to)
		cloned += 1
	end
end
moved += relocated + shifted + cloned

-- 6) 돌린 부지 3·6의 손님 나타나는/사라지는 자리 중 바깥쪽(|x| 94, z 720)은 옆 부지 2·5 판 모서리라 광장 쪽 (±80, 726)으로
for _, n in ipairs({ "CustomerSpawn3", "CustomerExit3", "CustomerSpawn6", "CustomerExit6" }) do
	local p = v.Spots:FindFirstChild(n)
	if p and math.abs(p.Position.X) > 90 then
		p.CFrame = CFrame.new(p.Position.X > 0 and 80 or -80, p.Position.Y, 726) * p.CFrame.Rotation
	end
end

v:SetAttribute("Layout1277", true)
return string.format("moved %d (trees relocated %d shifted %d cloned %d)", moved, relocated, shifted, cloned)
