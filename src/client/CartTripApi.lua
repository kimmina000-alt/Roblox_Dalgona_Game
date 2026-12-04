-- 리어카 출장 화면 ↔ 서버 연결 (묶음 1244, GDD 26장 D80)
-- 화면(CartTripUi)은 이 모듈만 부른다. 서버 Remote 이름·모양은 16-17 세션이 노트 cart-trip-1244-api.md에 적으면 여기만 고친다.
-- 서버 Remote(ReplicatedStorage.Remotes.CartAction)가 없으면 가짜(mock) 상태로 돌아서 화면을 Studio에서 혼자 볼 수 있다.
--
-- 화면이 쓰는 상태 모양 (지금은 가정, api 문서가 오면 맞춤):
--   state = {
--     level = 플레이어 레벨, money = 돈,
--     owned = 리어카 샀나, tier = 1, cap = 적재 칸(20), price = 50000, unlockLevel = 6,
--     load = { { s = 도안 id, plain = true|nil, bread = true|nil, n = 개수 }, ... },   -- 실은 것
--     stock = { 보관함 행 (PlayerState.stockList와 같은 모양) },
--     stars = { [장소 id] = { [난이도] = 0~3 } },
--     trip = nil | { place, diff, endsAt(workspace:GetServerTimeNow 기준), duration, goals = {10,15,20}, sold, earned, left },
--   }
--   result = { place, diff, stars, sold, earned, first = { money, exp } | nil, best = true|nil }

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Api = {}

-- 장소·난이도 기본값 (서버 G.Trips가 생기면 그 값을 씀). GDD 26-2 권장안
Api.PLACES = {
	{ id = "school", name = "학교 앞", icon = "🏫", level = 6, desc = "아이 손님이 많고 빨리 왔다 가요. 하교 종이 울리면 몰려요!", diffs = { { goals = { 10, 15, 20 }, patience = 40 }, { goals = { 13, 19, 25 }, patience = 34 }, { goals = { 16, 23, 30 }, patience = 28 } } },
	{ id = "playground", name = "놀이터", icon = "🛝", level = 8, desc = "뽑기 도전 손님이 와요", soon = true },
	{ id = "festival", name = "행사장", icon = "🎪", level = 12, desc = "한꺼번에 큰 줄이 서요", soon = true },
	{ id = "department", name = "백화점", icon = "🏬", level = 16, desc = "비싸지만 까다로운 손님", soon = true },
}
Api.TRIP_SECONDS = 180
Api.CART = { price = 50000, unlockLevel = 6, cap = 20 }

local listeners = { state = {}, result = {} }
function Api.onState(fn)
	table.insert(listeners.state, fn)
end
function Api.onResult(fn)
	table.insert(listeners.result, fn)
end
local function emit(kind, v)
	for _, fn in ipairs(listeners[kind]) do
		task.spawn(fn, v)
	end
end

local function remote(name)
	return Remotes:FindFirstChild(name)
end
local function live()
	return remote("CartAction") ~= nil
end
Api.isMock = function()
	return not live()
end

-- G.Trips가 있으면 장소 목록을 그걸로 덮음 (모양은 서버 문서가 오면 맞춤)
do
	local ok, G = pcall(function()
		return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GrowthConfig"))
	end)
	if ok and type(G) == "table" then
		if type(G.Cart) == "table" then
			Api.CART.price = G.Cart.price or Api.CART.price
			Api.CART.unlockLevel = G.Cart.unlockLevel or G.Cart.level or Api.CART.unlockLevel
			Api.CART.cap = G.Cart.cap or Api.CART.cap
		end
		if type(G.Trips) == "table" and type(G.Trips.duration) == "number" then
			Api.TRIP_SECONDS = G.Trips.duration
		end
	end
end

---------------------------------------------------------------- 가짜 상태 (서버 없을 때)
local mock = {
	level = 6,
	money = 80000,
	owned = false,
	tier = 1,
	cap = Api.CART.cap,
	price = Api.CART.price,
	unlockLevel = Api.CART.unlockLevel,
	load = {},
	stock = {
		{ s = "star", n = 12, g = { Excellent = 4, Good = 8 } },
		{ s = "heart", n = 9, g = { Good = 9 } },
		{ s = "circle", n = 6, g = { Perfect = 2, Normal = 4 } },
		{ s = "umbrella", n = 3, g = { Good = 3 } },
	},
	stars = { school = { 0, 0, 0 } },
	trip = nil,
}
local function same(a, b)
	return a.s == b.s and (a.plain == true) == (b.plain == true) and (a.bread == true) == (b.bread == true)
end
local function find(list, row)
	for i, r in ipairs(list) do
		if same(r, row) then
			return i, r
		end
	end
end
local function loaded()
	local n = 0
	for _, r in ipairs(mock.load) do
		n += r.n
	end
	return n
end
local function move(from, to, row, n)
	local i, r = find(from, row)
	if not r then
		return 0
	end
	n = math.min(n, r.n)
	r.n -= n
	if r.n <= 0 then
		table.remove(from, i)
	end
	local _, t = find(to, row)
	if t then
		t.n += n
	else
		table.insert(to, { s = row.s, plain = row.plain, bread = row.bread, n = n })
	end
	return n
