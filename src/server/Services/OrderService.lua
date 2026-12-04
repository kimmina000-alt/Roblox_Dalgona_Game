-- 주문 제작 손님 (D55, 2026-11-25 확정, GDD 15장, 판매 세션). 수치는 GrowthConfig.OrderCustomer
-- 손님 7종(D37)이 가끔 주문서를 들고 와 주문 대기 자리에 앉음. 가게마다 동시에 1명, 접속 중에만 (저장 안 함).
--   주문: 도안 1종 · 최소 품질 · 포장 여부 · 개수(1~2). 손님 종류별 표(OrderCustomer.orders)를 따름
--   기다리기: 4분 (O.wait 240, Epic 이상·포장 주문은 +O.waitBonus). 1204에 없앴다가 1217 사용자 요청으로 되살림 (0이면 시간 제한 없음). 가게마다 동시 1명(O.maxActive). 끝나면(채우거나 가게가 닫혀 떠나면) 약 3분(±30%) 뒤 다음 손님
--   건네기: 맞는 달고나(보관함·진열대 어디든) → 판매가 × 1.5(주문 뒤 새로 만든 것) / × 1.3(그 전에 만든 것), Perfect면 ×2 / ×1.7,
--           + 손님 종류 팁. 다 채우면 EXP 20 + 그 손님 하트 판매 수 +3. 계산 알바(D43)가 있으면 맞는 게 생기는 순간 자동으로 건넴
--   D59 (2026-11-26 사용자 확정): 계산 알바가 없으면 자동으로 안 팔리고, 내가 손님 가까이(sellRange)에서 [팔기]를 눌러야 팔림.
--     알바 없을 때 맞는 게 생기면 남은 시간을 readyGrace초 이상으로 한 번 늘림, 남은 leaveWarn초에 "곧 떠나요" 알림,
--     내가 만드는 중(플레이어 속성 Making)에는 기다림이 절반 속도로 줄어듦. 부지 속성 OrderReady = 지금 팔 수 있는 개수
--   실패: 시간이 지나면 떠남, 벌 없음
--
-- 화면 쪽 약속 (UI 세션):
--   가게 부지 모델 ShopPlots.Plot<i> 속성 (모두가 봄): OrderGuest(손님 id, 없으면 nil), OrderShape(도안 id), OrderMinQ(품질 이름),
--     OrderPack(bool), OrderNeed(개수), OrderDone(건넨 수), OrderUntil(서버 시각 workspace:GetServerTimeNow() 기준 떠나는 때)
--   주문 손님 모델: Plot<i>.OrderGuest (Model, 속성 OrderGuest = true, CustomerId). 말풍선은 화면이 위 속성으로 그림
--   Remotes.OrderAction:InvokeServer("give", ids | nil) → { ok, reason, coins, given, done }
--     ids = 건넬 달고나 id 목록(보관함 stock의 id). nil이면 서버가 맞는 것을 골라 남은 개수만큼 (새로 만든 것 먼저)
--   Remotes.OrderAction:InvokeServer("match") → { ids = 지금 건넬 수 있는 달고나 id 목록 (좋은 값 먼저) } (고르기 창에 씀)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local G = require(Shared:WaitForChild("GrowthConfig"))
local ShapeCatalog = require(Shared:WaitForChild("ShapeCatalog"))

local OrderService = {}

local O = G.OrderCustomer
local Data, Economy, Plots, Sales, Collection

local state = {} -- [player] = { order = 주문 | nil, nextAt = os.clock() 기준 다음 손님 때 }

local GRADE_INDEX = {}
for i, g in ipairs(ShapeCatalog.Grades) do
	GRADE_INDEX[g.id] = i
end

local function jitter(sec)
	return sec * (1 + (math.random() * 2 - 1) * O.spread)
end

local function plotOf(player)
	local plot, i = Plots.get(player)
	return plot, i
end

