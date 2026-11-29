-- 대량 납품 화면 (D47, 묶음 1201, GDD 14장): 공장 제어대 [납품] 탭 · 성장 창 공장 탭 요약 · 출고장 칠판이 같이 씀
--   주문 3칸: 주문처 · 도안 · 최소 품질 · 수량 · 포장 필요 · 상자 진행 n/N (상자 1개 = 25개) · 예상 보상
--   버튼: [이 주문 만들기] [보관함에서 넣기], 다 차면 [출고!]. 빈 칸은 다음 주문까지 남은 시간.
-- 서버 (판매 세션 feat/delivery-1201 4f7dbd7): Remotes.DeliveryAction:InvokeServer(what, a)
--   "get" → { ok, unlocked, reason?, active(0~3), boxSize, orders = { [1..3] = { slot, empty, nextAt } 또는
--            { slot, id, client, clientName, shapes = { {id, name} }, minQ, pack, n, got, boxes, boxesNeed, coins, total, ready, active, expiresAt } } }
--   "pick", k (0 = 멈춤) / "fromStorage", k / "ship", k → { ok, reason?, msg, … }. 0.4초 안 다시 부르면 "천천히!" ("get"은 제한 없음)
-- 화면 안에서는 주문을 { id = slot, client = 이름, icon, shapes = {id…}, minQ, qty, filled, pack, reward, active, ready } 로 바꿔 씀.
-- Remote가 없으면 Studio에서만 예시 주문 (sample = true)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UI = require(Shared:WaitForChild("UiStyle"))
local ShapeCatalog = require(Shared:WaitForChild("ShapeCatalog"))
local Config = require(Shared:WaitForChild("DalgonaConfig"))
local G = require(Shared:WaitForChild("GrowthConfig"))
local C = UI.C
local new = UI.new

local M = {}

local DV = G.Delivery or {}
local BOX = DV.box or 25
local WHOLESALE = DV.wholesale or 0.7
local BONUS = DV.bonus or 0.2
local Q_KO = { Normal = "보통", Good = "좋음", Excellent = "훌륭", Perfect = "완벽" }
local Q_MULT = {}
for _, g in ipairs(Config.Grades) do
	Q_MULT[g.name] = g.mult
end

---------------------------------------------------------------- 데이터
local SAMPLE = nil
local function sample()
	if not SAMPLE then
		local now = workspace:GetServerTimeNow()
		SAMPLE = {
			sample = true,
			box = BOX,
			orders = {
				{ id = "s1", client = "학교 앞 문방구", icon = "✏️", shape = "Star", minQ = "Normal", qty = 100, filled = 100, pack = false },
				{ id = "s2", client = "백화점 과자 코너", icon = "🏬", shape = "Butterfly", minQ = "Excellent", qty = 250, filled = 75, pack = true, active = true },
				{ empty = true, nextAt = now + 1234 },
			},
		}
	end
	return SAMPLE
end

local ICON = { school = "✏️", festival = "🎪", dept = "🏬", park = "🎡" }

local function remote()
	local r = ReplicatedStorage:FindFirstChild("Remotes")
	return r and r:FindFirstChild("DeliveryAction")
end

-- 서버 주문 → 화면 주문
local function norm(o)
	if o.empty then
		return { empty = true, nextAt = o.nextAt or 0, id = o.slot }
	end
	local ids = {}
	for _, sh in ipairs(o.shapes or {}) do
		table.insert(ids, type(sh) == "table" and sh.id or sh)
	end
	return {
		id = o.slot,
		client = o.clientName or o.client,
		icon = ICON[o.client] or "📦",
		shapes = ids,
		minQ = o.minQ,
		qty = o.n,
		filled = o.got or 0,
		pack = o.pack,
		reward = (o.total and o.total > 0) and o.total or nil,
		coins = o.coins,
		active = o.active,
		ready = o.ready,
		expiresAt = o.expiresAt,
	}
end

