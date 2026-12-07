-- 첫 60초 안내 화면 (21번, 2026-11-22). 서버 TutorialService가 플레이어 속성 Tutorial(단계, 0 = 없음)을 정함
--  - (2026-11-25부터 안 씀) 할아버지 NPC — 사용자 "할아버지 삭제하고 그냥 텍스트랑 화살표로만 안내"
--  - 아래 안내 판 (제작 화면 위에도 보이게 DisplayOrder 높게): 할아버지 말 + 단계 n/6 + 건너뛰기
--  - 가리킬 곳: 작업대·진열대는 빛나는 테두리(Highlight) + 위에서 통통 튀는 화살표, 상점 버튼은 화면 화살표
--  - 알림: 작업대에 가까이 가면 "near", 상점 창을 열면 "shop", 건너뛰기 "skip" → Remotes.Tutorial

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local G = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GrowthConfig"))
local T = G.Tutorial
-- 안내 글은 스토리 세션 StoryText.Tutorial (2026-12-03 사용자 결정: 할아버지 말투 "~단다" 빼고 "~해 보세요" 안내 말투).
-- 단계 순서·대상은 GrowthConfig.Tutorial 그대로, 글만 같은 key로 StoryText에서 (없으면 GrowthConfig 글)
local StoryOk, Story = pcall(function()
	return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("StoryText", 5))
end)
local STORY = StoryOk and type(Story) == "table" and Story.Tutorial or nil
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local remote = Remotes:WaitForChild("Tutorial")

local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local S = touch and 0.85 or 1
-- 2026-11-23 새 스타일(shared/UiStyle): 크림 말풍선 판 + 나무 테두리, 이름은 나무 리본, 할아버지 얼굴은 동그란 액자
local UI = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiStyle"))
local CREAM = UI.C.cream
local BROWN = UI.C.ink
local CARAMEL = UI.C.woodLight
local GLOW = Color3.fromRGB(255, 214, 90)
local PANEL_W, PANEL_H = 580, 104 -- 폰에서도 글씨가 읽히게 (예전 520x92)

---------------------------------------------------------------- 화면 판

local gui = Instance.new("ScreenGui")
gui.Name = "Tutorial"
gui.ResetOnSpawn = false
gui.DisplayOrder = 50 -- 제작 화면(MakingScreen) 위
gui.Enabled = false
gui.Parent = playerGui

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 1)
panel.Position = UDim2.new(0.5, 0, 1, -16 * S)
panel.Size = UDim2.fromOffset(PANEL_W * S, PANEL_H * S)
panel.BackgroundColor3 = CREAM
panel.BackgroundTransparency = UI.PANEL_GLASS or 0 -- 1218: 안내 판은 창이라 불투명 (버튼만 반투명)
panel.Parent = gui
do
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 18)
	c.Parent = panel
	-- 1225 사용자: 튜토리얼 판 테두리 삭제
end
-- 할아버지 얼굴: 판 왼쪽에 걸친 동그란 나무 액자
local faceRing = Instance.new("Frame")
faceRing.AnchorPoint = Vector2.new(0, 0.5)
faceRing.Position = UDim2.new(0, 10 * S, 0.5, 0)
faceRing.Size = UDim2.fromOffset(70 * S, 70 * S)
faceRing.BackgroundColor3 = UI.C.tan
faceRing.Parent = panel
UI.corner("round").Parent = faceRing
UI.stroke(UI.C.woodDark, 3).Parent = faceRing
local face = Instance.new("TextLabel")
face.BackgroundTransparency = 1
face.Position = UDim2.fromScale(0.12, 0.12)
face.Size = UDim2.fromScale(0.76, 0.76)
face.Text = "👴"
face.TextScaled = true
face.Parent = faceRing
faceRing.Visible = false -- 2026-11-25: 할아버지 없이 글씨·화살표로만 안내
-- 이름: 판 위 모서리에 걸친 나무 리본
local title = Instance.new("TextLabel")
title.AnchorPoint = Vector2.new(0, 0.5)
title.Position = UDim2.fromOffset(88 * S, 0)
title.Size = UDim2.fromOffset(0, 26 * S)
title.AutomaticSize = Enum.AutomaticSize.X
title.BackgroundColor3 = UI.C.wood
title.FontFace = UI.F.heavy
title.TextSize = 16 * S
title.TextColor3 = UI.C.cream
title.Text = "달고나 할아버지"
title.Visible = false -- 2026-11-25: 할아버지 없이 (이름 리본도 숨김)
title.Parent = panel
UI.corner(8).Parent = title
UI.stroke(UI.C.woodDark, 2.5).Parent = title
UI.stroke(UI.C.woodDark, 1.8, true).Parent = title
do
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 12 * S)
	pad.PaddingRight = UDim.new(0, 12 * S)
	pad.Parent = title