local function setAttrs(plot, o)
	local m = plot and plot.model
	if not m then
		return
	end
	m:SetAttribute("OrderGuest", o and o.cust or nil)
	m:SetAttribute("OrderShape", o and o.shape or nil)
	m:SetAttribute("OrderMinQ", o and o.minQ or nil)
	m:SetAttribute("OrderPack", o and o.pack or nil)
	m:SetAttribute("OrderNeed", o and o.n or nil)
	m:SetAttribute("OrderDone", o and o.done or nil)
	m:SetAttribute("OrderUntil", o and o.untilT or nil)
	m:SetAttribute("OrderReady", o and o.ready or nil)
end

-- 맞는 달고나인가
local function matches(o, it)
	if it.s ~= o.shape then
		return false
	end
	if (G.GradeRank[it.g] or 0) < (G.GradeRank[o.minQ] or 0) then
		return false
	end
	if o.pack and not it.pk then
		return false
	end
	return true
end

-- 지금 건넬 수 있는 것: 새로 만든 것(주문 뒤) 먼저, 그 안에서 값 높은 것 먼저
local function matchList(d, o)
	local list = {}
	for _, it in ipairs(d.stock) do
		if matches(o, it) then
			table.insert(list, it)
		end
	end
	table.sort(list, function(a, b)
		local na, nb = (a.id or 0) >= o.firstId, (b.id or 0) >= o.firstId
		if na ~= nb then
			return na
		end
		return (tonumber(a.p) or 0) > (tonumber(b.p) or 0)
	end)
	return list
end