local cache, cacheAt, fetching = nil, 0, false
-- 서버에서 다시 받음 (막힘, 돌려줌)
function M.fetch()
	local r = remote()
	if not r then
		cache = RunService:IsStudio() and sample() or nil
		return cache
	end
	fetching = true
	local ok, res = pcall(function()
		return r:InvokeServer("get")
	end)
	fetching = false
	cacheAt = os.clock()
	if ok and type(res) == "table" then
		if res.unlocked == false or res.ok == false then
			cache = { locked = true, reason = res.reason or "공장(Lv25)을 사면 납품 주문이 열려요", orders = {} }
		else
			local orders = {}
			for k = 1, 3 do
				local o = res.orders and res.orders[k]
				orders[k] = o and norm(o) or { empty = true, nextAt = 0, id = k }
			end
			cache = { box = res.boxSize or BOX, active = res.active, orders = orders }
		end
	end
	return cache
end

-- 지금 납품 데이터 (받아 둔 것, 2초 지나면 뒤에서 다시 받음). state는 안 씀 (예전 호출과 맞추려고 받기만)
function M.data(_state)
	if not cache or (os.clock() - cacheAt > 2 and not fetching) then
		if cache then
			task.spawn(M.fetch)
		else
			M.fetch()
		end
	end
	return cache
end

local function shapeNames(o)
	local ids = o.shapes or { o.shape }
	if #ids == 0 then
		ids = { o.shape }
	end
	local names = {}
	for _, id in ipairs(ids) do
		local e = ShapeCatalog.get(id or "")
		table.insert(names, e and e.name or tostring(id))
	end
	return table.concat(names, "·"), ids
end

-- 예상 보상 (서버가 reward를 주면 그것): 기본가 × 품질 배율 × 0.7 × 수량, 다 채우면 +20%
function M.reward(o)
	if o.reward then
		return o.reward
	end
	local _, ids = shapeNames(o)
	local e = ShapeCatalog.get(ids[1] or "")
	local per = (e and e.price or 20) * (Q_MULT[o.minQ or "Normal"] or 1) * WHOLESALE * (o.pack and (G.PackedPriceMult or 1.1) or 1)
	return math.floor(per * (o.qty or 0) * (1 + BONUS) + 0.5)
end

local function comma(n)
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end
M.comma = comma

local function boxes(o, box)
	local total = math.ceil((o.qty or 0) / box)
	local full = math.floor((o.filled or 0) / box)
	return full, total
end

