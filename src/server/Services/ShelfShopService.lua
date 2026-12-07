-- 골목 슈퍼·문방구 선반 재고와 눌러서 사기 (2026-11-28 사용자, 수치·근거는 GrowthConfig.ShelfShop)
--   선반 물건 = Workspace.Alley 안 속성 ItemId가 있는 부품 (AlleyBuilder가 놓음):
--     슈퍼 봉지 ItemId = "sugar" | "soda" (AlleyMarket.Building.Mk_Goods.Bag) → EconomyService.shelfBuy (1팩, 봉지에 담김)
--     문방구 모양틀 ItemId = "cutter", 속성 ShapeId (AlleyStationery.St_Goods.Cutter_<id>) → 아직 안 열린 도안을 미리 삼
--   재고는 서버 공용: 물건 하나 = 재고 하나. 사면 그 물건이 안 보이고(속성 InStock = false) 못 누름. restockSeconds마다 빈 자리를 다 채움.
--   누르기 = 물건마다 ClickDetector (컴퓨터 마우스·폰 터치 둘 다). 가까이(clickDistance) 있어야 눌림, 서버에서도 거리를 다시 확인.
--     1252: 다른 3D가 앞을 가려 ClickDetector가 못 받으면 클라이언트 ShelfTapClient → Remotes.ShelfTap(부품)으로 같은 onClick
--   화면에 보이는 것: 물건에 마우스를 올리면 이름·값 (ClickDetector 커서), 사면 알림(Remotes.Notify)
--   Workspace.Alley 속성 ShelfRestockAt = 다음 채우는 서버 시각 (workspace:GetServerTimeNow 기준)
--   1216: 선반 상자(속성 ItemId 부품)가 투명한 누르는 판이고 그 안에 3D(SugarBowlMesh·SodaCanMesh 등)가 있으면 사고 채울 때 3D도 같이 숨기고 보임.
--   도구 (D77, 묶음 1214): 슈퍼 선반 ItemId = "presser" | "cutters" (3D ServerStorage.Assets.Shelf.ShelfPresser / ShelfCutterSet) → EconomyService.buyTool.
--     재고 없이 늘 있음. 골목에 아직 없으면 시작 때 슈퍼 계산대(MarketCounter) 윗면에 하나씩 놓음 (3D 세션이 선반 자리로 옮기면 그대로 씀).
--     선반의 Uncommon 이상 모양틀은 모양틀 기본 묶음(cutters)을 산 뒤에만 팜
--   새 슈퍼 (2026-12-01 사용자, 3D 세션): Workspace 바로 아래 속성 ShelfRoot = true인 모델 안 물건도 같이 걸음 (Workspace.AlleyMarket_New1130).
--     물건 속성 AlwaysStock = true → 사도 안 사라짐 (선반 한 줄이 메시 하나라서). 설탕·소다 줄, 아이스크림 냉장고(ItemId "iceCream").
--     속성 OpenSound = 누를 때 그 자리에서 나는 소리 (냉장고 문 여는 소리, 1216부터 클라이언트 FridgeSoundClient가 냄). 속성 Fridge = 냉장고 이름 → 같은 이름의 FridgeLid 부품을
--     LidSlide(월드 방향 Vector3)만큼 밀었다가 잠시 뒤 되돌림 (뚜껑 열고 꺼내는 모습)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local G = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GrowthConfig"))
local ShapeCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ShapeCatalog"))

local ShelfShop = {}

local C = G.ShelfShop or { restockSeconds = 300, clickDistance = 12, levelAhead = 2, cutterPrice = {} }
local Data, Economy
local items = {} -- 선반 물건 부품 목록
local busy = {} -- [player] = true (한 번에 하나씩)
local lids = {} -- [냉장고 이름] = { 부품, ... } (FridgeLid)
local lidOpen = {} -- [냉장고 이름] = 닫힐 시각
local TweenService = game:GetService("TweenService")

local ING = {}
for _, ing in ipairs(G.Ingredients) do
	ING[ing.id] = ing
end

local function notify(player, text)
	if Economy and Economy.notify then
		Economy.notify(player, text)
	end
end

