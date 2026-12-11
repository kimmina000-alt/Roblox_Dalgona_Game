-- 리어카 출장 (GDD 26장 D80, 묶음 1244)
--  - 리어카 사기 (G.Cart.tiers, Lv6 · 50,000원 · 적재 20). 가게 옆에 리어카(Plot<i>.Cart, ProximityPrompt CartPrompt)
--  - 싣기·내리기: 보관함(d.stock, 진열 칸 아닌 것) ↔ 리어카(d.cart.load)
--  - 출장: 장소 공간(workspace.Trips.Trip_<UserId>, 플레이어마다 따로)으로 순간이동, 한 판 G.Trips.places[id].seconds초.
--    장소 손님이 와서 줄 서고 인내가 줄어듦. 손님을 누르면(ClickDetector ServeClick 또는 CartAction "serve") 리어카에서 맞는 것을 팖
--    (값 = 진열값 × priceMult). 끝나면 판 수로 별 1~3, 처음 별 3개 보상, 남은 달고나는 보관함으로, 가게 입구로 돌아감.
--  - 현장 손 제작 = 내 손 작업대를 출장 동안 리어카 옆으로 옮김 (PlotService.setTripPlace, 지금 ProductionService 그대로).
--    출장 중에 만든 달고나는 제작 화면이 끝나면(속성 Making 풀림) 리어카에 실림.
--  - 출장 중에도 가게(기계·알바·손님)는 그대로 돎 (이 서비스는 가게를 건드리지 않음)
-- Remote·상태 약속: 노트 cart-trip-1244-api.md (Remotes.CartAction / CartState / CartEvent)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local G = require(Shared:WaitForChild("GrowthConfig"))
local ShapeCatalog = require(Shared:WaitForChild("ShapeCatalog"))

local CartService = {}

local Data, Economy, Plots = nil, nil, nil
local Collection = nil -- CollectionService (손님 도감, 처음 쓸 때 가져옴)
local remotes = nil
local trips = {} -- [player] = 진행 중인 출장
local lastAction = {} -- [player] = os.clock()

local function now()
	return workspace:GetServerTimeNow()
end

local function notify(player, text)
	if Economy then
		Economy.notify(player, text)
	end
end

local function event(player, t)
	if remotes and player.Parent then
		remotes.CartEvent:FireClient(player, t)
	end
end

local function rank(g)
	return G.GradeRank[g or ""] or 0
end

local function keyOf(it)
	return tostring(it.s) .. "|" .. (it.plain and "p" or "") .. (it.bread and "b" or "")
end

local function wantKey(arg)
	if type(arg) ~= "table" or type(arg.s) ~= "string" then
		return nil
	end
	return arg.s .. "|" .. (arg.plain and "p" or "") .. (arg.bread and "b" or "")
end

-- HUD stockList와 같은 모양으로 묶기
local function groupList(items)
	local list, by = {}, {}
	for _, it in ipairs(items) do
		if type(it) == "table" and it.s then
			local k = keyOf(it)
			local e = by[k]
			if not e then
				e = { s = it.s, plain = it.plain and true or nil, bread = it.bread and true or nil, n = 0, g = {}, pk = 0 }
				by[k] = e
				table.insert(list, e)
			end
			e.n += 1
			if it.g then
				e.g[it.g] = (e.g[it.g] or 0) + 1
			end
			if it.pk then
				e.pk += 1
			end
		end
	end
	return list
end

local function cartOf(d)
	d.cart = type(d.cart) == "table" and d.cart or { owned = false, tier = 0, stars = {}, load = {} }
	d.cart.stars = type(d.cart.stars) == "table" and d.cart.stars or {}
	d.cart.load = type(d.cart.load) == "table" and d.cart.load or {}
	return d.cart
end

local function starsOf(d, placeId)
	local c = cartOf(d)
	local st = c.stars[placeId]
	if type(st) ~= "table" then
		st = {}
		c.stars[placeId] = st
	end
	return st
end

---------------------------------------------------------------- 상태 (CartState)
local function buildState(player, d)
	local c = cartOf(d)
	local tier = G.Cart.tiers[c.tier or 0]
	local nextTier = G.Cart.tiers[(c.tier or 0) + 1]
	local places = {}
	for _, id in ipairs(G.Trips.order) do
		local pl = G.Trips.places[id]
		if pl then
			local st = starsOf(d, id)
			local diffs = {}
			for n, df in ipairs(pl.diffs) do
				table.insert(diffs, {
					n = n,
					open = G.tripOpen(d, id, n),
					stars = tonumber(st[n]) or 0,
					goals = df.goals,
					patience = df.patience,
					interval = df.interval,
					accept = df.accept,
					grades = df.grades,
					minQ = df.minQ,
					wantChance = df.wantChance,
					firstReward = df.firstReward,
					gotReward = (tonumber(st[n]) or 0) >= 3,
				})
			end
			table.insert(places, { id = id, name = pl.name, icon = pl.icon, level = pl.level, unlocked = (d.level or 1) >= pl.level, seconds = pl.seconds, diffs = diffs })
		end
	end
	local t = trips[player]
	local tripState = nil
	if t then
		tripState = {
			place = t.placeId,
			diff = t.diff,
			name = t.pl.name,
			endsAt = t.endsAt,
			seconds = t.pl.seconds,
			sold = t.sold,
			coins = t.coins,
			goals = t.df.goals,
			minQ = t.df.minQ,
			accept = t.df.accept,
			stars = G.tripStars(t.df.goals, t.sold),
			missed = t.missed,
			waiting = t.waitingCount or 0,
			rushUntil = (t.rushUntil and t.rushUntil > now()) and t.rushUntil or nil,
		}
	end
	return {
		owned = c.owned == true,
		tier = c.tier or 0,
		cap = tier and tier.cap or 0,
		buy = (not c.owned) and nextTier and { level = nextTier.level, price = nextTier.price, cap = nextTier.cap, name = nextTier.name } or nil,
		load = groupList(c.load),
		loadCount = #c.load,
		-- loadAll이 거르는 기준 (loadRule 기본값 = 학교 앞 난이도 1). UI 싣기 창이 품질 기준으로 씀
		loadMinQPlace = G.Trips.order[1],
		loadMinQ = (function()
			local pl = G.Trips.places[G.Trips.order[1]]
			return pl and pl.diffs[1] and pl.diffs[1].minQ or nil
		end)(),
		loadAccept = (function()
			local pl = G.Trips.places[G.Trips.order[1]]
			return pl and pl.diffs[1] and pl.diffs[1].accept or nil
		end)(),
		places = places,
		trip = tripState,
	}
end

