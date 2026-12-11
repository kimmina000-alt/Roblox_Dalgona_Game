-- 리어카 출장 화면 (묶음 1244, GDD 26장 D80 · 26-2 / 26-3 "화면 (UI)")
-- 범위: 리어카 1단계 + 학교 앞 난이도 1~3 + 결과 화면.
--   ① 리어카 창: 안 샀으면 사기, 샀으면 싣기 (보관함 달고나 ↔ 적재 20칸, 누르면 1개씩 옮김) → [출장 가기]
--   ② 장소 지도: 장소 카드(학교 앞 + 잠긴 곳) · 난이도 1~3 카드(별, 목표, 손님 인내) → [출발!]
--   ③ 출장 중 HUD: 남은 시간(3분), 판 개수·남은 달고나, 별 목표 막대
--   ④ 결과 화면: 별 1~3, 판 개수, 번 돈, 처음 클리어 보상 → [가게로 돌아가기]
-- 여는 법: 가게 옆 리어카의 ProximityPrompt "CartPrompt"(서버가 만듦, 주인 것만 켜짐) 또는 이 스크립트의 BindableEvent Open:Fire() (Studio 시험).
-- 서버 연결은 CartTripApi 모듈 하나 (서버 약속: 노트 cart-trip-1244-api.md). 숫자는 모두 CartState에서 읽음.
-- 손님 머리 위 원하는 것·인내 막대는 CartCustomerTags.client.lua.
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
local DalgonaConfig = require(Shared:WaitForChild("DalgonaConfig"))
local Api = require(script.Parent:WaitForChild("CartTripApi"))
local C = UI.C
local new = UI.new

local gui = UI.screen("CartTripUi", 8, playerGui)
local root = UI.root(gui)
local fit = UI.fitter(root)

local state, ps = {}, {} -- CartState, PlayerState
-- 아직 안 만든 장소 (지도에 잠긴 채 보여 주기만, GDD 26-2). 서버 places에 같은 id가 오면 그걸 씀
local FUTURE = {
	{ id = "playground", name = "놀이터", icon = "🛝", level = 8 },
	{ id = "festival", name = "행사장", icon = "🎪", level = 12 },
	{ id = "department", name = "백화점", icon = "🏬", level = 16 },
}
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
	if s.loadCount then
		return s.loadCount
	end
	local n = 0
	for _, r in ipairs(s.load or {}) do
		n += tonumber(r.n) or 0
	end
	return n
end
local function kindOf(row, n)
	return { s = row.s, plain = row.plain, bread = row.bread, n = n }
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
	W.cartHead = UI.text({ Text = "리어카 0 / 20", Position = UDim2.new(0.5, 6, 0, 4), Size = UDim2.new(0.5, -170, 0, 24), TextSize = 18, TextScaled = true, ZIndex = 12, Parent = loadView })
	new("UITextSizeConstraint", { MaxTextSize = 18, MinTextSize = 10, Parent = W.cartHead })
	-- 1244 PM: "몇 단계 출장용" 고르기 (서버는 이 난이도가 안 사는 것을 안 실음). 칩은 renderCart가 채움
	W.diffPick = new("Frame", { Name = "DiffPick", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -2, 0, 2), Size = UDim2.fromOffset(0, 28), AutomaticSize = Enum.AutomaticSize.X, BackgroundTransparency = 1, ZIndex = 12, Parent = loadView }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }),
	})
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
	W.buyInfo = UI.text({ Text = "", TextSize = 15, TextWrapped = true, TextColor3 = C.soft, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.new(0.05, 0, 0.36, 32), Size = UDim2.new(0.9, 0, 0, 44), ZIndex = 13, Parent = card })
	W.buyBtn = UI.button({ Text = "50,000원에 사기", Color = C.yellow, TextSize = 20, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -30), Size = UDim2.fromOffset(230, 46), ZIndex = 13, Parent = card })
	W.buyMsg = UI.text({ Text = "", TextSize = 14, TextColor3 = C.soft, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, -6), Size = UDim2.new(1, 0, 0, 20), ZIndex = 13, Parent = card })
end

-- 품질 순위 (DalgonaConfig.Grades: Perfect가 가장 높음). 1244 PM: 서버는 출장지 최소 품질(minQ)보다 낮은 것을 안 실음
local GRADE_RANK = {}
for i, gr in ipairs(DalgonaConfig.Grades) do
	GRADE_RANK[gr.name] = #DalgonaConfig.Grades - i + 1
end
-- 싣기 기준 난이도 (1244 서버 688fd4f): 서버는 고른 난이도가 안 사는 것(minQ 미만·accept·등급)을 빼고 실음.
-- W.loadDiff = 고른 난이도 번호 (nil이면 난이도 1 = 서버 3364a27 기본: loadMinQ·loadAccept와 같은 기준)
local function loadTarget()
	local p = Api.place(W.sel and W.sel.place or "school") or (state.places or {})[1]
	if not p then
		return nil, nil
	end
	local first, pick
	for _, d in ipairs(p.diffs or {}) do
		if d.open then
			first = first or d
			if d.n == (W.loadDiff or 1) then
				pick = d
			end
		end
	end
	return p, pick or first