local function setStock(p, inStock)
	p:SetAttribute("InStock", inStock)
	if p:GetAttribute("ShownTransparency") == nil then
		p:SetAttribute("ShownTransparency", p.Transparency)
	end
	p.Transparency = inStock and p:GetAttribute("ShownTransparency") or 1
	-- 새 슈퍼 벽선반 상자 (2026-12-01): 상품 그림이 부품 위 Decal이라 그림도 같이 숨김
	for _, d in ipairs(p:GetChildren()) do
		if d:IsA("Decal") or d:IsA("Texture") then
			if d:GetAttribute("ShownTransparency") == nil then
				d:SetAttribute("ShownTransparency", d.Transparency)
			end
			d.Transparency = inStock and d:GetAttribute("ShownTransparency") or 1
		elseif d:IsA("BasePart") then
			-- 1216: 선반 상자는 투명한 누르는 판, 보이는 모양은 그 안 3D(설탕 그릇·소다 깡통) → 같이 숨김
			if d:GetAttribute("ShownTransparency") == nil then
				d:SetAttribute("ShownTransparency", d.Transparency)
			end
			d.Transparency = inStock and d:GetAttribute("ShownTransparency") or 1
		end
	end
	local cd = p:FindFirstChildOfClass("ClickDetector")
	if cd then
		cd.MaxActivationDistance = inStock and C.clickDistance or 0
	end
end

local function cutterPrice(entry)
	return entry and C.cutterPrice[entry.grade] or nil
end

-- 모양틀 미리 사기
local function buyCutter(player, p)
	local id = p:GetAttribute("ShapeId")
	local entry = id and ShapeCatalog.get(id)
	local d = Data.get(player)
	if not (entry and d) then
		return false
	end
	if table.find(d.unlockedShapes, id) then
		notify(player, entry.name .. " 모양틀은 벌써 있어요")
		return false
	end
	if not G.hasTool(d, "cutters") then
		notify(player, G.josa(G.Tools.cutters.name, "을", "를") .. " 먼저 사요 (누름판 다음)")
		return false
	end
	local need = G.UnlockLevel[entry.grade]
	local price = cutterPrice(entry)
	if not (need and price) then
		notify(player, entry.name .. " 모양틀은 도감을 채우면 열려요")
		return false
	end
	local from = math.max(1, need - (C.levelAhead or 0))
	if (d.level or 1) < from then
		notify(player, string.format("%s 모양틀은 Lv%d부터 살 수 있어요 (Lv%d에 저절로 열려요)", entry.name, from, need))
		return false
	end
	if d.coins < price then
		notify(player, string.format("돈이 모자라요 (%s 필요)", G.won(price)))
		return false
	end
	Data.update(player, function(dd)
		dd.coins -= price
		table.insert(dd.unlockedShapes, id)
	end)
	player:SetAttribute("UnlockedShapes", table.concat(Data.get(player).unlockedShapes, ","))
	notify(player, string.format("%s 모양틀을 샀어요! (-%s)", entry.name, G.won(price)))
	return true
end

-- 냉장고 뚜껑 밀어 열었다 닫기 (누를 때마다, 사기 성공과 상관없이)
-- 문 여는 소리는 1216부터 클라이언트 FridgeSoundClient가 누르는 순간 바로 냄 (서버에서 Sound를 만들면 받아서 불러오느라 늦게 났음)
local function openFridge(p)
	local name = p:GetAttribute("Fridge")
	local parts = name and lids[name]
	if not parts then
		return
	end
	local closeAt = os.clock() + 1.6
	local wasOpen = lidOpen[name] ~= nil
	lidOpen[name] = closeAt
	if not wasOpen then
		for _, lp in ipairs(parts) do
			local home = lp:GetAttribute("LidHome")
			TweenService:Create(lp, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { CFrame = home + (lp:GetAttribute("LidSlide") or Vector3.zero) }):Play()
		end
	end
	task.delay(1.6, function()
		if lidOpen[name] ~= closeAt then
			return -- 그 사이 또 누름 → 나중 것이 닫음
		end
		lidOpen[name] = nil
		for _, lp in ipairs(parts) do
			TweenService:Create(lp, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { CFrame = lp:GetAttribute("LidHome") }):Play()
		end
	end)
end

