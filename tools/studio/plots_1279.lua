-- 1279 사용자 "겹치는 만큼 양쪽 부지 바깥쪽으로 이동" → 다시 "양 옆에 부지들을 넓히라고" (사진: 좌우 줄 부지에 ←·→ 화살표, 2026-12-10)
-- 처음엔 z(+17, 슈퍼 쪽)로 옮겼는데 틀림 → 그건 되돌림 (백업 ServerStorage.Backup_1279_Plots 위치로, 2차 광장·띠 나무 포함).
-- 지금 판: 1277에서 돌린 부지 3·6(판·트럭 길 x ±23~105)과 옆 줄 부지 1·2·4·5(판 x ±86 ~ 트럭 길 ±202)가 x로 19칸 겹침.
-- → 옆 줄을 통째로(판·울타리·뒤뜰·트럭 길·파라솔·가게 자리·자리 표시) 바깥(마을 담 쪽)으로 DX = 24 (부지 3 트럭 길 105 ↔ 부지 2 판 110, 틈 5).
--   트럭 길 끝 202 → 226이라 마을을 양쪽 24씩 넓힘 (420 → 468): 1층 바닥·길·담, 2·3층 바닥·축대 위·난간, 북쪽 담.
--   넓이 방향 긴 부품은 바깥으로 늘이고, 동·서 담(세로)은 바깥으로 옮기고, 남·북 담 난간 기둥은 간격 맞춰 펼침.
-- 광장(x 가운데)은 그대로. 광장과 옆 줄 사이에 생긴 잔디 띠(x ±86~110)에 나무 한쪽 4그루.
-- 실행: Studio 편집 화면 (MCP execute_luau). 마을 속성 Layout1279x이면 건너뜀. 백업 ServerStorage.Backup_1279x_Wide (바꾸기 전 마을 통째)
-- 다음: tools/studio/edit_preview_village.lua (1280)로 편집 화면 미리보기를 새 자리에 다시 지음
local DX = 24
local OLD_EDGE = 207 -- 담 기둥 줄 x

local v = workspace:FindFirstChild("DalgonaVillage")
assert(v, "DalgonaVillage 없음")
if v:GetAttribute("Layout1279x") then
	return "이미 1279x 적용됨"
end
assert(not v:GetAttribute("Layout1279"), "z로 옮긴 1279가 남아 있음 - 먼저 Backup_1279_Plots 위치로 되돌릴 것")
local SS = game:GetService("ServerStorage")
if not SS:FindFirstChild("Backup_1279x_Wide") then
	local b = v:Clone()
	b.Name = "Backup_1279x_Wide"
	b.Parent = SS
end

local function move(obj, t)
	if not obj then
		return
	end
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

-- 1) 옆 줄 부지: 1·2 = +x, 4·5 = -x
local SIDE = { [1] = 1, [2] = 1, [4] = -1, [5] = -1 }
local moved = 0
for i, s in pairs(SIDE) do
	local T = CFrame.new(s * DX, 0, 0)
	for _, obj in ipairs({ v.Sites:FindFirstChild("Site" .. i), v.Plots:FindFirstChild("Plot" .. i) }) do
		move(obj, T)
		moved += 1
	end
end
for _, sp in ipairs(v.Spots:GetChildren()) do
	local i = tonumber(sp.Name:match("^MachineSlot(%d)_%d$") or sp.Name:match("^%a+(%d)$") or "")
	if i and SIDE[i] and not sp.Name:match("Portal") then
		move(sp, CFrame.new(SIDE[i] * DX, 0, 0))
		moved += 1
	end
end

-- 2) 마을 넓히기 (Ground·Walls·North)
local function worldX(p)
	local cf, s = p.CFrame, p.Size
	local hx = math.abs(cf.RightVector.X) * s.X / 2 + math.abs(cf.UpVector.X) * s.Y / 2 + math.abs(cf.LookVector.X) * s.Z / 2
	return p.Position.X - hx, p.Position.X + hx
