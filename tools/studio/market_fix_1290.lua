-- 1290 (사용자): 마을 슈퍼 냉동고 왼쪽 칸 뚜껑 + 슈퍼·문방구 나무 문 짙은 선
-- Studio 편집 모드에서 execute_luau로 실행. 장소 저장은 하지 않음 (머지 세션이 함).
--
-- 1) 냉동고 IceFreezer: 전에는 누르면 뚜껑 두 장이 서로 자리를 바꿔(Lid1 +Z, Lid2 -Z)
--    통 아이스크림 칸(Lid2 아래, IceCreamTubs z≈903)이 계속 덮여 보였음.
--    → Lid1(막대 아이스크림 칸)은 그대로 두고, Lid2만 막대 칸 쪽(-Z, 3.9)으로 Lid1 아래로 미끄러짐.
--    여닫기는 코드(ShelfShopService.openFridge)가 속성 LidSlide로 하므로 코드는 안 바꿈.
--    VillageService가 마을에 놓을 때 LidSlideLocal → 월드 LidSlide로 바꿔 넣음.
-- 2) 1286에 UV를 다시 편 문 부품(속성 DoorUV1286)의 나무 그림을 문 전용 그림으로 바꿈:
--    원래 그림(75141034609619, 벽·기둥도 같이 씀)에서 판자 이음 짙은 선을 없애고
--    판자 안쪽 결만 늘려 이어 붙인 그림 (scratchpad wood_noseam_1290.py, 이음 경계 14px 섞음,
--    위·아래 나사 틀 줄은 안쪽 줄 거울) → rbxassetid://88198291658333. UV는 그대로.
-- 백업: ServerStorage.Backup_1290_Market (VillageMarket1259, VillageStationery1260 통째)

local SS = game:GetService("ServerStorage")
local A = SS.Assets
local NEW_WOOD = "rbxassetid://88198291658333"

if not SS:FindFirstChild("Backup_1290_Market") then
	local b = Instance.new("Folder")
	b.Name = "Backup_1290_Market"
	A.VillageMarket1259:Clone().Parent = b
	A.VillageStationery1260:Clone().Parent = b
	b.Parent = SS
end

local roots = { A.VillageMarket1259, A.VillageStationery1260 }
local village = workspace:FindFirstChild("DalgonaVillage")
local preview = village and village:FindFirstChild("EditPreview")
if preview then
	table.insert(roots, preview)
end

local doors, lids = 0, 0
for _, r in ipairs(roots) do
	for _, d in ipairs(r:GetDescendants()) do
		if d:IsA("MeshPart") and d:GetAttribute("DoorUV1286") ~= nil then
			d.TextureID = NEW_WOOD
			d:SetAttribute("DoorWood1290", true)
			doors += 1
		end
		if d:IsA("BasePart") and d:GetAttribute("FridgeLid") == "IceFreezer" and d:GetAttribute("GlbNode") == "IceFreezerLid1" then
			d:SetAttribute("LidSlideLocal", Vector3.zero)
			if d:GetAttribute("LidSlide") ~= nil then
				d:SetAttribute("LidSlide", Vector3.zero)
			end
			d:SetAttribute("LidFix1290", "stays")
			lids += 1
		end
	end
end
print(string.format("[1290] door parts %d, lid1 fixed %d", doors, lids))
