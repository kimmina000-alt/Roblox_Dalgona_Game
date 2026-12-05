-- 가게 HUD (Phase 2, 2026-11-20): 코인·레벨(EXP 막대)·재료·달고나 보관함·가게 번호 + 재료 상점 + 알림
-- 2026-11-22 새 스타일(shared/UiStyle): 왼쪽 위 레벨 동그라미+가게 이름판, 그 아래 코인·보관함 알약(2026-11-24), 그 아래 재료 줄, 오른쪽 위 네모 메뉴(Menu, 성장 버튼은 GrowthUi가 넣음)
-- 서버가 Remotes.PlayerState로 바뀔 때마다 보내 준다. 제작 화면(MakingScreen)이 켜져 있으면 숨긴다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
-- 1224 사용자: 폰에서 게임을 시작하면 자동으로 가로 화면 (기기를 돌리면 가로 두 방향만 따라감)
-- 접속 뒤 캐릭터가 생길 때 StarterGui 값(Sensor)으로 덮여서, 캐릭터가 생길 때마다·값이 바뀔 때마다 다시 넣음
local function landscape()
	if playerGui.ScreenOrientation ~= Enum.ScreenOrientation.LandscapeSensor then
		pcall(function()
			playerGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor
		end)
	end
end
landscape()
playerGui:GetPropertyChangedSignal("ScreenOrientation"):Connect(function()
	task.defer(landscape)
end)
player.CharacterAdded:Connect(function()
	task.defer(landscape)
	task.delay(1, landscape)
end)
local G = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GrowthConfig"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local UI = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiStyle"))
local C = UI.C
local new = UI.new
local label = UI.text

local gui = UI.screen("ShopHud", 5, playerGui)
local root = UI.root(gui) -- HUD 조각은 Root 안, 상점 창은 gui 바로 아래 (튜토리얼이 ShopHud.Shop을 찾음)
local fit = UI.fitter(root)

local ROW_H = 40 -- 위 한 줄 높이 (1218)
local BAG_X, BAG_W = 550, 44 -- 가방 버튼 자리

---------------------------------------------------------------- 왼쪽 위: 레벨 동그라미 + 가게 이름판(EXP) + 재료 줄
local panel = new("Frame", {
	Name = "Status",
	Position = UDim2.fromOffset(8, 6),
	Size = UDim2.fromOffset(600, 210),
	BackgroundTransparency = 1,
	Parent = root,
})
local panelScale = fit(panel)
-- 1218 사용자 "레벨·돈·보관함을 위쪽 로블록스 버튼 옆으로": Roblox 위 메뉴 줄의 빈 칸(GuiService.TopbarInset, 화면 좌표)
-- 왼쪽 끝 + 8에 줄 가운데를 맞춤. 이 gui는 Roblox 메뉴 줄 아래부터라서 root의 화면 위치를 빼서 root 기준 자리로 바꿈
local GuiService = game:GetService("GuiService")
local TOP_NUDGE = 6
local function placeTop()
	local okTb, tb = pcall(function()
		return GuiService.TopbarInset
	end)
	if not okTb or typeof(tb) ~= "Rect" or tb.Width <= 0 then
		panel.Position = UDim2.fromOffset(8, 6)
		return
	end
	local inset = GuiService:GetGuiInset()
	local origin = root.AbsolutePosition + inset
	local k = panelScale.Scale
	local rowCenter = (5 + ROW_H / 2) * k -- 패널 안 줄 가운데 (레벨 동그라미 50 / 2)
	local cy = tb.Min.Y + tb.Height / 2 + TOP_NUDGE -- 1223 사용자: 왼쪽 Roblox 버튼과 맞춰 조금 내림
	panel.Position = UDim2.fromOffset(math.floor(tb.Min.X + 8 - origin.X), math.floor(cy - rowCenter - origin.Y))
end
GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(placeTop)
root:GetPropertyChangedSignal("AbsolutePosition"):Connect(placeTop)
root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	task.defer(placeTop)
end)
panelScale:GetPropertyChangedSignal("Scale"):Connect(placeTop)
task.defer(placeTop)
local plank = new("Frame", {
	Name = "Plank",
	-- 1218 사용자 "상단에 나란히 크기 맞춰서 정렬": 레벨·가게 이름판·돈·보관함·가방을 한 줄, 높이 40으로
	Position = UDim2.fromOffset(28, 5),
	Size = UDim2.fromOffset(210, ROW_H),
	BackgroundColor3 = C.cream, -- 1218 섬 마을: 크림 둥근 칸
	BackgroundTransparency = 0, -- 1218 사용자: 홈 화면 칸도 불투명
	Parent = panel,
}, { UI.corner(20) }) -- 1222: 더 둥글게, 1223 사용자: 테두리 선 없음
local plotText = label({ Name = "Plot", Text = "달고나 가게", Position = UDim2.fromOffset(30, 1), Size = UDim2.new(1, -38, 0, 20), TextSize = 15, TextColor3 = C.ink, ZIndex = 2, Parent = plank })
local _, expFill, expText = UI.bar({ Name = "ExpBar", Position = UDim2.fromOffset(30, 22), Size = UDim2.new(1, -40, 0, 13), Color = C.yellow, TextSize = 10, ZIndex = 2, Parent = plank })
local lvCircle = new("Frame", {
	Name = "LevelBadge",
	Size = UDim2.fromOffset(50, 50),
	BackgroundColor3 = C.teal, -- 섬 마을: 청록 동그라미
	ZIndex = 3,
	Parent = panel,
}, { UI.corner("round"), UI.stroke(C.cream, 3) })
label({ Text = "LV", FontFace = UI.F.round, TextSize = 11, TextColor3 = C.cream, Outline = C.tealDark, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 5), Size = UDim2.new(1, 0, 0, 12), ZIndex = 4, Parent = lvCircle })
local levelText = label({ Name = "Level", Text = "1", FontFace = UI.F.round, TextSize = 24, TextColor3 = C.white, Outline = C.tealDark, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 15), Size = UDim2.new(1, 0, 0, 28), ZIndex = 4, Parent = lvCircle })