function CartService.push(player)
	local d = Data and Data.get(player)
	if not d or not player.Parent then
		return
	end
	local c = cartOf(d)
	player:SetAttribute("CartOwned", c.owned == true)
	player:SetAttribute("CartLoad", #c.load)
	if remotes then
		remotes.CartState:FireClient(player, buildState(player, d))
	end
end

---------------------------------------------------------------- 모델 도우미
local function assets()
	return ServerStorage:FindFirstChild("Assets")
end

local function anchorAll(m, collide)
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanCollide = collide == true
			p.CanTouch = false
		end
	end
	if m:IsA("BasePart") then
		m.Anchored = true
	end
end

local function part(parent, name, size, cf, color, material, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color or Color3.new(1, 1, 1)
	p.Material = material or Enum.Material.SmoothPlastic
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local function marker(parent, name, cf)
	return part(parent, name, Vector3.new(1, 0.2, 1), cf * CFrame.new(0, 0.1, 0), Color3.new(1, 0, 1), nil, { Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false })
end

-- 표시 부품의 바닥 가운데 CFrame (방향 = 부품 방향)
local function spotCF(p)
	if not (p and p:IsA("BasePart")) then
		return nil
	end
	return CFrame.new(p.Position - p.CFrame.UpVector * (p.Size.Y / 2)) * p.CFrame.Rotation
end

-- 모델 기준점과 발바닥 높이 차이 (발을 땅에 놓으려고)
local function footOffset(m)
	local ok, cf, size = pcall(function()
		return m:GetBoundingBox()
	end)
	if not ok then
		return 0
	end
	return m:GetPivot().Y - (cf.Y - size.Y / 2)
end

---------------------------------------------------------------- 리어카 모델
-- 임시 리어카 (3D 에셋 Assets.Carts.Cart1이 없을 때): 기준 = 바닥 가운데, 앞 = -Z. 위에 ItemSpot 20개
local function buildTempCart()
	local m = Instance.new("Model")
	m.Name = "Cart"
	local base = CFrame.new()
	local wood = Color3.fromRGB(150, 98, 66) -- 골목 나무 #966242 (1252 콘셉트 컬러)
	part(m, "Bed", Vector3.new(6, 0.4, 3.4), base * CFrame.new(0, 2.4, 0), wood, Enum.Material.Wood)
	part(m, "RimF", Vector3.new(6, 0.5, 0.2), base * CFrame.new(0, 2.85, -1.6), wood, Enum.Material.Wood)
	part(m, "RimB", Vector3.new(6, 0.5, 0.2), base * CFrame.new(0, 2.85, 1.6), wood, Enum.Material.Wood)
	for _, x in ipairs({ -2.4, 2.4 }) do
		local w = part(m, "Wheel", Vector3.new(0.4, 2.2, 2.2), base * CFrame.new(x * 1.08, 1.1, 0), Color3.fromRGB(90, 58, 38)) -- 호두나무 #5A3A26
		w.Shape = Enum.PartType.Cylinder
	end
	part(m, "Handle", Vector3.new(0.25, 0.25, 3), base * CFrame.new(-1.2, 2.6, 3), wood, Enum.Material.Wood)
	part(m, "Handle2", Vector3.new(0.25, 0.25, 3), base * CFrame.new(1.2, 2.6, 3), wood, Enum.Material.Wood)
	local k = 0
	for row = 0, 3 do
		for col = 0, 4 do
			k += 1
			marker(m, "ItemSpot" .. k, base * CFrame.new(-2.2 + col * 1.1, 2.6, -1.1 + row * 0.75))
		end
	end
	m.PrimaryPart = nil
	m.WorldPivot = base
	m:SetAttribute("Temp", true)
	return m
end

-- stand = true: 가게 옆에 세워 둔 접은 모습 (Cart<n>Stand, 없으면 펼친 것)
local function cartTemplate(tier, stand)
	local a = assets()
	local f = a and a:FindFirstChild("Carts")
	local base = "Cart" .. tostring(tier or 1)
	local src = f and ((stand and f:FindFirstChild(base .. "Stand")) or f:FindFirstChild(base))
	if src and src:IsA("Model") then
		local m = src:Clone()
		m.Name = "Cart"
		return m
	end
	return buildTempCart()
end

-- 리어카 위에 실은 달고나 보이기 (ItemSpot<n> 자리마다 작은 원판, 최대 그 자리 수)
local function showLoad(cart, n)
	if not cart then
		return
	end
	local old = cart:FindFirstChild("LoadShow")
	if old then
		old:Destroy()
	end
	local f = Instance.new("Folder")
	f.Name = "LoadShow"
	for k = 1, n do
		local spot = cart:FindFirstChild("ItemSpot" .. k, true)
		if not (spot and spot:IsA("BasePart")) then
			break
		end
		local cf = spotCF(spot)
		local disc = part(f, "Dalgona", Vector3.new(0.12, 0.9, 0.9), cf * CFrame.new(0, 0.06, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(214, 150, 70), Enum.Material.SmoothPlastic, { CanCollide = false, CanQuery = false, CanTouch = false })
		disc.Shape = Enum.PartType.Cylinder
	end
	f.Parent = cart
end

-- 가게 옆 리어카 (접은 Cart1Stand; 안 샀으면 "팝니다" 모습). 자리 = 부지 틀 CartStandSpot(예전 이름 CartSpot), 없으면 입구 옆
local function placeHomeCart(player)
	local d = Data.get(player)
	local plot = Plots.get(player)
	if not (d and plot and plot.model) then
		return
	end
	local c = cartOf(d)
	local cart = plot.model:FindFirstChild("Cart")
	-- 자리 표시 부품은 게임에서 안 보이게 (리어카가 없어도)
	for _, name in ipairs({ "CartStandSpot", "CartSpot" }) do
		local sp = plot.model:FindFirstChild(name, true)
		if sp and sp:IsA("BasePart") then
			sp.Transparency = 1
			sp.CanCollide = false
			sp.CanQuery = false
			sp.CanTouch = false
		end
	end
	-- 사기 전(PM 2026-12-05): 같은 자리에 접은 리어카를 "팝니다" 모습(반투명 + 가격표)으로 세우고, 프롬프트를 누르면 사기 창.
	-- 사면 진짜 리어카로 바꿈 (속성 ForSale로 구분)
	local saleTier = (not c.owned) and G.Cart.tiers[(c.tier or 0) + 1] or nil
	if not c.owned and not saleTier then
		if cart then
			cart:Destroy()
		end
		return
	end
	local forSale = saleTier ~= nil
	if cart and (cart:GetAttribute("ForSale") == true) ~= forSale then
		cart:Destroy()
		cart = nil
	end
	if not cart then
		cart = cartTemplate(forSale and 1 or c.tier, true)
		anchorAll(cart, true)
		if forSale then
			cart:SetAttribute("ForSale", true)
			for _, p in ipairs(cart:GetDescendants()) do
				if p:IsA("BasePart") and p.Transparency < 1 then
					p.Transparency = math.max(p.Transparency, 0.45)
				end
			end
		end
		local spot = plot.model:FindFirstChild("CartStandSpot", true) or plot.model:FindFirstChild("CartSpot", true)
		local cf = spot and spotCF(spot)
		if not cf then
			local entry = plot.model:FindFirstChild("Entry")
			if entry and entry:IsA("BasePart") then
				local floorCF = spotCF(entry)
				cf = floorCF * CFrame.new(G.Cart.homeOffset)
			else
				cf = plot.cframe * CFrame.new(G.Cart.homeOffset)
			end
		end
		cart:PivotTo(cf)
		cart:SetAttribute("OwnerUserId", player.UserId)
		local holder = cart.PrimaryPart or cart:FindFirstChild("Bed") or cart:FindFirstChildWhichIsA("BasePart", true)
		if holder then
			local pr = Instance.new("ProximityPrompt")
			pr.Name = "CartPrompt"
			pr.ActionText = forSale and "리어카 사기" or "리어카"
			pr.ObjectText = forSale and G.won(saleTier.price) or "출장"
			pr.HoldDuration = 0
			pr.RequiresLineOfSight = false
			pr.MaxActivationDistance = G.Cart.promptDistance
			pr.Parent = holder
			if forSale then
				-- 가격표 (불투명·테두리 없음, 가까이에서만)
				local bb = Instance.new("BillboardGui")
				bb.Name = "SaleTag"
				bb.Size = UDim2.fromOffset(150, 46)
				bb.StudsOffsetWorldSpace = Vector3.new(0, 5, 0)
				bb.MaxDistance = 45
				bb.LightInfluence = 0
				bb.AlwaysOnTop = false
				local bg = Instance.new("Frame")
				bg.Size = UDim2.fromScale(1, 1)
				bg.BackgroundColor3 = Color3.fromRGB(255, 246, 222)
				bg.BorderSizePixel = 0
				local corner = Instance.new("UICorner")
				corner.CornerRadius = UDim.new(0, 16)
				corner.Parent = bg
				local tl = Instance.new("TextLabel")
				tl.BackgroundTransparency = 1
				tl.Size = UDim2.new(1, -12, 1, -6)
				tl.Position = UDim2.fromOffset(6, 3)
				tl.TextScaled = true
				tl.Font = Enum.Font.GothamBold
				tl.TextColor3 = Color3.fromRGB(92, 64, 44)
				tl.Text = string.format("🛒 팝니다\n%s · Lv%d부터", G.won(saleTier.price), saleTier.level)
				tl.Parent = bg
				bg.Parent = bb
				bb.Parent = holder
			end
		end
		cart.Parent = plot.model
	end
	if not forSale then
		showLoad(cart, #c.load)
	end
end

---------------------------------------------------------------- 출장 장소
local function tripOrigin(player)
	local _, i = Plots.get(player)
	i = i or 1
	return CFrame.new(G.Trips.origin + G.Trips.spacing * (i - 1))
end

-- 임시 학교 앞 (3D 에셋 Assets.TripPlaces.School이 없을 때). 기준 = 바닥 가운데, 앞 = -Z (손님 쪽)
local function buildTempPlace(placeId)
	local m = Instance.new("Model")
	m.Name = "Place"
	local o = CFrame.new()
	part(m, "Ground", Vector3.new(140, 1, 140), o * CFrame.new(0, -0.5, 0), Color3.fromRGB(214, 194, 156), Enum.Material.Concrete, { CanCollide = true })
	part(m, "Road", Vector3.new(140, 0.05, 14), o * CFrame.new(0, 0.03, -30), Color3.fromRGB(169, 163, 154), Enum.Material.Asphalt)
	-- 학교 담장·정문
	part(m, "WallL", Vector3.new(50, 6, 1.5), o * CFrame.new(-40, 3, -50), Color3.fromRGB(239, 228, 204), Enum.Material.Brick, { CanCollide = true })
	part(m, "WallR", Vector3.new(50, 6, 1.5), o * CFrame.new(40, 3, -50), Color3.fromRGB(239, 228, 204), Enum.Material.Brick, { CanCollide = true })
	local gate = part(m, "GateSign", Vector3.new(30, 3, 1), o * CFrame.new(0, 9, -50), Color3.fromRGB(62, 92, 128), nil, { CanCollide = false })
	local sg = Instance.new("SurfaceGui")
	sg.Face = Enum.NormalId.Back
	sg.CanvasSize = Vector2.new(600, 60)
	local tl = Instance.new("TextLabel")
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundTransparency = 1
	tl.Text = (G.Trips.places[placeId] and G.Trips.places[placeId].name or "출장") .. " · 달고나 골목 초등학교"
	tl.TextScaled = true
	tl.TextColor3 = Color3.new(1, 1, 1)
	tl.Font = Enum.Font.GothamBold
	tl.Parent = sg
	sg.Parent = gate
	part(m, "GatePostL", Vector3.new(1.5, 10, 1.5), o * CFrame.new(-15, 5, -50), Color3.fromRGB(47, 110, 98), nil, { CanCollide = true })
	part(m, "GatePostR", Vector3.new(1.5, 10, 1.5), o * CFrame.new(15, 5, -50), Color3.fromRGB(47, 110, 98), nil, { CanCollide = true })
	-- 표시 부품 (투명)
	local face = CFrame.Angles(0, 0, 0) -- 앞 = -Z
	marker(m, "PlayerSpawn", o * CFrame.new(0, 0, 10) * face)
	marker(m, "CartSpot", o * CFrame.new(-5, 0, 0) * face)
	marker(m, "StationSpot", o * CFrame.new(6, 0, 2) * face)
	marker(m, "CustomerSpawn1", o * CFrame.new(-8, 0, -48))
	marker(m, "CustomerSpawn2", o * CFrame.new(8, 0, -48))
	marker(m, "CustomerSpawn3", o * CFrame.new(-60, 0, -30))
	for k = 1, G.Trips.maxQueue do
		marker(m, "QueueSpot" .. k, o * CFrame.new(-5 + (k - 1) * 0.6, 0, -4 - (k - 1) * 3.2) * CFrame.Angles(0, math.pi, 0))
	end
	marker(m, "ExitSpot", o * CFrame.new(60, 0, -30))
	m.WorldPivot = o
	m:SetAttribute("Temp", true)
	return m
end

local PLACE_ASSET = { school = "School" }

local function placeTemplate(placeId)
	local a = assets()
	local f = a and a:FindFirstChild("TripPlaces")
	local src = f and f:FindFirstChild(PLACE_ASSET[placeId] or placeId)
	if src and src:IsA("Model") then
		local m = src:Clone()
		m.Name = "Place"
		return m
	end
	return buildTempPlace(placeId)
end

local function findSpots(place, prefix)
	local out = {}
	for k = 1, 50 do
		local p = place:FindFirstChild(prefix .. k, true)
		if not p then
			break
		end
		out[k] = p
	end
	return out
end

---------------------------------------------------------------- 손님
local function tempCustomer()
	local m = Instance.new("Model")
	m.Name = "Cust"
	local colors = { Color3.fromRGB(240, 120, 120), Color3.fromRGB(120, 170, 240), Color3.fromRGB(250, 200, 90), Color3.fromRGB(140, 210, 140) }
	local c = colors[math.random(#colors)]
	local body = part(m, "Body", Vector3.new(1.4, 1.8, 1), CFrame.new(0, 1.7, 0), c)
	local head = part(m, "Head", Vector3.new(1.2, 1.2, 1.2), CFrame.new(0, 3.2, 0), Color3.fromRGB(255, 220, 190))
	head.Shape = Enum.PartType.Ball
	part(m, "LegL", Vector3.new(0.5, 0.8, 0.5), CFrame.new(-0.35, 0.4, 0), Color3.fromRGB(60, 60, 90))
	part(m, "LegR", Vector3.new(0.5, 0.8, 0.5), CFrame.new(0.35, 0.4, 0), Color3.fromRGB(60, 60, 90))
	part(m, "Bag", Vector3.new(1.2, 1.2, 0.5), CFrame.new(0, 1.9, 0.75), Color3.fromRGB(90, 60, 140)) -- 책가방 (등 = +Z)
	m.PrimaryPart = body
	m.WorldPivot = CFrame.new()
	return m
end

local function customerModel()
	local a = assets()
	for _, folderName in ipairs({ "TripCustomers", "Customers" }) do
		local f = a and a:FindFirstChild(folderName)
		if f then
			local list = {}
			for _, c in ipairs(f:GetChildren()) do
				if c:IsA("Model") then
					table.insert(list, c)
				end
			end
			if #list > 0 then
				return list[math.random(#list)]:Clone()
			end
		end
	end
	return tempCustomer()
end

-- 손님 종류 id (손님 도감): 모델 속성 CustomerType, 없으면 이름 Customer_<id>
local function customerTypeOf(m)
	local id = m:GetAttribute("CustomerType")
	if type(id) == "string" and id ~= "" then
		return id
	end
	return m.Name:match("^Customer_(.+)$")
end

local function collection()
	if not Collection then
		local ok, mod = pcall(function()
			return require(script.Parent:WaitForChild("CollectionService", 5))
		end)
		Collection = ok and mod or false
	end
	return Collection or nil
end

local function placeCustomer(c, pos, faceDir)
	local flat = Vector3.new(faceDir.X, 0, faceDir.Z)
	if flat.Magnitude < 1e-3 then
		flat = Vector3.new(0, 0, -1)
	end
	local p = pos + Vector3.new(0, c.foot, 0)
	c.model:PivotTo(CFrame.lookAt(p, p + flat.Unit))
	c.pos = pos
end

-- 이 난이도 손님이 사는 달고나인가 (accept·등급·최소 품질). want = 도안 id | "any"
local function matches(it, want, df)
	if type(it) ~= "table" or not it.s or rank(it.g) < rank(df.minQ) then
		return false
	end
	local isShape = not it.plain and not it.bread
	if df.accept ~= "any" then
		if not isShape then
			return false
		end
		if df.grades then
			local e = ShapeCatalog.get(it.s)
			if not (e and table.find(df.grades, e.grade)) then
				return false
			end
		end
	end
	if want == "any" then
		return true
	end
	return isShape and it.s == want
end

-- 원하는 것: 특정 도안(wantChance, 열어 둔 grades 도안 중에서) / 나머지는 "아무거나"(난이도가 받는 것 중)
local function rollWant(d, df)
	if (df.wantChance or 0) <= 0 or math.random() >= df.wantChance then
		return "any"
	end
	local pool = {}
	for _, id in ipairs(d.unlockedShapes or {}) do
		local e = ShapeCatalog.get(id)
		if e and (not df.grades or table.find(df.grades, e.grade)) then
			table.insert(pool, id)
		end
	end
	if #pool == 0 then
		return "any"
	end
	return pool[math.random(#pool)]
end

---------------------------------------------------------------- 출장 진행
local finish -- (player, reason)

local function queueOrder(t)
	local list = {}
	for _, c in pairs(t.customers) do
		if c.state == "walk" or c.state == "wait" then
			table.insert(list, c)
		end
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	return list
end

local function retarget(t)
	local list = queueOrder(t)
	for k, c in ipairs(list) do
		local spot = t.queueSpots[math.min(k, #t.queueSpots)]
		c.target = spot and spotCF(spot).Position or t.cartCF.Position
		c.qIndex = k
	end
	t.waitingCount = #list
end

local function leave(t, c, state)
	c.state = state
	c.model:SetAttribute("State", state)
	local exitSpot = t.exitSpot and spotCF(t.exitSpot)
	c.target = exitSpot and exitSpot.Position or (c.pos + Vector3.new(0, 0, -40))
	c.leaveAt = os.clock() + 12
	local cd = c.model:FindFirstChild("ServeClick")
	if cd then
		cd:Destroy()
	end
	retarget(t)
end

local function serve(player, custId)
	local t = trips[player]
	if not t or t.ended then
		return { ok = false, msg = "출장 중이 아니에요" }
	end
	local c = t.customers[tonumber(custId) or -1]
	if not c or (c.state ~= "wait" and c.state ~= "walk") then
		return { ok = false, msg = "그 손님은 이미 갔어요" }
	end
	if c.state == "walk" then
		return { ok = false, msg = "손님이 아직 오는 중이에요" }
	end
	local sold, price, shape = false, 0, nil
	Data.update(player, function(d)
		local load = cartOf(d).load
		local pick = nil
		for i, it in ipairs(load) do
			if matches(it, c.want, t.df) then
				pick = i
				break
			end
		end
		if not pick then
			return false
		end
		local it = table.remove(load, pick)
		price = math.floor(math.max(0, tonumber(it.p) or 0) * t.pl.priceMult / 10 + 0.5) * 10 -- 10원 반올림
		shape = it.s
		d.coins += price
		d.stats.sold = (d.stats.sold or 0) + 1
		d.stats.coinsEarned = (d.stats.coinsEarned or 0) + price
		sold = true
	end)
	if not sold then
		event(player, { kind = "noItem", custId = c.id, want = c.want })
		local name = c.want == "any" and "팔 달고나" or ((ShapeCatalog.get(c.want) or { name = c.want }).name .. " 달고나")
		return { ok = false, msg = string.format("리어카에 %s가 없어요", name) }
	end
	t.sold += 1
	t.coins += price
	leave(t, c, "happy")
	if t.cart then
		local d = Data.get(player)
		showLoad(t.cart, d and #cartOf(d).load or 0)
	end
	event(player, { kind = "sold", custId = c.id, s = shape, coins = price, sold = t.sold })
	-- 일일 목표(판매·번 돈)와 손님 도감 하트에도 셈 (사용자 답 2026-12-05)
	if Economy.emit then
		Economy.emit("sold", player, 1, price)
	end
	local col = c.ctype and collection()
	if col and col.onCustomerSold then
		task.spawn(col.onCustomerSold, player, c.ctype, 1)
	end
	CartService.push(player)
	return { ok = true, coins = price, sold = t.sold }
end

local function spawnCustomer(player, t)
	local d = Data.get(player)
	if not d then
		return
	end
	t.nextId += 1
	local id = t.nextId
	local m = customerModel()
	local ctype = customerTypeOf(m)
	anchorAll(m, false)
	local c = { id = id, model = m, ctype = ctype, want = rollWant(d, t.df), minQ = t.df.minQ, max = t.df.patience, patience = t.df.patience, state = "walk" }
	c.foot = footOffset(m)
	m.Name = "Cust_" .. id
	m:SetAttribute("CustId", id)
	m:SetAttribute("Want", c.want)
	m:SetAttribute("MinQ", c.minQ)
	m:SetAttribute("Patience", c.patience)
	m:SetAttribute("PatienceMax", c.max)
	m:SetAttribute("State", "walk")
	local cd = Instance.new("ClickDetector")
	cd.Name = "ServeClick"
	cd.MaxActivationDistance = 60
	cd.Parent = m
	cd.MouseClick:Connect(function(who)
		if who == player then
			local r = serve(player, id)
			if not r.ok and r.msg then
				notify(player, r.msg)
			end
		end
	end)
	local spawnSpot = t.spawns[math.random(math.max(1, #t.spawns))]
	local from = spawnSpot and spotCF(spawnSpot).Position or (t.cartCF.Position + Vector3.new(0, 0, -40))
	t.customers[id] = c
	retarget(t)
	placeCustomer(c, from, (c.target or t.cartCF.Position) - from)
	m.Parent = t.custFolder
	-- 손님 도감: 처음 만나면 (가게 손님과 같은 종류 id)
	local col = ctype and collection()
	if col and col.onCustomerMet then
		task.spawn(col.onCustomerMet, player, ctype)
	end
end

local function step(player, t, dt)
	local tnow = now()
	-- 하교 종 (몰림)
	local rush = t.pl.rush
	if rush and not t.rushDone and tnow >= t.startAt + rush.at then
		t.rushDone = true
		t.rushUntil = tnow + rush.seconds
		event(player, { kind = "rush", untilAt = t.rushUntil })
		notify(player, "🔔 하교 종이 울렸어요! 손님이 몰려와요")
		CartService.push(player)
	end
	-- 손님 오기
	if os.clock() >= t.nextSpawn then
		if (t.waitingCount or 0) < G.Trips.maxQueue then
			spawnCustomer(player, t)
		end
		local base = (t.rushUntil and tnow < t.rushUntil and t.df.rushInterval) or t.df.interval
		local iv = base * (0.7 + math.random() * 0.6)
		t.nextSpawn = os.clock() + iv
	end
	-- 걷기·인내
	local speed = G.Trips.walkSpeed
	local changed = false
	for id, c in pairs(t.customers) do
		if c.target then
			local to = c.target - c.pos
			to = Vector3.new(to.X, 0, to.Z)
			local dist = to.Magnitude
			if dist > 0.05 then
				local move = math.min(dist, speed * dt)
				local dir = to.Unit
				local face = dir
				if c.state == "wait" or (c.state == "walk" and dist - move < 0.05) then
					face = (t.cartCF.Position - c.target)
				end
				placeCustomer(c, c.pos + dir * move, face)
			elseif c.state == "walk" then
				c.state = "wait"
				c.model:SetAttribute("State", "wait")
				placeCustomer(c, c.pos, t.cartCF.Position - c.pos)
				event(player, { kind = "arrive", custId = c.id, want = c.want })
			end
		end
		if c.state == "wait" then
			c.patience -= dt
			if c.patience <= 0 then
				t.missed += 1
				leave(t, c, "angry")
				event(player, { kind = "miss", custId = c.id })
				changed = true
			end
		end
		if (c.state == "happy" or c.state == "angry") and (os.clock() >= (c.leaveAt or 0) or (c.target and (c.target - c.pos).Magnitude < 0.5)) then
			c.model:Destroy()
			t.customers[id] = nil
		end
	end
	-- 인내 속성 (0.5초마다)
	t.attrT = (t.attrT or 0) + dt
	if t.attrT >= 0.5 then
		t.attrT = 0
		for _, c in pairs(t.customers) do
			if c.state == "wait" then
				c.model:SetAttribute("Patience", math.max(0, math.floor(c.patience * 10 + 0.5) / 10))
			end
		end
	end
	if changed then
		CartService.push(player)
	end
	if tnow >= t.endsAt then
		finish(player, "time")
	end
end

-- 출장 중에 현장에서 만든 달고나(이 출장 시작 뒤 번호, 손 제작)를 리어카에 실음
local function sweepMade(player, t)
	local moved = 0
	Data.update(player, function(d)
		local load = cartOf(d).load
		for i = #d.stock, 1, -1 do
			local it = d.stock[i]
			if type(it) == "table" and (tonumber(it.id) or 0) >= t.firstItemId and it.by == nil then
				table.remove(d.stock, i)
				it.sl = nil
				table.insert(load, 1, it)
				moved += 1
			end
		end
		if moved == 0 then
			return false
		end
	end)
	if moved > 0 then
		if t.cart then
			showLoad(t.cart, #cartOf(Data.get(player)).load)
		end
		notify(player, string.format("만든 달고나 %d개를 리어카에 실었어요", moved))
		CartService.push(player)
	end
end

local function startTrip(player, arg)
	if trips[player] then
		return { ok = false, msg = "이미 출장 중이에요" }
	end
	local d = Data.get(player)
	if not d then
		return { ok = false, msg = "불러오는 중이에요" }
	end
	local c = cartOf(d)
	if not c.owned then
		return { ok = false, msg = "리어카가 없어요" }
	end
	local placeId = type(arg) == "table" and arg.place or "school"
	local diff = type(arg) == "table" and tonumber(arg.diff) or 1
	diff = math.floor(diff or 1)
	local pl = G.Trips.places[placeId]
	if not pl or not pl.diffs[diff] then
		return { ok = false, msg = "그런 장소는 없어요" }
	end
	if not G.tripOpen(d, placeId, diff) then
		return { ok = false, msg = (d.level or 1) < pl.level and string.format("Lv%d에 열려요", pl.level) or "앞 난이도에서 별을 1개 이상 받아야 열려요" }
	end
	if #c.load == 0 then
		return { ok = false, msg = "리어카에 달고나를 먼저 실어요" }
	end
	if player:GetAttribute("Making") == true then
		return { ok = false, msg = "만들기를 끝내고 떠나요" }
	end
	local plot = Plots.get(player)
	local char = player.Character
	if not (plot and char and char:FindFirstChild("HumanoidRootPart")) then
		return { ok = false, msg = "가게를 받은 뒤에 갈 수 있어요" }
	end
	-- 공간 만들기
	local root = workspace:FindFirstChild("Trips")
	if not root then
		root = Instance.new("Folder")
		root.Name = "Trips"
		root.Parent = workspace
	end
	local old = root:FindFirstChild("Trip_" .. player.UserId)
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "Trip_" .. player.UserId
	folder:SetAttribute("OwnerUserId", player.UserId)
	local place = placeTemplate(placeId)
	local origin = tripOrigin(player)
	place:PivotTo(origin)
	for _, p in ipairs(place:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Anchored = true
		end
	end
	place.Parent = folder
	local cartSpot = place:FindFirstChild("CartSpot", true)
	local cartCF = spotCF(cartSpot) or origin
	local cart = cartTemplate(c.tier)
	anchorAll(cart, true)
	cart:PivotTo(cartCF)
	cart.Parent = folder
	local custFolder = Instance.new("Folder")
	custFolder.Name = "Customers"
	custFolder.Parent = folder
	folder.Parent = root

	local t = {
		placeId = placeId,
		diff = diff,
		pl = pl,
		df = pl.diffs[diff],
		folder = folder,
		cart = cart,
		cartCF = cartCF,
		custFolder = custFolder,
		spawns = findSpots(place, "CustomerSpawn"),
		queueSpots = findSpots(place, "QueueSpot"),
		exitSpot = place:FindFirstChild("ExitSpot", true),
		customers = {},
		nextId = 0,
		sold = 0,
		coins = 0,
		missed = 0,
		startAt = now(),
		endsAt = now() + pl.seconds,
		nextSpawn = os.clock() + 2,
		firstItemId = d.nextItemId or 1,
	}
	trips[player] = t
	showLoad(cart, #c.load)

	-- 손 작업대 = 휴대 화로: 리어카 윗판(속성 ToolBoard·ToolBoardSize)에 가게 성장 단계 판과 같은 규칙으로
	-- (테이블 숨기고 도구만 판 크기에 맞춰 줄임). 윗판이 없으면 StationSpot(BoardSize가 있으면 판) / StationSpotGround에 작업대째
	local tripPlace
	local board = cart:GetAttribute("ToolBoard")
	local stationSpot = place:FindFirstChild("StationSpot", true)
	if typeof(board) == "CFrame" then
		local size = cart:GetAttribute("ToolBoardSize")
		tripPlace = { cf = cartCF * board, size = typeof(size) == "Vector3" and size or nil, ground = cartCF.Y }
	elseif stationSpot and stationSpot:IsA("BasePart") and typeof(stationSpot:GetAttribute("BoardSize")) == "Vector3" then
		local top = CFrame.new(stationSpot.Position + stationSpot.CFrame.UpVector * (stationSpot.Size.Y / 2)) * stationSpot.CFrame.Rotation
		tripPlace = { cf = top, size = stationSpot:GetAttribute("BoardSize"), ground = cartCF.Y }
	else
		local ground = place:FindFirstChild("StationSpotGround", true) or stationSpot
		tripPlace = { cf = spotCF(ground) or (cartCF * CFrame.new(9, 0, 2)), floor = true }
	end
	local ws = Plots.workstation(player)
	if ws then
		ws:SetAttribute("OnTrip", true)
	end
	Plots.setTripPlace(player, tripPlace)

	-- 순간이동
	local spawn = place:FindFirstChild("PlayerSpawn", true)
	local scf = spotCF(spawn) or (origin * CFrame.new(0, 0, 10))
	char:PivotTo(scf * CFrame.new(0, 3, 0))
	player:SetAttribute("OnTrip", placeId)
	player:SetAttribute("TripEndsAt", t.endsAt)

	t.makingConn = player:GetAttributeChangedSignal("Making"):Connect(function()
		if player:GetAttribute("Making") ~= true and trips[player] == t and not t.ended then
			sweepMade(player, t)
		end
	end)
	t.loop = task.spawn(function()
		local last = os.clock()
		while trips[player] == t and not t.ended do
			task.wait(0.1)
			local nowc = os.clock()
			local dt = math.min(0.5, nowc - last)
			last = nowc
			local ok, err = pcall(step, player, t, dt)
			if not ok then
				warn("[Cart] step error", err)
			end
		end
	end)
	event(player, { kind = "start", place = placeId, diff = diff, endsAt = t.endsAt })
	notify(player, string.format("%s 출장! %d분 동안 최대한 많이 팔아요", pl.name, math.floor(pl.seconds / 60 + 0.5)))
	CartService.push(player)
	print(string.format("[Cart] %s trip %s diff=%d load=%d", player.Name, placeId, diff, #c.load))
	return { ok = true, endsAt = t.endsAt }
end

function finish(player, reason)
	local t = trips[player]
	if not t or t.ended then
		return nil
	end
	t.ended = true
	if t.makingConn then
		t.makingConn:Disconnect()
	end
	local leaving = reason == "left"
	if not leaving and player:GetAttribute("Making") ~= true then
		sweepMade(player, t) -- 마지막으로 만든 것
	end
	local stars = G.tripStars(t.df.goals, t.sold)
	local result = { kind = "result", place = t.placeId, diff = t.diff, stars = stars, sold = t.sold, coins = t.coins, missed = t.missed, firstThree = false, reward = nil, returned = 0, best = stars }
	local ups = {}
	Data.update(player, function(d)
		local st = starsOf(d, t.placeId)
		local before = tonumber(st[t.diff]) or 0
		if stars > before then
			st[t.diff] = stars
		end
		result.best = math.max(before, stars)
		if stars >= 3 and before < 3 and t.df.firstReward then
			result.firstThree = true
			result.reward = { coins = t.df.firstReward.coins or 0, exp = t.df.firstReward.exp or 0 }
			d.coins += result.reward.coins
			ups = Economy.addExp(d, result.reward.exp)
		end
		-- 남은 달고나는 보관함으로 (보관함이 꽉 차도 잃지 않게 그대로 넣음)
		local load = cartOf(d).load
		for _, it in ipairs(load) do
			it.sl = nil
			table.insert(d.stock, it)
		end
		result.returned = #load
		cartOf(d).load = {}
	end)
	if #ups > 0 then
		Economy.announceLevels(player, ups)
	end
	trips[player] = nil
	for _, c in pairs(t.customers) do
		if c.model then
			c.model:Destroy()
		end
	end
	t.customers = {}
	if player.Parent then
		player:SetAttribute("OnTrip", nil)
		player:SetAttribute("TripEndsAt", nil)
	end
	-- 정리: 손 작업대를 가게로, 장소 공간 치우기, 가게 입구로, 결과
	local function wrapUp()
		if player.Parent then
			player:SetAttribute("TripWaitUntil", nil) -- 1302: 화면 위 안내 지움
		end
		local ws = Plots.workstation(player)
		if ws then
			ws:SetAttribute("OnTrip", nil)
		end
		Plots.setTripPlace(player, nil)
		if t.folder then
			t.folder:Destroy()
		end
		if player.Parent and not leaving then
			Plots.teleportHome(player)
			event(player, result)
			local msg = stars > 0 and string.format("출장 끝! 별 %d개 · %d개 팔아 %s", stars, t.sold, G.won(t.coins)) or string.format("출장 끝! %d개 팔았어요 (별은 %d개부터)", t.sold, t.df.goals[1])
			notify(player, msg)
			CartService.push(player)
			placeHomeCart(player)
		end
	end
	-- 시간이 끝났을 때 현장에서 만드는 중이면: 판은 끝났지만(손님 없음) 그 판을 마저 만들 때까지 장소·작업대를 두고, 끝나면 돌아감
	-- (만든 달고나는 보관함·작업대 앞 진열로, 출장 판 수에는 안 셈)
	if player.Parent and not leaving and player:GetAttribute("Making") == true then
		notify(player, "출장 시간이 끝났어요. 만들던 것을 마치면 가게로 돌아가요")
		-- 1302 사용자 "1 안내 띄우기": 기다리는 동안 화면 위에 안내를 계속 띄움 (CartTripUi가 이 속성을 봄, 값 = 저절로 돌아가는 서버 시각).
		-- 기다리는 시간 600초 → G.Trips.makingWait(120초). 만들던 판은 그대로 마칠 수 있음
		local wait = (G.Trips and G.Trips.makingWait) or 120
		player:SetAttribute("TripWaitUntil", workspace:GetServerTimeNow() + wait)
		local done = false
		local conn
		conn = player:GetAttributeChangedSignal("Making"):Connect(function()
			if player:GetAttribute("Making") ~= true and not done then
				done = true
				conn:Disconnect()
				if player.Parent then
					player:SetAttribute("TripWaitUntil", nil)
				end
				task.delay(0.5, wrapUp)
			end
		end)
		task.delay(wait, function()
			if not done then
				done = true
				conn:Disconnect()
				wrapUp()
			end
		end)
	else
		wrapUp()
	end
	print(string.format("[Cart] %s trip end %s diff=%d reason=%s sold=%d coins=%d missed=%d stars=%d returned=%d first3=%s", player.Name, t.placeId, t.diff, reason, t.sold, t.coins, t.missed, stars, result.returned, tostring(result.firstThree)))
	return result
end

---------------------------------------------------------------- 사기·싣기
local function buyCart(player)
	local d = Data.get(player)
	if not d then
		return { ok = false, msg = "불러오는 중이에요" }
	end
	local c = cartOf(d)
	local tier = G.Cart.tiers[(c.tier or 0) + 1]
	if c.owned or not tier then
		return { ok = false, msg = "이미 리어카가 있어요" }
	end
	if (d.level or 1) < tier.level then
		return { ok = false, msg = string.format("Lv%d에 살 수 있어요", tier.level) }
	end
	if d.coins < tier.price then
		return { ok = false, msg = string.format("%s이 모자라요", G.won(tier.price - d.coins)) }
	end
	Data.update(player, function(dd)
		dd.coins -= tier.price
		local cc = cartOf(dd)
		cc.owned = true
		cc.tier = (cc.tier or 0) + 1
	end)
	placeHomeCart(player)
	notify(player, string.format("%s를 샀어요! 달고나를 싣고 출장을 떠나요", tier.name))
	CartService.push(player)
	print(string.format("[Cart] %s bought cart tier %d", player.Name, cartOf(d).tier))
	return { ok = true }
end

-- 싣기 기준: arg = { place?, diff? }. diff가 없으면 가장 낮은 기준(난이도 1) (PM 2026-12-05: 어느 난이도로 갈지 모름,
-- 출발할 때 그 난이도에서 못 파는 것은 UI가 표시)
local function loadRule(d, arg)
	local placeId = type(arg) == "table" and type(arg.place) == "string" and arg.place or G.Trips.order[1]
	local pl = G.Trips.places[placeId]
	if not pl then
		return placeId, nil, nil
	end
	local n = type(arg) == "table" and tonumber(arg.diff) or nil
	if not (n and pl.diffs[n]) then
		n = 1
	end
	return placeId, pl.diffs[n], n
end

local function ruleText(placeId, n, df)
	local pl = G.Trips.places[placeId]
	local what = (df.accept == "any" or not df.grades) and "달고나" or (table.concat(df.grades, "·") .. " 모양 달고나")
	return string.format("%s 난이도 %d에서는 %s 품질 이상 %s만 팔려요", pl and pl.name or "출장지", n or 1, tostring(df.minQ), what)
end

local function load(player, arg, all)
	if trips[player] then
		return { ok = false, msg = "출장 중에는 싣지 못해요" }
	end
	local d = Data.get(player)
	if not d then
		return { ok = false, msg = "불러오는 중이에요" }
	end
	local c = cartOf(d)
	if not c.owned then
		return { ok = false, msg = "리어카가 없어요" }
	end
	local key = (not all) and wantKey(arg) or nil
	if not all and not key then
		return { ok = false, msg = "실을 달고나를 골라요" }
	end
	local want = all and math.huge or math.max(0, math.floor(tonumber(arg.n) or 1))
	local room = G.cartCap(d) - #c.load
	if room <= 0 then
		return { ok = false, msg = "리어카가 꽉 찼어요" }
	end
	-- 출장지 난이도가 받는 것만 실음 (최소 품질·accept·등급, PM 2026-12-05): loadAll은 늘, 하나씩 고르는 load는 arg.diff를 줄 때만.
	-- 기준 = arg.place·arg.diff, 없으면 학교 앞 난이도 1
	local placeId, df, diffN = loadRule(d, arg)
	if not all and not (type(arg) == "table" and tonumber(arg.diff)) then
		df = nil
	end
	local loaded, refused = 0, 0
	Data.update(player, function(dd)
		local cand = {}
		local holding = Economy.carrying(player)
		for _, it in ipairs(dd.stock) do
			if type(it) == "table" and not it.sl and it.s and it.id ~= holding and not Economy.isHeld(it) and (all or keyOf(it) == key) then
				if not df or matches(it, "any", df) then
					table.insert(cand, it)
				else
					refused += 1
				end
			end
		end
		table.sort(cand, function(a, b)
			return (tonumber(a.q) or 0) > (tonumber(b.q) or 0)
		end)
		local n = math.min(want, room, #cand)
		local cc = cartOf(dd)
		for k = 1, n do
			local it = cand[k]
			local i = table.find(dd.stock, it)
			if i then
				table.remove(dd.stock, i)
				table.insert(cc.load, it)
				loaded += 1
			end
		end
		if loaded == 0 then
			return false
		end
	end)
	if loaded == 0 then
		if refused > 0 then
			return { ok = false, msg = ruleText(placeId, diffN, df), refused = refused }
		end
		return { ok = false, msg = "실을 달고나가 보관함에 없어요" }
	end
	placeHomeCart(player)
	CartService.push(player)
	if refused > 0 and all then
		notify(player, string.format("%s · %d개는 안 실었어요", ruleText(placeId, diffN, df), refused))
	end
	return { ok = true, loaded = loaded, loadCount = #cartOf(d).load, refused = refused, diff = diffN }
end

local function unload(player, arg, all)
	if trips[player] then
		return { ok = false, msg = "출장 중에는 내리지 못해요" }
	end
	local d = Data.get(player)
	if not d then
		return { ok = false, msg = "불러오는 중이에요" }
	end
	local key = (not all) and wantKey(arg) or nil
	if not all and not key then
		return { ok = false, msg = "내릴 달고나를 골라요" }
	end
	local want = all and math.huge or math.max(0, math.floor(tonumber(arg.n) or 1))
	local moved = 0
	Data.update(player, function(dd)
		local cc = cartOf(dd)
		for i = #cc.load, 1, -1 do
			if moved >= want then
				break
			end
			local it = cc.load[i]
			if all or keyOf(it) == key then
				table.remove(cc.load, i)
				it.sl = nil
				table.insert(dd.stock, it)
				moved += 1
			end
		end
		if moved == 0 then
			return false
		end
	end)
	if moved == 0 then
		return { ok = false, msg = "내릴 달고나가 없어요" }
	end
	placeHomeCart(player)
	CartService.push(player)
	return { ok = true, unloaded = moved, loadCount = #cartOf(d).load }
end

local ACTIONS = {
	state = function(player)
		local d = Data.get(player)
		return d and { ok = true, state = buildState(player, d) } or { ok = false, msg = "불러오는 중이에요" }
	end,
	buy = buyCart,
	load = function(player, arg)
		return load(player, arg, false)
	end,
	loadAll = function(player, arg)
		return load(player, arg, true)
	end,
	unload = function(player, arg)
		return unload(player, arg, false)
	end,
	unloadAll = function(player)
		return unload(player, nil, true)
	end,
	start = startTrip,
	serve = serve,
	leave = function(player)
		local r = finish(player, "leave")
		return r and { ok = true, result = r } or { ok = false, msg = "출장 중이 아니에요" }
	end,
}

local function onAction(player, action, arg)
	local fn = ACTIONS[action]
	if not fn then
		return { ok = false, msg = "?" }
	end
	if action ~= "state" and action ~= "serve" then
		local t = os.clock()
		if lastAction[player] and t - lastAction[player] < 0.2 then
			return { ok = false, msg = "잠깐만요" }
		end
		lastAction[player] = t
	end
	local ok, r = pcall(fn, player, arg)
	if not ok then
		warn("[Cart] action error", action, r)
		return { ok = false, msg = "다시 해 봐요" }
	end
	if type(r) == "table" and not r.ok and r.msg and action ~= "serve" then
		notify(player, r.msg)
	end
	return r
end

-- 시험·다른 서비스용
CartService.start = startTrip
CartService.finish = finish
CartService.serve = serve
CartService.load = load
CartService.trip = function(player)
	return trips[player]
end

function CartService.init(dataService, economyService, plotService, r)
	Data = dataService
	Economy = economyService
	Plots = plotService
	remotes = r
	remotes.CartAction.OnServerInvoke = onAction
	local lastLevel = {}
	local function onJoin(player)
		task.spawn(function()
			local d = Data.get(player, true)
			if not d then
				return
			end
			for _ = 1, 60 do
				if not player.Parent or Plots.get(player) then
					break
				end
				task.wait(0.5)
			end
			if not player.Parent then
				return
			end
			placeHomeCart(player)
			CartService.push(player)
		end)
	end
	Players.PlayerAdded:Connect(onJoin)
	for _, p in ipairs(Players:GetPlayers()) do
		onJoin(p)
	end
	Players.PlayerRemoving:Connect(function(p)
		if trips[p] then
			finish(p, "left")
		end
		trips[p] = nil
		lastAction[p] = nil
		lastLevel[p] = nil
	end)
	-- 레벨이 오르면 지도(열림)가 바뀜 → 레벨이 바뀌었을 때만 다시 보냄
	Data.Changed:Connect(function(player, d)
		if d and lastLevel[player] ~= d.level then
			lastLevel[player] = d.level
			CartService.push(player)
		end
	end)
	-- 출장 중 캐릭터가 다시 생기면(쓰러짐) 출장 자리로
	Players.PlayerAdded:Connect(function(p)
		p.CharacterAdded:Connect(function(char)
			local t = trips[p]
			if t and t.folder then
				task.wait(0.2)
				local spawn = t.folder:FindFirstChild("PlayerSpawn", true)
				local cf = spawn and spotCF(spawn)
				if cf then
					char:PivotTo(cf * CFrame.new(0, 3, 0))
				end
			end
		end)
	end)
end

return CartService