end
local body = Instance.new("TextLabel")
body.BackgroundTransparency = 1
body.Position = UDim2.fromOffset(92 * S, 18 * S)
body.Size = UDim2.new(1, -210 * S, 1, -24 * S)
body.FontFace = UI.F.heavy
body.TextSize = 18 * S
body.TextColor3 = BROWN
body.TextWrapped = true
body.TextXAlignment = Enum.TextXAlignment.Left
body.TextYAlignment = Enum.TextYAlignment.Top
body.Parent = panel
local count = Instance.new("TextLabel")
count.BackgroundTransparency = 1
count.AnchorPoint = Vector2.new(1, 0)
count.Position = UDim2.new(1, -12 * S, 0, 8 * S)
count.Size = UDim2.fromOffset(90 * S, 20 * S)
count.FontFace = UI.F.round
count.TextSize = 15 * S
count.TextColor3 = UI.C.soft
count.TextXAlignment = Enum.TextXAlignment.Right
count.Parent = panel
local skip = Instance.new("TextButton")
skip.AnchorPoint = Vector2.new(1, 1)
skip.Position = UDim2.new(1, -12 * S, 1, -10 * S)
skip.Size = UDim2.fromOffset(104 * S, 44 * S)
skip.BackgroundColor3 = UI.C.grey
skip.FontFace = UI.F.heavy
skip.TextSize = 16 * S
skip.TextColor3 = Color3.new(1, 1, 1)
skip.Text = "건너뛰기"
skip.Parent = panel
do
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 12)
	c.Parent = skip
	UI.stroke(UI.C.woodDark, 2.5).Parent = skip
	UI.stroke(UI.darker(UI.C.grey, 0.45), 1.8, true).Parent = skip
	UI.gloss(0.2).Parent = skip
end

-- 상점 버튼을 가리키는 화면 화살표
local uiArrow = Instance.new("TextLabel")
uiArrow.BackgroundTransparency = 1
uiArrow.Size = UDim2.fromOffset(40 * S, 40 * S)
uiArrow.AnchorPoint = Vector2.new(0.5, 0)
uiArrow.FontFace = UI.F.heavy
uiArrow.TextScaled = true
uiArrow.TextColor3 = GLOW
uiArrow.TextStrokeTransparency = 0.2
uiArrow.Text = "⬆"
uiArrow.Visible = false
uiArrow.Parent = gui

---------------------------------------------------------------- 할아버지 NPC (내 화면에만)

local function myPlot()
	local idx = player:GetAttribute("PlotIndex")
	local plots = workspace:FindFirstChild("ShopPlots")
	return idx and plots and plots:FindFirstChild("Plot" .. idx) or nil
end

local npc = nil
local npcBubble = nil

