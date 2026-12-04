-- 리어카 출장 화면 (묶음 1244, GDD 26장 D80 · 26-2 / 26-3 "화면 (UI)")
-- 범위: 리어카 1단계 + 학교 앞 난이도 1~3 + 결과 화면.
--   ① 리어카 창: 안 샀으면 사기, 샀으면 싣기 (보관함 달고나 ↔ 적재 20칸, 누르면 1개씩 옮김) → [출장 가기]
--   ② 장소 지도: 장소 카드(학교 앞 + 잠긴 곳) · 난이도 1~3 카드(별, 목표, 손님 인내) → [출발!]
--   ③ 출장 중 HUD: 남은 시간(3분), 판 개수·남은 달고나, 별 목표 막대
--   ④ 결과 화면: 별 1~3, 판 개수, 번 돈, 처음 클리어 보상 → [가게로 돌아가기]
-- 여는 법: 리어카 ProximityPrompt 이름 "CartPrompt"를 누르거나 이 스크립트의 BindableEvent Open:Fire() (Studio 시험).
-- 서버 연결은 CartTripApi 모듈 하나에 모음 (Remote가 없으면 가짜 상태로 화면만 돎).
-- 섬 마을 UiStyle, 불투명, 테두리 없음. 폰 가로(약 750×310)에서 창은 fit(…, true)로 화면 비율.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local UI = require(Shared:WaitForChild("UiStyle"))
local ShapeCatalog = require(Shared:WaitForChild("ShapeCatalog"))
local Api = require(script.Parent:WaitForChild("CartTripApi"))
local C = UI.C
local new = UI.new

local gui = UI.screen("CartTripUi", 8, playerGui)
local root = UI.root(gui)
local fit = UI.fitter(root)

local state = Api.snapshot() or {}
local W = {} -- 화면 조각들 (로컬 변수 200개 제한 때문에 표에 모음)

---------------------------------------------------------------- 공용
local function say(label, text, bad)
	label.Text = text or ""
	label.TextColor3 = bad and C.bad or C.soft
end

local function nameOf(row)
	return ShapeCatalog.itemName({ s = row.s, bread = row.bread, plain = row.plain })
end

-- 도안 그림 (재고 창과 같은 방식: Cutters 메시를 위에서 봄). 달고나빵·민짜·그림 없는 것은 글자
local function preview(parent, row, z)
	local vpf = new("ViewportFrame", {
		BackgroundColor3 = Color3.fromRGB(226, 172, 96),
		Ambient = Color3.fromRGB(190, 190, 195),
		LightColor = Color3.new(1, 1, 1),
		LightDirection = Vector3.new(-0.4, -1, -0.6),
		Size = UDim2.fromScale(1, 1),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		ZIndex = z,
		Parent = parent,
	}, { UI.corner("round") })
	local entry = row and not row.bread and not row.plain and ShapeCatalog.get(row.s or "") or nil
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Cutters")
	local tpl = entry and folder and folder:FindFirstChild("Cutter_" .. entry.id)
	if tpl and entry.data and entry.data.center then
		local mesh = tpl:Clone()
		for _, c in ipairs(mesh:GetChildren()) do
			c:Destroy()
		end
		mesh.Material = Enum.Material.SmoothPlastic
		mesh.Color = Color3.fromRGB(70, 60, 52)
		local c = entry.data.center
		mesh.CFrame = CFrame.new(c.X, 0, -c.Y) * CFrame.Angles(0, math.pi, 0)
		mesh.Parent = vpf
		local cam = new("Camera", { FieldOfView = 22, Parent = vpf })
		cam.CFrame = CFrame.lookAt(Vector3.new(0, 4.6, 0), Vector3.zero, Vector3.new(0, 0, -1))
		vpf.CurrentCamera = cam
	else
		UI.text({ Text = row and row.bread and "🍞" or "🍪", TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = z + 1, Parent = vpf })
	end
	return vpf
end

local function clearList(frame)
	for _, c in ipairs(frame:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function scroller(props)
	return new("ScrollingFrame", {
		Name = props.Name,
		Position = props.Position,
		Size = props.Size,
		BackgroundColor3 = C.cream,
		BackgroundTransparency = 0,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = C.softLine,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ZIndex = 12,
		Parent = props.Parent,
	}, { UI.corner(18), new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) }) })
end

local function loadedCount(s)
	local n = 0
	for _, r in ipairs(s.load or {}) do
		n += tonumber(r.n) or 0
	end
	return n
