-- 1302 만국기: 광장 가로등 4개(±34,760)(±34,820)에서 느티나무 줄기 윗부분(높이 약 10)으로 방사형 4가닥 (PM 추천 ①, 사진 ② 정자나무 분위기)
-- 예전: 가로등끼리 가로로 2줄 (z 760·820, 깃발 29개씩) → 새 나무 잎(폭 약 45) 앞을 지나 잎을 뚫고 떠 보였음.
-- 깃발 58개는 그대로 다시 씀 (Plaza 바로 아래 "Flag" → Plaza.FlagLines1302 안으로), 줄(가는 끈)을 새로 넣음. 예전 모습은 Backup_1301_Plaza.Before.
-- Studio 편집 모드 execute_luau로 실행. 다시 돌려도 됨 (FlagLines1302 안 깃발을 다시 씀). 장소 저장 안 함.
local V = workspace:WaitForChild("DalgonaVillage")
local plaza = V:WaitForChild("Plaza")
local TREE = Vector3.new(0.09, 0, 789.97)
local LINES = { -- 가로등 기둥 꼭대기 쪽 (기둥 x ±32.6, 높이 13)
	Vector3.new(32.6, 11.6, 760), Vector3.new(-32.6, 11.6, 760), Vector3.new(32.6, 11.6, 820), Vector3.new(-32.6, 11.6, 820),
}
local TIE_R, TIE_Y = 3.2, 10.4 -- 줄기에 묶는 자리 (가운데에서 반지름, 높이): 줄기 윗부분 반지름 약 3.7, 원가지는 8.2부터
local SAG = 1.2 -- 가운데 처짐
local ROPE_SEG = 6

local F = plaza:FindFirstChild("FlagLines1302")
local flags = {}
if F then
	for _, c in ipairs(F:GetChildren()) do
		if c.Name == "Flag" then table.insert(flags, c) else c:Destroy() end
	end
else
	F = Instance.new("Model")
	F.Name = "FlagLines1302"
	F:SetAttribute("Note", "1302 만국기: 가로등 4개 → 느티나무 줄기로 방사형. tools/studio/plaza_1302_flags.lua")
	F.Parent = plaza
end
for _, c in ipairs(plaza:GetChildren()) do
	if c:IsA("BasePart") and c.Name == "Flag" then table.insert(flags, c) end
end
assert(#flags > 0, "깃발 없음")
table.sort(flags, function(a, b) return a.Color:ToHex() .. a.Position.X < b.Color:ToHex() .. b.Position.X end)
-- 색이 고르게 섞이게 차례로 (예전 줄 순서대로 다시 섞음)
local order = {}
for i = 1, #flags do order[i] = flags[((i - 1) * 7) % #flags + 1] end

local function curve(a, b, t)
	local p = a:Lerp(b, t)
	return p - Vector3.new(0, SAG * 4 * t * (1 - t), 0)
end
local used = 0
local per = math.floor(#flags / #LINES)
for li, A in ipairs(LINES) do
	local dir = (Vector3.new(TREE.X, 0, TREE.Z) - Vector3.new(A.X, 0, A.Z)).Unit
	local B = Vector3.new(TREE.X, TIE_Y, TREE.Z) - dir * TIE_R
	-- 끈
	for k = 0, ROPE_SEG - 1 do
		local p0, p1 = curve(A, B, k / ROPE_SEG), curve(A, B, (k + 1) / ROPE_SEG)
		local r = Instance.new("Part")
		r.Name = "Rope"
		r.Anchored, r.CanCollide, r.CanTouch, r.CanQuery, r.CastShadow = true, false, false, false, false
		r.Material = Enum.Material.Fabric
		r.Color = Color3.fromHex("EFE4CC")
		r.Size = Vector3.new(0.1, 0.1, (p1 - p0).Magnitude + 0.05)
		r.CFrame = CFrame.lookAt((p0 + p1) / 2, p1)
		r.Parent = F
	end
	-- 깃발: 끈 아래 매달림, 마름모 (예전처럼), 끈과 같은 면
	local n = (li == #LINES) and (#flags - used) or per
	local side = Vector3.new(-dir.Z, 0, dir.X)
	for j = 1, n do
		local t = 0.06 + 0.86 * (j - 0.5) / n
		local p = curve(A, B, t) - Vector3.new(0, 0.62, 0)
		local f = order[used + j]
		f.Parent = F
		f.CFrame = CFrame.lookAt(p, p + side) * CFrame.Angles(0, 0, math.rad(45))
		f.Anchored, f.CanCollide = true, false
	end
	used += n
end
return ("만국기 %d가닥, 깃발 %d, 끈 %d"):format(#LINES, used, #LINES * ROPE_SEG)