local function buildNpc()
	local plot = myPlot()
	local entry = plot and plot:FindFirstChild("Entry")
	if not entry then
		return
	end
	-- 입구 옆 (골목 쪽을 봄): 입구에서 부지 오른쪽으로 3칸
	local floor = plot:FindFirstChild("Floor")
	local toward = floor and (entry.Position - floor.Position) or Vector3.new(0, 0, -1)
	toward = Vector3.new(toward.X, 0, toward.Z).Unit
	local side = toward:Cross(Vector3.yAxis).Unit
	local base = entry.Position + side * 3.5 + Vector3.new(0, entry.Size.Y / 2, 0)
	local cf = CFrame.lookAt(base, base + toward)
	local m = Instance.new("Model")
	m.Name = "TutorialGrandpa"
	local function p(name, size, off, color, shape)
		local x = Instance.new("Part")
		x.Name = name
		x.Anchored = true
		x.CanCollide = false
		x.CanQuery = false
		x.CanTouch = false
		x.Size = size
		x.CFrame = cf * off
		x.Color = color
		x.Material = Enum.Material.SmoothPlastic
		if shape then
			x.Shape = shape
		end
		x.Parent = m
		return x
	end
	p("Legs", Vector3.new(0.9, 1.1, 0.5), CFrame.new(0, 0.55, 0), Color3.fromRGB(90, 80, 70))
	p("Body", Vector3.new(1.4, 1.4, 0.9), CFrame.new(0, 1.8, 0), Color3.fromRGB(150, 110, 80)) -- 조끼
	local head = p("Head", Vector3.new(1.3, 1.3, 1.3), CFrame.new(0, 3.1, 0), Color3.fromRGB(240, 205, 175), Enum.PartType.Ball)
	p("Hair", Vector3.new(1.4, 0.5, 1.4), CFrame.new(0, 3.55, 0.12), Color3.fromRGB(235, 235, 235), Enum.PartType.Ball)
	p("Beard", Vector3.new(0.9, 0.6, 0.4), CFrame.new(0, 2.75, -0.5), Color3.fromRGB(245, 245, 245), Enum.PartType.Ball)
	p("EyeL", Vector3.new(0.14, 0.12, 0.06), CFrame.new(-0.24, 3.18, -0.63), Color3.fromRGB(30, 25, 25))
	p("EyeR", Vector3.new(0.14, 0.12, 0.06), CFrame.new(0.24, 3.18, -0.63), Color3.fromRGB(30, 25, 25))
	p("Cane", Vector3.new(0.15, 2.4, 0.15), CFrame.new(0.95, 1.2, -0.3), Color3.fromRGB(120, 80, 50))
	local bb = Instance.new("BillboardGui")
	bb.Name = "Bubble"
	bb.Size = UDim2.fromOffset(240, 70)
	bb.StudsOffset = Vector3.new(0, 2.2, 0)
	bb.MaxDistance = 120
	bb.AlwaysOnTop = true
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundColor3 = CREAM
	t.TextColor3 = BROWN
	t.FontFace = UI.F.heavy
	UI.stroke(UI.C.woodDark, 3).Parent = t
	t.TextScaled = true
	t.TextWrapped = true
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.25, 0)
	c.Parent = t
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 4)
	pad.Parent = t
	t.Parent = bb
	bb.Parent = head
	m.Parent = workspace
	npc = m
	npcBubble = t
end

---------------------------------------------------------------- 가리키기 (빛나는 테두리 + 통통 튀는 화살표)

local highlight = Instance.new("Highlight")
highlight.Name = "TutorialGlow"
highlight.FillColor = GLOW
highlight.FillTransparency = 0.75
highlight.OutlineColor = GLOW
highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
highlight.Enabled = false
highlight.Parent = workspace.CurrentCamera -- 내 화면에만, Adornee로 가리킴

local arrow = Instance.new("BillboardGui")
arrow.Name = "TutorialArrow"
arrow.Size = UDim2.fromOffset(60, 60)
arrow.AlwaysOnTop = true
arrow.Enabled = false
arrow.Parent = gui
local arrowText = Instance.new("TextLabel")
arrowText.BackgroundTransparency = 1
arrowText.Size = UDim2.fromScale(1, 1)
arrowText.FontFace = UI.F.heavy
arrowText.TextScaled = true
arrowText.TextColor3 = GLOW
arrowText.TextStrokeTransparency = 0.2
arrowText.Text = "⬇"
arrowText.Parent = arrow