end

local function starText(n, max)
	return string.rep("★", n) .. string.rep("☆", (max or 3) - n)
end

---------------------------------------------------------------- ① 리어카 창 (사기 / 싣기)
do
	local win, body = UI.window({ Name = "CartWindow", Title = "🛒 리어카", Position = UDim2.new(0.5, 0, 0.5, 8), Size = UDim2.fromOffset(660, 340), ZIndex = 10, Parent = root })
	fit(win, 620, 320, true)
	W.cartWin = win
	-- 싣기 화면
	local loadView = new("Frame", { Name = "Load", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 11, Parent = body })
	W.loadView = loadView
	W.stockHead = UI.text({ Text = "보관함", Position = UDim2.fromOffset(6, 4), Size = UDim2.new(0.5, -12, 0, 24), TextSize = 18, ZIndex = 12, Parent = loadView })
	W.cartHead = UI.text({ Text = "리어카 0 / 20", Position = UDim2.new(0.5, 6, 0, 4), Size = UDim2.new(0.5, -12, 0, 24), TextSize = 18, ZIndex = 12, Parent = loadView })
	W.stockList = scroller({ Name = "Stock", Position = UDim2.fromOffset(0, 32), Size = UDim2.new(0.5, -6, 1, -84), Parent = loadView })
	local sg = new("UIGridLayout", { CellSize = UDim2.fromOffset(86, 110), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = W.stockList })
	UI.fillGrid(sg, 80, 1, 26)
	W.cartList = scroller({ Name = "Cart", Position = UDim2.new(0.5, 6, 0, 32), Size = UDim2.new(0.5, -6, 1, -84), Parent = loadView })
	W.cartList.BackgroundColor3 = Color3.fromRGB(236, 214, 178) -- 나무 짐칸 느낌
	local cg = new("UIGridLayout", { CellSize = UDim2.fromOffset(48, 48), CellPadding = UDim2.fromOffset(5, 5), SortOrder = Enum.SortOrder.LayoutOrder, FillDirectionMaxCells = 5, Parent = W.cartList })
	UI.fillGrid(cg, 40, 1, 0)
	W.loadMsg = UI.text({ Text = "", TextSize = 14, TextColor3 = C.soft, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 6, 1, -46), Size = UDim2.new(1, -12, 0, 0), ZIndex = 12, Parent = loadView })
	local row = new("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 44), BackgroundTransparency = 1, ZIndex = 12, Parent = loadView }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	W.hint = UI.text({ Text = "누르면 1개씩 싣고 내려요", TextSize = 14, TextColor3 = C.soft, LayoutOrder = 0, Size = UDim2.new(1, -470, 1, 0), ZIndex = 12, Parent = row })
	W.allIn = UI.button({ Text = "모두 싣기", Color = C.teal, TextSize = 17, LayoutOrder = 1, Size = UDim2.fromOffset(120, 42), ZIndex = 12, Parent = row })
	W.allOut = UI.button({ Text = "모두 내리기", Color = C.grey, TextSize = 17, LayoutOrder = 2, Size = UDim2.fromOffset(120, 42), ZIndex = 12, Parent = row })
	W.go = UI.button({ Text = "출장 가기 ▶", Color = C.yellow, TextSize = 19, LayoutOrder = 3, Size = UDim2.fromOffset(170, 42), ZIndex = 12, Parent = row })
	-- 사기 화면 (리어카가 없을 때)
	local buyView = new("Frame", { Name = "Buy", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 11, Parent = body })
	W.buyView = buyView
	local card = UI.card({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.8, 0, 1, -16), Radius = 24, ZIndex = 12, Parent = buyView })
	UI.text({ Text = "🛒", TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromScale(0, 0.04), Size = UDim2.fromScale(1, 0.3), ZIndex = 13, Parent = card })
	UI.text({ Text = "리어카", TextSize = 26, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromScale(0, 0.36), Size = UDim2.new(1, 0, 0, 30), ZIndex = 13, Parent = card })
	UI.text({ Text = "달고나를 싣고 학교 앞으로 출장 가요!\n출장 동안 가게는 기계·알바생이 돌려요.  적재 20개", TextSize = 15, TextWrapped = true, TextColor3 = C.soft, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.new(0.05, 0, 0.36, 32), Size = UDim2.new(0.9, 0, 0, 44), ZIndex = 13, Parent = card })
	W.buyBtn = UI.button({ Text = "50,000원에 사기", Color = C.yellow, TextSize = 20, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -30), Size = UDim2.fromOffset(230, 46), ZIndex = 13, Parent = card })
	W.buyMsg = UI.text({ Text = "", TextSize = 14, TextColor3 = C.soft, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -6), Size = UDim2.new(1, 0, 0, 20), ZIndex = 13, Parent = card })