-- 재료 줄 (0개면 빨갛게)
local ingBar = new("Frame", {
	Name = "Ingredients",
	-- 1218 사용자 "가방 버튼 클릭 시 소지 중인 물품 개수": 평소엔 숨기고 가방 버튼 아래로 펼침 (오른쪽 끝 = 가방 오른쪽 끝)
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.fromOffset(BAG_X + BAG_W, ROW_H + 14),
	Visible = false,
	ZIndex = 5,
	Size = UDim2.fromOffset(0, 0),
	AutomaticSize = Enum.AutomaticSize.XY,
	BackgroundColor3 = C.cream, -- 섬 마을: 크림 말풍선 (글씨 진한 갈색)
	BackgroundTransparency = 0, -- 1218 사용자: 홈 화면 칸도 불투명
	Parent = panel,
}, {
	UI.corner(16), -- 1223 사용자: 가방 팝업 테두리 없음
	new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 3), PaddingBottom = UDim.new(0, 3) }),
	-- 재료가 8개(묶음 1204: 우유·커피)라 한 줄 4칸씩 접음. 묶음 1209: 디저트 재료는 그 메뉴가 열리는 레벨부터 (아래 dessertLevel)
	new("UIGridLayout", { CellSize = UDim2.fromOffset(78, 28), CellPadding = UDim2.fromOffset(4, 2), FillDirectionMaxCells = 4, SortOrder = Enum.SortOrder.LayoutOrder }),
})
local ingText = {}
local function ingPrefix(ing) -- 연탄은 이모지 대신 그린 아이콘을 앞에 따로 둠
	return ing.id == "coal" and "" or (ing.icon .. " ")
end
for i, ing in ipairs(G.Ingredients) do
	-- 재료 한 칸 (연탄은 그린 아이콘 + 숫자)
	local cell = new("Frame", { Name = ing.id, LayoutOrder = i, BackgroundTransparency = 1, Parent = ingBar })
	local tx = 0
	if ing.id == "coal" then
		local ic = UI.coal(cell, 20, 2)
		ic.AnchorPoint = Vector2.new(0, 0.5)
		ic.Position = UDim2.new(0, 0, 0.5, 0)
		tx = 24
	end
	ingText[ing.id] = label({
		Name = "Value",
		Text = ingPrefix(ing) .. "0",
		FontFace = UI.F.round,
		TextSize = 17,
		TextColor3 = C.ink,
		Position = UDim2.fromOffset(tx, 0),
		Size = UDim2.new(1, -tx, 1, 0),
		TextScaled = true,
		Parent = cell,
	})
	new("UITextSizeConstraint", { MaxTextSize = 17, MinTextSize = 11, Parent = ingText[ing.id] })
end
-- 디저트 재료 칸은 그 재료를 쓰는 메뉴의 레벨(가장 낮은 것)부터 보임, 갖고 있으면 언제나 보임 (묶음 1209: 재료 12개)
local dessertLevel = {}
for _, m in pairs(G.Desserts and G.Desserts.menu or {}) do
	for id in pairs(m.use or {}) do
		dessertLevel[id] = math.min(dessertLevel[id] or math.huge, m.level or 1)
	end
end
local saveWarn = label({ Name = "SaveWarn", Position = UDim2.fromOffset(28, ROW_H + 14), Size = UDim2.fromOffset(210, 20), TextSize = 14, TextColor3 = C.white, Outline = C.bad, Text = "⚠ 저장 안 됨 (DataStore 꺼짐)", Visible = false, Parent = panel })

---------------------------------------------------------------- 레벨 아래: 코인 · 달고나 보관함 알약 (2026-11-24 사용자 요청: 레벨 밑으로, 가운데 화면을 비움)
local top = new("Frame", {
	Name = "TopBar",
	Position = UDim2.fromOffset(252, 5),
	Size = UDim2.fromOffset(280, ROW_H),
	BackgroundTransparency = 1,
	Parent = panel,
}, { new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 18), VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }) })
-- 2026-11-24 사용자: 코인·보관함 줄 오른쪽 끝을 가게 이름판 오른쪽 끝(294)에 맞추고 작게
-- D78 (1214 사용자 "숫자 뒤 '원'만"): 동전 그림 없이 "1,000원". 값이 × 25라 자리가 길어져서 칸을 넓히고 글씨는 넘치면 줄임
local coinPill, coinText, coinHolder = UI.pill({ Name = "Coins", LayoutOrder = 1, Size = UDim2.fromOffset(150, ROW_H), IconColor = C.gold, TextSize = 19, Parent = top })
coinHolder.Visible = false
coinText.Size = UDim2.new(1, -46, 1, -6)
coinText.Position = UDim2.fromOffset(10, 3)
coinText.TextScaled = true
coinText.TextXAlignment = Enum.TextXAlignment.Center
new("UITextSizeConstraint", { MaxTextSize = 19, MinTextSize = 11, Parent = coinText })
coinText.Text = UI.won(0)
-- 1223 사용자 "금액 칸의 + 삭제" + "슈퍼로 가는 버튼 없어도 돼 (재고 떨어지면 사러 가는 안내는 나중에)": 돈 칸은 보여 주기만
coinText.Size = UDim2.new(1, -16, 1, -6)
coinText.Position = UDim2.fromOffset(8, 3)
-- 1223 사용자 "재고 앞 아이콘 삭제": 아이콘 칸 숨기고 숫자를 가운데
local stockPill, stockText, stockHolder = UI.pill({ Name = "Stock", LayoutOrder = 2, Size = UDim2.fromOffset(118, ROW_H), TextSize = 18, Parent = top })
stockHolder.Visible = false
-- 1225 사용자 "재고 숫자 앞에 달고나 그림": 갈색 동그라미 + 가운데 아이보리 별 (간판 그림 색: 갈색 184,114,69 / 아이보리 247,235,205)
local DALGONA_BROWN = Color3.fromRGB(184, 114, 69)
local DALGONA_IVORY = Color3.fromRGB(247, 235, 205)
local stockIcon = new("Frame", { Name = "DalgonaIcon", AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0), Size = UDim2.fromOffset(26, 26), BackgroundColor3 = DALGONA_BROWN, ZIndex = 3, Parent = stockPill }, { UI.corner("round") })
UI.text({ Name = "Star", Text = "★", TextColor3 = DALGONA_IVORY, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.52), Size = UDim2.fromScale(0.72, 0.72), ZIndex = 4, Parent = stockIcon })
stockText.Position = UDim2.fromOffset(38, 0)
stockText.Size = UDim2.new(1, -44, 1, 0)
-- 1223 사용자: 돈·재고 칸 테두리 없음
for _, pl in ipairs({ coinPill, stockPill }) do
	local st = pl:FindFirstChildOfClass("UIStroke")
	if st then
		st:Destroy()
	end