local function onClick(player, p)
	if busy[player] or p:GetAttribute("InStock") == false then
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root or (root.Position - p.Position).Magnitude > C.clickDistance + 4 then
		return
	end
	if p:GetAttribute("OpenSound") or p:GetAttribute("Fridge") then
		openFridge(p)
	end
	busy[player] = true
	local ok = false
	local item = p:GetAttribute("ItemId")
	if item == "cutter" then
		ok = buyCutter(player, p)
	elseif G.Tools[item] then
		-- 도구 (D77): 재고 없이 늘 있음 → 사도 선반에서 안 빠짐
		local r = Economy.buyTool(player, item, true)
		if not r.ok and r.reason then
			notify(player, r.reason)
		end
	elseif ING[item] then
		local r = Economy.shelfBuy(player, item)
		ok = r and r.ok
		if ok then
			notify(player, string.format("%s %d개를 샀어요 (-%s)", ING[item].name, r.amount, G.won(r.cost)))
		elseif r and r.reason then
			notify(player, r.reason)
		end
	end
	if ok and not p:GetAttribute("AlwaysStock") then
		setStock(p, false)
	end
	busy[player] = nil
end

local itemSet = {} -- [부품] = true (Remotes.ShelfTap 검사)

local function hook(p)
	if p:GetAttribute("ShelfHooked") then
		return
	end
	p:SetAttribute("ShelfHooked", true)
	table.insert(items, p)
	itemSet[p] = true
	p.CanQuery = true -- 눌리려면 광선에 맞아야 함
	local cd = Instance.new("ClickDetector")
	cd.MaxActivationDistance = C.clickDistance
	cd.CursorIcon = ""
	cd.Parent = p
	cd.MouseClick:Connect(function(player)
		onClick(player, p)
	end)
	-- 마우스를 올리면 보이는 이름 (ClickDetector는 이름을 못 띄워서 부품 속성으로 남김: 클라이언트가 쓰고 싶으면)
	local item = p:GetAttribute("ItemId")
	if item == "cutter" then
		local entry = ShapeCatalog.get(p:GetAttribute("ShapeId") or "")
		local need = entry and G.UnlockLevel[entry.grade]
		local what = cutterPrice(entry) and G.won(cutterPrice(entry)) or (need and string.format("Lv%d 기본", need)) or "도감 보상"
		p:SetAttribute("ShelfLabel", entry and string.format("%s 모양틀 · %s", entry.name, what))
	elseif ING[item] then
		-- 1259: 속성 ShelfName이 있으면 이름표만 그 이름 (마을 새 슈퍼 백설탕·황설탕 칸 = 둘 다 재료 "설탕", 사용자 결정)
		p:SetAttribute("ShelfLabel", string.format("%s %d개 · %s", p:GetAttribute("ShelfName") or ING[item].name, ING[item].pack, G.won(ING[item].price)))
	elseif G.Tools[item] then
		p:SetAttribute("ShelfLabel", string.format("%s · %s", G.Tools[item].name, G.won(G.Tools[item].price)))
	end
	setStock(p, true)
end