end

local function stockCard(row, order)
	local b = new("TextButton", { Name = "S_" .. tostring(row.s), Text = "", AutoButtonColor = false, LayoutOrder = order, BackgroundColor3 = C.cream2, ZIndex = 13, Parent = W.stockList }, { UI.corner(14) })
	local pic = new("Frame", { Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 1, -34), BackgroundTransparency = 1, ZIndex = 13, Parent = b })
	preview(pic, row, 14)
	UI.text({ Text = nameOf(row), TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 4, 1, -4), Size = UDim2.new(1, -8, 0, 22), ZIndex = 14, Parent = b })
	local badge = new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -3, 0, 3), Size = UDim2.fromOffset(0, 22), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = C.teal, ZIndex = 16, Parent = b }, {
		UI.corner("round"),
		new("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7) }),
	})
	UI.text({ Text = "×" .. tostring(row.n), FontFace = UI.F.round, TextSize = 15, TextColor3 = C.white, Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 17, Parent = badge })
	b.Activated:Connect(function()
		local ok, msg = Api.act("load", { s = row.s, plain = row.plain, bread = row.bread }, 1)
		say(W.loadMsg, msg or "", not ok)
	end)
end

local function cartSlot(row, order)
	local b = new("TextButton", { Name = "Slot" .. order, Text = "", AutoButtonColor = false, LayoutOrder = order, BackgroundColor3 = C.cream, ZIndex = 13, Parent = W.cartList }, { UI.corner("round") })
	if row then
		preview(b, row, 14)
		b.Activated:Connect(function()
			local ok, msg = Api.act("unload", { s = row.s, plain = row.plain, bread = row.bread }, 1)
			say(W.loadMsg, msg or "", not ok)
		end)
	else
		b.BackgroundColor3 = Color3.fromRGB(246, 232, 206) -- 빈 칸
		b.AutoButtonColor = false
	end
end

local function renderCart()
	local s = state
	W.buyView.Visible = not s.owned
	W.loadView.Visible = s.owned == true
	if not s.owned then
		local lv, need = s.level or 1, s.unlockLevel or Api.CART.unlockLevel
		local price = s.price or Api.CART.price
		if lv < need then
			UI.setButton(W.buyBtn, { Text = "Lv" .. need .. "부터 살 수 있어요", Enabled = false })
		else
			UI.setButton(W.buyBtn, { Text = UI.won(price) .. "에 사기", Enabled = (s.money or 0) >= price })
			say(W.buyMsg, (s.money or 0) >= price and "" or "돈이 모자라요")
		end
		return
	end
	local cap = s.cap or Api.CART.cap
	local n = loadedCount(s)
	W.cartHead.Text = string.format("리어카 %d / %d", n, cap)
	local stockN = 0
	clearList(W.stockList)
	for i, r in ipairs(s.stock or {}) do
		if (tonumber(r.n) or 0) > 0 then
			stockN += r.n
			stockCard(r, i)
		end
	end
	W.stockHead.Text = stockN > 0 and string.format("보관함 %d개", stockN) or "보관함이 비었어요"
	clearList(W.cartList)
	local k = 0
	for _, r in ipairs(s.load or {}) do
		for _ = 1, (tonumber(r.n) or 0) do
			k += 1
			cartSlot(r, k)
		end
	end
	for i = k + 1, cap do
		cartSlot(nil, i)
	end
	UI.setButton(W.allIn, { Enabled = n < cap and stockN > 0 })
	UI.setButton(W.allOut, { Enabled = n > 0 })
	UI.setButton(W.go, { Enabled = n > 0 })
end

W.buyBtn.Activated:Connect(function()
	if not W.buyBtn:GetAttribute("Enabled") then
		return
	end
	local ok, msg = Api.act("buy")
	if ok then
		UI.coinSound()
	end
	say(W.buyMsg, msg or (ok and "리어카를 샀어요!" or ""), not ok)
end)
W.allIn.Activated:Connect(function()
	if W.allIn:GetAttribute("Enabled") then
		local ok, msg = Api.act("loadAll")
		say(W.loadMsg, msg or "", not ok)
	end
end)
W.allOut.Activated:Connect(function()
	if W.allOut:GetAttribute("Enabled") then
		local ok, msg = Api.act("unloadAll")
		say(W.loadMsg, msg or "", not ok)
	end
end)