-- 1224: 슈퍼 버튼이 없어져서(사용자 "슈퍼로 가는 버튼 없어도 돼") 슈퍼를 직접 가리킴 = 골목 슈퍼 문(MarketDoor, 없으면 MarketSpot)
local function marketDoor()
	-- 1258 마을로 옮기기: 마을 슈퍼(VillageShops.VillageMarket)가 먼저, 없으면 골목 슈퍼
	local vs = workspace:FindFirstChild("VillageShops")
	local m = vs and vs:FindFirstChild("VillageMarket")
	if not m then
		local alley = workspace:FindFirstChild("Alley")
		m = alley and alley:FindFirstChild("AlleyMarket")
	end
	local p = m and (m:FindFirstChild("MarketDoor", true) or m:FindFirstChild("Mk_Pt_Door", true) or m:FindFirstChild("MarketSpot", true))
	return p and p:IsA("BasePart") and p or nil
end

local function targetInstance(key)
	if key == "market" or key == "shopButton" then
		return marketDoor()
	end
	local plot = myPlot()
	if not plot then
		return nil
	end
	if key == "workstation" then
		return plot:FindFirstChild("Workstation")
	elseif key == "shelf" then
		return plot:FindFirstChild("DisplayShelf")
	end
	return nil
end

local function shopButton()
	local hud = playerGui:FindFirstChild("ShopHud")
	-- 1218: 오른쪽 [슈퍼 가기] 버튼이 없어져서 돈 옆 [+] (누르면 슈퍼 길 안내)
	return hud and (hud:FindFirstChild("ShopButton", true) or hud:FindFirstChild("Plus", true)) or nil
end

---------------------------------------------------------------- 단계 보여 주기

local current = 0
local makeStep = false
local plateStep -- 아래에서 정함 (철판 화면인지)
local shownFold = false -- 지금 판이 접힌 모양인지 (돈이 모이면 다시 그림)

-- 3단계 작은 판 자리: 평소 아래 가운데, 도안 고르기 창(picker)이 있으면 그 창 위 빈 곳에 (높이도 빈 곳에 맞춤)
-- 1214: 철판 화면(붓기·누르기)이면 오른쪽 위 구석에 작게 (아래 가운데 판이 철판 아래 끝을 가렸음). picker = "plate"
local function placeMakePanel(picker)
	local mp = T.makePanel
	local w = math.min(mp.width * S, gui.AbsoluteSize.X * mp.maxWidthScale)
	local h = mp.height * S
	if picker == "plate" then
		w = math.min(300 * S, gui.AbsoluteSize.X * 0.24)
		h = 56 * S
		panel.AnchorPoint = Vector2.new(1, 0)
		panel.Position = UDim2.new(1, -8, 0, 8)
		panel.Size = UDim2.fromOffset(w, h)
		body.TextSize = 12 * S
		body.Position = UDim2.fromOffset(10 * S, 4)
		body.Size = UDim2.new(1, -20 * S, 1, -8)
		count.Visible = false
		return
	end
	if picker then
		local top = picker.AbsolutePosition.Y - gui.AbsolutePosition.Y
		local free = top - 8
		if free >= 34 then
			h = math.min(h, free - 4)
			w = math.min(mp.width * S * 1.25, gui.AbsoluteSize.X * 0.7) -- 낮아진 만큼 넓게
			panel.AnchorPoint = Vector2.new(0.5, 0)
			panel.Position = UDim2.fromOffset(gui.AbsoluteSize.X / 2, math.max(4, (free - h) / 2))
			panel.Size = UDim2.fromOffset(w, h)
			body.TextSize = math.clamp(math.floor(h * 0.32), 11, 15 * S)
			body.Position = UDim2.fromOffset(14 * S, 4)
			body.Size = UDim2.new(1, -28 * S, 1, -8)
			count.Visible = false -- 낮은 판이라 "3 / 6"이 글씨와 겹침
			return
		end
	end
	count.Visible = true
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Size = UDim2.fromOffset(w, h)
	panel.Position = UDim2.new(0.5, 0, 1, -mp.bottom * S)
	body.Position = UDim2.fromOffset(14 * S, 16 * S)
	body.Size = UDim2.new(1, -28 * S, 1, -20 * S)
	body.TextSize = 15 * S
end

