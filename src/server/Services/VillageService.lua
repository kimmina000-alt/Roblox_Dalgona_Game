-- 달고나 마을 (2026-12-07 묶음 1253, 사용자 "첨부 사진 참고하여 마을 맵 구현. 현재 있는 부지 건드리지 말고 옆에 따로 건축.
-- 달고나 가게는 성장 테스트 중인 건물로, 손제작대부터 5단계 가게에 리어카까지 배치할 수 있도록 개인 부지").
--   마을 모양 = 편집 화면 Workspace.DalgonaVillage (tools/studio/village_1253.lua가 만듦, 사용자가 옮기고 고칠 수 있음):
--     Sites.Site1~6   개인 부지 6칸의 가게 자리 (바닥 가운데, 앞 -Z = 광장 쪽). 가게 1~5단계는 StoreGrowthService가 놓음.
--     Spots.Cart1~6   그 부지 리어카 자리 (바닥 가운데, 앞 -Z)
--     Spots.Sign1~6   (1277 사용자 "표지판 삭제"로 없앰. 있으면 예전처럼 SurfaceGui 글 OwnerLabel에 주인 이름)
--     Spots.MarketSpot / StationerySpot   공용 슈퍼·문방구 자리 (바닥 가운데, 앞 -Z = 광장 쪽)
--     Spots.VillageSpawn   마을 입구 (순간이동 도착), Spots.GatePortal = 마을 입구 [골목으로]·[내 가게로] 버튼
--     Spots.AlleyPortal    골목 쪽 [달고나 마을] 버튼 (스폰 옆)
--     속성 EditPreview = true인 것은 편집 화면 미리보기 (게임 시작 때 지움)
--   사용자 결정 (1253): 마을 부지 = 성장·제작만 (손님·진열·판매는 지금 골목 부지 그대로), 성장은 시험용(조건 없음·저장 안 함),
--     공용 슈퍼·문방구 = 골목 것 복제 + 기능(장보기·선반·모양틀), 학교·업그레이드 구역·확장 구역은 겉모습만.
--   슈퍼·문방구 복제 = Workspace.VillageShops (속성 ShelfRoot → ShelfShopService 선반, 계산대 속성 MarketCounter → MarketService·MarketClient).
--     AlleyBuilder.build() 뒤, ShelfShopService.init() 앞에 불러야 함 (ServerMain).
--   리어카: 그 부지 주인이 리어카를 샀으면(플레이어 속성 CartOwned) 접은 리어카(Assets.Carts.Cart1Stand), 아니면 "팝니다" 반투명.
--     버튼 CartPrompt = 골목 가게 옆 리어카와 같은 출장 창 (CartTripUi).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local G = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GrowthConfig"))

local Village = {}

local function bottomCF(p)
	return p.CFrame - p.CFrame.UpVector * (p.Size.Y / 2)
end

local function hideMarker(p)
	if p:IsA("BasePart") then
		p.Transparency = 1
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		for _, d in ipairs(p:GetDescendants()) do
			if d:IsA("Decal") or d:IsA("SurfaceGui") then
				d:Destroy()
			end
		end
	end
end

-- 골목 가게를 복제해 자리(바닥 가운데, 앞 -Z)에 맞춤: 문(앞) 방향을 자리 앞으로 돌리고 상자 바닥 가운데를 자리에
local function placeCopy(src, spotCF, frontPartNames)
	local m = src:Clone()
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		end
	end
	local cf, size = m:GetBoundingBox()
	local front
	for _, n in ipairs(frontPartNames) do
		local p = m:FindFirstChild(n, true)
		if p and p:IsA("BasePart") then
			front = p.Position - cf.Position
			break
		end
	end
	if not front then
		front = m:GetPivot().LookVector -- 문을 못 찾으면 모델 기준점 앞(-Z)
	end
	front = Vector3.new(front.X, 0, front.Z)
	if front.Magnitude < 1e-3 then
		front = Vector3.new(0, 0, -1)
	end
	-- 1255: 문 위치 - 상자 가운데는 어림이라 비스듬함(슈퍼 23°, 문방구 62°) → 모델 기준점 축 4방향 중 가장 가까운 쪽으로 맞춤
	local pv = m:GetPivot()
	local lf = pv:VectorToObjectSpace(front)
	local la = math.atan2(lf.X, lf.Z)
	la = math.floor(la / (math.pi / 2) + 0.5) * (math.pi / 2)
	front = pv:VectorToWorldSpace(Vector3.new(math.sin(la), 0, math.cos(la)))
	front = Vector3.new(front.X, 0, front.Z)
	local want = Vector3.new(spotCF.LookVector.X, 0, spotCF.LookVector.Z).Unit
	local a1 = math.atan2(front.X, front.Z)
	local a2 = math.atan2(want.X, want.Z)
	local rot = CFrame.Angles(0, a2 - a1, 0)
	-- 상자 가운데 기준으로 돌림
	local center = CFrame.new(cf.Position)
	m:PivotTo(center * rot * center:Inverse() * m:GetPivot())
	local cf2, size2 = m:GetBoundingBox()
	local bottom = Vector3.new(cf2.X, cf2.Y - size2.Y / 2, cf2.Z)
	m:PivotTo(m:GetPivot() + (spotCF.Position - bottom))
	return m, size
end

local function setShelfRoot(m)
	m:SetAttribute("ShelfRoot", true)
	m:SetAttribute("Village", true)
end

-- 1259 사용자 "마을 공용 슈퍼를 새 모델로 (선반 설탕·소다 진열·구매, 아이스크림 냉장고 구매)". 골목 슈퍼는 그대로.
-- 새 슈퍼 건물 (3D 세션이 넣음), 먼저 찾는 순서:
--   ① 편집 화면 틀 Workspace.VillageMarketTemplate (Model): 편집 화면에 놓인 자리 그대로 씀 (게임 시작 때 원본은 ServerStorage로 옮기고 복제)
--   ② ServerStorage.Assets.VillageMarket1259 (예전 이름 VillageMarket도 찾음, Model): 기준점 = 바닥 가운데, 앞(-Z) = 문 = 광장 쪽
--      → 마을 Spots.MarketSpot 바닥에 그대로 PivotTo (3D 세션 약속 1259)
-- 모델 안 표시 (이름·속성, 자세한 것은 docs/VILLAGE_MARKET_1259.md):
--   문 MarketDoor (또는 Mk_Pt_Door) · 계산대 MarketCounter (또는 Mk_Pt_Customer) · 사장님 Mk_Pt_Owner (없으면 계산대 옆으로 어림)
--   선반 물건 = 속성 ItemId "sugar"|"soda" 부품 (투명한 누르는 판, 예: Shelf_Sugar1·Shelf_Sugar2·Shelf_Soda1) · AlwaysStock = true면 사도 안 사라짐
--   냉장고 = 속성 ItemId "iceCream", AlwaysStock, Fridge = 냉장고 이름 (예: IceFreezer), OpenSound (소리 id, true면 기본 문 소리)
--     뚜껑 부품 FridgeLid = 같은 이름, LidSlideLocal = 모델 기준점 기준 밀 거리 (놓은 뒤 월드 LidSlide로 바꿔 넣음), 또는 LidSlide = 월드 거리
--   Mk_Goods (진열 묶음, 멀면 클라이언트가 숨김)
local AlleyBuilder = require(script.Parent:WaitForChild("AlleyBuilder"))
local FRIDGE_SOUND = "rbxassetid://9118124760" -- 골목 슈퍼 아이스크림 냉장고와 같은 문 소리

-- 1264 사용자 "슈퍼랑 문방구 문 미닫이로 구현. 효과음 넣기": 문짝 Model(또는 부품)에 속성 DoorSlideLocal (Vector3, 건물 기준점 기준 미는 거리)이 있으면
-- 놓인 방향의 월드 거리 DoorSlide로 바꾸고 AutoDoor = true → 서버 AutoDoorService가 사람이 다가오면 옆으로 밀어 열고 멀어지면 닫음.
-- SlideSfx = true → DoorBellClient가 문종에 더해 미닫이 여닫는 소리. DoorRange 없으면 8
local function markSlideDoors(building, pivot)
	local n = 0
	for _, d in ipairs(building:GetDescendants()) do
		local ds = d:GetAttribute("DoorSlideLocal")
		if typeof(ds) == "Vector3" and (d:IsA("Model") or d:IsA("Folder") or d:IsA("BasePart")) then
			d:SetAttribute("DoorSlide", pivot:VectorToWorldSpace(ds))
			d:SetAttribute("AutoDoor", true)
			d:SetAttribute("SlideSfx", true)
			if d:GetAttribute("DoorRange") == nil then
				d:SetAttribute("DoorRange", 8)
			end
			n += 1
		end
	end
	return n
end
local function newVillageMarket(mSpot, preview)
	local building
	local base -- 앞벽 바깥 가운데 바닥 (앞 = LookVector = 밖)
	local t = workspace:FindFirstChild("VillageMarketTemplate")
	local sa = ServerStorage:FindFirstChild("Assets")
	local src = sa and (sa:FindFirstChild("VillageMarket1259") or sa:FindFirstChild("VillageMarket"))
	if t and t:IsA("Model") then
		if not preview then
			t.Parent = ServerStorage -- 게임에서 두 번 보이지 않게 (편집 화면 원본은 장소에 그대로)
		end
		building = t:Clone()
	elseif src and src:IsA("Model") and mSpot then
		building = src:Clone()
		building:PivotTo(bottomCF(mSpot))
	else
		return nil
	end
	local pivot = building:GetPivot()
	for _, d in ipairs(building:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			-- 1259 시험: 가져온 모델에 안 고정된 부품(100개)이 있어 Play 때 벽이 쓰러짐 → 건물은 모두 고정
			d.Anchored = true
			-- 뚜껑 미는 거리: 모델 기준 → 놓인 방향의 월드 거리 (ShelfShopService는 월드 LidSlide를 씀)
			local ls = d:GetAttribute("LidSlideLocal")
			if typeof(ls) == "Vector3" then
				d:SetAttribute("LidSlide", pivot:VectorToWorldSpace(ls))
			end
			-- 1259 사용자: 백설탕·황설탕 칸은 둘 다 재료 "설탕", 이름표만 다르게 (3D 세션 Shelf_Sugar1 = 백, Shelf_Sugar2 = 황)
			if d:GetAttribute("ShelfName") == nil and d:GetAttribute("ItemId") == "sugar" then
				local n = d.Name:lower()
				if n:find("sugar2") or n:find("brown") then
					d:SetAttribute("ShelfName", "황설탕")
				elseif n:find("sugar1") or n:find("white") then
					d:SetAttribute("ShelfName", "백설탕")
				end
			end
			if d:GetAttribute("OpenSound") == true then
				d:SetAttribute("OpenSound", FRIDGE_SOUND) -- FridgeSoundClient는 소리 id 문자열을 씀
			end
		end
	end
	markSlideDoors(building, pivot)
	local marker = building:FindFirstChild("Mk_Pt_Door", true)
	if marker and marker:IsA("BasePart") then
		base = marker.CFrame * CFrame.new(0, -marker.Size.Y / 2, 1.5) -- 문 바깥 1.5 표시 → 앞벽
	else
		-- 기준점(바닥 가운데, 앞 -Z)에서 모델 상자 앞면까지
		local cf, size = building:GetBoundingBox()
		local front = pivot:PointToObjectSpace(cf.Position).Z - size.Z / 2
		base = pivot * CFrame.new(0, 0, front)
	end
	print("[Village] 새 마을 슈퍼: " .. ((t and t:IsA("Model")) and "편집 화면 틀 VillageMarketTemplate" or ("Assets." .. src.Name)))
	return AlleyBuilder.wrapMarket(building, base, "VillageMarket")
end

-- 1260 사용자 "문방구 새 glb로 교체 (기능 그대로)": 마을 문방구 새 건물 (3D 세션이 넣음). 먼저 찾는 순서:
--   ① 편집 화면 틀 Workspace.VillageStationeryTemplate (Model, 놓인 자리 그대로)
--   ② ServerStorage.Assets.VillageStationery1260 (예전 이름 VillageStationery도 찾음): 기준점 = 바닥 가운데, 앞(-Z) = 문 = 광장 쪽 → Spots.StationerySpot 바닥에 PivotTo
--   ③ 둘 다 없으면 예전처럼 골목 문방구 복제
-- 기능은 골목 문방구와 같음: 선반 판(속성 Display = "cutters")에 도안 모양틀을 세우고 누르면 삼 (ItemId "cutter" + ShapeId, ShelfShopService),
--   탁자(Display = "ladles")에 국자. 모델에 이미 ItemId "cutter" 부품이나 St_Goods가 있으면 그대로 씀. 문 표시 Mk_Pt_Door(또는 St_Door), 계산대 St_Counter(겉모습)
local function newVillageStationery(sSpot, preview)
	local building
	local t = workspace:FindFirstChild("VillageStationeryTemplate")
	local sa = ServerStorage:FindFirstChild("Assets")
	local src = sa and (sa:FindFirstChild("VillageStationery1260") or sa:FindFirstChild("VillageStationery"))
	if t and t:IsA("Model") then
		if not preview then
			t.Parent = ServerStorage -- 게임에서 두 번 보이지 않게 (편집 화면 원본은 장소에 그대로)
		end
		building = t:Clone()
	elseif src and src:IsA("Model") and sSpot then
		building = src:Clone()
		building:PivotTo(bottomCF(sSpot))
	else
		return nil
	end
	local hasGoods = building:FindFirstChild("St_Goods", true) ~= nil
	for _, d in ipairs(building:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = true -- 1259 슈퍼처럼 가져온 모델에 안 고정된 부품이 있어도 쓰러지지 않게
			if d:GetAttribute("ItemId") then
				hasGoods = true
			end
		end
	end
	markSlideDoors(building, building:GetPivot())
	local m = Instance.new("Model")
	m.Name = "VillageStationery"
	m:SetAttribute("Stationery", true)
	building.Name = "Building"
	building.Parent = m
	if not hasGoods then
		AlleyBuilder.fillStationery(building, m)
	end
	print("[Village] 새 마을 문방구: " .. ((t and t:IsA("Model")) and "편집 화면 틀 VillageStationeryTemplate" or ("Assets." .. src.Name)))
	return m
end

local function teleportTo(player, cf)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root then
		-- 스트리밍(반경 256): 골목 ↔ 마을은 멀어서 도착 자리 둘레를 먼저 받게 함 (1258)
		pcall(function()
			player:RequestStreamAroundAsync(cf.Position, 5)
		end)
		if char.Parent then
			char:PivotTo(cf + Vector3.new(0, 3.5, 0))
		end
	end
end

local function prompt(parent, name, action, object, key)
	local pr = Instance.new("ProximityPrompt")
	pr.Name = name
	pr.ActionText = action
	pr.ObjectText = object or ""
	pr.HoldDuration = 0
	pr.MaxActivationDistance = 12
	pr.RequiresLineOfSight = false
	if key then
		pr.KeyboardKeyCode = key
	end
	pr.Parent = parent
	return pr
end

-- 공용 슈퍼·문방구 겉모습+기능 부품 (게임 Village.init과 편집 화면 미리보기 tools/studio/edit_preview_village.lua가 같이 씀, 1280).
-- preview = 편집 화면: 틀(Workspace.Village*Template)을 ServerStorage로 치우지 않음
local function buildShops(spots, shops, preview)
	local alley = workspace:FindFirstChild("Alley")
	local mSpot = spots and spots:FindFirstChild("MarketSpot")
	local sSpot = spots and spots:FindFirstChild("StationerySpot")
	local market = alley and alley:FindFirstChild("AlleyMarket")
	local stat = alley and alley:FindFirstChild("AlleyStationery")
	-- 1259: 새 슈퍼 모델이 있으면 그것, 없으면 예전처럼 골목 슈퍼 복제
	local newM = newVillageMarket(mSpot, preview)
	if newM or (market and mSpot) then
		local m = newM or placeCopy(market, bottomCF(mSpot), { "MarketDoor", "Mk_Pt_Door", "MarketSpot", "MarketCounter" })
		m.Name = "VillageMarket"
		setShelfRoot(m)
		local counter = m:FindFirstChild("MarketCounter", true)
		if counter and counter:IsA("BasePart") then
			counter:SetAttribute("MarketCounter", true)
		end
		local keeper = m:FindFirstChild("Shopkeeper", true)
		if keeper then
			keeper:SetAttribute("VillageCopy", true) -- 골목 사장님 동작 스크립트는 골목 것만 움직임 (여기선 서 있기만)
		end
		m.Parent = shops
	elseif mSpot then
		warn("[Village] 골목 슈퍼(Workspace.Alley.AlleyMarket)가 없어 마을 슈퍼를 못 놓음")
	end
	-- 1260: 새 문방구 모델이 있으면 그것, 없으면 예전처럼 골목 문방구 복제
	local newS = newVillageStationery(sSpot, preview)
	if newS or (stat and sSpot) then
		local m = newS or placeCopy(stat, bottomCF(sSpot), { "StationeryDoor", "St_Door", "Mk_Pt_Door", "StationerySpot", "St_Counter" })
		m.Name = "VillageStationery"
		setShelfRoot(m)
		m.Parent = shops
	end
	return mSpot, sSpot
end

-- 1280 사용자 "편집 모드랑 플레이 모드 맵 동일하게": 편집 화면에 게임과 같은 슈퍼·문방구를 parent 폴더에 지음
function Village.previewShops(parent)
	local village = workspace:FindFirstChild("DalgonaVillage")
	return buildShops(village and village:FindFirstChild("Spots"), parent, true)
end

function Village.init(PlotService)
	local village = workspace:FindFirstChild("DalgonaVillage")
	if not village then
		return
	end
	local spots = village:FindFirstChild("Spots")
	-- 편집 화면 미리보기 지움
	for _, d in ipairs(village:GetDescendants()) do
		if d:GetAttribute("EditPreview") == true then
			d:Destroy()
		end
	end

	---------------------------------------------------------------- 공용 슈퍼·문방구 (골목 것 복제, 기능 그대로)
	local shops = Instance.new("Folder")
	shops.Name = "VillageShops"
	local mSpot, sSpot = buildShops(spots, shops, false)
	if mSpot then
		hideMarker(mSpot)
	end
	if sSpot then
		hideMarker(sSpot)
	end
	shops.Parent = workspace

	---------------------------------------------------------------- 순간이동 (마을 입구 ↔ 골목)
	local spawnPart = spots and spots:FindFirstChild("VillageSpawn")
	local spawnCF = spawnPart and bottomCF(spawnPart) or village:GetPivot()
	if spawnPart then
		hideMarker(spawnPart)
	end
	-- 1258 (Q6): 처음 나타나는 자리 = 마을 입구. 부지를 받으면 PlotService가 내 부지 앞으로 옮김
	local villagePlots = G.Plots and G.Plots.villageSites == true
	if villagePlots and spawnPart then
		local sl = workspace:FindFirstChildOfClass("SpawnLocation")
		if sl then
			sl.CFrame = spawnCF * CFrame.new(0, sl.Size.Y / 2 + 0.05, 0)
		end
	end
	local alleyPortal = spots and spots:FindFirstChild("AlleyPortal")
	local gate = spots and spots:FindFirstChild("GatePortal")
	if gate then
		-- 1258 (Q7): 집이 마을이 됨 → [골목으로] = 골목(슈퍼·문방구 거리) 입구, [내 가게로] = 마을 안 내 부지 앞
		local home = prompt(gate, "VillageHome", "골목으로", villagePlots and "골목 슈퍼·문방구" or "내 골목 가게", Enum.KeyCode.E)
		home.Triggered:Connect(function(p)
			if villagePlots and alleyPortal then
				teleportTo(p, bottomCF(alleyPortal) * CFrame.new(0, 0, -6) * CFrame.Angles(0, math.pi, 0))
			else
				PlotService.teleportHome(p)
			end
		end)
		local mine = prompt(gate, "VillageMine", "내 가게로", "마을 부지", Enum.KeyCode.R)
		mine.UIOffset = Vector2.new(0, 70)
		mine.Triggered:Connect(function(p)
			local _, i = PlotService.get(p)
			if villagePlots then
				PlotService.teleportHome(p)
				return
			end
			local site = i and village:FindFirstChild("Sites") and village.Sites:FindFirstChild("Site" .. i)
			if site then
				teleportTo(p, bottomCF(site) * CFrame.new(0, 0, -(site.Size.Z / 2) - 10) * CFrame.Angles(0, math.pi, 0))
			end
		end)
	end
	if alleyPortal then
		local go = prompt(alleyPortal, "ToVillage", "달고나 마을", "마을로 가기", Enum.KeyCode.E)
		go.Triggered:Connect(function(p)
			teleportTo(p, spawnCF)
		end)
	end

	---------------------------------------------------------------- 부지 간판 이름 · 리어카
	local carts = Instance.new("Folder")
	carts.Name = "VillageCarts"
	carts.Parent = workspace
	local assets = ServerStorage:FindFirstChild("Assets")
	local cartFolder = assets and assets:FindFirstChild("Carts")
	local stand = cartFolder and (cartFolder:FindFirstChild("Cart1Stand") or cartFolder:FindFirstChild("Cart1"))
	local tier1 = G.Cart and G.Cart.tiers and G.Cart.tiers[1]

	local cartSpots = {}
	for i = 1, 6 do
		local sp = spots and spots:FindFirstChild("Cart" .. i)
		if sp and sp:IsA("BasePart") then
			cartSpots[i] = bottomCF(sp)
			hideMarker(sp)
		end
	end

	local shown = {} -- [i] = { key, model }
	local function ownerOf(i)
		local sg = workspace:FindFirstChild("StoreGrowthSites")
		local f = sg and sg:FindFirstChild("StoreGrowth" .. i)
		local id = f and f:GetAttribute("OwnerUserId")
		if type(id) ~= "number" then
			-- 성장 자리가 아직 없으면 가게 부지 주인
			local plot = PlotService.plotAt(i)
			local o = plot and plot.owner
			return typeof(o) == "Instance" and o or nil
		end
		return Players:GetPlayerByUserId(id)
	end

	local function syncCart(i)
		local cf = cartSpots[i]
		-- 1258 (Q8): 마을 부지면 진짜 리어카(CartService, 부지 CartStandSpot = Spots.Cart<i>)만 씀
		if villagePlots then
			return
		end
		if not (cf and stand) then
			return
		end
		local owner = ownerOf(i)
		local owned = owner and owner:GetAttribute("CartOwned") == true
		local key = owner and (tostring(owner.UserId) .. (owned and "o" or "s")) or nil
		local cur = shown[i]
		if cur and cur.key == key then
			return
		end
		if cur and cur.model then
			cur.model:Destroy()
		end
		shown[i] = { key = key }
		if not owner then
			return
		end
		local m = stand:Clone()
		m.Name = "VillageCart" .. i
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				if not owned and d.Transparency < 1 then
					d.Transparency = math.max(d.Transparency, 0.45)
				end
			end
		end
		m:PivotTo(cf)
		m:SetAttribute("OwnerUserId", owner.UserId)
		m:SetAttribute("ForSale", not owned or nil)
		local holder = m.PrimaryPart or m:FindFirstChild("Bed") or m:FindFirstChildWhichIsA("BasePart", true)
		if holder then
			local pr = prompt(holder, "CartPrompt", owned and "리어카" or "리어카 사기", owned and "출장" or (tier1 and G.won and G.won(tier1.price) or ""))
			pr.MaxActivationDistance = (G.Cart and G.Cart.promptDistance) or 10
		end
		m.Parent = carts
		shown[i].model = m
	end

	local signs = {}
	for i = 1, 6 do
		local s = spots and spots:FindFirstChild("Sign" .. i)
		local label = s and s:FindFirstChild("OwnerLabel", true)
		if label and label:IsA("TextLabel") then
			signs[i] = label
		end
	end
	local function syncSign(i)
		local label = signs[i]
		-- 1258 (Q8): 마을 부지면 간판 글은 PlotService(부지 간판)가 씀
		if label and not villagePlots then
			local owner = ownerOf(i)
			label.Text = owner and (owner.DisplayName .. "의 가게") or "빈 부지"
		end
	end

	task.spawn(function()
		while true do
			for i = 1, 6 do
				pcall(syncCart, i)
				pcall(syncSign, i)
			end
			task.wait(1)
		end
	end)
	print(string.format("[Village] 달고나 마을 준비 (슈퍼 %s, 문방구 %s)", tostring(shops:FindFirstChild("VillageMarket") ~= nil), tostring(shops:FindFirstChild("VillageStationery") ~= nil)))
end

return Village