end

-- 가방 버튼 (1218 사용자: 줄 끝 빨간 동그라미 자리): 누르면 재료 개수 칸을 펼치고 접음. 0개인 재료가 있으면 빨간 !
local bagBtn = UI.button({ Name = "Bag", Text = "🎒", Color = C.teal, Round = true, TextSize = 24, Position = UDim2.fromOffset(BAG_X, 3), Size = UDim2.fromOffset(BAG_W, BAG_W + 2), ZIndex = 3, Parent = panel })
local bagBadge = UI.badge(bagBtn, 4)
do -- 1223 사용자: 가방 배경 테두리 없음 (배경은 불투명)
	local st = bagBtn:FindFirstChildOfClass("UIStroke")
	if st then
		st:Destroy()
	end
	bagBtn.Face.BackgroundTransparency = 0
end
bagBtn.Activated:Connect(function()
	ingBar.Visible = not ingBar.Visible
end)

-- 1239 사용자 "상단 ui에 연한 그림자 효과": 레벨·가게 이름판·돈·재고·가방 아래에 같은 모양의 옅은 검은 판을 살짝 아래로 깔아 둠
-- (ZIndexBehavior가 Sibling이라 자식은 늘 부모 위에 그려짐 → 그림자는 panel 바로 아래 ZIndex 0 형제로 두고 대상 자리를 따라감)
local SHADOW_DY, SHADOW_T = 3, 0.84
local function dropShadow(target, radius)
	local sh = new("Frame", {
		Name = target.Name .. "Shadow",
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = SHADOW_T,
		BorderSizePixel = 0,
		ZIndex = 0,
		Parent = panel,
	}, { UI.corner(radius) })
	local function sync()
		local k = panelScale.Scale
		if k <= 0 then
			return
		end
		local rel = (target.AbsolutePosition - panel.AbsolutePosition) / k
		local sz = target.AbsoluteSize / k
		sh.Position = UDim2.fromOffset(rel.X, rel.Y + SHADOW_DY)
		sh.Size = UDim2.fromOffset(sz.X, sz.Y)
		sh.Visible = target.Visible
	end
	target:GetPropertyChangedSignal("AbsolutePosition"):Connect(sync)
	target:GetPropertyChangedSignal("AbsoluteSize"):Connect(sync)
	target:GetPropertyChangedSignal("Visible"):Connect(sync)
	panel:GetPropertyChangedSignal("AbsolutePosition"):Connect(sync)
	panelScale:GetPropertyChangedSignal("Scale"):Connect(sync)
	task.defer(sync)
end
dropShadow(lvCircle, "round")
dropShadow(plank, 20)
dropShadow(coinPill, 20)
dropShadow(stockPill, 20)
dropShadow(bagBtn, "round")

---------------------------------------------------------------- 오른쪽 위: 네모 메뉴 버튼 (상점, 성장은 GrowthUi가 여기 넣음)
local menu = new("Frame", {
	Name = "Menu",
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -8, 0, 8),
	Size = UDim2.fromOffset(88, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundTransparency = 1, -- 1222 사용자: 메뉴 버튼을 묶은 아이보리 판 지움
	Parent = root,
}, {
	new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 4) }),
	new("UIListLayout", { Padding = UDim.new(0, 4), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }),
})
fit(menu)
-- 다른 스크립트(성장·도감·꾸미기·배경음)가 넣는 칸의 이름 글씨도 같은 모양으로
local function captionStyle(d)
	-- 1222: 판이 없어져서 세상 위에서 읽히게 흰 글씨 + 진한 외곽선
	if d:IsA("TextLabel") and d.Parent and d.Parent.Parent == menu and d.Parent:IsA("Frame") and d.Parent.Name:match("Slot$") then
		d.TextColor3 = C.white
		if not d:FindFirstChildOfClass("UIStroke") then
			UI.stroke(C.woodDark, 2, true).Parent = d
		end
	end
end
-- 1220 사용자 "오른쪽 버튼 위아래 밝고 어두운 원형 삭제": 메뉴 버튼은 위 반짝이(Shine)·아래 턱(Lip)·그라데이션 없이 납작하게
local function flatButton(d)
	if not (d:IsA("TextButton") and d.Parent and d.Parent.Parent == menu) then
		return
	end
	local face = d:FindFirstChild("Face")
	-- 1223 사용자 "배경 투명도 삭제, 테두리 선 삭제" (오른쪽 메뉴 버튼)
	local st = d:FindFirstChildOfClass("UIStroke")
	if st then
		st:Destroy()
	end
	if face then
		face.BackgroundTransparency = 0
	end
	local lip = d:FindFirstChild("Lip")
	if lip then
		lip:Destroy()
	end
	if face then
		face.Size = UDim2.fromScale(1, 1)
		local shine = face:FindFirstChild("Shine")
		if shine then
			shine:Destroy()
		end
		local grad = face:FindFirstChildOfClass("UIGradient")
		if grad then
			grad:Destroy()
		end
	end
