-- 상호작용 버튼(ProximityPrompt) 모양 (2026-11-25 사용자 "기계 근처 갔을 때 뜨는 버튼 ui 게임 ui에 맞춰서 디자인 작업 크기 조금 줄이기")
-- 기본 Roblox 모양 대신 UiStyle: 크림 말랑 덩어리(1220, 테두리 없음), 왼쪽 노란 사탕 동그라미에 키(E / 탭 손가락 / 패드 버튼), 오른쪽 행동·물건 이름.
-- 기본 모양보다 조금 작게 (높이 72 → 54). 길게 누르는 프롬프트는 동그라미 아래 초록 막대가 참.
-- 내 화면에서만 Style = Custom으로 바꿔 그림 (서버 값은 그대로). 원래 Custom인 프롬프트(다른 스크립트가 직접 그림)는 건드리지 않음.
-- E 키(KeyboardKeyCode)·패드는 ProximityPromptService가 그대로 처리, 탭·클릭은 판을 누르면 InputHoldBegin/End.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local UI = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiStyle"))
local C = UI.C
local new = UI.new

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local folder = UI.liveFolder(playerGui, "PromptGuis") -- 1233: 리셋 때 지워지면 다시 만듦

local H = 54 -- 판 높이 (기본 72보다 작게, 폰에서 누르기엔 충분)
local KEY = 42 -- 키 동그라미

-- 이 스크립트가 Custom으로 바꾼 프롬프트 표시 = 프롬프트 속성 (내 화면에만 있음).
-- 예전엔 약한 키 표(__mode "k")에 넣었는데, 다른 스크립트가 붙잡지 않는 프롬프트(손 작업대 MakePrompt 등)는
-- 가비지 수집 때 표에서 빠져 Custom인 채 아무도 안 그려 버튼이 안 뜸 (2026-11-26 사용자 "다가가도 제작하는 버튼 안 뜸")
local MARK = "PromptStyled"

-- 1264-7 사용자 "손제작대 버튼 안 누르고 근처만 가도 자동으로 만들기 창 켜짐": 폰에서 조이스틱(걷는 손가락)을 누른 채로 다가가면
-- 화면 아래 가운데 [달고나 만들기] 판이 그 손가락 밑에 나타나거나 손가락이 판 위로 미끄러져 들어옴 → 판의 InputBegan이 불리고
-- HoldDuration 0이라 바로 Triggered. 그래서 판이 뜬 뒤에 판 위에서 새로 누른 손가락·클릭만 누름으로 침.
-- 손가락·클릭이 처음 닿은 시각·자리를 기억 (같은 손가락은 뗄 때까지 같은 InputObject)
local touchStart = setmetatable({}, { __mode = "k" })
UserInputService.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		touchStart[input] = { t = os.clock(), pos = Vector2.new(input.Position.X, input.Position.Y) }
	end
end)
local PRESS_SLACK = 64 -- 판 밖 여유 (화면 위 바 높이 차이·판이 커지는 중 애니메이션)
local function freshPress(input, plate, born)
	local s = touchStart[input]
	if not s then
		return true -- 아직 기록 전 = 방금 새로 누름 (미끄러져 들어온 손가락은 이미 기록돼 있음)
	end
	if s.t < born - 0.02 then
		return false -- 판이 뜨기 전부터 누르고 있던 손가락 (조이스틱·화면 돌리기)
	end
	local a, z = plate.AbsolutePosition, plate.AbsoluteSize
	local x, y = s.pos.X, s.pos.Y
	return x >= a.X - PRESS_SLACK and x <= a.X + z.X + PRESS_SLACK and y >= a.Y - PRESS_SLACK and y <= a.Y + z.Y + PRESS_SLACK
end

local function adopt(p)
	if p:IsA("ProximityPrompt") and p.Style == Enum.ProximityPromptStyle.Default then
		p:SetAttribute(MARK, true)
		p.Style = Enum.ProximityPromptStyle.Custom
	end
end
for _, d in ipairs(workspace:GetDescendants()) do
	adopt(d)
end
workspace.DescendantAdded:Connect(adopt)