-- 도구 상품 (D77): 골목에 ItemId presser·cutters가 없으면 Assets.Shelf의 3D를 슈퍼 계산대 윗면에 놓음. 3D가 없으면 건너뜀
local TOOL_ASSET = { presser = "ShelfPresser", cutters = "ShelfCutterSet" }
local function placeTools(alley)
	local have = {}
	for _, d in ipairs(alley:GetDescendants()) do
		local id = d:GetAttribute("ItemId")
		if id and G.Tools[id] then
			have[id] = true
		end
	end
	local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
	local shelf = assets and assets:FindFirstChild("Shelf")
	local market = alley:FindFirstChild("AlleyMarket")
	local counter = market and market:FindFirstChild("MarketCounter", true)
	if not (shelf and counter and counter:IsA("BasePart")) then
		return
	end
	local k = 0
	for _, id in ipairs(G.ToolOrder or { "presser", "cutters" }) do
		local tpl = shelf:FindFirstChild(TOOL_ASSET[id])
		if tpl and not have[id] then
			k += 1
			local c = tpl:Clone()
			c.Name = "Tool_" .. id
			local cf, size
			if c:IsA("Model") then
				cf, size = c:GetBoundingBox()
			else
				cf, size = c.CFrame, c.Size
			end
			-- 계산대 윗면, 가운데에서 옆으로 나란히 (presser 왼쪽, cutters 오른쪽).
			-- MarketCounter는 계산대 뒤 바닥 표시 판이라(1214 시험: 상자가 계산대 뒤 바닥에 묻힘) 앞(LookVector)으로 0~6칸 가며
			-- 위에서 아래로 쏴서 처음 나오는 높은 면(계산대 윗면 Mk_CounterTop)에 놓음. 못 찾으면 표시 판 위
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { counter, c, market:FindFirstChild("Tool_presser"), market:FindFirstChild("Tool_cutters") }
			local spot, topY = counter.CFrame * CFrame.new((k - 1.5) * 2.2, 0, 0), nil
			for dz = 0, 6, 0.5 do
				local s2 = counter.CFrame * CFrame.new((k - 1.5) * 2.2, 0, -dz)
				local hit = workspace:Raycast(s2.Position + Vector3.new(0, 6, 0), Vector3.new(0, -8, 0), params) -- 천장에 안 닿게 낮게
				if hit and hit.Position.Y > counter.Position.Y + 1.5 and not hit.Instance:FindFirstAncestorWhichIsA("Humanoid") and not (hit.Instance.Parent and hit.Instance.Parent:FindFirstChildOfClass("Humanoid")) then
					spot, topY = s2 * CFrame.new(0, 0, -0.6), hit.Position.Y -- 앞 가장자리에서 조금 안쪽
					break
				end
			end
			topY = topY or (counter.Position.Y + counter.Size.Y / 2)
			local top = (spot - spot.Position) + Vector3.new(spot.Position.X, topY + size.Y / 2, spot.Position.Z)
			local parts = c:IsA("Model") and c:GetDescendants() or { c }
			for _, d in ipairs(parts) do
				if d:IsA("BasePart") then
					d.Anchored = true
					d:SetAttribute("ItemId", id)
				end
			end
			if c:IsA("Model") then
				c:PivotTo(top * cf:ToObjectSpace(c:GetPivot()))
			else
				c.CFrame = top
			end
			c.Parent = market
		end
	end
end

local function scanRoot(root)
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") then
			if d:GetAttribute("ItemId") then
				hook(d)
			end
			local lid = d:GetAttribute("FridgeLid")
			if lid and d:GetAttribute("LidHome") == nil then
				d:SetAttribute("LidHome", d.CFrame)
				lids[lid] = lids[lid] or {}
				table.insert(lids[lid], d)
			end
		end
	end
end

local function scan()
	local alley = workspace:FindFirstChild("Alley")
	if alley then
		pcall(placeTools, alley)
		scanRoot(alley)
	end
	-- 새 슈퍼처럼 골목 밖에 놓인 가게 (속성 ShelfRoot)
	for _, m in ipairs(workspace:GetChildren()) do
		if m:GetAttribute("ShelfRoot") then
			scanRoot(m)
		end
	end
	-- 1253 달고나 마을 슈퍼·문방구 복제 (VillageService가 Workspace.VillageShops 폴더 안에 둠)
	local village = workspace:FindFirstChild("VillageShops")
	if village then
		for _, m in ipairs(village:GetChildren()) do
			if m:GetAttribute("ShelfRoot") then
				scanRoot(m)
			end
		end
	end
	return #items
end

-- 다시 채움. 반환: 채운 수, 채운 물건 종류 { [ItemId] = true }
local function restock()
	local n, kinds = 0, {}
	for _, p in ipairs(items) do
		if p.Parent and p:GetAttribute("InStock") == false then
			setStock(p, true)
			n += 1
			kinds[p:GetAttribute("ItemId") or "?"] = true
		end
	end
	return n, kinds
end