end
menu.DescendantAdded:Connect(function(d)
	task.defer(captionStyle, d)
	task.defer(flatButton, d)
end)
-- 다른 스크립트도 같은 모양 버튼을 쓰게: 메뉴 버튼 하나 = 아이콘 버튼 + 아래 이름
local function menuButton(name, icon, text, color, order)
	local holder = new("Frame", { Name = name .. "Slot", LayoutOrder = order, Size = UDim2.fromOffset(72, 86), BackgroundTransparency = 1, Parent = menu })
	local b = UI.button({ Name = name, Text = icon, Color = color, Radius = 20, TextSize = 32, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.fromOffset(64, 66), Parent = holder })
	label({ Name = "Caption", Text = text, TextSize = 15, TextColor3 = C.white, Outline = C.woodDark, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 66), Size = UDim2.new(1, 0, 0, 18), Parent = holder })
	return b, holder
end
-- D54 (2026-11-25): 재료는 골목 슈퍼에 가서 삼 → [재료 상점] 버튼이 [슈퍼 가기] (누르면 바닥 길 안내, MarketClient).
-- 슈퍼 계산대에서 [장보기] → 아래 상점 창을 "market"으로 엶. Lv10부터 [전화 주문] 버튼 → 같은 창을 "phone"으로 (배달비).
local MK = G.Market or {}
local PHONE_LEVEL = MK.phoneLevel or 10
local PHONE_FEE = MK.phoneMult and (MK.phoneMult - 1) or MK.phoneFee or 0.1
-- 서버 (판매 세션 feat/shop-features-1125 MarketService): 장보기 = BuyIngredient(id, 묶음) (슈퍼 계산대 14칸 안, 결과 bag = true면 봉지에),
-- 전화 = Remotes.MarketPhone:InvokeServer(id, 묶음) → { ok, reason, amount, cost, at }
-- 1218 사용자 "오른쪽에 슈퍼 가기 버튼 삭제": 슈퍼 길 안내는 돈 옆 [+]로 (전화가 있으면 전화 주문)
local phoneBtn, phoneSlot = menuButton("PhoneButton", "📞", "전화 주문", C.cyan, 8)
phoneSlot.Visible = false

---------------------------------------------------------------- 재료 상점 창 (나무 판 + 재료마다 한 줄, 묶음 3가지 ×1 / ×5 / ×10)
-- 2026-11-24 사용자 "재료 구매 10회분씩만 되는데 10, 50, 100 단위로 추가": 버튼 3개 = 묶음 1·5·10개
-- (서버 Remotes.BuyIngredient(재료 id, 묶음 수) 그대로, 1~10 허용). 10회분 묶음이면 10 / 50 / 100, 연탄(5장 묶음)은 5 / 25 / 50.
local BUY_PACKS = G.BuyPacks or { 1, 5, 10 } -- 서버(feat/buy-bulk-1124)가 이 값만 받음
local shop = UI.window({ Name = "Shop", Title = "재료 상점", Position = UDim2.new(0.5, 0, 0.5, 8), Size = UDim2.fromOffset(760, 330), ZIndex = 10, Parent = gui })
fit(shop, 760, 355, true) -- 화면 비율 창 (2026-11-24)
local shopBody = shop.Body
shopBody.Size = UDim2.new(1, -28, 1, -34 - 14 - 26)
local closeBtn = shop.Close
local shopMsg = label({ Text = "", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 20, 1, -8), Size = UDim2.new(1, -40, 0, 22), TextSize = 16, TextColor3 = C.white, Outline = C.woodDark, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 12, Parent = shop })
local grid = new("ScrollingFrame", {
	Name = "Grid",
	Position = UDim2.fromOffset(10, 10),
	Size = UDim2.new(1, -20, 1, -20),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	ScrollBarImageColor3 = C.cream,
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(),
	ZIndex = 12,
	Parent = shopBody,
}, {
	new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	new("UIPadding", { PaddingRight = UDim.new(0, 8) }),
})

local state = nil
local buyButtons = {}
-- 상점 아래 한 줄 알림 (성공 초록 테두리, 실패 빨간 테두리)
local function setMsg(text, good)
	shopMsg.Text = text
	shopMsg:FindFirstChildOfClass("UIStroke").Color = good and C.good or C.bad
end