local GAMEPAD = {
	[Enum.KeyCode.ButtonX] = "X",
	[Enum.KeyCode.ButtonY] = "Y",
	[Enum.KeyCode.ButtonA] = "A",
	[Enum.KeyCode.ButtonB] = "B",
}

local function keyText(prompt, inputType)
	if inputType == Enum.ProximityPromptInputType.Touch then
		return "👆"
	elseif inputType == Enum.ProximityPromptInputType.Gamepad then
		return GAMEPAD[prompt.GamepadKeyCode] or "●"
	end
	local k = prompt.KeyboardKeyCode
	local s = UserInputService:GetStringForKeyCode(k)
	if s == nil or s == "" then
		s = k.Name
	end
	return string.upper(s)
end

local function textWidth(text, size)
	-- 대략 (한글 1자 ≈ 글자 크기, 영숫자 ≈ 0.55배)
	local w = 0
	for _, cp in utf8.codes(text) do
		w += (cp > 127) and size or size * 0.55
	end
	return w
end

-- 1222 사용자 "[계산] 버튼은 둥근 네모 한 칸, 손 아이콘과 '손님' 글자 지우고 '계산'만": 키 동그라미·물건 이름 없이 청록 둥근 네모 + 글씨
local SIMPLE = { CheckoutPrompt = true }
local function buildSimple(prompt)
	local action = prompt.ActionText ~= "" and prompt.ActionText or "누르기"
	local W = math.floor(textWidth(action, 24) + 56)
	local bb = new("BillboardGui", {
		Name = "Prompt",
		Adornee = prompt.Parent,
		AlwaysOnTop = false,
		StudsOffsetWorldSpace = Vector3.new(0, 2.2, 0),
		LightInfluence = 0,
		ResetOnSpawn = false,
		Active = true,
		Size = UDim2.fromOffset(W + 8, H + 8),
		SizeOffset = Vector2.new(prompt.UIOffset.X / W, prompt.UIOffset.Y / (H + 8)),
		Parent = folder(),
	})
	local plate = new("TextButton", {
		Name = "Plate",
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(W, H - 6),
		BackgroundColor3 = C.cream, -- 1225 사용자: 아이보리 배경, 불투명, 더 둥글게, 테두리 없음
		BackgroundTransparency = 0,
		Parent = bb,
	}, { UI.corner(26) })
	UI.text({ Text = action, TextSize = 24, TextColor3 = C.ink, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = plate })
	local scale = new("UIScale", { Scale = 0.6, Parent = plate })
	TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	local conns = {}
	local born, pressed = os.clock(), {} -- 1264-7: 판이 뜬 시각, 이 판에서 누른 손가락
	table.insert(conns, plate.InputBegan:Connect(function(input)
		if (input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1) and freshPress(input, plate, born) then
			pressed[input] = true
			prompt:InputHoldBegin()
			scale.Scale = 0.94
		end
	end))
	table.insert(conns, plate.InputEnded:Connect(function(input)
		if pressed[input] then
			pressed[input] = nil
			prompt:InputHoldEnd()
			scale.Scale = 1
		end
	end))
	return function()
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
		bb:Destroy()
	end
end

