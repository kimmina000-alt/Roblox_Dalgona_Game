-- 서버 진입점 (Phase 1 제작 프로토타입 + Phase 2 저장·가게 부지·재료 상점)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Services = script.Parent:WaitForChild("Services")
local WorkstationBuilder = require(Services:WaitForChild("WorkstationBuilder"))
local ProductionService = require(Services:WaitForChild("ProductionService"))
local FactoryBuilder = require(Services:WaitForChild("FactoryBuilder"))
local StallDecor = require(Services:WaitForChild("StallDecor"))
local PlayerDataService = require(Services:WaitForChild("PlayerDataService"))
local PlotService = require(Services:WaitForChild("PlotService"))
local EconomyService = require(Services:WaitForChild("EconomyService"))
local SalesService = require(Services:WaitForChild("SalesService"))
local GrowthService = require(Services:WaitForChild("GrowthService"))
local MachineDisplay = require(Services:WaitForChild("MachineDisplay"))
local FactoryDisplay = require(Services:WaitForChild("FactoryDisplay"))

local remotes = ReplicatedStorage:FindFirstChild("Remotes")
if not remotes then
	remotes = Instance.new("Folder")
	remotes.Name = "Remotes"
	remotes.Parent = ReplicatedStorage
end
for _, name in ipairs({ "StartProduction", "SubmitProduction", "BuyIngredient", "GetPlayerState", "PackDalgona", "GrowthAction", "SubmitPpopgi", "StartMachineMake", "SubmitMachineMake", "CartAction" }) do
	if not remotes:FindFirstChild(name) then
		local rf = Instance.new("RemoteFunction")
		rf.Name = name
		rf.Parent = remotes
	end
end
for _, name in ipairs({ "PlayerState", "Notify", "MakingState", "CartState", "CartEvent" }) do
	if not remotes:FindFirstChild(name) then
		local re = Instance.new("RemoteEvent")
		re.Name = name
		re.Parent = remotes
	end
end