-- 주문 내용 고르기 (손님 종류별 표)
local function pickShape(d, kind, cust)
	local T = O.orders[kind]
	local cands = {}
	for _, id in ipairs(d.unlockedShapes or {}) do
		local e = ShapeCatalog.get(id)
		if e then
			local gi = GRADE_INDEX[e.grade] or 1
			local ok
			if T.grades then
				ok = table.find(T.grades, e.grade) ~= nil
			elseif T.minGrade then
				ok = gi >= (GRADE_INDEX[T.minGrade] or 1)
			else
				ok = true
			end
			if ok then
				table.insert(cands, id)
			end
		end
	end
	if T.fav then
		local c = d.custDex and d.custDex[cust]
		local fav = d.custFav and d.custFav[cust]
		if c and (c.h or 0) >= 2 and fav and table.find(d.unlockedShapes or {}, fav) then
			return fav
		end
	end
	if #cands == 0 then
		return nil
	end
	return cands[math.random(#cands)]
end

local function newOrder(player, d)
	local t = G.rollCustomer(d.level or 1)
	if t.kind == "vip" and (d.level or 1) < O.vipLevel then
		t = G.Customers.types[math.random(3)] -- 아이 셋 중
	end
	local shape = pickShape(d, t.kind, t.id)
	-- Studio 시험 전용: 플레이어 속성 TestOrderFromStock이면 보관함에 있는(등급이 맞는) 모양으로 주문 ([팔기]까지 시험)
	if game:GetService("RunService"):IsStudio() and player:GetAttribute("TestOrderFromStock") then
		if O.orders[t.kind].pack ~= false then
			t = G.Customers.types[1] -- 포장 없는 아이 손님
		end
		local minQ = O.orders[t.kind].minQ
		for _, it in ipairs(d.stock or {}) do
			if (G.GradeRank[it.g] or 0) >= (G.GradeRank[minQ] or 0) then
				shape = it.s
				break
			end
		end
	end
	if not shape then
		t = G.Customers.types[math.random(3)]
		shape = pickShape(d, t.kind, t.id)
	end
	if not shape then
		return nil
	end
	local T = O.orders[t.kind]
	local pack = T.pack == true or (T.pack == "sometimes" and math.random() < (T.packChance or 0.3))
	local e = ShapeCatalog.get(shape)
	local wait = O.wait or 0
	if wait > 0 and (pack or (GRADE_INDEX[e.grade] or 1) >= (GRADE_INDEX.Epic or 4)) then
		wait += O.waitBonus
	end
	return {
		cust = t.id,
		kind = t.kind,
		shape = shape,
		minQ = T.minQ,
		pack = pack,
		n = math.random(T.n[1], T.n[2]),
		done = 0,
		untilT = wait > 0 and workspace:GetServerTimeNow() + wait or nil, -- nil = 시간 제한 없음 (1204, 부지 속성 OrderUntil도 없음)
		firstId = d.nextItemId or 0, -- 이 번호부터는 주문 뒤 새로 만든 것
		coins = 0,
	}
end

local function removeGuest(plot)
	local g = plot and plot.model:FindFirstChild("OrderGuest")
	if g then
		g:Destroy()
	end
end

local function showGuest(player, plot, i, o)
	removeGuest(plot)
	Sales = Sales or require(script.Parent:WaitForChild("SalesService"))
	local cf, seated = Sales.orderSeat(i) -- 손님 의자(가구 상점 stool)·OrderSeat면 앉음 (D70)
	local m = cf and Sales.buildGuest(cf, o.cust, seated)
	if m then
		m.Name = "OrderGuest"
		m:SetAttribute("OrderGuest", true)
		m:SetAttribute("CustomerId", o.cust)
		m:SetAttribute("SeatCF", cf) -- 앉힌 자리 (followSeat가 자리가 바뀌었는지 봄)
		m:SetAttribute("Seated", seated == true)
		m.Parent = plot.model
	end
end

-- 1231 사용자 사진 50 "주문 손님이 가게 밖 골목에 앉아 있음": 손님은 주문이 생길 때 한 번만 앉혔는데, 그 뒤 손 작업대가
-- 옮겨지면(노점 자리 ↔ 가게 안, 월세·열림 상태) 기본 스툴은 진열 갱신 때 따라가도 손님은 예전 자리에 남았음 →
-- 주문 중에는 1초마다 자리를 다시 계산해 바뀌었으면 다시 앉힘
local function followSeat(player, plot, i, o)
	Sales = Sales or require(script.Parent:WaitForChild("SalesService"))
	local cf, seated = Sales.orderSeat(i)
	if not cf then
		return
	end
	local g = plot.model:FindFirstChild("OrderGuest")
	local old = g and g:GetAttribute("SeatCF")
	if g and typeof(old) == "CFrame" and (old.Position - cf.Position).Magnitude < 0.3 and g:GetAttribute("Seated") == (seated == true) then
		return
	end
	showGuest(player, plot, i, o)
end

local function finish(player, why)
	local st = state[player]
	local plot = plotOf(player)
	if st then
		st.order = nil
		st.nextAt = os.clock() + jitter(O.every)
	end
	removeGuest(plot)
	setAttrs(plot, nil)
	if why then
		Economy.notify(player, why)
	end
end

-- 플레이어가 주문 손님 가까이 있나 (D59 [팔기] 거리)
local function nearGuest(player, plot)
	local guest = plot and plot.model:FindFirstChild("OrderGuest")
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not (guest and root) then
		return false
	end
	local p = guest:GetPivot().Position
	local d = Vector3.new(p.X - root.Position.X, 0, p.Z - root.Position.Z).Magnitude
	return d <= (O.sellRange or 12)
end

-- 팔기(건네기). ids = 건넬 달고나 id 목록(없으면 서버가 고름), auto = 계산 알바가 자동으로 (거리 안 봄). 반환 결과 표
local function give(player, ids, auto)
	local st = state[player]
	local o = st and st.order
	if not o then
		return { ok = false, reason = "주문 손님이 없어요" }
	end
	if not auto and not nearGuest(player, plotOf(player)) then
		return { ok = false, reason = "주문 손님 가까이 가서 팔아요" }
	end
	local tip = O.tip[o.kind] or 0
	local given, coins = 0, 0
	Data.update(player, function(dd)
		local want = o.n - o.done
		local pick = {}
		if type(ids) == "table" then
			for _, id in ipairs(ids) do
				if #pick >= want then
					break
				end
				for _, it in ipairs(dd.stock) do
					if it.id == id and matches(o, it) and not table.find(pick, it) then
						table.insert(pick, it)
						break
					end
				end
			end
		else
			for _, it in ipairs(matchList(dd, o)) do
				if #pick >= want then
					break
				end
				table.insert(pick, it)
			end
		end
		if #pick == 0 then
			return false
		end
		for _, it in ipairs(pick) do
			local i = table.find(dd.stock, it)
			if i then
				table.remove(dd.stock, i)
				local isNew = (it.id or 0) >= o.firstId
				local perfect = it.g == "Perfect"
				local mult = isNew and (perfect and O.perfectNew or O.newMult) or (perfect and O.perfectPre or O.preMult)
				local c = math.floor((tonumber(it.p) or 0) * mult * (1 + tip) + 0.5)
				coins += c
				given += 1
			end
		end
		dd.coins += coins
		dd.stats.sold = (dd.stats.sold or 0) + given
		dd.stats.coinsEarned = (dd.stats.coinsEarned or 0) + coins
		dd.stats.orders = (dd.stats.orders or 0) + (o.done + given >= o.n and 1 or 0)
	end)
	if given == 0 then
		return { ok = false, reason = "맞는 달고나가 없어요" }
	end
	o.done += given
	o.coins += coins
	local plot = plotOf(player)
	setAttrs(plot, o)
	local done = o.done >= o.n
	if done then
		local ups = {}
		Data.update(player, function(dd)
			ups = Economy.addExp(dd, O.exp)
		end)
		Economy.announceLevels(player, ups)
		Collection = Collection or require(script.Parent:WaitForChild("CollectionService"))
		local d = Data.get(player)
		if d and not (d.custDex and d.custDex[o.cust]) then
			pcall(Collection.onCustomerMet, player, o.cust)
		end
		pcall(Collection.onCustomerSold, player, o.cust, O.hearts)
		local t = G.customerType(o.cust)
		finish(player, string.format("%s 주문 완료! +%s · +%d EXP", t and t.name or "손님", G.won(o.coins), O.exp))
	end
	Economy.push(player)
	return { ok = true, coins = coins, given = given, done = done }
end

local function step(player)
	local st = state[player]
	local d = Data.get(player)
	if not (st and d) then
		return
	end
	local plot, i = plotOf(player)
	local o = st.order
	-- 리어카 출장 중(1244, 플레이어 속성 OnTrip): 주문 손님을 멈춤 (사용자 답 2026-12-05).
	-- 새 손님은 안 오고, 와 있던 손님은 기다림이 안 줄고 자동 건네기도 안 함. 돌아오면 이어서
	if player:GetAttribute("OnTrip") ~= nil then
		if o and o.untilT then
			o.untilT += 1
			if plot then
				setAttrs(plot, o)
			end
		end
		if not o and os.clock() >= st.nextAt then
			st.nextAt = os.clock() + jitter(O.every)
		end
		return
	end
	if o then
		local now = workspace:GetServerTimeNow()
		-- 내가 만드는 중이면 기다림이 절반 속도 (D59, D56 계산과 같음): 1초마다 도는 step이라 그만큼 뒤로 미룸
		if o.untilT and player:GetAttribute("Making") then
			o.untilT += 1 - (O.makingSlow or 0.5)
		end
		if not plot or (o.untilT and now > o.untilT) or not G.shopOpen(d) then
			local t = G.customerType(o.cust)
			finish(player, (t and t.name or "손님") .. ": 아쉽다… (주문 손님이 떠났어요)")
			return
		end
		local ready = #matchList(d, o)
		local cashier = G.helperAt(d, "cashier")
		-- Studio 시험 전용: 플레이어 속성 TestNoCashier면 계산 알바가 없는 것처럼 ([팔기] 길 시험, 저장 데이터는 안 바뀜)
		if cashier and game:GetService("RunService"):IsStudio() and player:GetAttribute("TestNoCashier") then
			cashier = nil
		end
		-- 계산 알바(D43)가 있으면 맞는 게 생기는 순간 자동으로 건넴 (D59 Q1 ②: 지금 그대로)
		if cashier and ready > 0 then
			give(player, nil, true)
			return
		end
		-- 알바 없음: 내가 [팔기]를 눌러야 팔림. 맞는 게 처음 생기면 남은 시간을 readyGrace 이상으로 (한 번)
		if ready > 0 and not o.graced then
			o.graced = true
			if o.untilT and o.untilT - now < (O.readyGrace or 60) then
				o.untilT = now + (O.readyGrace or 60)
			end
			local t = G.customerType(o.cust)
			Economy.notify(player, string.format("%s 주문 달고나 준비됐어요! 손님에게 가서 [팔기]", t and t.name or "손님"))
		end
		if o.untilT and o.untilT - now <= (O.leaveWarn or 30) and not o.warned then
			o.warned = true
			Economy.notify(player, "주문 손님이 곧 떠나요")
		end
		if o.ready ~= ready or (plot and plot.model:GetAttribute("OrderUntil") ~= o.untilT) then
			o.ready = ready
			setAttrs(plot, o)
		end
		followSeat(player, plot, i, o)
		return
	end
	if not plot or (d.level or 1) < O.level or not G.shopOpen(d) then
		return
	end
	if os.clock() < st.nextAt then
		return
	end
	o = newOrder(player, d)
	if not o then
		st.nextAt = os.clock() + jitter(O.every)
		return
	end
	st.order = o
	setAttrs(plot, o)
	showGuest(player, plot, i, o)
	local t = G.customerType(o.cust)
	local e = ShapeCatalog.get(o.shape)
	Economy.notify(player, string.format("주문 손님! %s: %s %d개 (%s 이상%s)", t and t.name or "손님", e and e.name or o.shape, o.n, o.minQ, o.pack and " · 포장" or ""))
end

function OrderService.init(dataService, economyService, plotService)
	Data, Economy, Plots = dataService, economyService, plotService
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local fn = remotes:FindFirstChild("OrderAction")
	if not fn then
		fn = Instance.new("RemoteFunction")
		fn.Name = "OrderAction"
		fn.Parent = remotes
	end
	local last = {}
	fn.OnServerInvoke = function(player, what, a)
		if last[player] and os.clock() - last[player] < 0.3 then
			return { ok = false, reason = "천천히!" }
		end
		last[player] = os.clock()
		if what == "give" then
			return give(player, type(a) == "table" and a or nil)
		elseif what == "match" then
			local st = state[player]
			local d = Data.get(player)
			local ids = {}
			if st and st.order and d then
				for _, it in ipairs(matchList(d, st.order)) do
					table.insert(ids, it.id)
				end
			end
			return { ok = true, ids = ids }
		end
		return { ok = false, reason = "잘못된 요청" }
	end
	local function join(p)
		state[p] = { order = nil, nextAt = os.clock() + jitter(O.firstDelay) }
	end
	for _, p in ipairs(Players:GetPlayers()) do
		join(p)
	end
	Players.PlayerAdded:Connect(join)
	Players.PlayerRemoving:Connect(function(p)
		local plot = plotOf(p)
		removeGuest(plot)
		setAttrs(plot, nil)
		state[p] = nil
		last[p] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			for _, p in ipairs(Players:GetPlayers()) do
				local ok, err = pcall(step, p)
				if not ok then
					warn("[Order]", err)
				end
			end
		end
	end)
end

return OrderService