-- 1240 사용자 "ui 참고해서 첨부한 파일로 교체" + 화면 예시 사진: [달고나 만들기]·[계산하기]는 물건 위 판 대신 화면 아래 큰 그림 버튼
--   달고나 만들기 = 노란 판 + 달고나 냄비 (640×429, 글씨는 아래 노란 칸) → 화면 아래 가운데 왼쪽
--   계산하기 = 초록 띠 + 금전등록기 (640×354, 글씨는 오른쪽 초록 칸) → 화면 아래 가운데 오른쪽
--   txt = 글 자리 (그림 비율 x0, y0, x1, y1), 버튼 높이 = 화면 높이의 26% (70~140)
local IMAGE_PROMPT = {
	-- 1251 사용자 "달고나 만들기 버튼 가운데 정렬": side 0 = 화면 가운데 (다른 그림 버튼과 같이 뜨면 왼쪽으로 비킴, restack)
	MakePrompt = { image = "rbxassetid://99173947296365", w = 640, h = 429, side = 0, text = "달고나 만들기", txt = { 0.1, 0.56, 0.9, 0.9 } },
	-- (1262 진열하기 화면 아래 그림 버튼 → 1265 진열장 위에 뜨는 버튼으로 바꿈, 아래 buildFloat)
	CheckoutPrompt = { image = "rbxassetid://106874868710457", w = 640, h = 354, side = 1, text = "계산하기", txt = { 0.47, 0.3, 0.93, 0.84 } },
	-- 1250 주문 손님 [계산하기] (OrderClient가 손님 몫이 있을 때 주문 손님에 붙임). 같은 그림, 줄 선 손님 [계산하기]와 같이 뜨면 위로 쌓임 (restack)
	OrderCheckoutPrompt = { image = "rbxassetid://106874868710457", w = 640, h = 354, side = 1, text = "주문 계산하기", txt = { 0.47, 0.3, 0.93, 0.84 } },
	-- 1245 리어카 (가게 옆, 서버 CartService: 사기 전 ActionText "리어카 사기", 산 뒤 "리어카"). 3D 반투명 "팝니다" 리어카에 가려 흐리게 보여서
	-- 화면 아래 그림 버튼으로. 사용자 그림이 오면 imageBuy·imageOwned(사기 전·산 뒤)와 w·h·txt만 채우면 됨.
	-- 그림이 없는 동안은 같은 틀의 임시 모양: 크림 둥근 판 + 청록 동그라미 🛒 + 글씨 (sub = ObjectText 작은 글씨)
	CartPrompt = {
		imageBuy = nil,
		imageOwned = nil,
		w = 600,
		h = 260,
		side = 1,
		txt = { 0.4, 0.16, 0.94, 0.6 },
		sub = { 0.4, 0.6, 0.94, 0.84 },
		icon = "🛒",
		hideAttr = "CartWindowOpen", -- 1245 시험: 리어카 창이 열려 있으면 버튼 숨김 (CartTripUi가 플레이어 속성으로 알림)
		pick = function(prompt, spec)
			return string.find(prompt.ActionText, "사기", 1, true) and spec.imageBuy or spec.imageOwned
		end,
	},
}
local TEXT_BROWN = Color3.fromRGB(92, 44, 22)
local screenGui = new("ScreenGui", {
	Name = "PromptButtons",
	ResetOnSpawn = false,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	DisplayOrder = 4,
	ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
	Parent = playerGui,
})
-- 1250: 같은 쪽(side)에 그림 버튼이 여럿이면(줄 손님 [계산하기] + 주문 [계산하기] + 리어카) 겹치지 않게 먼저 뜬 것부터 아래에서 위로 쌓음
local plateSeq = 0
local function restack()
	local bySide = {}
	for _, c in ipairs(screenGui:GetChildren()) do
		local side = c:GetAttribute("Side")
		if side and c.Visible then
			bySide[side] = bySide[side] or {}
			table.insert(bySide[side], c)
		end
	end
	local h = math.clamp(screenGui.AbsoluteSize.Y * 0.26, 70, 140) -- buildImage 크기와 같은 셈 (UIScale 전 높이)
	-- 1251: 가운데(side 0) 버튼은 혼자 뜨면 화면 가운데, 다른 쪽 버튼(계산하기·리어카)과 같이 뜨면 예전처럼 왼쪽(-1)으로 비킴
	local center = bySide[0]
	if center then
		bySide[0] = nil
		local alone = next(bySide) == nil
		for _, c in ipairs(center) do
			c.AnchorPoint = Vector2.new(alone and 0.5 or 1, 1)
			if not alone then
				bySide[-1] = bySide[-1] or {}
				table.insert(bySide[-1], c)
			end
		end
		if alone then
			bySide[0] = center
		end
	end
	for side, list in pairs(bySide) do
		table.sort(list, function(a, b)
			return (a:GetAttribute("Seq") or 0) < (b:GetAttribute("Seq") or 0)
		end)
		for k, c in ipairs(list) do
			c.Position = UDim2.new(0.5, side * 10, 1, -10 - (k - 1) * (h + 8))
		end
	end
end