local haveText = {}
local busy = false
local shopMode = "market" -- "market" = 슈퍼 계산대, "phone" = 전화 주문 (배달비)
for i, ing in ipairs(G.Ingredients) do
	local row = UI.card({ Name = ing.id, LayoutOrder = i, Size = UDim2.new(1, 0, 0, 72), ZIndex = 13, Parent = grid })
	local iconBox = new("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0), Size = UDim2.fromOffset(56, 56), BackgroundColor3 = C.tan, ZIndex = 14, Parent = row }, { UI.corner(12), UI.stroke(C.line, 2) })
	UI.ingredientIcon(ing, iconBox, 32, 15)
	label({ Text = ing.name, Position = UDim2.fromOffset(72, 10), Size = UDim2.new(1, -560, 0, 26), TextSize = 21, TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 14, Parent = row })
	haveText[ing.id] = label({ Text = "보유 0", Position = UDim2.fromOffset(72, 36), Size = UDim2.new(1, -560, 0, 30), TextSize = 16, FontFace = UI.F.bold, TextColor3 = C.soft, TextScaled = true, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 14, Parent = row })
	new("UITextSizeConstraint", { MaxTextSize = 16, MinTextSize = 10, Parent = haveText[ing.id] })
	-- 오른쪽에 묶음 버튼 3개 (폰에서 누르기 쉽게 넓게: 150 × 56)
	local btnRow = new("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(3 * 150 + 2 * 8, 56), BackgroundTransparency = 1, ZIndex = 14, Parent = row }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	for k, packs in ipairs(BUY_PACKS) do
		local units = ing.pack * packs
		local price = ing.price * packs
		local b = UI.button({ Name = string.format("Buy_%s_%d", ing.id, units), Text = "", Color = k == 1 and C.yellow or (k == 2 and C.green or C.cyan), LayoutOrder = k, Size = UDim2.fromOffset(150, 56), ZIndex = 15, Parent = btnRow })
		-- 위: 몇 회분 / 아래: 가격 "750원" (D78: 동전 그림 없음)
		UI.text({ Text = string.format("%d%s", units, ing.id == "coal" and "장" or "회분"), Position = UDim2.fromOffset(0, 3), Size = UDim2.new(1, 0, 0, 20), TextSize = 16, TextColor3 = C.white, Outline = UI.darker(b:GetAttribute("Color"), 0.45), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 18, Parent = b.Face })
		local priceL = UI.text({ Text = UI.won(price), FontFace = UI.F.round, TextXAlignment = Enum.TextXAlignment.Center, TextScaled = true, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 35), Size = UDim2.new(1, -12, 0, 22), TextSize = 19, TextColor3 = C.white, Outline = UI.darker(b:GetAttribute("Color"), 0.45), ZIndex = 18, Parent = b.Face })
		new("UITextSizeConstraint", { MaxTextSize = 19, Parent = priceL })
		local info = { button = b, base = price, price = price, label = priceL, id = ing.id, units = units }
		table.insert(buyButtons, info)
		b.Activated:Connect(function()
			if busy or not b:GetAttribute("Enabled") then
				return
			end
			busy = true
			local phone = shopMode == "phone"
			local ok, res = pcall(function()
				if phone then
					return Remotes:WaitForChild("MarketPhone", 2):InvokeServer(ing.id, packs)
				end
				return Remotes.BuyIngredient:InvokeServer(ing.id, packs)
			end)
			if ok and type(res) == "table" and res.ok then
				UI.coinSound()
				local unit = ing.id == "coal" and "장" or "회분"
				if phone then
					local wait = res.at and math.max(0, math.floor(res.at - workspace:GetServerTimeNow() + 0.5)) or nil
					setMsg(string.format("%s %d%s 주문했어요 (-%s)%s", ing.name, res.amount or units, unit, UI.won(res.cost or info.price), wait and string.format(" · %d초 뒤 배달", wait) or ""), true)
				elseif res.bag then
					setMsg(string.format("%s %d%s 봉지에 담았어요 (-%s) · 가게에 가져가면 정리돼요", ing.name, units, unit, UI.won(info.price)), true)
				else
					setMsg(res.msg or string.format("%s %d%s을 샀어요 (-%s)", ing.name, units, unit, UI.won(info.price)), true)
				end
			else
				setMsg((ok and type(res) == "table" and res.reason) or "살 수 없어요", false)
			end
			busy = false
		end)
	end
end

---------------------------------------------------------------- 도구 칸 (D77, 묶음 1214): 슈퍼 계산대 장보기 창 맨 위 "🧰 도구" 줄
-- 누름판 → 모양틀 기본 묶음(Common 6종). 한 번 사면 계속 씀. 전화 주문 창에서는 숨김.
-- 서버: PlayerState.tools = { presser = bool, cutters = bool } (없으면 이 줄을 안 보임 = 서버 준비 전),
--       사기 = Remotes.GrowthAction:InvokeServer("buyTool", id) → { ok, reason }. 값 = G.Tools[id].price
local TOOLS = G.Tools or { presser = { price = 1000 }, cutters = { price = 3750, needs = "presser" } }
local TOOL_LIST = {
	{ id = "presser", icon = "🥞", name = "누름판", desc = "납작하게 눌러 민짜 달고나를 만들어요" },
	{ id = "cutters", icon = "⭐", name = "모양틀 기본 묶음", desc = "원·네모·세모·뼈다귀·초승달·물방울 6종" },
}
local toolRow = new("Frame", { Name = "Tools", LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 108), BackgroundTransparency = 1, Visible = false, ZIndex = 13, Parent = grid }, {
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
})
local toolCards = {}
for i, t in ipairs(TOOL_LIST) do
	local card = UI.card({ Name = "Tool_" .. t.id, LayoutOrder = i, Size = UDim2.new(0.5, -4, 1, 0), BackgroundColor3 = Color3.fromRGB(255, 236, 200), ZIndex = 13, Parent = toolRow })
	local iconBox = new("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 8, 0.5, 0), Size = UDim2.fromOffset(60, 60), BackgroundColor3 = C.tan, ZIndex = 14, Parent = card }, { UI.corner(12), UI.stroke(C.line, 2) })
	UI.text({ Text = t.icon, TextSize = 34, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 15, Parent = iconBox })
	label({ Text = "🧰 " .. t.name, Position = UDim2.fromOffset(76, 8), Size = UDim2.new(1, -84, 0, 26), TextSize = 20, TextScaled = true, ZIndex = 14, Parent = card })
	local desc = label({ Text = t.desc, Position = UDim2.fromOffset(76, 34), Size = UDim2.new(1, -84, 0, 20), TextSize = 14, FontFace = UI.F.bold, TextColor3 = C.soft, TextScaled = true, ZIndex = 14, Parent = card })
	new("UITextSizeConstraint", { MaxTextSize = 14, Parent = desc })
	local b = UI.button({ Name = "BuyTool_" .. t.id, Text = UI.won((TOOLS[t.id] or {}).price or 0), Color = C.yellow, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 76, 1, -8), Size = UDim2.new(1, -84, 0, 42), TextSize = 18, ZIndex = 15, Parent = card })
	toolCards[t.id] = { card = card, button = b }
	b.Activated:Connect(function()
		if busy or not b:GetAttribute("Enabled") then
			return
		end
		busy = true
		local ok, res = pcall(function()
			return Remotes:WaitForChild("GrowthAction", 2):InvokeServer("buyTool", t.id)
		end)
		if ok and type(res) == "table" and res.ok then
			UI.coinSound()
			setMsg(string.format("%s을(를) 샀어요! (-%s)", t.name, UI.won((TOOLS[t.id] or {}).price or 0)), true)
		else
			setMsg((ok and type(res) == "table" and (res.reason or res.msg)) or "살 수 없어요", false)
		end
		busy = false
	end)