-- 1214 (D77, GDD 25-4): 새 단계 글 자리 (StoryText·GrowthConfig에 아직 없을 때만)
local FALLBACK = {
	buy = "먼저 마을 슈퍼에 걸어가서 설탕이랑 소다를 사 보세요",
	presser = "돈이 모였어요! 슈퍼에서 누름판을 사면 납작하게 눌러 팔 수 있어요",
	cutters = "모양틀을 사면 별·하트 같은 모양을 찍을 수 있어요",
}
-- presser·cutters = 돈이 모일 때까지 기다리는 단계: 모자라면 판을 작게 접어 둠 (다른 일을 막지 않게)
local TOOL_NAME = { presser = "누름판", cutters = "모양틀 묶음" }
local TOOLS = G.Tools or { presser = { price = 1000 }, cutters = { price = 3750 } }
local money = nil -- PlayerState.coins
local UIW = UI.won
local stepKey = nil
-- 슈퍼 버튼을 가리키는 단계 (buy, 예전 shop, 돈이 모인 presser·cutters)
local function pointsAtShop(key)
	if key == "buy" or key == "shop" then
		return true
	end
	local tool = TOOLS[key]
	return tool ~= nil and money ~= nil and money >= (tool.price or 0)
end
local function folded(key)
	local tool = TOOL_NAME[key] and TOOLS[key]
	return tool ~= nil and not pointsAtShop(key)
end

local function stepText(n)
	local st = T.steps[n]
	if not st then
		return ""
	end
	if folded(st.key) then
		local price = TOOLS[st.key].price or 0
		-- 스토리 글 waitText (StoryText 1214) 뒤에 모은 돈 / 값
		local w = STORY and STORY.steps and STORY.steps[st.key] and STORY.steps[st.key].waitText
		local have = string.format("%s / %s", UIW(money or 0), UIW(price))
		if w then
			return w .. " (" .. have .. ")"
		end
		return string.format("%s까지 %s 남았어요 (%s) · 달고나를 팔아 모아요", TOOL_NAME[st.key], UIW(math.max(0, price - (money or 0))), have)
	end
	local s2 = STORY and STORY.steps and st.key and STORY.steps[st.key]
	if s2 then
		-- 1212: 노점(가게 열기 전, 부지 속성 ShopOpen = false)이면 노점 글 (손님이 작업대 앞 진열 칸 앞에 섬)
		local plot = myPlot()
		if s2.stallText and plot and plot:GetAttribute("ShopOpen") == false then
			return (touch and s2.stallTouchText) or s2.stallText
		end
		return (touch and s2.touchText) or s2.text or st.text or FALLBACK[st.key] or ""
	end
	return (touch and st.touchText) or st.text or FALLBACK[st.key] or ""
end
local DONE_TEXT = (STORY and STORY.doneText) or T.doneText

