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
for _, n in ipairs({ "PlazaRing", "PlazaInner" }) do
	local g = v.Ground:FindFirstChild(n)
	if g then
		g.CFrame = PLAZA * g.CFrame
	end
end

-- 5) 옛 부지 3·6 자리 바깥 빈 땅 (x ±105~205, z 590~706): 사용자 "잔디와 나무" → 바닥은 원래 잔디(Ground.Grass), 나무 6그루씩
--    나무 = Trees 안 나무 모델 하나를 복제 (돌아가며), 이름 Tree1277_<n>
local kinds = {}
for _, c in ipairs(v.Trees:GetChildren()) do
	if c:IsA("Model") and #kinds < 4 then
		table.insert(kinds, c)
	end
end
local SPOTS = { { 125, 612 }, { 165, 608 }, { 192, 640 }, { 140, 660 }, { 180, 690 }, { 120, 700 } }
local n = 0
if #kinds > 0 then
	for _, s in ipairs({ 1, -1 }) do
		for k, p in ipairs(SPOTS) do
			n += 1
			local src = kinds[(n - 1) % #kinds + 1]
			local t = src:Clone()
			t.Name = "Tree1277_" .. n
			local _, size = src:GetBoundingBox()
			local piv = src:GetPivot()
			local cf, _ = src:GetBoundingBox()
			local bottomY = cf.Y - size.Y / 2
			local off = piv.Position - Vector3.new(cf.X, bottomY, cf.Z) -- 기준점 ↔ 바닥 가운데
			t:PivotTo(CFrame.new(s * p[1], 0, p[2]) * CFrame.Angles(0, math.rad(k * 53), 0) * CFrame.new(off) * piv.Rotation)
			for _, d in ipairs(t:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = true
				end
			end
			t.Parent = v.Trees
		end
	end
end

v:SetAttribute("Layout1277", true)
return "moved " .. moved