end
-- 이 묶음 중 그 난이도에서 팔리는(=실리는) 개수와 안 되는 이유 (서버 CartService.matches와 같은 규칙)
local function sellableCount(row, df)
	local n = tonumber(row.n) or 0
	if not df then
		return n
	end
	local isShape = not row.plain and not row.bread
	if df.accept and df.accept ~= "any" then
		if not isShape then
			return 0, (row.bread and "빵" or "민짜") .. " 안 팔려요"
		end
		if df.grades then
			local e = ShapeCatalog.get(row.s or "")
			if not (e and table.find(df.grades, e.grade)) then
				return 0, "등급이 안 맞아요"
			end
		end
	end
	if not df.minQ or type(row.g) ~= "table" then
		return n
	end
	local need = GRADE_RANK[df.minQ] or 0
	local ok = 0
	for grade, k in pairs(row.g) do
		if (GRADE_RANK[grade] or 0) >= need then
			ok += tonumber(k) or 0
		end
	end
	return ok, "품질 부족"
end
local function loadArg(extra)
	local p, df = loadTarget()
	extra = extra or {}
	extra.place = p and p.id or nil
	extra.diff = df and df.n or nil
	return extra
end

local function stockCard(row, order)
	local place, df = loadTarget()
	local can, why = sellableCount(row, df)
	local b = new("TextButton", { Name = "S_" .. tostring(row.s), Text = "", AutoButtonColor = false, LayoutOrder = order, BackgroundColor3 = C.cream2, ZIndex = 13, Parent = W.stockList }, { UI.corner(14) })
	local pic = new("Frame", { Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 1, -34), BackgroundTransparency = 1, ZIndex = 13, Parent = b })
	preview(pic, row, 14)
	UI.text({ Text = nameOf(row), TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 4, 1, -4), Size = UDim2.new(1, -8, 0, 22), ZIndex = 14, Parent = b })
	local badge = new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -3, 0, 3), Size = UDim2.fromOffset(0, 22), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = C.teal, ZIndex = 16, Parent = b }, {
		UI.corner("round"),
		new("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7) }),
	})
	UI.text({ Text = "×" .. tostring(row.n), FontFace = UI.F.round, TextSize = 15, TextColor3 = C.white, Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 17, Parent = badge })
	-- 품질이 모자라면 흐리게 + 짧은 표시 (일부만 모자라면 실을 수 있는 수)
	if can < (tonumber(row.n) or 0) then
		local tag = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.new(1, -10, 0, 22), BackgroundColor3 = can > 0 and C.yellow or C.grey, ZIndex = 18, Parent = b }, { UI.corner("round") })
		local t = UI.text({ Text = can > 0 and string.format("%d개만 실어요", can) or string.format("%d단계 %s", df and df.n or 0, why or "안 팔려요"), TextScaled = true, TextColor3 = can > 0 and C.ink or C.white, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(4, 2), Size = UDim2.new(1, -8, 1, -4), ZIndex = 19, Parent = tag })
		new("UITextSizeConstraint", { MaxTextSize = 13, MinTextSize = 8, Parent = t })
		if can <= 0 then
			b.BackgroundColor3 = Color3.fromRGB(226, 220, 208)
			for _, d in ipairs(b:GetDescendants()) do
				if d:IsA("ViewportFrame") then
					d.ImageTransparency = 0.55
					d.BackgroundTransparency = 0.5
				elseif d:IsA("TextLabel") and d.Parent ~= tag then
					d.TextTransparency = 0.45
				end
			end
		end
	end
	b.Activated:Connect(function()
		local ok, msg = Api.act("load", loadArg(kindOf(row, 1)))
		say(W.loadMsg, msg or "", not ok)
	end)
end