---------------------------------------------------------------- ② 장소 지도
do
	local win, body = UI.window({ Name = "MapWindow", Title = "🗺 출장 장소", Position = UDim2.new(0.5, 0, 0.5, 8), Size = UDim2.fromOffset(680, 340), ZIndex = 10, Parent = root })
	fit(win, 640, 320, true)
	W.mapWin = win
	W.placeList = scroller({ Name = "Places", Position = UDim2.fromOffset(0, 0), Size = UDim2.new(0.34, -6, 1, 0), Parent = body })
	new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = W.placeList })
	local right = new("Frame", { Name = "Detail", Position = UDim2.new(0.34, 6, 0, 0), Size = UDim2.new(0.66, -6, 1, 0), BackgroundColor3 = C.cream, ZIndex = 12, Parent = body }, { UI.corner(18) })
	W.placeTitle = UI.text({ Text = "", TextSize = 22, Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 28), ZIndex = 13, Parent = right })
	W.placeDesc = UI.text({ Text = "", TextSize = 14, TextColor3 = C.soft, TextWrapped = true, Position = UDim2.fromOffset(14, 36), Size = UDim2.new(1, -28, 0, 20), ZIndex = 13, Parent = right })
	W.diffRow = new("Frame", { Position = UDim2.fromOffset(10, 62), Size = UDim2.new(1, -20, 1, -122), BackgroundTransparency = 1, ZIndex = 13, Parent = right }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	W.mapMsg = UI.text({ Text = "", TextSize = 14, TextColor3 = C.soft, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 14, 1, -10), Size = UDim2.new(1, -220, 0, 40), TextWrapped = true, ZIndex = 13, Parent = right })
	W.depart = UI.button({ Text = "출발! ▶", Color = C.yellow, TextSize = 20, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -10, 1, -8), Size = UDim2.fromOffset(170, 46), ZIndex = 13, Parent = right })
end
W.sel = { place = "school", diff = 1 }

local function diffUnlocked(stars, d)
	return d == 1 or ((stars and stars[d - 1]) or 0) >= 1 -- 앞 난이도에서 별 1개 이상이면 열림 (GDD 26-2)
end

