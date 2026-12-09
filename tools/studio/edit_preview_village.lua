-- 1280 사용자 "편집 모드랑 플레이 모드 맵 동일하게" (2026-12-10, 답 "Play처럼 모두 1단계")
-- 달고나 마을 편집 화면 미리보기를 게임 서버와 같은 코드로 다시 지음 = "아무도 안 들어온 Play" 모습:
--   - 부지 6곳 가게 = 1단계, 꾸밈 색 없음, 간판 "달고나 가게"   (StoreGrowthService.previewLook = 게임 put()과 같은 buildLook)
--   - 마을 슈퍼·문방구 = 새 모델(VillageMarket1259·VillageStationery1260)을 게임 자리에 (VillageService.previewShops = 게임 Village.init과 같은 buildShops)
--   - 부지마다 공장 문 (틀 Workspace.PlotLayout.FactoryDoor를 PlotService.fitVillageDoor로 = 게임 fitVillage와 같은 식)
--   - 부지마다 출고장 칠판 (DeliveryService.previewBoard = 게임 buildDock과 같은 makeBoard)
--   - 리어카는 없음 (게임에서도 주인이 산 리어카만 나옴)
-- 지은 것은 DalgonaVillage.EditPreview 폴더(속성 EditPreview = true, 잠금) → 게임 시작 때 Village.init이 지우고 진짜로 다시 지음.
-- 예전 미리보기(PreviewStore<i>·PreviewCart<i>·PreviewMarket·PreviewStationery, 1253 village_1253.lua)는 지움.
-- 부지·자리·틀을 옮긴 뒤 이 도구를 다시 돌리면 편집 화면도 Play와 같아짐. 편집용 자리 표시(Sites·Spots 반투명 판)는 그대로 둠.
-- 실행: Studio 편집 화면, MCP execute_luau (datamodel Edit). 처음 한 번 백업 ServerStorage.Backup_1280_EditPreview
local SS = game:GetService("ServerStorage")
local Services = game:GetService("ServerScriptService").Server.Services
local v = workspace:FindFirstChild("DalgonaVillage")
assert(v, "DalgonaVillage 없음")

if not SS:FindFirstChild("Backup_1280_EditPreview") then
	local b = Instance.new("Folder")
	b.Name = "Backup_1280_EditPreview"
	for _, c in ipairs(v:GetChildren()) do
		if c:GetAttribute("EditPreview") then
			c:Clone().Parent = b
		end
	end
	b.Parent = SS
end

-- 모듈은 고친 Source가 바로 쓰이게 복제본을 require (편집 화면은 require 결과를 기억함)
local function fresh(name)
	local src = Services:FindFirstChild(name)
	local c = src:Clone()
	c.Name = name .. "_EditPreviewTmp"
	c.Parent = Services
	local ok, mod = pcall(require, c)
	c:Destroy()
	assert(ok, tostring(mod))
	return mod
end
local StoreGrowth = fresh("StoreGrowthService")
local Village = fresh("VillageService")
local Plots = fresh("PlotService")
local Delivery = fresh("DeliveryService")

-- 예전 미리보기 지움
for _, c in ipairs(v:GetChildren()) do
	if c:GetAttribute("EditPreview") or c.Name == "EditPreview" then
		c:Destroy()
	end
end

local F = Instance.new("Folder")
F.Name = "EditPreview"
F:SetAttribute("EditPreview", true)
F:SetAttribute("Note", "편집 화면 미리보기 (tools/studio/edit_preview_village.lua). 게임 시작 때 지워지고 서버가 같은 코드로 다시 지음. 여기서 고치지 말 것")

local out = {}
local spots = v:FindFirstChild("Spots")
local layoutDoor = workspace:FindFirstChild("PlotLayout") and workspace.PlotLayout:FindFirstChild("FactoryDoor")
for i = 1, 6 do
	local m = StoreGrowth.previewLook(i, 1)
	if m then
		m.Parent = F
	end
	if layoutDoor then
		local d = layoutDoor:Clone()
		for _, x in ipairs(d:GetDescendants()) do
			if x:IsA("ProximityPrompt") or x:IsA("LuaSourceContainer") then
				x:Destroy()
			end
		end
		d.Name = "FactoryDoor" .. i
		if Plots.fitVillageDoor(d, i) then
			d.Parent = F
		else
			d:Destroy()
		end
	end
	local site = v.Sites:FindFirstChild("Site" .. i)
	local dock = spots and spots:FindFirstChild("DeliveryDock" .. i)
	if site and dock then
		local b = Delivery.previewBoard(F, site.CFrame * CFrame.new(0, site.Size.Y / 2, 0), dock)
		b.Name = "DeliveryBoard" .. i
	end
	table.insert(out, string.format("부지%d 가게 %s", i, m and m.Name or "없음"))
end
Village.previewShops(F)
for _, c in ipairs(F:GetChildren()) do
	if c:IsA("Model") and (c.Name == "VillageMarket" or c.Name == "VillageStationery") then
		table.insert(out, c.Name)
	end
end

for _, d in ipairs(F:GetDescendants()) do
	if d:IsA("BasePart") then
		d.Anchored = true
		d.Locked = true
	elseif d:IsA("ProximityPrompt") or d:IsA("LuaSourceContainer") then
		d:Destroy()
	end
end
F.Parent = v
return table.concat(out, ", ")