local function cartSlot(row, order)
	local b = new("TextButton", { Name = "Slot" .. order, Text = "", AutoButtonColor = false, LayoutOrder = order, BackgroundColor3 = C.cream, ZIndex = 13, Parent = W.cartList }, { UI.corner("round") })
	if row then
		preview(b, row, 14)
		b.Activated:Connect(function()
			local ok, msg = Api.act("unload", kindOf(row, 1))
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
		local b = s.buy or {}
		local lv, need, price = ps.level or 1, b.level or 0, b.price or 0
		W.buyInfo.Text = string.format("달고나를 싣고 학교 앞으로 출장 가요!\n출장 동안 가게는 기계·알바생이 돌려요.  적재 %d개", b.cap or 0)
		if not s.buy then
			UI.setButton(W.buyBtn, { Text = "준비 중이에요", Enabled = false })
		elseif lv < need then
			UI.setButton(W.buyBtn, { Text = "Lv" .. need .. "부터 살 수 있어요", Enabled = false })
		else
			local afford = (ps.coins or 0) >= price
			UI.setButton(W.buyBtn, { Text = UI.won(price) .. "에 사기", Enabled = afford })
			if W.buyMsg.TextColor3 ~= C.bad then
				say(W.buyMsg, afford and "" or "돈이 모자라요")
			end
		end
		return
	end
	local cap = s.cap or 0
	local n = loadedCount(s)
	W.cartHead.Text = string.format("리어카 %d / %d", n, cap)
	clearList(W.diffPick)
	local place, df = loadTarget()
	if place then
		UI.text({ Text = "출장", LayoutOrder = 0, TextSize = 14, TextColor3 = C.soft, Size = UDim2.fromOffset(0, 28), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 13, Parent = W.diffPick })
		for _, d in ipairs(place.diffs or {}) do
			local on = df and df.n == d.n
			local chip = new("TextButton", { Name = "D" .. d.n, Text = "", AutoButtonColor = false, LayoutOrder = d.n, Size = UDim2.fromOffset(34, 28), BackgroundColor3 = on and C.teal or (d.open and C.cream or Color3.fromRGB(232, 226, 214)), ZIndex = 13, Parent = W.diffPick }, { UI.corner("round") })
			UI.text({ Text = d.open and (d.n .. "단") or "🔒", FontFace = UI.F.bold, TextSize = 13, TextColor3 = on and C.white or (d.open and C.ink or C.soft), TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 14, Parent = chip })
			chip.Activated:Connect(function()
				if not d.open then
					say(W.loadMsg, "난이도 " .. (d.n - 1) .. "에서 별을 1개 이상 받아야 열려요", true)
					return
				end
				W.loadDiff = d.n
				W.sel.diff = d.n -- 지도에서도 같은 난이도로 시작
				local q = d.minQ and d.minQ ~= "Poor" and (d.minQ .. " 이상 ") or ""
				local what = (d.accept and d.accept ~= "any") and ((d.grades and table.concat(d.grades, "·") .. " ") or "") .. "모양 달고나" or "모든 달고나"
				say(W.loadMsg, string.format("난이도 %d용: %s%s만 실어요", d.n, q, what))
				renderCart()
			end)
		end
	end
	local stockN = 0
	clearList(W.stockList)
	for i, r in ipairs(ps.stockList or {}) do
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
		local ok, msg, res = Api.act("loadAll", loadArg())
		if ok and not msg and res and (res.refused or 0) > 0 then
			msg = string.format("이 난이도에서 안 팔리는 %d개는 빼고 실었어요", res.refused)
		end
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

local renderMap
local function placeCard(p, order)
	local lv = ps.level or 1
	local soon = p.soon == true
	local locked = soon or not p.unlocked
	local selected = W.sel.place == p.id
	local b = new("TextButton", { Name = p.id, Text = "", AutoButtonColor = false, LayoutOrder = order, Size = UDim2.new(1, 0, 0, 58), BackgroundColor3 = selected and C.tealLight or C.cream2, ZIndex = 13, Parent = W.placeList }, { UI.corner(16) })
	UI.text({ Text = p.icon or "📍", TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(6, 8), Size = UDim2.fromOffset(42, 42), ZIndex = 14, Parent = b })
	UI.text({ Text = p.name or p.id, TextSize = 18, Position = UDim2.fromOffset(54, 6), Size = UDim2.new(1, -60, 0, 24), ZIndex = 14, Parent = b })
	local sub
	if soon then
		sub = "🔒 다음에 열려요"
	elseif locked then
		sub = (lv < (p.level or 0)) and ("🔒 Lv" .. p.level .. "부터") or "🔒 리어카가 있어야 해요"
	else
		local total = 0
		for _, d in ipairs(p.diffs or {}) do
			total += d.stars or 0
		end
		sub = string.format("★ %d / %d", total, 3 * #(p.diffs or {}))
	end
	UI.text({ Text = sub, TextSize = 14, TextColor3 = locked and C.soft or Color3.fromRGB(214, 150, 20), Position = UDim2.fromOffset(54, 30), Size = UDim2.new(1, -60, 0, 20), ZIndex = 14, Parent = b })
	if locked then
		b.BackgroundColor3 = Color3.fromRGB(232, 226, 214)
	end
	b.Activated:Connect(function()
		if locked then
			say(W.mapMsg, soon and ((p.name or "") .. "은(는) 다음에 열려요") or sub:gsub("🔒 ", ""), true)
			return
		end
		W.sel.place = p.id
		W.sel.diff = 1
		say(W.mapMsg, "")
		renderMap()
	end)
end

local function diffCard(p, info)
	local d = info.n
	local open = info.open == true
	local selected = open and W.sel.diff == d
	local got = info.stars or 0
	local b = new("TextButton", { Name = "Diff" .. d, Text = "", AutoButtonColor = false, LayoutOrder = d, Size = UDim2.new(1 / #p.diffs, -6, 1, 0), BackgroundColor3 = selected and C.tealLight or (open and C.cream2 or Color3.fromRGB(232, 226, 214)), ZIndex = 14, Parent = W.diffRow }, { UI.corner(16) })
	UI.text({ Text = "난이도 " .. d, TextSize = 17, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 22), ZIndex = 15, Parent = b })
	if not open then
		UI.text({ Text = "🔒", TextSize = 30, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 0, 34), ZIndex = 15, Parent = b })
		UI.text({ Text = "앞 난이도\n별 1개", TextSize = 13, TextColor3 = C.soft, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 70), Size = UDim2.new(1, 0, 0, 34), ZIndex = 15, Parent = b })
	else
		UI.text({ Text = starText(math.clamp(got, 0, 3)), FontFace = UI.F.round, TextSize = 24, TextColor3 = Color3.fromRGB(240, 170, 20), TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 28), ZIndex = 15, Parent = b })
		UI.text({ Text = string.format("목표 %s개", table.concat(info.goals or {}, "·")), TextSize = 13, TextColor3 = C.ink, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(2, 60), Size = UDim2.new(1, -4, 0, 17), TextScaled = true, ZIndex = 15, Parent = b })
		UI.text({ Text = string.format("손님 인내 %d초", info.patience or 0), TextSize = 13, TextColor3 = C.soft, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(2, 78), Size = UDim2.new(1, -4, 0, 17), TextScaled = true, ZIndex = 15, Parent = b })
		local fr = info.firstReward
		if fr and not info.gotReward then
			local parts = {}
			if (fr.coins or 0) > 0 then
				table.insert(parts, UI.won(fr.coins))
			end
			if (fr.exp or 0) > 0 then
				table.insert(parts, fr.exp .. " EXP")
			end
			UI.text({ Text = "🎁 ★3 " .. table.concat(parts, "+"), TextSize = 12, TextColor3 = UI.darker(C.honey or Color3.fromRGB(226, 162, 58), 0.78), TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(2, 96), Size = UDim2.new(1, -4, 0, 16), TextScaled = true, ZIndex = 15, Parent = b })
		end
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
	local list, seen = {}, {}
	for _, p in ipairs(state.places or {}) do
		table.insert(list, p)
		seen[p.id] = true
	end
	for _, f in ipairs(FUTURE) do
		if not seen[f.id] then
			table.insert(list, { id = f.id, name = f.name, icon = f.icon, level = f.level, soon = true })
		end
	end
	for i, p in ipairs(list) do
		placeCard(p, i)
	end
	local p = Api.place(W.sel.place) or (state.places or {})[1]
	clearList(W.diffRow)
	if not p then
		W.placeTitle.Text = "장소를 불러오는 중"
		W.placeDesc.Text = ""
		UI.setButton(W.depart, { Enabled = false })
		return
	end
	W.sel.place = p.id
	W.placeTitle.Text = (p.icon or "") .. " " .. (p.name or p.id)
	W.placeDesc.Text = p.desc or "손님이 와서 원하는 달고나를 말해요. 손님을 누르면 팔려요!"
	local cur
	for _, info in ipairs(p.diffs or {}) do
		diffCard(p, info)
		if info.n == W.sel.diff then
			cur = info
		end
	end
	local n = loadedCount(state)
	if W.mapMsg.TextColor3 ~= C.bad then -- 방금 띄운 안내(빨강)는 남김
		-- 1244 PM: 고른 난이도에서 안 팔리는 것을 실었으면 출발 전에 알려 줌 (출발은 막지 않음)
		local bad = 0
		for _, r in ipairs(state.load or {}) do
			local can = sellableCount(r, cur)
			bad += math.max(0, (tonumber(r.n) or 0) - can)
		end
		if cur and bad > 0 then
			say(W.mapMsg, string.format("실은 것 중 %d개는 난이도 %d에서 안 팔려요 · 현장에서 만들어 채워요", bad, cur.n))
			W.mapMsg.TextColor3 = Color3.fromRGB(214, 120, 20)
		else
			say(W.mapMsg, string.format("리어카에 달고나 %d개 · 모자라면 현장에서 만들어요", n))
		end
	end
	UI.setButton(W.depart, { Enabled = n > 0 and p.unlocked == true and cur ~= nil and cur.open == true })
end

---------------------------------------------------------------- ③ 출장 중 HUD (가운데 위, 레벨 줄 아래)
do
	local hud = new("Frame", { Name = "TripHud", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 58), Size = UDim2.fromOffset(400, 74), BackgroundColor3 = C.cream, Visible = false, ZIndex = 5, Parent = root }, { UI.corner(24) })
	fit(hud)
	W.hud = hud
	local clock = new("Frame", { Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(92, 58), BackgroundColor3 = C.teal, ZIndex = 6, Parent = hud }, { UI.corner(18) })
	UI.text({ Text = "남은 시간", TextSize = 12, TextColor3 = C.white, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 4), Size = UDim2.new(1, 0, 0, 14), ZIndex = 7, Parent = clock })
	W.time = UI.text({ Text = "3:00", FontFace = UI.F.round, TextSize = 28, TextColor3 = C.white, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 36), ZIndex = 7, Parent = clock })
	-- 1252 사진: "판 개수 2개 · 1,920원"과 "실은 것 · 기다림"이 한 줄에서 겹침 → 칸을 나누고 넘치면 글씨만 작게
	W.sold = UI.text({ Text = "판 개수 0개", TextSize = 17, TextScaled = true, Position = UDim2.fromOffset(110, 6), Size = UDim2.new(0, 150, 0, 22), ZIndex = 6, Parent = hud })
	new("UITextSizeConstraint", { MaxTextSize = 17, MinTextSize = 10, Parent = W.sold })
	W.left = UI.text({ Text = "실은 것 0", TextSize = 13, TextScaled = true, TextColor3 = C.soft, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 8), Size = UDim2.new(1, -110 - 150 - 18, 0, 18), ZIndex = 6, Parent = hud })
	new("UITextSizeConstraint", { MaxTextSize = 13, MinTextSize = 9, Parent = W.left })
	W.quit = UI.button({ Text = "그만하기", Color = C.grey, TextSize = 14, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 1, 6), Size = UDim2.fromOffset(92, 32), ZIndex = 6, Parent = hud })
	W.rush = new("Frame", { Name = "Rush", AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 0, 1, 6), Size = UDim2.fromOffset(0, 32), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = C.yellow, Visible = false, ZIndex = 6, Parent = hud }, {
		UI.corner("round"),
		new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }),
	})
	W.rushText = UI.text({ Text = "🔔 하교 종! 손님이 몰려요", TextSize = 15, TextColor3 = C.ink, Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 7, Parent = W.rush })
	W.tripMsg = UI.text({ Text = "", TextSize = 17, TextColor3 = C.white, Outline = C.woodDark, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 1, 44), Size = UDim2.new(1, 80, 0, 24), Visible = false, ZIndex = 6, Parent = hud })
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