local function buildImage(prompt, inputType, spec)
	if screenGui.Parent == nil then
		screenGui.Parent = playerGui
	end
	local image = spec.image
	if spec.pick then
		image = spec.pick(prompt, spec)
	end
	local plate = new("ImageButton", {
		Name = prompt.Name,
		Image = image or "",
		AutoButtonColor = false,
		BackgroundColor3 = C.cream,
		BackgroundTransparency = image and 1 or 0, -- 그림이 없으면 크림 판 (불투명, 테두리 없음)
		ScaleType = Enum.ScaleType.Fit,
		AnchorPoint = Vector2.new(spec.side < 0 and 1 or (spec.side > 0 and 0 or 0.5), 1),
		Position = UDim2.new(0.5, spec.side * 10, 1, -10),
		Size = UDim2.fromScale(1, 0.26),
		Parent = screenGui,
	}, {
		new("UIAspectRatioConstraint", { AspectRatio = spec.w / spec.h, DominantAxis = Enum.DominantAxis.Height }),
		new("UISizeConstraint", { MinSize = Vector2.new(70 * spec.w / spec.h, 70), MaxSize = Vector2.new(140 * spec.w / spec.h, 140) }),
	})
	plateSeq += 1
	plate:SetAttribute("Side", spec.side)
	plate:SetAttribute("Seq", plateSeq)
	restack()
	local t = spec.txt
	local label = UI.text({
		Text = spec.text or (prompt.ActionText ~= "" and prompt.ActionText or "누르기"),
		TextColor3 = TEXT_BROWN,
		Outline = C.cream,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextScaled = true,
		Position = UDim2.fromScale(t[1], t[2]),
		Size = UDim2.fromScale(t[3] - t[1], t[4] - t[2]),
		ZIndex = 2,
		Parent = plate,
	})
	new("UITextSizeConstraint", { MaxTextSize = 40, MinTextSize = 10, Parent = label })
	if not image then -- 임시 모양: 둥근 판 + 왼쪽 청록 동그라미 아이콘
		new("UICorner", { CornerRadius = UDim.new(0.3, 0), Parent = plate })
		local ic = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.2, 0.5), Size = UDim2.fromScale(0.66, 0.66), SizeConstraint = Enum.SizeConstraint.RelativeYY, BackgroundColor3 = C.teal, ZIndex = 2, Parent = plate }, { UI.corner("round") })
		UI.text({ Text = spec.icon or "⭐", TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromScale(0.15, 0.15), Size = UDim2.fromScale(0.7, 0.7), ZIndex = 3, Parent = ic })
	end
	if spec.sub and prompt.ObjectText ~= "" then
		local u = spec.sub
		local subLabel = UI.text({ Text = prompt.ObjectText, TextColor3 = C.soft, TextXAlignment = Enum.TextXAlignment.Center, TextScaled = true, Position = UDim2.fromScale(u[1], u[2]), Size = UDim2.fromScale(u[3] - u[1], u[4] - u[2]), ZIndex = 2, Parent = plate })
		new("UITextSizeConstraint", { MaxTextSize = 22, MinTextSize = 9, Parent = subLabel })
	end
	-- E 키·패드 버튼은 그림 왼쪽 위에 작은 노란 동그라미로 (폰은 그림을 누르면 되니 안 보임)
	if inputType ~= Enum.ProximityPromptInputType.Touch then
		local key = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.07, 0.22), Size = UDim2.fromScale(0.13, 0.13 * spec.w / spec.h), BackgroundColor3 = C.yellow, ZIndex = 3, Parent = plate }, { UI.corner("round") })
		UI.text({ Text = keyText(prompt, inputType), FontFace = UI.F.round, TextScaled = true, TextColor3 = C.white, Outline = UI.darker(C.yellow, 0.45), TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = key })
	end
	local scale = new("UIScale", { Scale = 0.6, Parent = plate })
	TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	local conns = {}
	local born, pressed = os.clock(), {} -- 1264-7: 판이 뜬 시각, 이 판에서 누른 손가락
	if spec.hideAttr then
		local me = Players.LocalPlayer
		local function syncHide()
			plate.Visible = me:GetAttribute(spec.hideAttr) ~= true
			restack()
		end
		syncHide()
		table.insert(conns, me:GetAttributeChangedSignal(spec.hideAttr):Connect(syncHide))
	end
	table.insert(conns, plate.InputBegan:Connect(function(input)
		if (input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1) and freshPress(input, plate, born) then
			pressed[input] = true
			prompt:InputHoldBegin()
			scale.Scale = 0.94
		end
	end))
	table.insert(conns, plate.InputEnded:Connect(function(input)
		if pressed[input] then
			pressed[input] = nil
			prompt:InputHoldEnd()
			scale.Scale = 1
		end
	end))
	table.insert(conns, prompt.Triggered:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.08), { Scale = 0.9 }):Play()
		task.delay(0.08, function()
			if scale.Parent then
				TweenService:Create(scale, TweenInfo.new(0.12, Enum.EasingStyle.Back), { Scale = 1 }):Play()
			end
		end)
	end))
	return function()
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
		plate:Destroy()
		restack()
	end