local renderMap
local function placeCard(p, order)
	local lv = state.level or 1
	local locked = p.soon or lv < (p.level or 0)
	local selected = W.sel.place == p.id
	local b = new("TextButton", { Name = p.id, Text = "", AutoButtonColor = false, LayoutOrder = order, Size = UDim2.new(1, 0, 0, 58), BackgroundColor3 = selected and C.tealLight or C.cream2, ZIndex = 13, Parent = W.placeList }, { UI.corner(16) })
	UI.text({ Text = p.icon, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(6, 8), Size = UDim2.fromOffset(42, 42), ZIndex = 14, Parent = b })
	UI.text({ Text = p.name, TextSize = 18, Position = UDim2.fromOffset(54, 6), Size = UDim2.new(1, -60, 0, 24), ZIndex = 14, Parent = b })
	local sub
	if p.soon then
		sub = "🔒 다음에 열려요"
	elseif lv < (p.level or 0) then
		sub = "🔒 Lv" .. p.level .. "부터"
	else
		local st = (state.stars or {})[p.id] or {}
		local total = 0
		for _, v in pairs(st) do
			total += v
		end
		sub = string.format("★ %d / %d", total, 3 * #(p.diffs or {}))
	end
	UI.text({ Text = sub, TextSize = 14, TextColor3 = locked and C.soft or Color3.fromRGB(214, 150, 20), Position = UDim2.fromOffset(54, 30), Size = UDim2.new(1, -60, 0, 20), ZIndex = 14, Parent = b })
	if locked then
		b.BackgroundColor3 = Color3.fromRGB(232, 226, 214)
	end
	b.Activated:Connect(function()
		if locked then
			say(W.mapMsg, p.soon and (p.name .. "은(는) 다음에 열려요") or ("Lv" .. p.level .. "부터 갈 수 있어요"), true)
			return
		end
		W.sel.place = p.id
		W.sel.diff = 1
		say(W.mapMsg, "")
		renderMap()
	end)
end

local function diffCard(p, d, info, stars)
	local open = diffUnlocked(stars, d)
	local selected = open and W.sel.diff == d
	local got = (stars and stars[d]) or 0
	local b = new("TextButton", { Name = "Diff" .. d, Text = "", AutoButtonColor = false, LayoutOrder = d, Size = UDim2.new(1 / #p.diffs, -6, 1, 0), BackgroundColor3 = selected and C.tealLight or (open and C.cream2 or Color3.fromRGB(232, 226, 214)), ZIndex = 14, Parent = W.diffRow }, { UI.corner(16) })
	UI.text({ Text = "난이도 " .. d, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 22), ZIndex = 15, Parent = b })
	if not open then
		UI.text({ Text = "🔒", TextSize = 30, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 0, 34), ZIndex = 15, Parent = b })
		UI.text({ Text = "앞 난이도\n별 1개", TextSize = 13, TextColor3 = C.soft, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 70), Size = UDim2.new(1, 0, 0, 34), ZIndex = 15, Parent = b })
	else
		UI.text({ Text = starText(got), FontFace = UI.F.round, TextSize = 24, TextColor3 = Color3.fromRGB(240, 170, 20), TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 32), Size = UDim2.new(1, 0, 0, 28), ZIndex = 15, Parent = b })
		local g = info.goals or {}
		UI.text({ Text = string.format("목표 %s개", table.concat(g, "·")), TextSize = 13, TextColor3 = C.ink, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(2, 64), Size = UDim2.new(1, -4, 0, 18), TextScaled = true, ZIndex = 15, Parent = b })
		UI.text({ Text = string.format("손님 인내 %d초", info.patience or 0), TextSize = 13, TextColor3 = C.soft, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(2, 84), Size = UDim2.new(1, -4, 0, 18), TextScaled = true, ZIndex = 15, Parent = b })
	end
	b.Activated:Connect(function()
		if not open then
			say(W.mapMsg, "난이도 " .. (d - 1) .. "에서 별을 1개 이상 받아야 열려요", true)
			return
		end
		W.sel.diff = d
		say(W.mapMsg, "")
		renderMap()
	end)
end

renderMap = function()
	clearList(W.placeList)
	for i, p in ipairs(Api.PLACES) do
		placeCard(p, i)
	end
	local p = Api.place(W.sel.place) or Api.PLACES[1]
	W.placeTitle.Text = p.icon .. " " .. p.name
	W.placeDesc.Text = p.desc or ""
	clearList(W.diffRow)
	local stars = (state.stars or {})[p.id] or {}
	for d, info in ipairs(p.diffs or {}) do
		diffCard(p, d, info, stars)
	end
	local n = loadedCount(state)
	if W.mapMsg.TextColor3 ~= C.bad then -- 방금 띄운 안내(빨강)는 남김
		say(W.mapMsg, string.format("리어카에 달고나 %d개 · 한 판 %d분", n, math.floor(Api.TRIP_SECONDS / 60 + 0.5)))
	end
	UI.setButton(W.depart, { Enabled = n > 0 and diffUnlocked(stars, W.sel.diff) })
end

---------------------------------------------------------------- ③ 출장 중 HUD (가운데 위, 레벨 줄 아래)
do
	local hud = new("Frame", { Name = "TripHud", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 58), Size = UDim2.fromOffset(360, 74), BackgroundColor3 = C.cream, Visible = false, ZIndex = 5, Parent = root }, { UI.corner(24) })
	fit(hud)
	W.hud = hud
	local clock = new("Frame", { Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(92, 58), BackgroundColor3 = C.teal, ZIndex = 6, Parent = hud }, { UI.corner(18) })
	UI.text({ Text = "남은 시간", TextSize = 12, TextColor3 = C.white, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 4), Size = UDim2.new(1, 0, 0, 14), ZIndex = 7, Parent = clock })
	W.time = UI.text({ Text = "3:00", FontFace = UI.F.round, TextSize = 28, TextColor3 = C.white, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 36), ZIndex = 7, Parent = clock })
	W.sold = UI.text({ Text = "판 개수 0개", TextSize = 17, Position = UDim2.fromOffset(110, 6), Size = UDim2.new(1, -120, 0, 22), ZIndex = 6, Parent = hud })
	W.left = UI.text({ Text = "남은 달고나 0", TextSize = 13, TextColor3 = C.soft, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromOffset(110, 8), Size = UDim2.new(1, -122, 0, 18), ZIndex = 6, Parent = hud })
	local back, fill = UI.bar({ Name = "Goal", Position = UDim2.fromOffset(112, 38), Size = UDim2.new(1, -132, 0, 16), Color = C.yellow, ZIndex = 6, Parent = hud })
	W.goalBack, W.goalFill = back, fill
	W.goalStars = {}
	for i = 1, 3 do
		local st = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(i / 3, 0.5), Size = UDim2.fromOffset(26, 26), BackgroundTransparency = 1, ZIndex = 9, Parent = back })
		local star = UI.text({ Text = "★", FontFace = UI.F.round, TextSize = 26, TextColor3 = C.softLine, Outline = C.white, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 9, Parent = st })
		local num = UI.text({ Text = "", TextSize = 11, TextColor3 = C.soft, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, -2), Size = UDim2.fromOffset(40, 14), ZIndex = 9, Parent = st })
		W.goalStars[i] = { holder = st, star = star, num = num }
	end
