-- 공장 대량 납품 (D47, GDD 14장, 2026-11-24 확정, 구현 2026-12-01 저장·부지 세션). 수치는 GrowthConfig.Delivery
-- 공장(Lv25)을 산 뒤: 주문 3칸. [이 주문 만들기] → 공장 도안을 주문 도안으로 + 조건 맞는 공장 생산물은 보관함 대신 납품 상자로
-- (FactoryService.deliveryTake 훅, 자리 비운 동안 오프라인 생산도 같은 길). [보관함에서 넣기]. 다 차면 [출고!] → 코인·EXP,
-- 그 칸은 30분 뒤 새 주문. 손 안 댄 주문은 24시간 지나면 바뀜 (기한 없음).
--
-- 화면 쪽 약속 (UI 세션: 제어대 [납품] 탭·칠판 / 제작 화면 세션: 출고 연출):
--   Remotes.DeliveryAction:InvokeServer(what, a)
--     "get"              → { ok, unlocked, reason?, active, boxSize, orders = { [k] = 주문 표 } }  (아래 orderView)
--     "pick", k          → { ok, reason?, msg? }  k번 주문을 공장이 채움 (공장 도안이 주문 도안으로). k = 0이면 그만 채움
--     "fromStorage", k?  → { ok, reason?, moved }  보관함(진열 안 된 것)의 맞는 달고나를 상자로 (k 없으면 지금 채우는 주문)
--     "ship", k          → { ok, reason?, coins, exp, boxes }  다 찬 주문 출고
--   주문 표: { slot, empty = true, nextAt(서버 시각) } 또는
--     { slot, id, client(id), clientName, shapes = { { id, name } … }, minQ, pack, n, got, boxes, boxesNeed, coins(지금까지 도매가 합),
--       total(다 채우면 받을 코인, +20% 포함), ready(다 참), active(공장이 채우는 중), expiresAt(서버 시각, 0개일 때만 바뀜) }
--   부지 모델 Plot<i>.Delivery (Folder, 모두가 봄): 속성
--     Active(칸 0~3), Shape(지금 채우는 도안 id), Got, Need, Boxes(= Got // 25), Ready(bool, 다 찬 주문이 있나)
--     ShipAt(출고 시작 서버 시각), ShipBoxes(실은 상자 수), ShipCoins, ShipShape  ← 출고 연출 신호 (바뀔 때마다 한 번)
--   그 안 표시 부품 (안 보임, 충돌 없음): DockDoor(트럭이 대는 셔터 문), DockRoller(공장 안 상자 → 셔터, 길이 방향 = 부품 Z),
--     DockBoxPile(상자 더미 바닥 가운데), TruckStop(트럭 멈추는 자리, LookVector = 트럭 앞), TruckSpawn·TruckExit(뒷길 양 끝, LookVector = 가는 쪽),
--     ObjectValue BackShutter = 가게 3D의 "공장 뒤 셔터"(Role) 부품 (있으면)
--   뒷길: Workspace.DeliveryRoads.Road_<줄> (줄마다 하나, 폭 16, 부지 두 줄 바깥)
-- 다른 세션 형식도 같이 받음 (2026-12-01):
--   UI 세션 (client/DeliveryUi): 성장 상태 growth.factory.delivery (DeliveryService.snapshot), 버튼 "make" | "fill" | "ship" + 주문 id,
--     출고장 칠판 = Plot<i>.Delivery.DeliveryBoard (속성 DeliveryBoard = true, BoardFace = "Front")
--   제작 화면 세션 (client/DeliveryClient): workspace.Factories.Factory<i> 속성 DeliveryBoxes · DeliveryShape · DeliveryReady,
--     "ship"(인자 없음 = 다 찬 주문), Remotes.DeliveryShipped:FireAllClients(부지 번호, { boxes, shape, coins, owner = UserId })

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local G = require(Shared:WaitForChild("GrowthConfig"))
local ShapeCatalog = require(Shared:WaitForChild("ShapeCatalog"))

local DeliveryService = {}

local D = G.Delivery
local Data, Economy, Plots, Factory

local GRADE_INDEX = {}
for i, g in ipairs(ShapeCatalog.Grades) do
	GRADE_INDEX[g.id] = i
end
local MAX_GRADE = GRADE_INDEX[D.maxGrade] or 5
local CLIENT = {}
for _, c in ipairs(D.clients) do
	CLIENT[c.id] = c
end
local QMULT = {} -- 품질 이름 → 판매가 배율 (DalgonaConfig.Grades)
for _, g in ipairs(require(Shared:WaitForChild("DalgonaConfig")).Grades) do
	QMULT[g.name] = g.mult
end

---------------------------------------------------------------- 데이터 (dd만 바꿈, 오프라인 정산에서도 씀)

local function unlocked(d)
	return d.factory ~= nil and d.factory.unlocked == true and (d.level or 1) >= D.level
end

local function ensure(d)
	local v = d.delivery
	if type(v) ~= "table" then
		v = {}
		d.delivery = v
	end
	v.orders = type(v.orders) == "table" and v.orders or {}
	v.nextAt = type(v.nextAt) == "table" and v.nextAt or {}
	v.active = tonumber(v.active) or 0
	v.nextId = tonumber(v.nextId) or 1
	v.shipped = tonumber(v.shipped) or 0
	return v
end

-- 주문처에 맞는 도안 후보 (해금한 것, Legendary까지)
local function candidates(d, client)
	local out = {}
	for _, id in ipairs(d.unlockedShapes or {}) do
		local e = ShapeCatalog.get(id)
		if e and e.gradeIndex <= MAX_GRADE and table.find(client.grades, e.grade) then
			table.insert(out, id)
		end
	end
	return out
end

local function rollClient(d)
	local pool, total = {}, 0
	for _, c in ipairs(D.clients) do
		if #candidates(d, c) > 0 then
			table.insert(pool, c)
			total += c.weight
		end
	end
	if total <= 0 then
		return nil
	end
	local r = math.random() * total
	for _, c in ipairs(pool) do
		r -= c.weight
		if r <= 0 then
			return c
		end
	end
	return pool[#pool]
end

local function newOrder(d, v)
	local c = rollClient(d)
	if not c then
		return nil
	end
	local cands = candidates(d, c)
	local shapes = {}
	for _ = 1, math.min(c.shapes or 1, #cands) do
		local i = math.random(#cands)
		table.insert(shapes, cands[i])
		table.remove(cands, i)
	end
	local o = { id = v.nextId, c = c.id, s = shapes, q = c.minQ, n = c.n, pk = c.pack == true, got = 0, coins = 0, t = os.time() }
	v.nextId += 1
	return o
end

-- 빈 칸 채우기·오래된 주문 바꾸기. 반환 = 바뀐 것이 있나
local function refill(d)
	if not unlocked(d) then
		return false
	end
	local v = ensure(d)
	local now = os.time()
	local changed = false
	for k = 1, D.slots do
		local o = v.orders[k]
		if type(o) ~= "table" then
			if (tonumber(v.nextAt[k]) or 0) <= now then
				local n = newOrder(d, v)
				if n then
					v.orders[k] = n
					changed = true
				end
			end
		elseif (o.got or 0) == 0 and v.active ~= k and now - (o.t or now) >= D.expireSeconds then
			local n = newOrder(d, v)
			if n then
				v.orders[k] = n
				changed = true
			end
		end
	end
	return changed
end

local function matches(o, it)
	if type(it) ~= "table" or not table.find(o.s, it.s) then
		return false
	end
	if (G.GradeRank[it.g] or 0) < (G.GradeRank[o.q] or 0) then
		return false -- Perfect(5)는 Excellent(4) 이상으로 셈
	end
	if o.pk and not it.pk then
		return false
	end
	return true
end

-- 1개 도매가 = 도안 기본가 × 품질 배율 × 0.7 (포장 ×1.1). 손 제작 ×1.5(D58)는 안 셈
local function wholesale(it)
	local e = ShapeCatalog.get(it.s)
	local base = tonumber(it.b) or (e and e.price) or 0
	return base * (tonumber(it.m) or 1) * D.priceMult * (it.pk and D.packMult or 1)
end

local function put(o, it)
	o.got = (o.got or 0) + 1
	o.coins = (o.coins or 0) + wholesale(it)
end

-- 공장 생산물 1개를 지금 채우는 주문에 담기 (FactoryService 훅). 담았으면 true (보관함에 안 넣음)
function DeliveryService.take(d, item)
	local v = d.delivery
	if type(v) ~= "table" or not v.active or v.active < 1 then
		return false
	end
	local o = v.orders[v.active]
	if type(o) ~= "table" or (o.got or 0) >= o.n or not matches(o, item) then
		return false
	end
	put(o, item)
	return true
end

-- 이 도안 판이 상자로 갈 수 있는 남은 수 (공장이 "보관함 가득"으로 멈추지 않게, FactoryService 훅)
function DeliveryService.room(d, shapeId)
	local v = d.delivery
	local o = type(v) == "table" and v.active and v.active > 0 and v.orders[v.active] or nil
	if type(o) ~= "table" or not table.find(o.s, shapeId) then
		return 0
	end
	return math.max(0, o.n - (o.got or 0))
end

-- 칸 찾기: a = 주문 id (UI 세션 형식, 먼저 봄) 또는 칸 번호 1~3. 못 찾으면 nil
local function slotOf(v, a)
	local x = tonumber(a)
	if not x then
		return nil
	end
	for k = 1, D.slots do
		local o = v.orders[k]
		if type(o) == "table" and o.id == x then
			return k
		end
	end
	if x >= 0 and x <= D.slots and x == math.floor(x) then
		return x
	end
	return nil
end

-- 다 찬 주문 칸 (지금 채우는 칸이 다 찼으면 그것, 아니면 첫 번째)
local function readySlot(v)
	local a = v.orders[v.active]
	if type(a) == "table" and (a.got or 0) >= a.n then
		return v.active
	end
	for k = 1, D.slots do
		local o = v.orders[k]
		if type(o) == "table" and (o.got or 0) >= o.n then
			return k
		end
	end
	return nil
end

---------------------------------------------------------------- 화면용

local function serverAt(osTime)
	return workspace:GetServerTimeNow() + ((tonumber(osTime) or 0) - os.time())
end

-- 성장 상태 PlayerState.growth.factory.delivery (UI 세션 형식, FactoryService.snapshot에 붙음)
--   { box = 25, unlocked, orders = { [1..3] = { id, slot, client(이름), clientId, icon, shape(1종) 또는 shapes = { id, id }, minQ, qty, filled,
--     pack, reward(다 채우면 받을 어림 코인, +20%), active, ready } 또는 { empty = true, slot, nextAt(서버 시각) } } }
function DeliveryService.snapshot(d)
	local out = { box = D.boxSize, unlocked = unlocked(d), orders = {} }
	if not out.unlocked then
		return out
	end
	local v = ensure(d)
	for k = 1, D.slots do
		local o = v.orders[k]
		if type(o) ~= "table" then
			out.orders[k] = { empty = true, slot = k, nextAt = serverAt(v.nextAt[k] or 0) }
		else
			local c = CLIENT[o.c]
			local got = math.min(o.got or 0, o.n)
			-- 어림 값: 담은 게 있으면 그 평균, 없으면 도안 기본가 × 최소 품질 배율 × 0.7
			local each
			if got > 0 then
				each = o.coins / got
			else
				local e = ShapeCatalog.get(o.s[1])
				local qm = QMULT[o.q] or 1
				each = (e and e.price or 0) * qm * D.priceMult * (o.pk and D.packMult or 1)
			end
			out.orders[k] = {
				id = o.id,
				slot = k,
				client = c and c.name or o.c,
				clientId = o.c,
				icon = c and c.icon or "📦",
				shape = #o.s == 1 and o.s[1] or nil,
				shapes = #o.s > 1 and table.clone(o.s) or nil,
				minQ = o.q,
				qty = o.n,
				filled = got,
				pack = o.pk == true,
				reward = math.floor(each * o.n * (1 + D.completeBonus) + 0.5),
				active = v.active == k,
				ready = got >= o.n,
			}
		end
	end
	return out
end

local function orderView(v, k)
	local o = v.orders[k]
	if type(o) ~= "table" then
		return { slot = k, empty = true, nextAt = serverAt(v.nextAt[k] or 0) }
	end
	local c = CLIENT[o.c]
	local shapes = {}
	for _, id in ipairs(o.s) do
		local e = ShapeCatalog.get(id)
		table.insert(shapes, { id = id, name = e and e.name or id })
	end
	local got = math.min(o.got or 0, o.n)
	local avg = got > 0 and (o.coins / got) or 0
	return {
		slot = k,
		id = o.id,
		client = o.c,
		clientName = c and c.name or o.c,
		shapes = shapes,
		minQ = o.q,
		pack = o.pk == true,
		n = o.n,
		got = got,
		boxes = got // D.boxSize,
		boxesNeed = math.ceil(o.n / D.boxSize),
		coins = math.floor(o.coins + 0.5),
		total = math.floor(avg * o.n * (1 + D.completeBonus) + 0.5), -- 지금까지 평균 값으로 어림 (0개면 0)
		ready = got >= o.n,
		active = v.active == k,
		expiresAt = got == 0 and serverAt((o.t or os.time()) + D.expireSeconds) or nil,
	}
end

local function view(d)
	if not unlocked(d) then
		return { ok = true, unlocked = false, reason = string.format("공장(Lv%d)을 사면 대량 납품이 열려요", D.level), orders = {}, active = 0, boxSize = D.boxSize }
	end
	local v = ensure(d)
	local list = {}
	for k = 1, D.slots do
		list[k] = orderView(v, k)
	end
	return { ok = true, unlocked = true, active = v.active, boxSize = D.boxSize, orders = list }
end

---------------------------------------------------------------- 부지 표시 (속성·표시 부품)

-- 주문 도안 중 공장이 만들 것 (공장이 이미 그 중 하나면 그대로, 아니면 첫 도안)
local function factoryShapeFor(d, o)
	local cur = d.factory and d.factory.shape
	if cur and table.find(o.s, cur) then
		return cur
	end
	return o.s[1]
end

local folders = {} -- [plot index] = Plot<i>.Delivery

local function folderOf(i)
	return folders[i]
end

local function publish(player)
	local _, i = Plots.get(player)
	local f = i and folderOf(i)
	local d = Data.get(player)
	if not (f and d) then
		return
	end
	local v = ensure(d)
	local o = v.active > 0 and v.orders[v.active] or nil
	local ready = false
	for k = 1, D.slots do
		local x = v.orders[k]
		if type(x) == "table" and (x.got or 0) >= x.n then
			ready = true
		end
	end
	local got = type(o) == "table" and math.min(o.got or 0, o.n) or 0
	f:SetAttribute("Active", type(o) == "table" and v.active or 0)
	f:SetAttribute("Shape", type(o) == "table" and factoryShapeFor(d, o) or "")
	f:SetAttribute("Got", got)
	f:SetAttribute("Need", type(o) == "table" and o.n or 0)
	f:SetAttribute("Boxes", got // D.boxSize)
	f:SetAttribute("Ready", ready)
	-- 제작 화면 세션 출고 연출 형식 (DeliveryClient): workspace.Factories.Factory<i> 속성.
	-- 상자 더미 = 지금 채우는 주문, 없으면 다 찬 주문 (출고 뒤 0·false)
	local fac = workspace:FindFirstChild("Factories")
	fac = fac and fac:FindFirstChild("Factory" .. i)
	if fac then
		local show = type(o) == "table" and o or nil
		local rk = readySlot(v)
		if rk then
			show = v.orders[rk]
		end
		local sg = show and math.min(show.got or 0, show.n) or 0
		fac:SetAttribute("DeliveryBoxes", sg // D.boxSize)
		fac:SetAttribute("DeliveryShape", show and factoryShapeFor(d, show) or "")
		fac:SetAttribute("DeliveryReady", ready)
	end
end

local function clearFolder(i)
	local f = folderOf(i)
	if f then
		for _, a in ipairs({ "Active", "Got", "Need", "Boxes" }) do
			f:SetAttribute(a, 0)
		end
		f:SetAttribute("Shape", "")
		f:SetAttribute("Ready", false)
	end
	local fac = workspace:FindFirstChild("Factories")
	fac = fac and fac:FindFirstChild("Factory" .. i)
	if fac then
		fac:SetAttribute("DeliveryBoxes", 0)
		fac:SetAttribute("DeliveryShape", "")
		fac:SetAttribute("DeliveryReady", false)
	end
end

local function marker(parent, name, cf, size)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = size
	p.CFrame = cf
	p.Parent = parent
	return p
end

-- 출고장 칠판 (게임 buildDock과 편집 화면 미리보기 edit_preview_village.lua가 같이 씀, 1280)
local function makeBoard(parent, cf, villageDock)
	local K = D.dock
	local bp = K.board.pos
	if villageDock then
		-- 마을: 칠판은 납품 자리 옆 (골목 값은 가게 뒷벽 높이라 그대로 옮기면 가게 앞으로 감)
		local dl = cf:PointToObjectSpace(villageDock.Position)
		bp = Vector3.new(dl.X + 9, 3, dl.Z)
	end
	local board = marker(parent, "DeliveryBoard", cf * CFrame.lookAt(bp, bp + Vector3.new(0, 0, 1)), K.board.size)
	board.Transparency = 0
	board.Material = Enum.Material.SmoothPlastic
	board.Color = Color3.fromRGB(46, 78, 60)
	board:SetAttribute("DeliveryBoard", true)
	board:SetAttribute("BoardFace", "Front")
	return board
end

-- 1280: 편집 화면에 마을 부지 i의 출고장 칠판 (부지 기준 = 가게 자리 윗면, 납품 자리 = Spots.DeliveryDock<i>)
function DeliveryService.previewBoard(parent, siteTop, dockPart)
	local dock = dockPart and dockPart.CFrame * CFrame.new(0, -dockPart.Size.Y / 2, 0)
	return makeBoard(parent, siteTop, dock)
end

local function findRole(model, role)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d:GetAttribute("Role") == role then
			return d
		end
	end
	return nil
end

-- 부지마다 출고장 표시 부품 (부지 로컬 → 세계). 3D·연출 세션이 이 자리에 맞춤
local function buildDock(i)
	local plot = Plots.plotAt(i)
	if not (plot and plot.model and plot.cframe) then
		return
	end
	local cf = plot.cframe
	local K = D.dock
	local f = plot.model:FindFirstChild("Delivery")
	if f then
		f:Destroy()
	end
	f = Instance.new("Folder")
	f.Name = "Delivery"
	local back = findRole(plot.model, K.shutterRole)
	local ref = Instance.new("ObjectValue")
	ref.Name = "BackShutter"
	ref.Value = back
	ref.Parent = f
	-- 1258 마을: 납품 자리 = Spots.DeliveryDock<i>. 문·롤러·상자 더미·칠판은 골목 값을 그 자리에 맞춰 통째로 옮김 (부지 로컬 X·Z만)
	local shift = Vector3.zero
	local villageDock = nil
	if plot.model:GetAttribute("Village") and Plots.villageSpot then
		local q = Plots.villageSpot("DeliveryDock" .. i)
		if q then
			villageDock = q.CFrame * CFrame.new(0, -q.Size.Y / 2, 0)
			local dl = cf:PointToObjectSpace(villageDock.Position)
			shift = Vector3.new(dl.X - K.truckStop.X, 0, dl.Z - K.truckStop.Z)
			back = nil
		end
	end
	-- 셔터 문: 공장동 뒷벽 가운데 (뒷벽 셔터 부품이 있으면 그 면에 붙임), 앞(LookVector) = 뒷길 쪽(로컬 +Z)
	local doorPos = K.shutter.pos + shift
	if back then
		local lp = cf:PointToObjectSpace(back.Position)
		doorPos = Vector3.new(doorPos.X, doorPos.Y, lp.Z - 0.2)
	end
	-- 1258 마을: 3D 세션 자리 부품 Spots.DockDoor<i>(문 크기·가운데, LookVector = 트럭 쪽, 속성 Hide = 문 안 세움)·DockRoller<i>·DockBoxPile<i>가 있으면 그 자리
	local vDoor = villageDock and Plots.villageSpot("DockDoor" .. i)
	local vRoller = villageDock and Plots.villageSpot("DockRoller" .. i)
	local vPile = villageDock and Plots.villageSpot("DockBoxPile" .. i)
	if vDoor then
		local dm = marker(f, "DockDoor", vDoor.CFrame, vDoor.Size)
		if vDoor:GetAttribute("Hide") then
			dm:SetAttribute("Hide", true)
		end
	else
		marker(f, "DockDoor", cf * CFrame.lookAt(doorPos, doorPos + Vector3.new(0, 0, 1)), K.shutter.size)
	end
	if vRoller then
		marker(f, "DockRoller", vRoller.CFrame, Vector3.new(vRoller.Size.X, 0.3, vRoller.Size.Z))
	else
		local a, b = K.roller.from + shift, K.roller.to + shift
		local mid = (a + b) / 2
		marker(f, "DockRoller", cf * CFrame.lookAt(mid, mid + (b - a).Unit), Vector3.new(K.roller.width, 0.3, (b - a).Magnitude))
	end
	if vPile then
		marker(f, "DockBoxPile", vPile.CFrame * CFrame.new(0, -vPile.Size.Y / 2 + 0.1, 0), Vector3.new(4, 0.2, 4))
	else
		marker(f, "DockBoxPile", cf * CFrame.new(K.boxPile + shift), Vector3.new(4, 0.2, 4))
	end
	-- 출고장 칠판 (UI 세션이 내 화면에서 SurfaceGui를 붙임, 면 = BoardFace "Front" = 뒷길 쪽, 길에서 보임)
	makeBoard(f, cf, villageDock)
	local ts = K.truckStop
	local R = D.road
	local sp = Vector3.new(-R.halfLength * 0.45, R.y, R.z)
	local ex = Vector3.new(R.halfLength * 0.45, R.y, R.z)
	local stopCF = cf * CFrame.lookAt(ts, ts + Vector3.new(0, 0, 1))
	local spawnCF = cf * CFrame.lookAt(sp, sp + Vector3.new(1, 0, 0))
	local exitCF = cf * CFrame.lookAt(ex, ex + Vector3.new(1, 0, 0))
	-- 1258 마을: 트럭 자리 = 마을 Spots.DeliveryDock<i>(멈추는 자리)·TruckSpawn<i>·TruckExit<i> (부지 뒤 트럭 길, 3D 세션). 없으면 골목 계산
	if plot.model:GetAttribute("Village") and Plots.villageSpot then
		local function at(name)
			local q = Plots.villageSpot(name .. i)
			return q and (q.CFrame * CFrame.new(0, -q.Size.Y / 2, 0)) or nil
		end
		stopCF = at("DeliveryDock") or stopCF
		spawnCF = at("TruckSpawn") or spawnCF
		exitCF = at("TruckExit") or exitCF
	end
	marker(f, "TruckStop", stopCF, Vector3.new(7, 0.2, K.truckLength))
	marker(f, "TruckSpawn", spawnCF, Vector3.new(4, 0.2, 4))
	marker(f, "TruckExit", exitCF, Vector3.new(4, 0.2, 4))
	f:SetAttribute("Active", 0)
	f:SetAttribute("Shape", "")
	f:SetAttribute("Got", 0)
	f:SetAttribute("Need", 0)
	f:SetAttribute("Boxes", 0)
	f:SetAttribute("Ready", false)
	f.Parent = plot.model
	folders[i] = f
end

-- 뒷길: 부지 줄마다 하나 (부지 로컬 z = road.z 를 세계로 옮긴 줄, 세계 X 방향으로 길게)
local function buildRoads()
	local root = workspace:FindFirstChild("DeliveryRoads")
	if root then
		root:Destroy()
	end
	root = Instance.new("Folder")
	root.Name = "DeliveryRoads"
	local R = D.road
	local rows = {}
	for i = 1, G.Plots.count do
		local plot = Plots.plotAt(i)
		-- 1258 마을 부지는 마을에 트럭 길이 있음 (3D 세션) → 뒷길을 따로 깔지 않음
		if plot and plot.cframe and not plot.model:GetAttribute("Village") then
			local w = plot.cframe * Vector3.new(0, R.y, R.z)
			local key = math.floor(w.Z + 0.5)
			local row = rows[key]
			if not row then
				row = { z = w.Z, y = w.Y, minX = w.X, maxX = w.X, north = plot.cframe.LookVector.Z > 0 }
				rows[key] = row
			end
			row.minX = math.min(row.minX, w.X)
			row.maxX = math.max(row.maxX, w.X)
		end
	end
	for key, row in pairs(rows) do
		local cx = (row.minX + row.maxX) / 2
		local len = math.max(2 * R.halfLength, (row.maxX - row.minX) + 60) -- 부지 x 범위 + 양 끝 여유
		local road = Instance.new("Part")
		road.Name = "Road_" .. key
		road.Anchored = true
		road.Material = Enum.Material.Asphalt
		road.Color = Color3.fromRGB(88, 86, 92)
		road.Size = Vector3.new(len, 0.4, R.width)
		road.CFrame = CFrame.new(cx, row.y - 0.2, row.z)
		road.TopSurface = Enum.SurfaceType.Smooth
		road.Parent = root
		-- 가운데 점선
		local dashes = math.floor(len / 8)
		for k = 0, dashes - 1 do
			local line = Instance.new("Part")
			line.Name = "Dash"
			line.Anchored = true
			line.CanCollide = false
			line.CanQuery = false
			line.Material = Enum.Material.SmoothPlastic
			line.Color = Color3.fromRGB(250, 236, 180)
			line.Size = Vector3.new(4, 0.05, 0.35)
			line.CFrame = CFrame.new(cx - len / 2 + 4 + k * 8, row.y + 0.02, row.z)
			line.Parent = road
		end
	end
	root.Parent = workspace
end

---------------------------------------------------------------- 동작

-- 공장 도안 되돌리기 (묶음 1208 사용자 결정): [이 주문 만들기] 때 원래 공장 도안을 v.prevShape에, 주문 때문에 바꾼 도안을
-- v.setShape에 남김. 주문을 멈추거나 출고하면 원래 도안으로 돌림. 그 사이 플레이어가 공장 도안을 직접 바꿨으면
-- (지금 도안 ~= setShape) 그 선택을 존중해 되돌리지 않음
local function restoreFactoryShape(d, v)
	local prev, set = v.prevShape, v.setShape
	v.prevShape, v.setShape = nil, nil
	if not (Factory and prev and set and d.factory) then
		return nil
	end
	if d.factory.shape ~= set or prev == set then
		return nil
	end
	local ok = Factory.set(d, { shape = prev })
	return ok and prev or nil
end

local function actionPick(player, d, k)
	if not unlocked(d) then
		return { ok = false, reason = string.format("공장(Lv%d)을 사면 대량 납품이 열려요", D.level) }
	end
	local v = ensure(d)
	k = slotOf(v, k) or -1
	if k == 0 then
		v.active = 0
		local back = restoreFactoryShape(d, v)
		local e = back and ShapeCatalog.get(back)
		return { ok = true, msg = "납품 주문 채우기를 멈췄어요 (공장 것은 다시 보관함으로)" .. (e and (" · 공장 도안 → " .. e.name) or "") }
	end
	local o = v.orders[k]
	if type(o) ~= "table" then
		return { ok = false, reason = "빈 주문 칸이에요" }
	end
	if (o.got or 0) >= o.n then
		return { ok = false, reason = "다 찬 주문이에요 · [출고!]를 눌러요" }
	end
	v.active = k
	local msg = "공장이 이 주문을 채워요"
	if Factory then
		-- 원래 도안은 처음 주문을 고를 때만 남김 (주문을 바로 다른 주문으로 바꿔도 처음 도안으로 돌아가게)
		local cur = d.factory and d.factory.shape
		if not (v.prevShape and v.setShape and cur == v.setShape) then
			v.prevShape = cur
		end
		local okS, why = Factory.set(d, { shape = factoryShapeFor(d, o) })
		v.setShape = okS and d.factory.shape or nil
		if okS then
			local e = ShapeCatalog.get(d.factory.shape)
			msg = string.format("공장 도안 → %s · %s 이상%s", e and e.name or d.factory.shape, o.q, o.pk and " · 포장(⑤ 포장 알바나 내가 직접)" or "")
		else
			msg = msg .. " (" .. tostring(why) .. ")"
		end
	end
	return { ok = true, msg = msg }
end

local function actionFromStorage(player, d, k)
	if not unlocked(d) then
		return { ok = false, reason = "대량 납품이 아직 안 열렸어요" }
	end
	local v = ensure(d)
	k = slotOf(v, k) or v.active
	local o = v.orders[k]
	if type(o) ~= "table" then
		return { ok = false, reason = "채울 주문을 먼저 골라요" }
	end
	local carrying = player:GetAttribute("Carrying")
	local moved = 0
	local i = 1
	while i <= #d.stock and (o.got or 0) < o.n do
		local it = d.stock[i]
		if type(it) == "table" and it.sl == nil and it.id ~= carrying and matches(o, it) then
			table.remove(d.stock, i)
			put(o, it)
			moved += 1
		else
			i += 1
		end
	end
	if moved == 0 then
		return { ok = false, reason = "보관함에 맞는 달고나가 없어요 (진열대 것은 안 넣어요)" }
	end
	return { ok = true, moved = moved, msg = string.format("보관함에서 %d개 넣었어요 (%d/%d)", moved, math.min(o.got, o.n), o.n) }
end

local function actionShip(player, d, k)
	if not unlocked(d) then
		return { ok = false, reason = "대량 납품이 아직 안 열렸어요" }
	end
	local v = ensure(d)
	k = slotOf(v, k) or readySlot(v) or v.active -- 칸·주문 id가 없으면 다 찬 주문 (제작 화면 [출고!])
	local o = v.orders[k]
	if type(o) ~= "table" then
		return { ok = false, reason = "출고할 주문이 없어요" }
	end
	if (o.got or 0) < o.n then
		return { ok = false, reason = string.format("아직 %d개 더 필요해요", o.n - (o.got or 0)) }
	end
	local coins = math.floor(o.coins * (1 + D.completeBonus) + 0.5)
	d.coins += coins
	d.stats.coinsEarned = (d.stats.coinsEarned or 0) + coins
	d.stats.delivered = (d.stats.delivered or 0) + o.n
	local ups = Economy.addExp(d, D.completeExp)
	v.orders[k] = false
	v.nextAt[k] = os.time() + D.refillSeconds
	if v.active == k then
		v.active = 0
		restoreFactoryShape(d, v)
	end
	v.shipped += 1
	return { ok = true, coins = coins, exp = D.completeExp, boxes = math.ceil(o.n / D.boxSize), shape = o.s[1], ups = ups }
end

local shippedEvent = nil -- Remotes.DeliveryShipped (제작 화면 세션 형식)

local function signalShip(player, res)
	local _, i = Plots.get(player)
	local f = i and folderOf(i)
	if f then
		f:SetAttribute("ShipBoxes", res.boxes)
		f:SetAttribute("ShipCoins", res.coins)
		f:SetAttribute("ShipShape", res.shape or "")
		f:SetAttribute("ShipAt", workspace:GetServerTimeNow()) -- 마지막에 (연출은 이 값이 바뀌면 시작)
	end
	if shippedEvent and i then
		shippedEvent:FireAllClients(i, { boxes = res.boxes, shape = res.shape, coins = res.coins, owner = player.UserId })
	end
end

function DeliveryService.action(player, what, a)
	if type(what) ~= "string" then
		return { ok = false, reason = "잘못된 요청" }
	end
	local d = Data.get(player)
	if not d then
		return { ok = false, reason = "불러오는 중이에요" }
	end
	if what == "get" then
		local changed = false
		Data.update(player, function(dd)
			changed = refill(dd)
			if not changed then
				return false
			end
		end)
		local res = view(Data.get(player))
		if changed then
			publish(player)
		end
		return res
	end
	-- UI 세션 이름 (화면 DeliveryUi): make = pick, fill = fromStorage (인자 = 주문 id 또는 칸 번호)
	if what == "make" then
		what = "pick"
	elseif what == "fill" then
		what = "fromStorage"
	end
	local res = nil
	Data.update(player, function(dd)
		refill(dd)
		if what == "pick" then
			res = actionPick(player, dd, a)
		elseif what == "fromStorage" then
			res = actionFromStorage(player, dd, a)
		elseif what == "ship" then
			res = actionShip(player, dd, a)
		else
			res = { ok = false, reason = "잘못된 요청" }
		end
		if not res.ok then
			return false
		end
	end)
	res = res or { ok = false, reason = "잘못된 요청" }
	if res.ok then
		if what == "ship" then
			Economy.announceLevels(player, res.ups or {})
			res.ups = nil
			signalShip(player, res)
			if Factory and Factory.changed then
				Factory.changed(player) -- 공장 도안을 원래대로 돌렸을 수 있음
			end
			Economy.notify(player, string.format("납품 완료! 상자 %d개 출고 +%s · EXP +%d", res.boxes, G.won(res.coins), res.exp))
		elseif what == "pick" and Factory then
			Factory.changed(player)
		end
		publish(player)
	end
	return res
end

---------------------------------------------------------------- 시작

-- 편집 화면 도구(tools/studio/edit_preview.lua)용: 플레이어 없이 부지마다 출고장 표시 부품과 뒷길을 게임과 같이 세워 봄 (게임 중에는 안 씀)
function DeliveryService.preview(plotService)
	Plots = plotService
	for i = 1, G.Plots.count do
		pcall(buildDock, i)
	end
	pcall(buildRoads)
end

function DeliveryService.init(dataService, economyService, plotService)
	Data, Economy, Plots = dataService, economyService, plotService
	Factory = require(script.Parent:WaitForChild("FactoryService"))
	-- 공장 생산물 → 납품 상자 (온라인·오프라인 모두 FactoryService.endJob에서 부름)
	Factory.deliveryTake = DeliveryService.take
	Factory.deliveryRoom = DeliveryService.room

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local fn = remotes:FindFirstChild("DeliveryAction")
	if not fn then
		fn = Instance.new("RemoteFunction")
		fn.Name = "DeliveryAction"
		fn.Parent = remotes
	end
	shippedEvent = remotes:FindFirstChild("DeliveryShipped")
	if not shippedEvent then
		shippedEvent = Instance.new("RemoteEvent")
		shippedEvent.Name = "DeliveryShipped"
		shippedEvent.Parent = remotes
	end
	Factory.deliverySnapshot = DeliveryService.snapshot -- 성장 상태 growth.factory.delivery (UI 세션)
	local last = {}
	fn.OnServerInvoke = function(player, what, a)
		-- 연타 막기는 바꾸는 동작끼리만 ("get"은 화면이 자주 부르므로 시간도 안 남김 — 남기면 버튼을 처음 눌러도 "천천히!")
		if what ~= "get" then
			if last[player] and os.clock() - last[player] < 0.4 then
				return { ok = false, reason = "천천히!" }
			end
			last[player] = os.clock()
		end
		local ok, res = pcall(DeliveryService.action, player, what, a)
		if not ok then
			warn("[Delivery]", res)
			return { ok = false, reason = "오류가 났어요" }
		end
		return res
	end

	for i = 1, G.Plots.count do
		pcall(buildDock, i)
	end
	pcall(buildRoads)

	-- 주문 채우기 (들어올 때·30초마다), 부지 속성은 데이터가 바뀔 때
	Data.Changed:Connect(function(player)
		pcall(publish, player)
	end)
	Players.PlayerRemoving:Connect(function(p)
		last[p] = nil
		local _, i = Plots.get(p)
		if i then
			clearFolder(i)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(10) -- 화면은 성장 상태(snapshot)만 보므로 빈 칸을 자주 채움
			for _, p in ipairs(Players:GetPlayers()) do
				local d = Data.get(p)
				if d and unlocked(d) then
					Data.update(p, function(dd)
						if not refill(dd) then
							return false
						end
					end)
				end
			end
		end
	end)
end

return DeliveryService