end

local function refreshTools()
	local tools = state and state.tools
	toolRow.Visible = shopMode == "market" and type(tools) == "table"
	if not toolRow.Visible then
		return
	end
	for _, t in ipairs(TOOL_LIST) do
		local info = TOOLS[t.id] or {}
		local price = info.price or 0
		local owned = tools[t.id] == true
		local needOk = not info.needs or tools[info.needs] == true
		local text = owned and "✓ 가지고 있어요" or (not needOk and "🔒 누름판 먼저") or UI.won(price)
		UI.setButton(toolCards[t.id].button, { Text = text, Enabled = not owned and needOk and (state.coins or 0) >= price })
	end
end

local function refreshButtons()
	refreshTools()
	for _, info in ipairs(buyButtons) do
		info.price = shopMode == "phone" and math.ceil(info.base * (1 + PHONE_FEE)) or info.base
		info.label.Text = UI.won(info.price)
		-- 보관 한도 (D57 냉장고·서랍장): 넘치게 사는 묶음은 끔
		local have = state and state.ingredients and state.ingredients[info.id] or 0
		local cap = state and state.ingredientMax and state.ingredientMax[info.id] or G.IngredientMax
		local afford = state ~= nil and state.coins >= info.price and have + info.units <= cap
		UI.setButton(info.button, { Enabled = afford })
	end
end

-- 상점 창 열기: mode = "market"(슈퍼 계산대) | "phone"(전화 주문)
local function openShopMode(mode)
	shopMode = mode
	local title = shop:FindFirstChild("Title")
	local t = title and title:FindFirstChild("Text")
	if t then
		t.Text = mode == "phone" and string.format("📞 전화 주문 (배달비 %d%%)", math.floor(PHONE_FEE * 100 + 0.5)) or "🏪 골목 슈퍼 · 장보기"
	end
	shopMsg.Text = ""
	refreshButtons()
	shop.Visible = true
end
local function hasPhone()
	return state ~= nil and (state.level or 0) >= PHONE_LEVEL
end
-- 슈퍼 길 안내 (MarketClient의 Guide BindableEvent: true 켜기 / false 끄기 / nil 바꾸기)
local function guide(on)
	local mc = script.Parent:FindFirstChild("MarketClient")
	local ev = mc and mc:FindFirstChild("Guide")
	if ev then
		ev:Fire(on)
	end
end
phoneBtn.Activated:Connect(function()
	if shop.Visible and shopMode == "phone" then
		shop.Visible = false
	else
		openShopMode("phone")
	end
end)
-- 슈퍼 계산대 [장보기] (MarketClient가 부름)
local openMarket = Instance.new("BindableEvent")
openMarket.Name = "OpenMarket"
openMarket.Parent = script
openMarket.Event:Connect(function(mode)
	openShopMode(mode or "market")
end)
-- 다른 스크립트(제작 화면)가 재료가 없을 때 부름: OpenShop:Fire(재료 id)
-- D54: 전화가 있으면(Lv10~) 전화 주문 창, 없으면 슈퍼 길 안내 + 알림
local openShop = Instance.new("BindableEvent")
openShop.Name = "OpenShop"
openShop.Parent = script
openShop.Event:Connect(function(id)
	local ing = nil
	for _, x in ipairs(G.Ingredients) do
		if x.id == id then
			ing = x
		end
	end
	if hasPhone() then
		openShopMode("phone")
		setMsg(ing and (ing.name .. "이(가) 없어요. 전화로 주문하세요!") or "", false)
	else
		guide(true)
		local toastEv = script:FindFirstChild("Toast")
		if toastEv and ing then
			toastEv:Fire(ing.name .. "이(가) 없어요 · 슈퍼에 가서 사 와요")
		end
	end
end)
closeBtn.Activated:Connect(function()
	shop.Visible = false
end)

---------------------------------------------------------------- 알림 (가운데 위, 제작 중엔 아래 — 제작 안내 문구와 겹치지 않게)
local toast = UI.card({
	Name = "Toast",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 74),
	Size = UDim2.fromOffset(300, 44), -- 1246 시험: 자동 크기(AutomaticSize)는 늘어난 그림 조각과 서로 밀어내 너비가 고장 → toastFit이 직접 정함
	Visible = false,
	ZIndex = 20,
	Parent = root,
})
-- 1240 사용자 "ui 참고해서 첨부한 파일로 교체": 알림 = 확성기 든 알바생 + 크림 구름 띠 그림 (판 색·테두리 없이 그림만)
-- 1241 사용자 "알림 ui 변경": 확성기 알바생 + 갈색 테두리 크림 알약 띠, 그림 1000×254 (가장자리 잡티 지움). 9칸 자르기: 왼쪽 300px(알바생·확성기)·오른쪽 110px(둥근 끝)은 그대로, 가운데 띠만 글 길이만큼 늘어남
toast.BackgroundTransparency = 1
toast:FindFirstChildOfClass("UIStroke"):Destroy()
-- 1246 사용자 "수정"(폰 사진): 9칸 자르기(SliceScale)는 폰에서 창 배율(UIScale)과 어긋나 위아래 칸이 띠 높이보다 커져서
-- 알바생 모자·얼굴이 잘리고 찌그러졌음 → 자르기 대신 같은 그림(1000×254)을 세 조각으로 잘라 붙임:
--   왼쪽 0~330px(알바생·확성기)·오른쪽 890~1000px(둥근 끝)은 높이에 맞춘 원래 비율, 가운데 330~890px(무늬 없는 띠)만 가로로 늘어남
local TOAST_IMG = "rbxassetid://124067328374103"
local TOAST_IMG_H, TOAST_L, TOAST_R = 254, 330, 110
local toastImg = new("Frame", { Name = "Banner", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 20, Parent = toast })
local function toastPiece(name, x, w)
	return new("ImageLabel", {
		Name = name,
		Image = TOAST_IMG,
		ImageRectOffset = Vector2.new(x, 0),
		ImageRectSize = Vector2.new(w, TOAST_IMG_H),
		ScaleType = Enum.ScaleType.Stretch,
		BackgroundTransparency = 1,
		ZIndex = 20,
		Parent = toastImg,
	})