end
-- 세계 X로 늘이기: 세계 X와 나란한 부품 축 크기를 d만큼, 가운데를 shift만큼
local function grow(p, d, shift)
	local cf = p.CFrame
	local axes = { cf.RightVector, cf.UpVector, cf.LookVector }
	for k, a in ipairs(axes) do
		if math.abs(a.X) > 0.9 then
			local s = p.Size
			p.Size = Vector3.new(k == 1 and s.X + d or s.X, k == 2 and s.Y + d or s.Y, k == 3 and s.Z + d or s.Z)
			p.CFrame = CFrame.new(shift, 0, 0) * cf
			return true
		end
	end
	return false
end
local SPREAD = { WallNPost = true, WallSEPost = true, WallSWPost = true, Floor2RailPost = true, Floor3RailPost = true }
local grown, shifted, spread = 0, 0, 0
for _, f in ipairs({ v.Ground, v.Walls, v.North }) do
	for _, p in ipairs(f:GetDescendants()) do
		if p:IsA("BasePart") then
			local lo, hi = worldX(p)
			local x = p.Position.X
			if SPREAD[p.Name] then
				-- 남·북 난간 기둥: 담까지 고르게 펼침
				p.CFrame = CFrame.new(x * (OLD_EDGE + DX) / OLD_EDGE - x, 0, 0) * p.CFrame
				spread += 1
			elseif lo < -150 and hi > 150 then
				if grow(p, 2 * DX, 0) then
					grown += 1
				end
			elseif hi > 195 and lo < 150 then
				if grow(p, DX, DX / 2) then
					grown += 1
				end
			elseif lo < -195 and hi > -150 then
				if grow(p, DX, -DX / 2) then
					grown += 1
				end
			elseif math.abs(x) >= 195 then
				p.CFrame = CFrame.new(x > 0 and DX or -DX, 0, 0) * p.CFrame
				shifted += 1
			end
		end
	end
end

-- 3) 광장과 옆 줄 사이 새 잔디 띠에 나무 (가까운 나무 복제)
local trees, cur = {}, nil
for _, c in ipairs(v.Trees:GetChildren()) do
	if c:IsA("BasePart") and c.Name == "Trunk" then
		cur = { c }
		table.insert(trees, cur)
	elseif cur and c:IsA("BasePart") then
		table.insert(cur, c)
	end
end
local function near(x, z)
	local best, bd = nil, 1e9
	for _, tr in ipairs(trees) do
		local p = tr[1].Position
		local d = (Vector2.new(p.X, p.Z) - Vector2.new(x, z)).Magnitude
		if d < bd then
			best, bd = tr, d
		end
	end
	return best
end
local planted = 0
for _, s in ipairs({ 1, -1 }) do
	for _, z in ipairs({ 730, 768, 812, 850 }) do
		local src = near(s * 80, z)
		if src then
			local base = src[1].Position
			for _, part in ipairs(src) do
				local c = part:Clone()
				c.CFrame = CFrame.new(s * 99 - base.X, 0, z - base.Z) * part.CFrame
				c.Anchored = true
				c.Parent = v.Trees
			end
			planted += 1
		end
	end
end

-- 4) 부지 1·4 뒤 울타리(z 869)에 붙어 있던 나무 (±152,870) → z 880 (울타리와 축대 918 사이)
for _, tr in ipairs(trees) do
	local p = tr[1].Position
	if math.abs(math.abs(p.X) - 152) < 1 and math.abs(p.Z - 870) < 1 then
		for _, part in ipairs(tr) do
			part.CFrame = CFrame.new(0, 0, 10) * part.CFrame
		end
	end
end

v:SetAttribute("Layout1279x", true)
return string.format("옮김 %d, 늘임 %d, 담 옮김 %d, 기둥 펼침 %d, 나무 %d", moved, grown, shifted, spread, planted)