end

-- 1265 사용자 "진열하기 버튼이랑 진열장 테두리 사진 참고해서 구현 … 사진 속 손가락 버튼 네모는 동그라미로":
-- 진열장 위(ShelfClient가 앵커를 진열장 윗면 가운데에 둠)에 뜨는 판 = 왼쪽 청록 동그라미 손가락 + "진열하기" (1267부터 배경 판 없음, 2/3 크기)
-- 폰은 판을 누르면 되고, PC·패드는 동그라미 왼쪽 위 작은 노란 동그라미에 키(F/Y)
local FLOAT = { DisplayPrompt = true }
local FLOAT_H = 58
local FLOAT_ICON = 46
-- 1267 사용자 "진열하기 크기 2/3로 줄이기" + "배경 삭제": 판 전체를 UIScale로 2/3 (안쪽 배치는 위 값 그대로),
-- 크림 판은 투명하게 (누르는 자리는 그대로 판 크기), 글씨는 흰 글씨 + 진한 갈색 외곽선 (밝은 바닥·어두운 벽 모두)
local FLOAT_K = 2 / 3
local function buildFloat(prompt, inputType)
	local action = prompt.ActionText ~= "" and prompt.ActionText or "누르기"
	local W = math.floor(6 + FLOAT_ICON + 10 + textWidth(action, 24) + 20)
	local bb = new("BillboardGui", {
		Name = "Prompt",
		Adornee = prompt.Parent,
		AlwaysOnTop = false, -- true는 이 게임 화면에 안 그려짐 (위 build 참고)
		StudsOffsetWorldSpace = Vector3.new(0, 1.9, 0),
		LightInfluence = 0,
		ResetOnSpawn = false,
		Active = true,
		Size = UDim2.fromOffset(math.ceil((W + 16) * FLOAT_K), math.ceil((FLOAT_H + 16) * FLOAT_K)),
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = folder(),
	})
	local plate = new("TextButton", {
		Name = "Plate",
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(W, FLOAT_H),
		BackgroundTransparency = 1,
		Parent = bb,
	})
	local icon = new("Frame", {
		Name = "Finger",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
		Size = UDim2.fromOffset(FLOAT_ICON, FLOAT_ICON),
		BackgroundColor3 = C.teal,
		ZIndex = 2,
		Parent = plate,
	}, { UI.corner("round") })
	UI.text({ Text = "👆", TextSize = 28, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = icon })
	if inputType ~= Enum.ProximityPromptInputType.Touch then
		local key = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(4, 4), Size = UDim2.fromOffset(22, 22), BackgroundColor3 = C.yellow, ZIndex = 4, Parent = icon }, { UI.corner("round") })
		UI.text({ Text = keyText(prompt, inputType), FontFace = UI.F.round, TextSize = 14, TextColor3 = C.white, Outline = UI.darker(C.yellow, 0.45), TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = key })
	end
	local tx = 6 + FLOAT_ICON + 10
	UI.text({ Text = action, TextSize = 24, TextColor3 = C.white, Outline = C.woodDark, Position = UDim2.fromOffset(tx, 0), Size = UDim2.new(1, -tx - 12, 1, 0), ZIndex = 2, Parent = plate })
	local scale = new("UIScale", { Scale = 0.6 * FLOAT_K, Parent = plate })
	TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = FLOAT_K }):Play()
	local conns = {}
	local born, pressed = os.clock(), {}
	table.insert(conns, plate.InputBegan:Connect(function(input)
		if (input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1) and freshPress(input, plate, born) then
			pressed[input] = true
			prompt:InputHoldBegin()
			scale.Scale = 0.94 * FLOAT_K
		end
	end))
	table.insert(conns, plate.InputEnded:Connect(function(input)
		if pressed[input] then
			pressed[input] = nil
			prompt:InputHoldEnd()
			scale.Scale = FLOAT_K
		end
	end))
	table.insert(conns, prompt.Triggered:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.08), { Scale = 0.9 * FLOAT_K }):Play()
		task.delay(0.08, function()
			if scale.Parent then
				TweenService:Create(scale, TweenInfo.new(0.12, Enum.EasingStyle.Back), { Scale = FLOAT_K }):Play()
			end
		end)
	end))
	return function()
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
		bb:Destroy()
	end