end

local function renderHud()
	local t = state.trip
	W.hud.Visible = t ~= nil
	if not t then
		return
	end
	local goals = t.goals or { 10, 15, 20 }
	local top = goals[#goals]
	W.sold.Text = string.format("판 개수 %d개", t.sold or 0)
	W.left.Text = string.format("남은 달고나 %d", t.left or loadedCount(state))
	W.goalFill.Size = UDim2.fromScale(math.clamp((t.sold or 0) / top, 0, 1), 1)
	for i, g in ipairs(W.goalStars) do
		local goal = goals[i]
		g.holder.Visible = goal ~= nil
		if goal then
			g.holder.Position = UDim2.fromScale(goal / top, 0.5)
			g.num.Text = tostring(goal)
			local on = (t.sold or 0) >= goal
			if on and g.star.TextColor3 ~= C.gold then
				g.star.TextColor3 = C.gold
				local sc = g.holder:FindFirstChildOfClass("UIScale") or new("UIScale", { Parent = g.holder })
				sc.Scale = 1.6
				TweenService:Create(sc, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
			elseif not on then
				g.star.TextColor3 = C.softLine
			end
		end
	end
end

RunService.Heartbeat:Connect(function()
	local t = state.trip
	if not (t and W.hud.Visible) then
		return
	end
	local left = math.max(0, math.ceil((t.endsAt or 0) - workspace:GetServerTimeNow()))
	W.time.Text = string.format("%d:%02d", left // 60, left % 60)
	W.time.TextColor3 = left <= 30 and Color3.fromRGB(255, 236, 120) or C.white -- 마지막 30초는 노랗게
end)

---------------------------------------------------------------- ④ 결과 화면
do
	local win, body = UI.window({ Name = "ResultWindow", Title = "출장 끝!", Position = UDim2.new(0.5, 0, 0.5, 8), Size = UDim2.fromOffset(460, 320), ZIndex = 20, Parent = root })
	fit(win, 460, 320)
	W.resWin = win
	win.Close.Visible = false -- [가게로 돌아가기]로만 닫음
	W.resPlace = UI.text({ Text = "", TextSize = 17, TextColor3 = C.soft, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 22), ZIndex = 22, Parent = body })
	local stars = new("Frame", { Position = UDim2.fromOffset(0, 32), Size = UDim2.new(1, 0, 0, 70), BackgroundTransparency = 1, ZIndex = 22, Parent = body }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 10), HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	W.resStars = {}
	for i = 1, 3 do
		local h = new("Frame", { LayoutOrder = i, Size = UDim2.fromOffset(64, 64), BackgroundTransparency = 1, ZIndex = 22, Parent = stars })
		local s = UI.text({ Text = "★", FontFace = UI.F.round, TextSize = 64, TextColor3 = C.softLine, Outline = C.white, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 23, Parent = h })
		W.resStars[i] = { holder = h, star = s, scale = new("UIScale", { Parent = h }) }
	end
	local lines = UI.card({ Position = UDim2.fromOffset(30, 108), Size = UDim2.new(1, -60, 0, 100), Radius = 18, ZIndex = 22, Parent = body })
	new("UIListLayout", { Padding = UDim.new(0, 2), HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Parent = lines })
	W.resSold = UI.text({ Text = "", LayoutOrder = 1, TextSize = 19, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 26), ZIndex = 23, Parent = lines })
	W.resMoney = UI.text({ Text = "", LayoutOrder = 2, TextSize = 22, TextColor3 = C.good, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 28), ZIndex = 23, Parent = lines })
	W.resFirst = UI.text({ Text = "", LayoutOrder = 3, TextSize = 16, TextColor3 = Color3.fromRGB(214, 140, 20), TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 24), ZIndex = 23, Parent = lines })
	W.home = UI.button({ Text = "가게로 돌아가기", Color = C.green, TextSize = 20, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -6), Size = UDim2.fromOffset(240, 48), ZIndex = 22, Parent = body })
