-- 1291 (사용자 "개인 부지 앞에 있는 나무 치우기"): 마을 개인 부지 1·2·4·5 앞(입구 x ±114,
-- 손님 길 x ±96) 벚나무 줄 x ±99, z 730/768/812/850 8그루를 뺌 (trees_1287에서 놓은 것).
-- 광장 쪽 벚나무(x ±75~80), 입구 한 쌍, 다른 나무는 그대로. 부지 3·6 앞(z 702~730)은 원래 나무 없음.
-- 뺀 나무는 ServerStorage.Backup_1291_Trees (속성 Removed1291). 편집 모드에서 execute_luau로 실행, 장소 저장 안 함.

local SS = game:GetService("ServerStorage")
local trees = workspace.DalgonaVillage.Trees
local backup = SS:FindFirstChild("Backup_1291_Trees") or Instance.new("Folder")
backup.Name = "Backup_1291_Trees"
backup.Parent = SS

local moved = {}
for _, t in ipairs(trees:GetChildren()) do
	local p = t:GetPivot().Position
	if math.abs(math.abs(p.X) - 99) < 1 and p.Z >= 720 and p.Z <= 860 and p.Y < 1 then
		t:SetAttribute("Removed1291", "in front of village plots 1/2/4/5 entries")
		t.Parent = backup
		table.insert(moved, string.format("%s (%.0f,%.0f)", t.Name, p.X, p.Z))
	end
end
print(string.format("[1291] removed %d trees, left %d", #moved, #trees:GetChildren()))
print(table.concat(moved, "\n"))