end

local function build(prompt, inputType)
	if FLOAT[prompt.Name] then
		return buildFloat(prompt, inputType)
	end
	if IMAGE_PROMPT[prompt.Name] then
		return buildImage(prompt, inputType, IMAGE_PROMPT[prompt.Name])
	end
	if SIMPLE[prompt.Name] then
		return buildSimple(prompt)
	end
	local action = prompt.ActionText ~= "" and prompt.ActionText or "누르기"
	local object = prompt.ObjectText
	local textW = math.max(textWidth(action, 19), object ~= "" and textWidth(object, 13) or 0)
	local W = math.floor(KEY + 22 + textW + 18)
	local bb = new("BillboardGui", {
		Name = "Prompt",
		Adornee = prompt.Parent,
		-- AlwaysOnTop = true인 판은 이 게임 화면에 안 그려짐 (2026-11-26 Studio 확인: 주문 말풍선·이름표처럼 false만 보임)
		-- → false로 두고 물건 위로 조금 띄워 책상·기계에 파묻히지 않게
		AlwaysOnTop = false,
		StudsOffsetWorldSpace = Vector3.new(0, 2.2, 0),
		LightInfluence = 0,
		ResetOnSpawn = false,
		Active = true,
		Size = UDim2.fromOffset(W + 16, H + 16),
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		SizeOffset = Vector2.new(prompt.UIOffset.X / W, prompt.UIOffset.Y / (H + 8)),
		Parent = folder(),
	})
	local plate = new("TextButton", {
		Name = "Plate",
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(W, H),
		BackgroundTransparency = 1,
		Parent = bb,
	})
	-- 1220 사용자: 말랑한 덩어리 모양 (갈색 테두리 없음, 크림). 판은 투명, 그 뒤에 덩어리
	-- 1223 사용자 "이렇게 생긴 버튼 모두 도형 하나로 깔끔하게": 덩어리 대신 크림 둥근 네모 한 칸 (테두리 없음)
	UI.new("Frame", { Name = "Back", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.cream, ZIndex = 0, Parent = plate }, { UI.corner(26) }) -- 1225: 더 둥글게
	local scale = new("UIScale", { Scale = 0.6, Parent = plate })
	-- 키 동그라미 (노란 사탕)
	local key = new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
		Size = UDim2.fromOffset(KEY, KEY),
		BackgroundColor3 = C.yellow,
		ZIndex = 2,
		Parent = plate,
	}, { UI.corner("round"), UI.stroke(C.white, 2.5), UI.gloss(0.22) })
	UI.text({ Text = keyText(prompt, inputType), FontFace = UI.F.round, TextSize = 22, TextColor3 = C.white, Outline = UI.darker(C.yellow, 0.45), TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 3, Parent = key })
	-- 길게 누르기 막대
	local barBack, barFill
	if prompt.HoldDuration > 0 then
		barBack = new("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 4), Size = UDim2.new(1, 4, 0, 7), BackgroundColor3 = C.softLine, ZIndex = 3, Parent = key }, { UI.corner("round") })
		barFill = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.teal, ZIndex = 4, Parent = barBack }, { UI.corner("round") })
	end
	-- 글자
	local tx = KEY + 16
	if object ~= "" then
		UI.text({ Text = object, Position = UDim2.fromOffset(tx, 5), Size = UDim2.new(1, -tx - 8, 0, 16), TextSize = 13, FontFace = UI.F.bold, TextColor3 = C.soft, ZIndex = 2, Parent = plate })
		UI.text({ Text = action, Position = UDim2.fromOffset(tx, 20), Size = UDim2.new(1, -tx - 8, 0, 26), TextSize = 19, TextColor3 = C.ink, ZIndex = 2, Parent = plate })
	else
		UI.text({ Text = action, Position = UDim2.fromOffset(tx, 0), Size = UDim2.new(1, -tx - 8, 1, 0), TextSize = 19, TextColor3 = C.ink, ZIndex = 2, Parent = plate })
	end
	-- 나타날 때 톡
	TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

	local conns = {}
	local born, pressed = os.clock(), {} -- 1264-7: 판이 뜬 시각, 이 판에서 누른 손가락
	-- 탭·클릭 (E 키·패드는 서비스가 처리)
	table.insert(conns, plate.InputBegan:Connect(function(input)
		if (input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1) and freshPress(input, plate, born) then
			pressed[input] = true
			prompt:InputHoldBegin()
			scale.Scale = 0.94
		end
	end))
	table.insert(conns, plate.InputEnded:Connect(function(input)
		if pressed[input] then
			pressed[input] = nil
			prompt:InputHoldEnd()
			scale.Scale = 1
		end
	end))
	local holdTween
	table.insert(conns, prompt.PromptButtonHoldBegan:Connect(function()
		if barFill then
			barFill.Size = UDim2.fromScale(0, 1)
			holdTween = TweenService:Create(barFill, TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 1) })
			holdTween:Play()
		end
		key.BackgroundColor3 = UI.darker(C.yellow, 0.85)
	end))
	table.insert(conns, prompt.PromptButtonHoldEnded:Connect(function()
		if holdTween then
			holdTween:Cancel()
		end
		if barFill then
			barFill.Size = UDim2.fromScale(0, 1)
		end
		key.BackgroundColor3 = C.yellow
	end))
	table.insert(conns, prompt.Triggered:Connect(function()
		TweenService:Create(scale, TweenInfo.new(0.08), { Scale = 0.9 }):Play()
		task.delay(0.08, function()
			if scale.Parent then
				TweenService:Create(scale, TweenInfo.new(0.12, Enum.EasingStyle.Back), { Scale = 1 }):Play()
			end
		end)
	end))
	return function()
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
		bb:Destroy()
	end