-- 손 작업대 틀 (17b·U8, 2026-11-21): 스폰 앞 공용 작업대는 없애고, 가게 부지마다 작업대를 둠 (PlotService).
-- 2026-11-21 사용자 "기존 작업대 백업해 놓고 ㄷ자 작업대로 교체": 틀 = Studio 편집 모드 Workspace의 WorkstationLayout
-- (ㄷ자 카운터, 사용자가 물건 자리를 직접 옮겨 둠). 게임이 시작되면 Workspace에서 빼서 틀 자리로 옮기므로 게임 안에는 안 보임.
-- 예전 노점 틀은 ServerStorage.Backup.WorkstationTemplate_Old 에 백업만 해 둠 (안 씀).
-- WorkstationLayout이 없을 때만 예전처럼 ServerStorage.Assets.WorkstationTemplate을 꾸며서 씀
do
	local ServerStorage = game:GetService("ServerStorage")
	local assets = ServerStorage:FindFirstChild("Assets")
	if not assets then
		assets = Instance.new("Folder")
		assets.Name = "Assets"
		assets.Parent = ServerStorage
	end
	local layout = workspace:FindFirstChild("WorkstationLayout") or workspace:FindFirstChild("WorkstationPreviewV3")
	local shared = workspace:FindFirstChild("DalgonaWorkstation")
	if layout then
		if shared then
			shared:Destroy()
		end
		local old = assets:FindFirstChild("WorkstationTemplate")
		if old then
			old:Destroy() -- 이번 게임에서만 (편집 모드 원본은 그대로)
		end
		for _, d in ipairs(layout:GetDescendants()) do
			if d:IsA("BillboardGui") and d.Name == "PreviewLabel" then
				d:Destroy()
			end
		end
		-- 편집 화면에서는 틀을 게임 화면 크기(가게 안 = ViewScale 1/2)로 줄여 둠 (2026-11-30 사용자 "편집 화면에서도 손제작대
		-- 플레이 화면에서 보이는 크기로"). 속성 EditScale = 줄인 비율, 피벗 = 바닥 가운데 → 원래 크기로 되돌린 뒤 씀
		local editScale = layout:GetAttribute("EditScale")
		if type(editScale) == "number" and editScale > 0 and math.abs(editScale - 1) > 1e-3 then
			layout:ScaleTo(layout:GetScale() / editScale)
			layout:SetAttribute("EditScale", nil)
		end
		WorkstationBuilder.syncCounter(layout) -- 모양 틀 기울기(RestYaw) 다시 읽기
		layout.Name = "WorkstationTemplate"
		layout.Parent = assets
		StallDecor.grade() -- 색감 보정 (예전에는 꾸미기 dress가 넣었음)
		if layout:GetAttribute("CoalLeft") == nil then
			WorkstationBuilder.setCoal(layout, 1)
		end
	else
		local tpl = assets:FindFirstChild("WorkstationTemplate")
		if not tpl and shared then
			shared.Name = "WorkstationTemplate"
			shared.Parent = assets
			tpl = shared
		elseif shared then
			shared:Destroy()
		end
		if tpl then
			if not tpl:FindFirstChild("Cutter") then
				WorkstationBuilder.buildCutter(tpl) -- 예전 별 전용 틀 → 도안을 바꿔 끼우는 틀
			end
			StallDecor.dress(tpl) -- 식탁보·러그·색감·포장 공간 (2026-11-19~20)
			WorkstationBuilder.streetLayout(tpl) -- 노점 배치: 화로는 테이블 옆 땅 위, 테이블 짧게, 젓가락은 소다 통 옆 (2026-11-21)
			if tpl:GetAttribute("CoalLeft") == nil then
				WorkstationBuilder.setCoal(tpl, 1)
			end
		else
			warn("[Server] 작업대 틀(Workspace.WorkstationLayout / ServerStorage.Assets.WorkstationTemplate)이 없어요 — 가게 작업대를 만들 수 없음")
		end
	end
end

-- Lv5 달고나 공장: 스폰 뒤 공용 공장(0,0,30)은 빼고, 플레이어별 공장 공간에 건물을 놓음 (FactoryDisplay, 2026-11-21)
-- Lv4 연속 생산 설비는 시험 자리(28,0,-14)에서 빼고 가게 기계 자리로 (20번, 2026-11-21: MachineDisplay)

-- 경제(HUD·상점) → 성장(데이터를 처음 불러올 때 듣기 위해 저장보다 먼저) → 저장 → 가게 부지 6칸 → 판매 → 제작 결과 연결
EconomyService.init(PlayerDataService, remotes)
GrowthService.init(PlayerDataService, EconomyService, PlotService, remotes) -- 해금·도감·장비·국자·알바생·일일 목표 (Phase 4)
PlayerDataService.init()
PlotService.init({ notify = EconomyService.notify })
SalesService.init(PlayerDataService, EconomyService, PlotService) -- 진열대 + 손님 (Phase 3)
require(Services:WaitForChild("OrderService")).init(PlayerDataService, EconomyService, PlotService) -- 주문 제작 손님 (D55)
require(Services:WaitForChild("DessertService")).init(PlayerDataService, EconomyService, PlotService) -- 디저트 바 · 달고나 라테 (D73, 1204)
require(Services:WaitForChild("MarketService")).init(PlayerDataService, EconomyService, PlotService) -- 골목 슈퍼마켓·봉지·전화 배달 (D54)
require(Services:WaitForChild("MachineMakeService")).init(PlayerDataService, EconomyService, remotes) -- 2·3단계 기계 직접 만들기 (D35·D41)
require(Services:WaitForChild("BuildService")).init(PlayerDataService, EconomyService, PlotService) -- 건설(꾸미기) 모드 (D53)
require(Services:WaitForChild("DeliveryService")).init(PlayerDataService, EconomyService, PlotService) -- 공장 대량 납품 (D47)
require(Services:WaitForChild("CartService")).init(PlayerDataService, EconomyService, PlotService, remotes) -- 리어카 출장 (D80, 1244)
MachineDisplay.init() -- 가게 기계 자리 모습 (2~4단계 기계, MachineSlot 속성 Stage를 따라 바꿈, 20번)
FactoryDisplay.init() -- 공장 건물(부지별 공장 공간)·가게 뒤 공장 문 모습 (5단계)
-- 레트로 골목 맵 (21번): 길·길 건너 꾸미기 가게 줄·전봇대·소품·골목 끝, 낮 조명. 부지 자리는 건드리지 않음
require(Services:WaitForChild("AlleyBuilder")).build()
-- 골목 슈퍼·문방구 선반: 재고 몇 분마다 채움, 물건을 누르면 삼 (2026-11-28)
require(Services:WaitForChild("VillageService")).init(PlotService) -- 달고나 마을 (1253): 마을 슈퍼·문방구 복제는 선반 훑기(ShelfShop) 전에
require(Services:WaitForChild("ShelfShopService")).init(PlayerDataService, EconomyService)
require(Services:WaitForChild("AutoDoorService")).init() -- 새 슈퍼 미닫이 자동문 (2026-12-01)
require(Services:WaitForChild("StoreGrowthService")).init(PlayerDataService, EconomyService) -- 노점→작은 가게→큰 가게 성장 (1229, 1258부터 마을 자리는 저장·조건)
require(Services:WaitForChild("GrowthCaseService")).init(PlotService) -- 성장 4단계 유리 진열장 = 작업대 앞 진열 칸 (1243)
ProductionService.hooks.mods = GrowthService.mods
ProductionService.hooks.canStart = EconomyService.canMake
ProductionService.hooks.tools = EconomyService.tools -- 도구 없이 누르기·찍기 결과 거절 (D77)
ProductionService.hooks.onStart = EconomyService.onStart -- 나무젓가락 1쌍
ProductionService.hooks.onResult = EconomyService.onMade
ProductionService.hooks.coalStart = EconomyService.coalStart -- 연탄 갈아 넣기 (D44)
ProductionService.hooks.coalBurn = EconomyService.coalBurn
ProductionService.hooks.workstation = PlotService.workstation -- 내 가게 작업대 (17b)
ProductionService.hooks.onPpopgi = EconomyService.onPpopgi -- 뽑기 보너스·쪼개짐 (15번)

ProductionService.init({
	StartProduction = remotes.StartProduction,
	SubmitProduction = remotes.SubmitProduction,
	SubmitPpopgi = remotes.SubmitPpopgi,
	MakingState = remotes.MakingState, -- 만드는 중 신호 → 플레이어 속성 Making (다른 사람 화면에서 칭호 숨김)
})
