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
if v:GetAttribute("Layout1279") then
	return "이미 1279 적용됨"
end
local SS = game:GetService("ServerStorage")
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
return string.format("옮김 %d, 나무 %d", moved, nt)