local function clock(sec)
	sec = math.max(0, math.floor(sec))
	if sec >= 3600 then
		return string.format("%d:%02d:%02d", sec // 3600, (sec % 3600) // 60, sec % 60)
	end
	return string.format("%d:%02d", sec // 60, sec % 60)
end
M.clock = clock

-- 한 줄 요약 (성장 창·칠판): 제목, 부제
function M.summary(o, box)
	box = box or BOX
	if o.empty then
		local left = (o.nextAt or 0) - workspace:GetServerTimeNow()
		return "📜 빈 주문 칸", left > 0 and ("다음 주문까지 " .. clock(left)) or "곧 새 주문이 와요"
	end
	local names = shapeNames(o)
	local full, total = boxes(o, box)
	local title = string.format("%s %s · %s %d개", o.icon or "📦", o.client or "주문", names, o.qty or 0)
	local state = (o.ready or (o.filled or 0) >= (o.qty or 1)) and "✅ 출고할 수 있어요!" or string.format("상자 %d/%d (%d/%d개)", full, total, o.filled or 0, o.qty or 0)
	local sub = string.format("%s 이상%s · %s · 약 %s코인%s", Q_KO[o.minQ] or tostring(o.minQ), o.pack and " · 🎁 포장" or "", state, comma(M.reward(o)), o.active and " · 만드는 중" or "")
	return title, sub
end

---------------------------------------------------------------- 공장 제어대 [납품] 탭
-- page = 탭 Frame, opts = { act = function(what, id) (기본: DeliveryAction), msg = function(text, good) }
function M.mountTab(page, opts)
	opts = opts or {}
	local holder = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 12, Parent = page }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local sampleTag = UI.text({ Text = "예시 주문 (서버 전)", Visible = false, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, -26), Size = UDim2.fromOffset(160, 20), TextSize = 13, TextColor3 = C.white, Outline = C.bad, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 16, Parent = page })
	local timers = {} -- 빈 칸 남은 시간 글씨 { label, nextAt }
	local api = {}
	local busy = false

	local function act(what, id)
		if opts.act then
			return opts.act(what, id)
		end
		if busy then
			return
		end
		local r = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("DeliveryAction")
		if not r then
			if opts.msg then
				opts.msg("납품 서버가 아직 없어요", false)
			end
			return
		end
		busy = true
		local serverWhat = ({ make = "pick", fill = "fromStorage", ship = "ship", stop = "pick" })[what] or what
		local ok, res = pcall(function()
			return r:InvokeServer(serverWhat, what == "stop" and 0 or id)
		end)
		busy = false
		M.fetch()
		local good = ok and type(res) == "table" and res.ok
		if good and what == "ship" then
			UI.coinSound()
		end
		if opts.msg then
			opts.msg((ok and type(res) == "table" and (res.msg or res.reason)) or (good and "좋아요!" or "할 수 없어요"), good)
		end
		if opts.refresh then
			task.spawn(opts.refresh)
		elseif api then
			api.render()
		end
	end

	local function card(i, o, box)
		local c = UI.card({ LayoutOrder = i, Size = UDim2.new(1 / 3, -6, 1, 0), BackgroundColor3 = o.empty and C.tan or C.cream, ZIndex = 13, Parent = holder })
		if o.active then
			local st = c:FindFirstChildOfClass("UIStroke")
			st.Color = C.green
			st.Thickness = 4
		end
		if o.empty then
			UI.text({ Text = "📜", TextSize = 40, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 0, 50), ZIndex = 14, Parent = c })
			UI.text({ Text = "새 주문 준비 중", TextSize = 18, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 80), Size = UDim2.new(1, 0, 0, 24), ZIndex = 14, Parent = c })
			local t = UI.text({ Text = "", TextSize = 20, FontFace = UI.F.round, TextColor3 = C.soft, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, Position = UDim2.fromOffset(0, 108), Size = UDim2.new(1, 0, 0, 52), ZIndex = 14, Parent = c })
			table.insert(timers, { label = t, nextAt = o.nextAt or 0 })
			return
		end
		local names = shapeNames(o)
		local e = ShapeCatalog.get((o.shapes and o.shapes[1]) or o.shape or "")
		local gr = e and ShapeCatalog.grade(e.grade)
		-- 머리: 주문처
		local head = new("Frame", { Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = C.woodLight, ZIndex = 14, Parent = c }, { UI.corner(12) })
		UI.text({ Text = string.format("%s %s", o.icon or "📦", o.client or "주문"), TextSize = 16, TextColor3 = C.cream, Outline = C.woodDark, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, Size = UDim2.new(1, -8, 1, 0), Position = UDim2.fromOffset(4, 0), ZIndex = 15, Parent = head })
		-- 도안 · 수량
		UI.text({ Text = string.format("%s × %d", names, o.qty or 0), TextSize = 18, TextColor3 = gr and gr.color or C.ink, Outline = C.woodDark, TextXAlignment = Enum.TextXAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd, Position = UDim2.fromOffset(4, 34), Size = UDim2.new(1, -8, 0, 22), ZIndex = 14, Parent = c })
		-- 최소 품질 · 포장
		UI.text({ Text = string.format("%s 이상%s", Q_KO[o.minQ] or tostring(o.minQ), o.pack and "  🎁 포장 필요" or ""), TextSize = 14, FontFace = UI.F.bold, TextColor3 = C.soft, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(4, 56), Size = UDim2.new(1, -8, 0, 18), ZIndex = 14, Parent = c })
		-- 상자 진행
		local full, total = boxes(o, box)
		local back, fill, label = UI.bar({ Position = UDim2.fromOffset(10, 80), Size = UDim2.new(1, -20, 0, 18), Color = C.yellow, TextSize = 12, ZIndex = 14, Parent = c })
		local _ = back
		fill.Size = UDim2.fromScale(math.clamp((o.filled or 0) / math.max(1, o.qty or 1), 0, 1), 1)
		label.Text = string.format("📦 상자 %d/%d · %d/%d개", full, total, o.filled or 0, o.qty or 0)
		-- 예상 보상
		local coinIcon = UI.coin(c, 16, 15)
		coinIcon.AnchorPoint = Vector2.new(1, 0.5)
		coinIcon.Position = UDim2.new(0.5, -40, 0, 112)
		UI.text({ Text = string.format("약 %s (+%d%%)", comma(M.reward(o)), math.floor(BONUS * 100 + 0.5)), TextSize = 15, FontFace = UI.F.round, TextColor3 = C.ink, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.5, -36, 0, 112), Size = UDim2.new(0.5, 30, 0, 20), ZIndex = 14, Parent = c })
		-- 버튼
		local done = o.ready or (o.filled or 0) >= (o.qty or 1)
		if done then
			local ship = UI.button({ Text = "🚚 출고!", Color = C.red, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.new(1, -16, 0, 56), TextSize = 22, ZIndex = 14, Parent = c })
			ship.Activated:Connect(function()
				act("ship", o.id)
			end)
		else
			local make = UI.button({ Text = o.active and "✓ 만드는 중 (멈추기)" or "이 주문 만들기", Color = o.active and C.green or C.yellow, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -52), Size = UDim2.new(1, -16, 0, 40), TextSize = 16, ZIndex = 14, Parent = c })
			make.Activated:Connect(function()
				act(o.active and "stop" or "make", o.id)
			end)
			local fillBtn = UI.button({ Text = "보관함에서 넣기", Color = C.cyan, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.new(1, -16, 0, 40), TextSize = 16, ZIndex = 14, Parent = c })
			fillBtn.Activated:Connect(function()
				act("fill", o.id)
			end)
		end
	end

	function api.render(state)
		for _, ch in ipairs(holder:GetChildren()) do
			if ch:IsA("GuiObject") then
				ch:Destroy()
			end
		end
		table.clear(timers)
		local d = M.data(state)
		sampleTag.Visible = d ~= nil and d.sample == true
		if d and d.locked then
			UI.text({ Text = "🔒 " .. tostring(d.reason), TextSize = 20, TextColor3 = C.cream, Outline = C.woodDark, TextWrapped = true, Size = UDim2.new(1, 0, 0, 60), ZIndex = 13, Parent = holder })
			return
		end
		if not d then
			UI.text({ Text = "납품 주문을 불러오는 중이에요", TextSize = 18, TextColor3 = C.cream, Outline = C.woodDark, Size = UDim2.new(1, 0, 0, 30), ZIndex = 13, Parent = holder })
			return
		end
		for i = 1, 3 do
			card(i, d.orders and d.orders[i] or { empty = true, nextAt = 0 }, d.box or BOX)
		end
		api.tick()
	end
	function api.tick()
		local now = workspace:GetServerTimeNow()
		for _, t in ipairs(timers) do
			local left = t.nextAt - now
			t.label.Text = left > 0 and ("다음 주문까지\n" .. clock(left)) or "곧 와요!"
		end
	end
	-- 남은 시간은 1초마다 (탭이 보일 때만)
	-- 탭이 보이는 동안 1초마다 남은 시간, 2초마다 서버에서 다시 받아 바뀌었으면 다시 그림
	local function sig(d)
		local t = {}
		for _, o in ipairs(d and d.orders or {}) do
			table.insert(t, string.format("%s:%s:%s:%s:%s", tostring(o.id), tostring(o.filled), tostring(o.active), tostring(o.ready), tostring(o.empty)))
		end
		return table.concat(t, ",") .. tostring(d and d.locked)
	end
	task.spawn(function()
		local last, n = nil, 0
		while page.Parent do
			task.wait(1)
			n += 1
			if page.Visible and page:FindFirstAncestorWhichIsA("LayerCollector") and page:FindFirstAncestorWhichIsA("LayerCollector").Enabled then
				if n % 2 == 0 then
					local d = M.fetch()
					local s = sig(d)
					if s ~= last then
						last = s
						api.render()
					end
				end
				api.tick()
			end
		end
	end)
	return api
end

return M