end
local mockActions = {}
function mockActions.buy()
	if mock.level < mock.unlockLevel then
		return false, "Lv" .. mock.unlockLevel .. "부터 살 수 있어요"
	end
	if mock.money < mock.price then
		return false, "돈이 모자라요"
	end
	mock.money -= mock.price
	mock.owned = true
	return true
end
function mockActions.load(row, n)
	local room = mock.cap - loaded()
	if room <= 0 then
		return false, "리어카가 꽉 찼어요"
	end
	move(mock.stock, mock.load, row, math.min(n or 1, room))
	return true
end
function mockActions.unload(row, n)
	move(mock.load, mock.stock, row, n or 1)
	return true
end
function mockActions.loadAll()
	for _, r in ipairs(table.clone(mock.stock)) do
		local room = mock.cap - loaded()
		if room <= 0 then
			break
		end
		move(mock.stock, mock.load, r, room)
	end
	return true
end
function mockActions.unloadAll()
	for _, r in ipairs(table.clone(mock.load)) do
		move(mock.load, mock.stock, r, r.n)
	end
	return true
end
function mockActions.start(place, diff)
	if loaded() <= 0 then
		return false, "리어카에 달고나를 실어 주세요"
	end
	local p = Api.place(place)
	local d = p and p.diffs and p.diffs[diff]
	if not d then
		return false, "아직 갈 수 없는 곳이에요"
	end
	local dur = 40 -- 가짜 판은 짧게 (화면 확인용)
	mock.trip = { place = place, diff = diff, endsAt = workspace:GetServerTimeNow() + dur, duration = dur, goals = d.goals, sold = 0, earned = 0, left = loaded() }
	task.spawn(function()
		local t = mock.trip
		while mock.trip == t and workspace:GetServerTimeNow() < t.endsAt do
			task.wait(1.5)
			if mock.trip ~= t or #mock.load == 0 then
				break
			end
			local r = mock.load[math.random(1, #mock.load)]
			move(mock.load, {}, r, 1)
			t.sold += 1
			t.earned += math.floor(25 * 1.2 * math.random(8, 14) / 10) * 25
			t.left = loaded()
			emit("state", Api.snapshot())
		end
		if mock.trip ~= t then
			return
		end
		local got = 0
		for i, g in ipairs(t.goals) do
			if t.sold >= g then
				got = i
			end
		end
		local before = mock.stars[place][diff] or 0
		mock.stars[place][diff] = math.max(before, got)
		local first = (got == 3 and before < 3) and { money = 5000 * diff, exp = 100 * diff } or nil
		mock.money += t.earned + (first and first.money or 0)
		mock.trip = nil
		emit("state", Api.snapshot())
		emit("result", { place = place, diff = diff, stars = got, sold = t.sold, earned = t.earned, first = first, best = got > before })
	end)
	return true
end
function mockActions.leave()
	mockActions.unloadAll()
	mock.trip = nil
	return true
end

function Api.snapshot()
	if live() then
		return Api.serverState
	end
	return table.clone(mock)
end

---------------------------------------------------------------- 서버 연결 (이름·인자는 api 문서가 오면 맞춤)
Api.serverState = nil
local function hookServer()
	local ev = remote("CartState")
	if ev and ev:IsA("RemoteEvent") then
		ev.OnClientEvent:Connect(function(kind, v)
			if kind == "result" then
				emit("result", v)
			else
				Api.serverState = (kind == "state") and v or kind -- (state) 또는 ("state", state) 둘 다 받음
				emit("state", Api.serverState)
			end
		end)
	end
end

-- 행동: "buy" | "load"(row, n) | "unload"(row, n) | "loadAll" | "unloadAll" | "start"(place, diff) | "leave"
-- 반환: ok, 안내 글
function Api.act(what, ...)
	local fnRemote = remote("CartAction")
	if fnRemote then
		local args = table.pack(...)
		local ok, a, b = pcall(function()
			return fnRemote:InvokeServer(what, table.unpack(args, 1, args.n))
		end)
		if not ok then
			return false, "잠시 뒤에 다시 해 봐요"
		end
		if type(a) == "table" then -- 새 상태를 돌려주는 경우
			Api.serverState = a
			emit("state", a)
			return true, b
		end
		return a ~= false, b
	end
	local f = mockActions[what]
	if not f then
		return false, "준비 중이에요"
	end
	local ok, msg = f(...)
	emit("state", Api.snapshot())
	return ok, msg
end

function Api.refresh()
	local fnRemote = remote("CartAction")
	if fnRemote then
		local ok, s = pcall(function()
			return fnRemote:InvokeServer("state")
		end)
		if ok and type(s) == "table" then
			Api.serverState = s
		end
	end
	emit("state", Api.snapshot())
end

function Api.place(id)
	for _, p in ipairs(Api.PLACES) do
		if p.id == id then
			return p
		end
	end
end

task.spawn(function()
	-- 서버 Remote가 늦게 생겨도 붙음
	local ev = Remotes:WaitForChild("CartState", 30)
	if ev then
		hookServer()
		Api.refresh()
	end
end)

return Api