-- 재입고 알림 (1217 사용자): 실제로 다시 채운 게 있을 때만, 골목 슈퍼·문방구 가까이 있는 사람에게 (멀리 있는 사람은 안 받음).
-- 채우기는 restockSeconds(1217부터 10분)마다라 알림도 많아야 10분에 한 번. 같은 사람에게 notifyCooldown 안에 두 번은 안 보냄
local lastNotified = {} -- [player] = os.clock()
local function shopsNear(root)
	for _, d in ipairs(items) do
		if d.Parent and (root.Position - d.Position).Magnitude <= (C.restockNotifyRange or 90) then
			return true
		end
	end
	return false
end
-- 1218 사용자 "이장님 마을 방송": 서버의 모든 사람에게 C.restockBroadcast.lines를 한 줄씩 gap초 간격으로.
-- 만들기 화면 중(플레이어 속성 Making)이면 끝날 때까지 기다렸다가 (최대 waitMax초, 넘으면 이번 방송은 건너뜀)
local broadcasting = {} -- [player] = true (같은 사람에게 겹쳐 틀지 않음)
local function broadcastTo(player, B)
	if broadcasting[player] then
		return
	end
	broadcasting[player] = true
	task.spawn(function()
		local t0 = os.clock()
		while player.Parent and player:GetAttribute("Making") and os.clock() - t0 < (B.waitMax or 300) do
			task.wait(1)
		end
		if player.Parent and not player:GetAttribute("Making") then
			for i, line in ipairs(B.lines) do
				if not player.Parent then
					break
				end
				if i > 1 then
					task.wait(B.gap or 2.5)
				end
				notify(player, line)
			end
		end
		broadcasting[player] = nil
	end)
end

local function announceRestock(kinds)
	local B = C.restockBroadcast
	if B and B.lines and #B.lines > 0 then
		for _, player in ipairs(Players:GetPlayers()) do
			broadcastTo(player, B)
		end
		return
	end
	local names = {}
	if kinds.sugar or kinds.soda then
		table.insert(names, "설탕·소다")
	end
	if kinds.cutter then
		table.insert(names, "모양틀")
	end
	-- 1218: 조사를 마지막 글자 받침에 맞춤 ("설탕·소다가", "모양틀이")
	local text = G.josa(#names > 0 and table.concat(names, ", ") or "물건", "이", "가") .. " 다시 들어왔어요! (골목 슈퍼 선반)"
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local last = lastNotified[player]
		if root and shopsNear(root) and not (last and os.clock() - last < (C.restockNotifyCooldown or 240)) then
			lastNotified[player] = os.clock()
			notify(player, text)
		end
	end
end

function ShelfShop.init(dataService, economyService)
	Data, Economy = dataService, economyService
	local n = scan()
	print(string.format("[ShelfShop] 선반 물건 %d개, %d초마다 채움", n, C.restockSeconds))
	-- 1252 (사용자 "식소다 클릭 잘 안 됨"): 새 슈퍼 천장 3D(Mk_Look.천장.001)의 충돌 모양이 맨 윗줄 식소다 앞을 덮어서
	-- ClickDetector 광선이 식소다까지 못 감 (아래 줄 설탕은 눌림). 클라이언트 ShelfTapClient가 물건만 맞히는 광선을 다시 쏴서
	-- 맞으면 이 이벤트로 알림 → 거리·재고 검사는 onClick 그대로
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local tapEvent = remotes:FindFirstChild("ShelfTap")
	if not tapEvent then
		tapEvent = Instance.new("RemoteEvent")
		tapEvent.Name = "ShelfTap"
		tapEvent.Parent = remotes
	end
	local lastTap = {}
	tapEvent.OnServerEvent:Connect(function(player, p)
		if typeof(p) ~= "Instance" or not itemSet[p] or not p.Parent then
			return
		end
		local now = os.clock()
		if lastTap[player] and now - lastTap[player] < 0.3 then
			return
		end
		lastTap[player] = now
		onClick(player, p)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastTap[player] = nil
		busy[player] = nil
		lastNotified[player] = nil
		broadcasting[player] = nil
	end)
	task.spawn(function()
		while true do
			local alley = workspace:FindFirstChild("Alley")
			if alley then
				alley:SetAttribute("ShelfRestockAt", workspace:GetServerTimeNow() + C.restockSeconds)
			end
			task.wait(C.restockSeconds)
			local n, kinds = restock()
			if n > 0 then
				announceRestock(kinds)
			end
		end
	end)
end

return ShelfShop