end

-- 만드는 중(손 작업대·기계 직접 만들기, 플레이어 속성 Making)에는 상호작용 버튼을 모두 끔 (2026-11-26 사용자 "2단계 기계에서 설탕 받은 뒤
-- 저으려고 드래그할 때 계속 모양 선택 창이 뜸"): 기계 제작 장면은 하늘(y 900)에 있고 카메라가 아래를 보는데, 가게에 서 있는 내 캐릭터
-- 옆 기계 버튼 판(BillboardGui)이 바닥에 가려 안 보여도 화면에 겹쳐 눌림 → 드래그마다 "도안 고르기"가 눌려 기계 창이 열림.
-- 서비스를 끄면 모든 프롬프트가 숨겨지고(PromptHidden → 판 지움) E 키도 안 먹음. Making이 풀리면 다시 켬
local player = Players.LocalPlayer
local function syncMaking()
	ProximityPromptService.Enabled = player:GetAttribute("Making") ~= true
end
player:GetAttributeChangedSignal("Making"):Connect(syncMaking)
syncMaking()

ProximityPromptService.PromptShown:Connect(function(prompt, inputType)
	if prompt:GetAttribute(MARK) ~= true then
		return
	end
	local cleanup = build(prompt, inputType)
	local hiddenConn
	hiddenConn = prompt.PromptHidden:Connect(function()
		hiddenConn:Disconnect()
		cleanup()
	end)
end)