end

local function showResult(r)
	local p = Api.place(r.place) or { icon = "", name = tostring(r.place) }
	W.resPlace.Text = string.format("%s %s · 난이도 %d%s", p.icon, p.name, r.diff or 1, r.best and "  ·  새 기록!" or "")
	W.resSold.Text = string.format("판 개수 %d개", r.sold or 0)
	W.resMoney.Text = "번 돈 " .. UI.won(r.earned or 0)
	local f = r.first
	W.resFirst.Visible = f ~= nil
	if f then
		local parts = {}
		if (f.money or 0) > 0 then
			table.insert(parts, "+" .. UI.won(f.money))
		end
		if (f.exp or 0) > 0 then
			table.insert(parts, "+" .. f.exp .. " EXP")
		end
		W.resFirst.Text = "🎁 처음 별 3개 보상 " .. table.concat(parts, " · ")
	end
	W.cartWin.Visible = false
	W.mapWin.Visible = false
	W.resWin.Visible = true
	local n = math.clamp(r.stars or 0, 0, 3)
	for i, s in ipairs(W.resStars) do
		s.star.TextColor3 = C.softLine
		s.scale.Scale = 1
		if i <= n then
			task.delay(0.25 + 0.35 * i, function()
				s.star.TextColor3 = C.gold
				s.scale.Scale = 1.8
				TweenService:Create(s.scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
			end)
		end
	end
	if (r.earned or 0) > 0 then
		task.delay(0.4 + 0.35 * n, UI.coinSound)
	end
end

W.home.Activated:Connect(function()
	W.resWin.Visible = false
	Api.act("leave")
end)

---------------------------------------------------------------- 흐름
local function openCart()
	if state.trip then
		return -- 출장 중엔 안 열림
	end
	W.mapWin.Visible = false
	W.resWin.Visible = false
	say(W.loadMsg, "")
	say(W.buyMsg, "")
	renderCart()
	W.cartWin.Visible = true
end

W.cartWin.Close.Activated:Connect(function()
	W.cartWin.Visible = false
end)
W.go.Activated:Connect(function()
	if not W.go:GetAttribute("Enabled") then
		return
	end
	W.cartWin.Visible = false
	say(W.mapMsg, "")
	renderMap()
	W.mapWin.Visible = true
end)
W.mapWin.Close.Activated:Connect(function() -- 지도 ✕ = 리어카 창으로 돌아감
	W.mapWin.Visible = false
	openCart()
end)
W.depart.Activated:Connect(function()
	if not W.depart:GetAttribute("Enabled") then
		return
	end
	local ok, msg = Api.act("start", W.sel.place, W.sel.diff)
	if ok then
		W.mapWin.Visible = false
	else
		say(W.mapMsg, msg or "지금은 갈 수 없어요", true)
	end
end)

Api.onState(function(s)
	state = s or {}
	if W.cartWin.Visible then
		renderCart()
	end
	if W.mapWin.Visible then
		renderMap()
	end
	if state.trip and (W.cartWin.Visible or W.mapWin.Visible) then
		W.cartWin.Visible = false
		W.mapWin.Visible = false
	end
	renderHud()
end)
Api.onResult(showResult)

-- 출장 중 표시: 다른 화면(Hud 등)이 보고 숨길 수 있게 플레이어 속성 (내 화면에서만)
Api.onState(function(s)
	player:SetAttribute("CartTripUi", s and s.trip ~= nil or nil)
end)

-- 여는 곳: 리어카 상호작용 버튼 (3D·서버 세션이 이름 CartPrompt로 만듦) + 시험용 BindableEvent
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt.Name == "CartPrompt" then
		openCart()
	end
end)
local openEv = Instance.new("BindableEvent")
openEv.Name = "Open"
openEv.Parent = script
openEv.Event:Connect(openCart)

task.spawn(Api.refresh)