end
local toastLeft = toastPiece("Left", 0, TOAST_L)
local toastMid = toastPiece("Mid", TOAST_L, 1000 - TOAST_L - TOAST_R)
local toastRight = toastPiece("Right", 1000 - TOAST_R, TOAST_R)
toastRight.AnchorPoint = Vector2.new(1, 0)
toastRight.Position = UDim2.fromScale(1, 0)
local toastPad = new("UIPadding", { Parent = toast })
local function toastLook(h) -- h = 알림 높이: 그림 비율에 맞춰 조각 너비·글 자리(크림 띠 안)를 정함
	local k = h / TOAST_IMG_H
	local lw, rw = math.floor(TOAST_L * k + 0.5), math.floor(TOAST_R * k + 0.5)
	toast.Size = UDim2.fromOffset(toast.Size.X.Offset, h)
	toastLeft.Size = UDim2.new(0, lw, 1, 0)
	toastMid.Position = UDim2.fromOffset(lw, 0)
	toastMid.Size = UDim2.new(1, -lw - rw, 1, 0)
	toastRight.Size = UDim2.new(0, rw, 1, 0)
	toastPad.PaddingLeft = UDim.new(0, math.floor(285 * k)) -- 확성기 끝(그림 x 약 275) 오른쪽부터 글
	toastPad.PaddingRight = UDim.new(0, math.floor(95 * k))
	toastPad.PaddingTop = UDim.new(0, math.floor(92 * k)) -- 크림 띠 안쪽 = 그림 y 약 88~238
	toastPad.PaddingBottom = UDim.new(0, math.floor(18 * k))
	-- 1240 시험: 그림도 Toast 안이라 UIPadding이 걸려 글 자리만큼 줄었음 → 패딩만큼 밖으로 늘려 Toast 전체를 덮게
	local L, R = toastPad.PaddingLeft.Offset, toastPad.PaddingRight.Offset
	local T, B = toastPad.PaddingTop.Offset, toastPad.PaddingBottom.Offset
	toastImg.Position = UDim2.fromOffset(-L, -T)
	toastImg.Size = UDim2.new(1, L + R, 1, T + B)
end
local toastScale = fit(toast, 600, 64) -- 알림 글씨는 창 배율 (읽혀야 함)
local toastText = label({ Text = "", TextSize = 19, TextColor3 = C.ink, Size = UDim2.fromScale(1, 1), TextScaled = true, ZIndex = 21, Parent = toast })
local toastTextMax = new("UITextSizeConstraint", { MaxTextSize = 19, MinTextSize = 9, Parent = toastText })
-- 너비 = 글 너비(TextService로 잼, 배율 없는 단위) + 좌우 패딩(알바생 몫 + 둥근 끝). 화면 폭을 넘으면 화면 안으로 줄이고 글씨는 그 안에 맞춰 작아짐
local TextService = game:GetService("TextService")
-- 1247 사용자 "막아 줘": 만드는 중 긴 알림이 가운데 고르기 창([포장하기])을 덮음 → 만드는 중에만 최대 너비 =
-- 화면 오른쪽 끝(−10)부터 고르기 창 오른쪽 끝(+8 여유)까지, 그리고 화면 오른쪽 절반 안. 화면 픽셀로 돌려줌, 평소엔 nil
local function toastMakingCap()
	local ms = playerGui:FindFirstChild("MakingScreen")
	if not (ms and ms:IsA("ScreenGui") and ms.Enabled) then
		return nil
	end
	local sw = root.AbsoluteSize.X
	local mroot = ms:FindFirstChild("Root")
	local ask = mroot and mroot:FindFirstChild("Ask")
	local edge
	if ask and ask:IsA("GuiObject") and ask.AbsoluteSize.X > 0 then
		edge = ask.AbsolutePosition.X + ask.AbsoluteSize.X -- 고르기 창이 한 번이라도 만들어졌으면 실제 자리
	else
		local sc = mroot and mroot:FindFirstChildOfClass("UIScale")
		edge = sw / 2 + 240 * (sc and sc.Scale or 1) -- 아직 없으면 Making/Ui 고르기 창 (PC 480 · 폰 400) 반 폭으로 어림
	end
	return math.max(math.min(sw - 10 - (edge + 8), sw / 2 - 10), 0)
end
local toastFitSeq = 0
local function toastFit()
	toastFitSeq += 1
	local my = toastFitSeq
	local size = toastText:GetAttribute("BaseSize") or 19
	toastTextMax.MaxTextSize = size
	local tw = size * utf8.len(toastText.Text or "") -- 잼이 실패할 때 어림
	local ok, v = pcall(function()
		local params = Instance.new("GetTextBoundsParams")
		params.Text = toastText.Text
		params.Font = toastText.FontFace
		params.Size = size
		params.Width = 100000
		return TextService:GetTextBoundsAsync(params)
	end)
	if my ~= toastFitSeq then
		return -- 그사이 새 알림
	end
	if ok and typeof(v) == "Vector2" then
		tw = v.X
	end
	local pad = toastPad.PaddingLeft.Offset + toastPad.PaddingRight.Offset
	local k = math.max(toastScale.Scale, 0.1)
	local maxW = math.max(root.AbsoluteSize.X / k - 24, pad + 40) -- 화면 안 (양쪽 여유)
	local capPx = toastMakingCap()
	if capPx then
		maxW = math.max(math.min(maxW, capPx / k), pad + 60)
	end
	local want = tw + 6 + pad
	-- 1247: 한 줄에 안 들어가면 두 줄로 (글씨는 TextScaled로 띠 안에 맞춰 작아짐, 그림 비율은 그대로)
	toastText.TextWrapped = capPx ~= nil and want > maxW
	toastText.TextScaled = true -- 1247 시험: TextWrapped를 넣으면 엔진이 TextScaled를 끔 → 다시 켬 (안 켜면 폰에서 3~4줄로 띠 밖에 넘침)
	toast.Size = UDim2.fromOffset(math.floor(math.min(want, maxW)), toast.Size.Y.Offset)