-- 1252 (사진 41577ad6): 출장지에서 만드는 동안 HUD(가운데 위)가 제작 안내 띠·설명과 겹침 →
-- 만드는 동안엔 큰 HUD를 숨기고 왼쪽 위 작은 카드(남은 시간 + 판 개수)만. 자리는 제작 화면 기준(Making/Ui): 왼쪽 끝 8,
-- 속도·거품 막대와 같은 높이, 폭 64 (국자 높이 막대 x 76보다 왼쪽, 단계 줄·X·고른 틀 카드(오른쪽)·알림(오른쪽 아래)과 안 겹침)
do
	local mini = new("Frame", { Name = "TripMini", Size = UDim2.fromOffset(64, 80), BackgroundColor3 = C.teal, Visible = false, ZIndex = 5, Parent = root }, { UI.corner(16) })
	W.miniScale = new("UIScale", { Parent = mini })
	UI.text({ Text = "남은 시간", TextSize = 11, TextColor3 = C.white, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 5), Size = UDim2.new(1, 0, 0, 13), ZIndex = 6, Parent = mini })
	W.miniTime = UI.text({ Text = "3:00", FontFace = UI.F.round, TextSize = 24, TextColor3 = C.white, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 28), ZIndex = 6, Parent = mini })
	W.miniSold = UI.text({ Text = "", TextSize = 13, TextScaled = true, TextColor3 = C.ink, BackgroundColor3 = C.cream, BackgroundTransparency = 0, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -6), Size = UDim2.new(1, -10, 0, 24), ZIndex = 6, Parent = mini })
	new("UITextSizeConstraint", { MaxTextSize = 13, MinTextSize = 8, Parent = W.miniSold })
	UI.corner(10).Parent = W.miniSold
	W.mini = mini