local function show(n)
	current = n
	local st = T.steps[n]
	stepKey = st and st.key or nil
	if not st then
		gui.Enabled = false
		highlight.Enabled = false
		arrow.Enabled = false
		uiArrow.Visible = false
		return
	end
	-- 2026-11-25 사용자 "처음 시작할 때 할아버지 삭제하고 그냥 텍스트랑 화살표로만 안내하기":
	-- 할아버지 NPC(buildNpc)·얼굴 액자·이름 리본은 안 씀. 아래 안내 판 글씨 + 물건 위 화살표/빛 + 버튼 화살표만.
	gui.Enabled = true
	-- 만드는 동안(3단계): 아래 가운데에 작게, 건너뛰기 없이, 입력을 막지 않게 (누르기·찍기는 화면 어디를 눌러도 되는 단계)
	panel.AnchorPoint = Vector2.new(0.5, 1)
	makeStep = st.key == "make"
	local fold = folded(st.key)
	if makeStep then
		placeMakePanel(nil)
		panel.Active = false
		skip.Visible = false
	elseif fold then
		-- 접은 판: 아래 가운데 작은 띠, 건너뛰기·번호 없이, 입력을 막지 않게
		count.Visible = false
		skip.Visible = false
		panel.Active = false
		panel.Size = UDim2.fromOffset(math.min(440 * S, gui.AbsoluteSize.X * 0.6), 46 * S)
		panel.Position = UDim2.new(0.5, 0, 1, -10 * S)
		body.Position = UDim2.fromOffset(12 * S, 6 * S)
		body.Size = UDim2.new(1, -24 * S, 1, -12 * S)
		body.TextSize = 14 * S
	else
		panel.Active = true
		count.Visible = true
		panel.Size = UDim2.fromOffset(PANEL_W * S, PANEL_H * S)
		panel.Position = UDim2.new(0.5, 0, 1, -16 * S)
		skip.Visible = true
		body.Position = UDim2.fromOffset(18 * S, 14 * S)
		body.Size = UDim2.new(1, -140 * S, 1, -20 * S)
		body.TextSize = 18 * S
	end
	body.Text = stepText(n)
	count.Text = string.format("%d / %d", n, #T.steps)
	if npcBubble then
		npcBubble.Text = stepText(n)
	end
	-- 슈퍼로 가야 하는 단계(buy, 돈이 모인 presser·cutters): 화면 버튼 대신 골목 슈퍼 문 위 화살표 + 바닥 길 안내 점
	local toMarket = pointsAtShop(st.key)
	local target = toMarket and marketDoor() or (st.target and st.target ~= "shopButton" and targetInstance(st.target)) or nil
	if toMarket then
		local guideEv = player:FindFirstChild("PlayerScripts") and player.PlayerScripts:FindFirstChild("Guide", true)
		if guideEv and guideEv:IsA("BindableEvent") then
			guideEv:Fire(true)
		end
	end
	highlight.Adornee = target
	highlight.Enabled = target ~= nil
	arrow.Adornee = target
	arrow.Enabled = target ~= nil
	if target then
		-- 1224: 대상이 Part(슈퍼 문 MarketDoor)일 수도 있음 → Model만 GetBoundingBox
		local size = target:IsA("Model") and select(2, target:GetBoundingBox()) or (target:IsA("BasePart") and target.Size) or Vector3.new(4, 4, 4)
		arrow.StudsOffset = Vector3.new(0, size.Y / 2 + 2, 0)
	end
	uiArrow.Visible = false -- 화면 버튼 화살표는 안 씀 (가리킬 슈퍼 버튼 없음)
	shownFold = fold
end

local function goodbye()
	gui.Enabled = true
	highlight.Enabled = false
	arrow.Enabled = false
	uiArrow.Visible = false
	body.Text = DONE_TEXT
	count.Text = ""
	skip.Visible = false
	if npcBubble then
		npcBubble.Text = DONE_TEXT
	end
	task.delay(4, function()
		if current == 0 then
			gui.Enabled = false
			if npc then
				npc:Destroy()
				npc = nil
			end
		end
	end)
end

player:GetAttributeChangedSignal("Tutorial"):Connect(function()
	local n = player:GetAttribute("Tutorial") or 0
	if n == 0 and current ~= 0 then
		current = 0
		goodbye()
		return
	end
	skip.Visible = true
	show(n)
end)
if (player:GetAttribute("Tutorial") or 0) > 0 then
	show(player:GetAttribute("Tutorial"))
end

skip.Activated:Connect(function()
	remote:FireServer("skip")
end)

-- 돈 (presser·cutters 단계가 돈이 모였는지 봄): HUD와 같은 PlayerState
-- 1225: 돈이 처음 오거나 바뀌면 돈을 기다리는 단계(presser·cutters)를 다시 그림
-- (접속 때 돈을 받기 전에 '접힌' 판으로 그려진 뒤 다시 안 그려져서, 이미 돈이 있어도 화살표가 꺼져 있던 것)
local function setMoney(v)
	v = tonumber(v)
	if v == nil or v == money then
		return
	end
	money = v
	if current > 0 and TOOL_NAME[stepKey] then
		show(current)
	end
end
Remotes:WaitForChild("PlayerState").OnClientEvent:Connect(function(st)
	if type(st) == "table" then
		setMoney(st.coins)
	end
end)
task.spawn(function()
	local ok, st = pcall(function()
		return Remotes:WaitForChild("GetPlayerState"):InvokeServer()
	end)
	if ok and type(st) == "table" and money == nil then
		setMoney(st.coins)
	end
end)

-- 매 프레임: 화살표 통통, 1단계 거리, 6단계 상점 열림, 상점 버튼 화살표 위치
local lastPickerCheck = 0
-- 제작 화면 위 단계 칩에서 지금 단계(노란 칩)가 붓기·누르기인지 (철판 화면)
local PLATE_STEPS = { ["붓기"] = true, ["누르기"] = true }
plateStep = function(ms)
	local row = ms:FindFirstChild("TopRow", true)
	if not row then
		return false
	end
	for _, d in ipairs(row:GetDescendants()) do
		if d:IsA("TextLabel") and PLATE_STEPS[d.Text] and d.BackgroundTransparency < 0.5 and d.BackgroundColor3 == UI.C.yellow then
			return true
		end
	end
	return false
end
local sentNear, sentShop = false, false
local lastMaking = 0
local t = 0
RunService.RenderStepped:Connect(function(dt)
	if current == 0 then
		return
	end
	t += dt
	if arrow.Enabled then
		arrowText.Position = UDim2.fromOffset(0, math.abs(math.sin(t * 4)) * -12)
	end
	if stepKey == "go" and not sentNear then
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local ws = targetInstance("workstation")
		if root and ws then
			local d = (ws:GetPivot().Position - root.Position) * Vector3.new(1, 0, 1)
			if d.Magnitude < T.nearDistance then
				sentNear = true
				remote:FireServer("near")
			end
		end
	end
	-- 1212: 3단계 도안 고르기 창이 떠 있으면 안내 판을 창 위 빈 곳으로 (모바일 가로에서 둘째 줄 카드를 가리던 것)
	if os.clock() - lastPickerCheck > 0.15 then
		lastPickerCheck = os.clock()
		local ms = playerGui:FindFirstChild("MakingScreen")
		local on = ms and ms.Enabled
		if makeStep then
			local picker = on and ms:FindFirstChild("CutterPicker", true)
			picker = picker and picker:IsA("GuiObject") and picker.Visible and picker or nil
			placeMakePanel(picker or (on and plateStep(ms) and "plate") or nil)
		end
		-- 1212 사용자: 완성 창(등급·완성도·뽑기 도전/포장 묻기, 결과 창)이 뜨면 안내 판을 제작 화면 아래로 (버튼을 가리지 않게)
		local function shown(name)
			local f = on and ms:FindFirstChild(name, true)
			return f and f:IsA("GuiObject") and f.Visible or false -- 1223: f가 false(제작 화면 꺼짐)일 때 오류 나던 것
		end
		gui.DisplayOrder = (shown("Ask") or shown("Result")) and (ms.DisplayOrder - 1) or 50
	end
	if stepKey == "go" or stepKey == "press" then
		local ms = playerGui:FindFirstChild("MakingScreen")
		if ms and ms.Enabled and os.clock() - lastMaking > 1 then
			lastMaking = os.clock()
			remote:FireServer("making") -- 제작 화면이 열리면 3단계 (도안 고르기부터, 서버 시작은 고른 뒤)
		end
	end
	-- 돈을 모으는 단계: 돈이 모이면 판을 펴고 슈퍼 버튼을 가리킴, 접혀 있으면 남은 돈 글씨만 고침
	if TOOL_NAME[stepKey] then
		if folded(stepKey) ~= shownFold then
			show(current)
		elseif shownFold then
			body.Text = stepText(current)
		end
	end
	if pointsAtShop(stepKey) then
		local hud = playerGui:FindFirstChild("ShopHud")
		local shop = hud and hud:FindFirstChild("Shop")
		-- 1224: 길 안내는 안내가 직접 켜므로, 슈퍼 장보기 창을 열었을 때만 "shop" (buy 끝은 서버가 설탕·소다를 산 걸 보고 정함)
		if shop and shop.Visible and not sentShop and (stepKey == "buy" or stepKey == "shop") then
			sentShop = true
			remote:FireServer("shop")
		end
	end
end)