end
toastText:SetAttribute("BaseSize", 19)
toastLook(64)
local toastSeq = 0
local function showToast(text)
	toastSeq += 1
	local my = toastSeq
	toastText.Text = text
	task.spawn(toastFit)
	toast.Visible = true
	task.delay(3, function()
		if toastSeq == my then
			toast.Visible = false
		end
	end)
end
-- 다른 스크립트가 알림을 띄울 때: Hud.Toast:Fire(글)
local toastEv = Instance.new("BindableEvent")
toastEv.Name = "Toast"
toastEv.Parent = script
toastEv.Event:Connect(showToast)

---------------------------------------------------------------- 상태 반영
local shownCoins = 0
local function apply(s)
	if type(s) ~= "table" then
		return
	end
	local prev = state
	state = s
	-- 코인은 숫자가 올라가는 느낌으로
	local from = shownCoins
	local to = s.coins
	local v = Instance.new("NumberValue")
	v.Value = from
	v.Changed:Connect(function(x)
		coinText.Text = UI.won(x)
	end)
	TweenService:Create(v, TweenInfo.new(prev and 0.4 or 0), { Value = to }):Play()
	task.delay(0.5, function()
		v:Destroy()
		coinText.Text = UI.won(to)
	end)
	shownCoins = to

	levelText.Text = tostring(s.level)
	if s.expToNext and s.expToNext > 0 then
		expText.Text = string.format("%d / %d", s.exp, s.expToNext)
		expFill:TweenSize(UDim2.fromScale(math.clamp(s.exp / s.expToNext, 0, 1), 1), Enum.EasingDirection.Out, Enum.EasingStyle.Quad, 0.3, true)
	else
		expText.Text = "MAX"
		expFill.Size = UDim2.fromScale(1, 1)
	end
	local shownIng = 0
	for _, ing in ipairs(G.Ingredients) do
		local n = s.ingredients and s.ingredients[ing.id] or 0
		local cell = ingText[ing.id].Parent
		cell.Visible = n > 0 or (s.level or 1) >= (dessertLevel[ing.id] or 0)
		if cell.Visible then
			shownIng += 1
		end
		ingText[ing.id].Text = ingPrefix(ing) .. n
		ingText[ing.id].TextColor3 = n > 0 and C.ink or C.bad
		-- 보관 한도 안내 (D57): 냉장고·서랍장이 꽉 차면 "보관 한도 · 냉장고를 키워요"
		local cap = s.ingredientMax and s.ingredientMax[ing.id] or G.IngredientMax
		local full = n + ing.pack > cap
		local where = (G.storageGroupOf and G.storageGroupOf(ing.id) or (ing.id == "sugar" or ing.id == "soda") and "fridge" or "drawer") == "fridge" and "냉장고" or "서랍장"
		haveText[ing.id].Text = full and string.format("보유 %d / %d · 보관 한도! %s를 키워요", n, cap, where) or string.format("보유 %d / %d", n, cap)
		haveText[ing.id].TextColor3 = full and C.bad or (n > 0 and C.soft or C.bad)
	end
	stockText.Text = string.format("%d/%d", s.stock or 0, s.stockMax or G.StockMax)
	-- 가방 !: 보이는 재료 중 0개가 있으면
	local empty = false
	for _, ing in ipairs(G.Ingredients) do
		local cell = ingText[ing.id].Parent
		if cell.Visible and (s.ingredients and s.ingredients[ing.id] or 0) <= 0 then
			empty = true
		end
	end
	bagBadge.Visible = empty
	plotText.Text = s.plot and string.format("%d번 달고나 가게", s.plot) or "달고나 가게"
	saveWarn.Visible = s.saving == false
	phoneSlot.Visible = (s.level or 0) >= PHONE_LEVEL
	refreshButtons()
end

Remotes:WaitForChild("PlayerState").OnClientEvent:Connect(apply)
Remotes:WaitForChild("Notify").OnClientEvent:Connect(showToast)
task.spawn(function()
	local ok, s = pcall(function()
		return Remotes:WaitForChild("GetPlayerState"):InvokeServer()
	end)
	if ok and s and not state then
		apply(s)
	end
end)

-- 제작 화면이 켜져 있으면 HUD·상점을 숨김
local function watchMaking(screen)
	local function sync()
		panel.Visible = not screen.Enabled
		menu.Visible = not screen.Enabled
		-- 1246 사용자 "수정"(폰 사진): 완성 창 위(1237 자리)는 보상 알림("우산 · 처음 만듦")과 완성 창 사이에 끼어 겹침 →
		-- 만드는 동안엔 화면 오른쪽 아래 구석 (완성 창·보상 알림·단계 줄·버튼은 가운데라 안 가림, 제작 중엔 점프 버튼도 숨김)
		toast.AnchorPoint = screen.Enabled and Vector2.new(1, 1) or Vector2.new(0.5, 0)
		toast.Position = screen.Enabled and UDim2.new(1, -10, 1, -12) or UDim2.new(0.5, 0, 0, 74)
		toastText.TextSize = screen.Enabled and 15 or 19
		toastText:SetAttribute("BaseSize", toastText.TextSize)
		toastLook(screen.Enabled and 50 or 64) -- 1240: 알림 그림 (만드는 중엔 조금 작게)
		task.spawn(toastFit)
		if screen.Enabled then
			shop.Visible = false
		end
	end
	screen:GetPropertyChangedSignal("Enabled"):Connect(sync)
	sync()
end
local making = playerGui:FindFirstChild("MakingScreen")
if making then
	watchMaking(making)
else
	playerGui.ChildAdded:Connect(function(c)
		if c.Name == "MakingScreen" and c:IsA("ScreenGui") then
			watchMaking(c)
		end
	end)
end