end
local function makingOn()
	local ms = playerGui:FindFirstChild("MakingScreen")
	return ms ~= nil and ms:IsA("ScreenGui") and ms.Enabled
end
local function placeMini()
	local ms = playerGui:FindFirstChild("MakingScreen")
	local mroot = ms and ms:FindFirstChild("Root")
	if not mroot then
		return
	end
	local msc = mroot:FindFirstChildOfClass("UIScale")
	local s = msc and msc.Scale or 1
	local vg = mroot:FindFirstChild("StirGaugeV")
	local qy = vg and vg.Position.Y.Offset or 16
	local rel = mroot.AbsolutePosition + Vector2.new(8 * s, qy * s) - root.AbsolutePosition
	W.mini.Position = UDim2.fromOffset(math.floor(rel.X), math.floor(rel.Y))
	W.miniScale.Scale = s
end

local function renderHud()
	local t = state.trip
	local making = makingOn()
	W.hud.Visible = t ~= nil and not making
	W.mini.Visible = t ~= nil and making
	if not t then
		W.confirm.Visible = false
		return
	end
	local goals = t.goals or {}
	local top = goals[#goals] or 1
	W.sold.Text = string.format("판 개수 %d개 · %s", t.sold or 0, UI.won(t.coins or 0))
	W.left.Text = string.format("실은 것 %d · 기다림 %d", loadedCount(state), t.waiting or 0)
	W.miniSold.Text = string.format("판 %d개", t.sold or 0)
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

-- 출장 중 한 줄 안내 (HUD 아래, 2.5초)
local msgSeq = 0
local function tripSay(text, color)
	msgSeq += 1
	local my = msgSeq
	W.tripMsg.Text = text
	W.tripMsg.TextColor3 = color or C.white
	W.tripMsg.Visible = true
	task.delay(2.5, function()
		if msgSeq == my then
			W.tripMsg.Visible = false
		end
	end)
end

RunService.Heartbeat:Connect(function()
	local t = state.trip
	if not t then
		return
	end
	-- 1252: 제작 화면이 켜지고 꺼질 때 큰 HUD ↔ 왼쪽 위 작은 카드
	local making = makingOn()
	if W.mini.Visible ~= making then
		renderHud()
	end
	if making then
		placeMini()
	end
	if not (W.hud.Visible or W.mini.Visible) then
		return
	end
	local left = math.max(0, math.ceil((t.endsAt or 0) - workspace:GetServerTimeNow()))
	W.time.Text = string.format("%d:%02d", left // 60, left % 60)
	W.time.TextColor3 = left <= 30 and Color3.fromRGB(255, 236, 120) or C.white -- 마지막 30초는 노랗게
	W.miniTime.Text = W.time.Text
	W.miniTime.TextColor3 = W.time.TextColor3
	W.rush.Visible = (t.rushUntil or 0) > workspace:GetServerTimeNow() -- 하교 종 몰림
end)

-- 1302 사용자 "1 안내 띄우기": 출장 시간이 끝났는데 만드는 중이면 서버가 플레이어 속성 TripWaitUntil(저절로 돌아가는 서버 시각)을 넣음.
-- 그동안 화면 위 가운데에 안내를 계속 띄우고(제작 화면 위, 이 화면 DisplayOrder 8 > MakingScreen 0), 속성이 지워지면 숨김
do
	local bar = UI.card({ Name = "TripWaitNotice", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 102), Size = UDim2.fromOffset(470, 44), Radius = 16, Visible = false, ZIndex = 40, Parent = root })
	fit(bar, 470, 44) -- 1302: 제작 화면 위쪽 안내 줄(위)과 도안 고르기 판(아래) 사이. 창 배율 (폰 ≈ 0.84): HUD 배율(≈0.54)이면 폰에서 글씨가 너무 작음
	UI.text({ Text = "만들던 것을 마치고 [나가기]를 누르면 가게로 돌아가요", TextSize = 18, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(14, 6), Size = UDim2.new(1, -28, 1, -12), ZIndex = 41, Parent = bar })
	new("UITextSizeConstraint", { MaxTextSize = 18, MinTextSize = 10, Parent = bar:FindFirstChildOfClass("TextLabel") })
	W.waitBar = bar
	local function sync()
		bar.Visible = type(player:GetAttribute("TripWaitUntil")) == "number"
	end
	player:GetAttributeChangedSignal("TripWaitUntil"):Connect(sync)
	sync()
end

-- [그만하기] → 한 번 묻고 leave (PM 1244 답 3)
do
	local box = UI.card({ Name = "QuitConfirm", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(340, 150), Radius = 24, Visible = false, ZIndex = 30, Parent = root })
	fit(box, 340, 150)
	W.confirm = box
	UI.text({ Text = "정말 그만할까요?", TextSize = 22, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 14), Size = UDim2.new(1, 0, 0, 28), ZIndex = 31, Parent = box })
	UI.text({ Text = "지금까지 판 것으로 결과가 나와요", TextSize = 14, TextColor3 = C.soft, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 0, 20), ZIndex = 31, Parent = box })
	W.quitYes = UI.button({ Text = "그만하기", Color = C.red, TextSize = 17, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(0.5, -6, 1, -16), Size = UDim2.fromOffset(130, 44), ZIndex = 31, Parent = box })
	W.quitNo = UI.button({ Text = "계속하기", Color = C.teal, TextSize = 17, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0.5, 6, 1, -16), Size = UDim2.fromOffset(130, 44), ZIndex = 31, Parent = box })
