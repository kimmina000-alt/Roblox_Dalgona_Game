-- 1279 사용자 "겹치는 만큼 양쪽 부지 바깥쪽으로 이동" (1278 후속, 2026-12-10)
-- 1277에서 돌린 부지 3·6(가게 판 x ±25~103, 앞 z 706)과 그 옆 줄 부지 2·5(판 x ±86~138, z 709~)가
-- x로 17칸(86~103) 겹쳐 지나가면서 z로 3칸밖에 안 떨어져 있었음 → 부지 2의 판 모서리·파라솔이 부지 3 앞줄에 붙어 보임.
-- 부지 3·6은 뒤(입구 문 쪽)로 갈 자리가 없음 (트럭 길 z 590 ↔ 남쪽 담 588)
-- → 부지 1·2·4·5 줄을 통째로(판·울타리·뒤뜰·트럭 길·파라솔·가게 자리·자리 표시·미리보기) 겹친 폭 17만큼 +Z(슈퍼·축대 쪽)로.
--   부지 3 앞 ↔ 부지 2 판 틈 3 → 20. 위쪽은 부지 1 트럭 길 끝 z 888 ↔ 2층 축대 918.
-- 같이 옮김: 줄 사이·광장 가장자리 나무 (80,788)(75,848) → +17, 새 부지 1·4 뒤뜰에 들어오는 나무 (±152,870) → (±152,902).
-- 실행: Studio 편집 화면 (MCP execute_luau). 마을 속성 Layout1279이면 건너뜀. 백업 ServerStorage.Backup_1279_Plots (바꾸기 전 마을 통째)
local DZ = 17

local v = workspace:FindFirstChild("DalgonaVillage")
assert(v, "DalgonaVillage 없음")
if v:GetAttribute("Layout1279") and v:GetAttribute("Layout1279b") then
	return "이미 1279 적용됨"
end
local SS = game:GetService("ServerStorage")
local res = "1차는 이미 됨"
local trees, cur
if not v:GetAttribute("Layout1279") then
	if not SS:FindFirstChild("Backup_1279_Plots") then
		local b = v:Clone()
		b.Name = "Backup_1279_Plots"
		b.Parent = SS
	end

	local T = CFrame.new(0, 0, DZ)
	local ROWS = { [1] = true, [2] = true, [4] = true, [5] = true }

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
	for i in pairs(ROWS) do
		for _, obj in ipairs({ v.Sites:FindFirstChild("Site" .. i), v.Plots:FindFirstChild("Plot" .. i), v:FindFirstChild("PreviewStore" .. i), v:FindFirstChild("PreviewCart" .. i) }) do
			move(obj, T)
			moved += 1
		end
	end
	-- 자리 표시: 이름 끝 번호(MachineSlot<i>_<n>은 가운데 번호)
	for _, s in ipairs(v.Spots:GetChildren()) do
		local i = tonumber(s.Name:match("^MachineSlot(%d)_%d$") or s.Name:match("^%a+(%d)$") or "")
		if i and ROWS[i] and not s.Name:match("Portal") then
			move(s, T)
			moved += 1
		end
	end

	-- 나무 (Trees = 나무마다 Trunk + Crown 3개, 낱 부품이 차례로)
	local trees, cur = {}, nil
	for _, c in ipairs(v.Trees:GetChildren()) do
		if c:IsA("BasePart") and c.Name == "Trunk" then
			cur = { c }
			table.insert(trees, cur)
		elseif cur and c:IsA("BasePart") then
			table.insert(cur, c)
		end
	end
	local nt = 0
	for _, tr in ipairs(trees) do
		local p = tr[1].Position
		local ax = math.abs(p.X)
		local dz
		if (ax > 70 and ax < 90 and p.Z > 760 and p.Z < 860) then
			dz = DZ -- 줄 사이·광장 가장자리
		elseif ax > 140 and ax < 165 and p.Z > 860 and p.Z < 880 then
			dz = 902 - p.Z -- 새 부지 1·4 뒤뜰 → 뒤뜰과 축대 사이
		end
		if dz then
			for _, part in ipairs(tr) do
				part.CFrame = CFrame.new(0, 0, dz) * part.CFrame
				part.Anchored = true
			end
			nt += 1
		end
	end
	v:SetAttribute("Layout1279", true)
	res = string.format("옮김 %d, 나무 %d", moved, nt)
end

-- 1279 2차 (사용자 "둘 다 해", 2026-12-10). 마을 속성 Layout1279b, 백업 ServerStorage.Backup_1279b_Plaza
--  ① 광장 가운데 무리(z 700~845: 둥근 벤치·벚꽃·깃발 줄·가로등·벤치·화분·바닥 표시 + 바닥 PlazaRing·PlazaInner)를 +Z 16 → 가운데 z 806 = 위아래 부지(1·2, 4·5) 사이 정가운데
--     (입구 문 쪽 화분·가로등 z 612·630, 슈퍼·문방구 앞 가로등 z 855는 그대로)
--  ② 부지 3↔2, 6↔5 사이 새 잔디 띠(z 706~724)에 나무 한쪽 3그루 (x ±120·150·180, z 715), 빈 땅 나무 (±118,695)(±165,698)를 번갈아 복제
if not v:GetAttribute("Layout1279b") then
	if not SS:FindFirstChild("Backup_1279b_Plaza") then
		local b = v:Clone()
		b.Name = "Backup_1279b_Plaza"
		b.Parent = SS
	end
	local PZ = 16 -- 줄 1·2(또는 4·5) 사이 = z 806 (예전 790)
	for _, c in ipairs(v.Plaza:GetDescendants()) do
		if c:IsA("BasePart") and c.Position.Z >= 700 and c.Position.Z <= 845 then
			c.CFrame = CFrame.new(0, 0, PZ) * c.CFrame
		end
	end
	for _, nm in ipairs({ "PlazaRing", "PlazaInner" }) do
		local p = v.Ground:FindFirstChild(nm)
		if p then
			p.CFrame = CFrame.new(0, 0, PZ) * p.CFrame
		end
	end
	trees, cur = {}, nil
	for _, c in ipairs(v.Trees:GetChildren()) do
		if c:IsA("BasePart") and c.Name == "Trunk" then
			cur = { c }
			table.insert(trees, cur)
		elseif cur and c:IsA("BasePart") then
			table.insert(cur, c)
		end
	end
	local function find(x, z)
		for _, tr in ipairs(trees) do
			local p = tr[1].Position
			if math.abs(p.X - x) < 2 and math.abs(p.Z - z) < 2 then
				return tr
			end
		end
	end
	for _, s in ipairs({ 1, -1 }) do
		local srcs = { find(s * 118, 695), find(s * 165, 698) }
		for k, x in ipairs({ 120, 150, 180 }) do
			local src = srcs[(k - 1) % 2 + 1]
			if src then
				local base = src[1].Position
				for _, part in ipairs(src) do
					local c = part:Clone()
					c.CFrame = CFrame.new(s * x - base.X, 0, 715 - base.Z) * part.CFrame
					c.Anchored = true
					c.Parent = v.Trees
				end
			end
		end
	end
	v:SetAttribute("Layout1279b", true)
	res ..= ", 광장 +16, 띠 나무 6"
end
return res