end
W.quit.Activated:Connect(function()
	W.confirm.Visible = true
end)
W.quitNo.Activated:Connect(function()
	W.confirm.Visible = false
end)
W.quitYes.Activated:Connect(function()
	W.confirm.Visible = false
	local ok, msg = Api.act("leave")
	if not ok and msg then
		tripSay(msg, C.bad)
	end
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
	-- 1252 콘셉트 컬러: 금색 글자 = 달고나 황금 (#E2A23A, 크림 위 대비가 낮아 큰 글자는 진한 갈색 외곽선, 작은 글자는 한 톤 진하게)
	W.resFirst = UI.text({ Text = "", LayoutOrder = 3, TextSize = 16, TextColor3 = C.honey or Color3.fromRGB(226, 162, 58), Outline = C.woodDark, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 24), ZIndex = 23, Parent = lines })
	W.home = UI.button({ Text = "가게로 돌아가기", Color = C.green, TextSize = 20, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -6), Size = UDim2.fromOffset(240, 48), ZIndex = 22, Parent = body })
end

local function showResult(r)
	local p = Api.place(r.place) or { icon = "", name = tostring(r.place or "") }
	W.resPlace.Text = string.format("%s %s · 난이도 %d", p.icon or "", p.name or "", r.diff or 1)
	local extra = {}
	if (r.missed or 0) > 0 then
		table.insert(extra, "놓친 손님 " .. r.missed)
	end
	if (r.returned or 0) > 0 then
		table.insert(extra, "보관함으로 " .. r.returned .. "개")
	end
	W.resSold.Text = string.format("판 개수 %d개", r.sold or 0) .. (#extra > 0 and ("  ·  " .. table.concat(extra, " · ")) or "")
	W.resMoney.Text = "번 돈 " .. UI.won(r.coins or 0)
	local f = r.reward
	W.resFirst.Visible = f ~= nil
	if f then
		local parts = {}
		if (f.coins or 0) > 0 then
			table.insert(parts, "+" .. UI.won(f.coins))
		end
		if (f.exp or 0) > 0 then
			table.insert(parts, "+" .. f.exp .. " EXP")
		end
		W.resFirst.Text = "🎁 처음 별 3개 보상 " .. table.concat(parts, " · ")
	end
	W.cartWin.Visible = false
	W.mapWin.Visible = false
	W.confirm.Visible = false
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
	if (r.coins or 0) > 0 then
		task.delay(0.4 + 0.35 * n, UI.coinSound)
	end
end

W.home.Activated:Connect(function() -- 서버가 이미 가게로 보냄 → 창만 닫음
	W.resWin.Visible = false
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
	local _, df = loadTarget()
	if df then
		W.sel.diff = df.n -- 지도는 싣기 때 고른 난이도로 시작
	end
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
	local ok, msg = Api.act("start", { place = W.sel.place, diff = W.sel.diff })
	if ok then
		W.mapWin.Visible = false
	else
		say(W.mapMsg, msg or "지금은 갈 수 없어요", true)
	end
end)

Api.onState(function(cart, playerState)
	state = cart or {}
	ps = playerState or {}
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

-- 1245 PM "+360원 글씨가 작고 손님 말풍선과 겹침": 판 돈은 크게, 산 손님 몸 오른쪽(말풍선은 머리 위)에서 위로 떠오르며 사라짐.
-- 손님을 못 찾으면 리어카 위. BillboardGui는 PlayerGui 바로 아래 (1233)
local function floatCoins(custId, coins)
	local trip = workspace:FindFirstChild("Trips")
	trip = trip and trip:FindFirstChild("Trip_" .. player.UserId)
	local cust = trip and trip:FindFirstChild("Customers")
	cust = cust and cust:FindFirstChild("Cust_" .. tostring(custId))
	local target = cust or (trip and trip:FindFirstChild("Cart"))
	local part = target and (target:IsA("BasePart") and target or target:FindFirstChildWhichIsA("BasePart", true))
	if not part then
		tripSay("+" .. UI.won(coins), Color3.fromRGB(255, 236, 120))
		return
	end
	local mid = target:IsA("Model") and target:GetBoundingBox().Position or part.Position
	local base = mid - part.Position
	local bb = new("BillboardGui", {
		Name = "CartCoinFloat",
		Adornee = part,
		AlwaysOnTop = false,
		LightInfluence = 0,
		ResetOnSpawn = false,
		Size = UDim2.fromOffset(200, 56),
		StudsOffsetWorldSpace = base,
		-- 화면 기준 오른쪽으로 비켜서, 조금 위로, 카메라 쪽(Z +)으로 4 당겨서 손님 말풍선보다 앞에 그려지게
		-- (1245 시험: 말풍선이 "+3"을 가림. AlwaysOnTop = true 판은 이 게임에서 안 그려져서(PromptStyle 2026-11-26 메모) 앞으로 당김)
		StudsOffset = Vector3.new(cust and 3.6 or 0, cust and 0.8 or 2.5, 4),
		Parent = playerGui,
	})
	local label = UI.text({ Text = "+" .. UI.won(coins), FontFace = UI.F.round, TextSize = 40, TextColor3 = Color3.fromRGB(255, 214, 60), Outline = C.woodDark, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = bb })
	local sc = new("UIScale", { Scale = 0.5, Parent = label })
	TweenService:Create(sc, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	TweenService:Create(bb, TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = bb.StudsOffset + Vector3.new(0, 2.2, 0) }):Play()
	task.delay(0.7, function()
		TweenService:Create(label, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
		local st = label:FindFirstChildOfClass("UIStroke")
		if st then
			TweenService:Create(st, TweenInfo.new(0.6), { Transparency = 1 }):Play()
		end
	end)
	task.delay(1.4, function()
		bb:Destroy()
	end)
end

-- 출장 중 일어난 일 (CartEvent)
Api.onEvent(function(e)
	local kind = e.kind
	if kind == "result" then
		showResult(e) -- 표 안 필드: place, diff, stars, sold, coins, missed, firstThree, reward, returned, best
	elseif kind == "sold" then
		floatCoins(e.custId, e.coins or 0)
		UI.coinSound()
	elseif kind == "noItem" then
		local want = (e.want == "any" or e.want == nil) and "달고나" or ShapeCatalog.itemName({ s = e.want })
		tripSay(want .. "이(가) 리어카에 없어요 · 화로에서 만들어 채워요", C.white)
	elseif kind == "miss" then
		tripSay("손님이 기다리다 떠났어요", Color3.fromRGB(255, 200, 190))
	elseif kind == "rush" then
		tripSay("🔔 하교 종이 울렸어요! 손님이 몰려와요", Color3.fromRGB(255, 236, 120))
	elseif kind == "start" then
		W.resWin.Visible = false
	end
end)

-- 1245 시험: 리어카·지도·결과 창이 열려 있는 동안 화면 아래 리어카 버튼(PromptStyle)을 숨기게 플레이어 속성으로 알림
local function syncWindowAttr()
	local open = W.cartWin.Visible or W.mapWin.Visible or W.resWin.Visible
	player:SetAttribute("CartWindowOpen", open or nil)
end
for _, w in ipairs({ W.cartWin, W.mapWin, W.resWin }) do
	w:GetPropertyChangedSignal("Visible"):Connect(syncWindowAttr)
end
syncWindowAttr()

ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt.Name == "CartPrompt" and prompt.Enabled then
		openCart()
	end
end)

-- 1244 서버 부탁: 남의 리어카 CartPrompt는 내 화면에서 끔 (리어카 모델 속성 OwnerUserId가 나일 때만 켬, MakePrompt와 같은 방식)
local function ownerHolder(prompt)
	local p = prompt.Parent
	while p and p ~= workspace do
		if p:GetAttribute("OwnerUserId") ~= nil then
			return p
		end
		p = p.Parent
	end
end
local function guardPrompt(prompt)
	if not (prompt:IsA("ProximityPrompt") and prompt.Name == "CartPrompt") then
		return
	end
	local function sync() -- 남의 것만 끄고, 내가 껐던 것만 다시 켬 (서버가 끈 내 버튼은 건드리지 않음)
		local h = ownerHolder(prompt)
		local mine = h ~= nil and h:GetAttribute("OwnerUserId") == player.UserId
		if not mine then
			prompt:SetAttribute("CartGuardOff", true)
			prompt.Enabled = false
		elseif prompt:GetAttribute("CartGuardOff") then
			prompt:SetAttribute("CartGuardOff", nil)
			prompt.Enabled = true
		end
	end
	sync()
	local h = ownerHolder(prompt)
	if h then
		h:GetAttributeChangedSignal("OwnerUserId"):Connect(sync)
	end
	prompt:GetPropertyChangedSignal("Enabled"):Connect(function() -- 서버가 다시 켜도 남의 것은 꺼 둠
		local hh = ownerHolder(prompt)
		if prompt.Enabled and not (hh and hh:GetAttribute("OwnerUserId") == player.UserId) then
			prompt.Enabled = false
		end
	end)
	prompt.AncestryChanged:Connect(function() -- 부지로 옮겨지며 주인 표시가 생길 때
		task.defer(sync)
	end)
end
for _, d in ipairs(workspace:GetDescendants()) do
	guardPrompt(d)
end
workspace.DescendantAdded:Connect(guardPrompt)
local openEv = Instance.new("BindableEvent")
openEv.Name = "Open"
openEv.Parent = script
openEv.Event:Connect(openCart)

task.spawn(Api.refresh)
