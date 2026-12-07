-- 공통 UI 스타일 (2026-11-22, 사용자 참고 그림: 아늑한 나무 가게 + 통통한 사탕 버튼)
-- 나무 판 테두리, 크림색 카드, 아래 그림자가 있는 두툼한 버튼, 빨간 동그라미 닫기, 나무 리본 제목판,
-- 어두운 반투명 자원 알약, 빨간 ! 알림 배지.
-- 폰 우선: 화면 크기에 맞춰 UIScale(폰 가로 ≈ 0.78), 노치·Roblox 메뉴는 ScreenInsets로 피한다.
-- 쓰는 법: local UI = require(ReplicatedStorage.Shared.UiStyle)
--   local gui = UI.screen("ShopHud", 5, playerGui); local root = UI.root(gui); local fit = UI.fitter(root); fit(frame)  -- 크기 맞춤
--   UI.button({ Text = "사기", Color = UI.C.yellow, Size = ..., Parent = ... }) / UI.setButton(btn, {...})
--   local outer, body = UI.window({ Title = "재료 상점", Size = ..., Parent = gui, OnClose = fn })

local UserInputService = game:GetService("UserInputService")

local UI = {}

---------------------------------------------------------------- 색
UI.C = {
	woodDark = Color3.fromRGB(78, 46, 26), -- 테두리 선·진한 글자
	wood = Color3.fromRGB(150, 96, 56), -- 창 나무 판
	woodLight = Color3.fromRGB(196, 136, 82), -- 리본 제목판·탭
	woodInner = Color3.fromRGB(104, 66, 38), -- 창 안쪽 바탕
	cream = Color3.fromRGB(255, 246, 226), -- 카드
	tan = Color3.fromRGB(240, 220, 186), -- 카드 안 칸·아이콘 받침
	line = Color3.fromRGB(214, 176, 128), -- 카드 테두리
	ink = Color3.fromRGB(74, 44, 24), -- 본문 글자
	soft = Color3.fromRGB(150, 110, 80), -- 보조 글자
	white = Color3.new(1, 1, 1),
	-- 버튼 (사탕 색)
	yellow = Color3.fromRGB(255, 196, 46),
	red = Color3.fromRGB(240, 82, 70),
	green = Color3.fromRGB(116, 200, 66),
	-- 1252 콘셉트 컬러 (골목 회벽·청록·나무, 사용자 승인): 형광 사탕색을 골목 색으로 낮춤. 버튼 흰 글자는 UI.button이 진한 외곽선을 둘러 읽힘
	cyan = Color3.fromRGB(127, 178, 164), -- 연청록 #7FB2A4 (예전 #3CC4E4)
	blue = Color3.fromRGB(62, 92, 128), -- 기와 남색 #3E5C80 (예전 #4A70E8)
	pink = Color3.fromRGB(200, 112, 122), -- 먼지 낀 장미 #C8707A (예전 #FF80A0)
	grey = Color3.fromRGB(176, 164, 150),
	-- 상태
	good = Color3.fromRGB(70, 160, 50),
	bad = Color3.fromRGB(214, 64, 52),
	gold = Color3.fromRGB(255, 206, 60),
	honey = Color3.fromRGB(226, 162, 58), -- 1252 달고나 황금 #E2A23A (출장 화면 금색 글자)
	pill = Color3.fromRGB(60, 36, 20), -- 자원 알약 바탕 (반투명)
	-- 1218 사용자 "섬 마을 시안": 크림 판 + 청록 띠·탭 + 사탕 색 아이콘 칸 (창·버튼·알약·HUD가 씀. 위 나무색은 다른 화면이 그대로 씀)
	-- 1252 콘셉트 컬러: 민트에 가깝던 청록을 골목 청록 쪽으로 한 톤 내림 (흰 글자 대비 2.4 → 3.6, 진한 쪽 6.0)
	teal = Color3.fromRGB(58, 150, 134), -- #3A9686 (예전 #3FB8A4)
	tealDark = Color3.fromRGB(47, 110, 98), -- #2F6E62 (예전 #2A9684)
	tealLight = Color3.fromRGB(127, 178, 164), -- 연청록 #7FB2A4 (고른 칸 바탕, 진한 갈색 글자)
	cream2 = Color3.fromRGB(243, 234, 208),
	softLine = Color3.fromRGB(227, 214, 176),
}

-- 반투명 (묶음 1218 사용자 "모든 팝업과 버튼 배경을 반투명하게", 주문 말풍선 0.3과 같게).
-- 창 나무 판·안쪽·카드·버튼 면에 씀. 글씨는 진하게 두고 외곽선을 조금 굵게 해서 대비를 지킴. 0이면 예전처럼 불투명.
UI.GLASS = 0 -- 1225 사용자 "모든 UI 투명도 없음 + 테두리 없음" (예전 버튼 0.3)
-- 1225: 테두리(Border UIStroke)는 모두 꺼 둠. 글씨 외곽선(Contextual)은 그대로. 다른 스크립트가 :FindFirstChildOfClass("UIStroke")로
-- 색·굵기를 바꿔도 Enabled = false라 안 보임 (그 코드가 깨지지 않게 UIStroke 자체는 남김)
UI.NO_BORDER = true
-- 1218 사용자 "반응형 버튼 배경만 반투명, 홈 화면 버튼으로 뜨는 창들은 반투명 취소": 창·카드는 불투명 (0), 버튼만 GLASS
UI.PANEL_GLASS = 0

---------------------------------------------------------------- 글꼴
-- 한글은 Roblox가 굵기에 맞는 한글 글꼴로 대신 그린다. 숫자·영문은 둥근 Fredoka.
UI.F = {
	bold = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold),
	heavy = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold),
	regular = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium),
	round = Font.new("rbxasset://fonts/families/FredokaOne.json"),
}

UI.touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

---------------------------------------------------------------- 기본 만들기
function UI.new(class, props, children)
	local o = Instance.new(class)
	for k, v in pairs(props or {}) do
		if k ~= "Parent" then
			o[k] = v
		end
	end
	for _, c in ipairs(children or {}) do
		c.Parent = o
	end
	o.Parent = props and props.Parent
	return o
end
local new = UI.new

function UI.corner(r)
	if r == "round" then
		return new("UICorner", { CornerRadius = UDim.new(0.5, 0) })
	end
	return new("UICorner", { CornerRadius = UDim.new(0, r or 12) })
end

function UI.stroke(color, th, contextual)
	return new("UIStroke", {
		Color = color or UI.C.woodDark,
		Thickness = th or 2,
		ApplyStrokeMode = contextual and Enum.ApplyStrokeMode.Contextual or Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round,
		Enabled = contextual or not UI.NO_BORDER,
	})
end

-- 위가 밝고 아래가 살짝 어두운 그라데이션 (사탕·나무 볼륨감)
function UI.gloss(amount)
	amount = amount or 0.25
	return new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(1 - amount, 1 - amount, 1 - amount)),
	})
end

function UI.darker(c, k)
	k = k or 0.7
	return Color3.new(c.R * k, c.G * k, c.B * k)
end

-- 글자. Outline = 색이면 글자 외곽선 (나무·버튼 위 흰 글자용)
function UI.text(props)
	local outline = props.Outline
	props.Outline = nil
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.FontFace = props.FontFace or UI.F.heavy
	props.TextColor3 = props.TextColor3 or UI.C.ink
	props.TextSize = props.TextSize or 18
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	local t = new("TextLabel", props)
	if outline then
		UI.stroke(outline, props.TextSize >= 24 and 2.8 or 2.1, true).Parent = t -- 1218: 반투명 배경 위에서도 읽히게 조금 굵게 (예전 2.5 / 1.8)
	end
	return t
end

---------------------------------------------------------------- 화면 + 크기 맞춤
-- 노치·Roblox 메뉴 버튼을 피하는 ScreenGui
function UI.screen(name, order, parent)
	return new("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = order or 5,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		Parent = parent,
	})
end

-- 배율 두 가지 (2026-11-24 사용자 "ui 줄이기"·실제 폰 사진: HUD가 너무 큼)
--   HUD 조각(레벨판·코인·메뉴 버튼 등, fit(obj)): 기준 1350x560 → 폰 가로(약 750x300) ≈ 0.54, PC는 1.0까지
--   창(fit(obj, w, h)): 기준 800x360 → 폰 ≈ 0.84 (글씨가 읽혀야 해서 HUD보다 크게), PC는 1.15까지 + 화면 안에 다 들어오게
function UI.scaleFor(size)
	return math.clamp(math.min(size.X / 1350, size.Y / 560), 0.5, 1.0)
end
function UI.windowScaleFor(size)
	return math.clamp(math.min(size.X / 800, size.Y / 360), 0.7, 1.15)
end

-- 비율 창 (fit(obj, w, h, true)): 화면 가로 92% × 세로 88%, 아주 큰 모니터에서는 화면 픽셀 1700 × 940까지
UI.WindowFill = Vector2.new(0.92, 0.88)
UI.WindowMax = Vector2.new(1700, 940)

-- UIGridLayout 칸을 줄 너비에 꽉 차게 (남는 오른쪽 빈칸 없이). minW = 칸 최소 너비(설계 px), ratio = 높이 / 너비,
-- extraH = 칸 높이에 더할 고정 px. 창 배율(UIScale)은 grid.AbsoluteSize에서 거꾸로 계산.
function UI.fillGrid(gridLayout, minW, ratio, extraH)
	local frame = gridLayout.Parent
	local pad = gridLayout.CellPadding.X.Offset
	local function update()
		local abs = frame.AbsoluteSize.X
		if abs < 10 then
			return
		end
		-- 설계 단위 너비: AbsoluteSize ÷ 배율 (배율 = 조상 UIScale들의 곱)
		local k = 1
		local p = frame
		while p do
			local sc = p:FindFirstChildOfClass("UIScale")
			if sc then
				k *= sc.Scale
			end
			p = p.Parent
			if p and p:IsA("LayerCollector") then
				break
			end
		end
		local padR = 0
		local up = frame:FindFirstChildOfClass("UIPadding")
		if up then
			padR = up.PaddingLeft.Offset + up.PaddingRight.Offset
		end
		local bar = frame:IsA("ScrollingFrame") and frame.ScrollBarThickness or 0
		local width = abs / k - padR - bar - 2
		local cols = math.max(1, math.floor((width + pad) / (minW + pad)))
		local cell = (width - pad * (cols - 1)) / cols
		gridLayout.CellSize = UDim2.fromOffset(math.floor(cell), math.floor(cell * ratio + (extraH or 0)))
	end
	frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	task.defer(update)
	return update
end

-- 화면 전체를 덮는 투명 Root (fitter가 이 크기로 배율을 잰다. 폰 미리보기 때 Root만 줄이면 됨)
-- 1233: PlayerGui 아래 Folder는 캐릭터가 다시 생길 때(리셋) Roblox가 지워 버린다 (ResetOnSpawn = false인 GUI만 남음).
-- 그 안에 넣은 BillboardGui도 같이 지워져서 칭호·버튼 판 등이 사라지고 오류가 났음.
-- UI.liveFolder(parent, name)는 "지금 살아 있는 폴더"를 돌려주는 함수를 만든다: 지워졌으면 새로 만들어 줌.
function UI.liveFolder(parent, name)
	local folder = nil
	return function()
		if not (folder and folder.Parent) then
			folder = parent:FindFirstChild(name)
			if not (folder and folder:IsA("Folder")) then
				folder = Instance.new("Folder")
				folder.Name = name
				folder.Parent = parent
			end
		end
		return folder
	end
end

function UI.root(gui)
	return new("Frame", { Name = "Root", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = gui })
end

-- fit(obj, w, h): obj에 UIScale을 달고 화면이 바뀌면 같이 맞춘다.
--   w, h(설계 크기)를 주면 화면 안에 다 들어오게 더 줄인다 (창).
--   fit(obj, w, h, true): 창 크기를 화면 비율로 (2026-11-24 사용자 "남는 공간 없게 정해진 고정 사이즈 말고
--   화면에 따른 비율 사이즈로"). 화면의 UI.WindowFill만큼 차지하고, w × h는 가장 작은 크기(내용이 들어가는 최소).
--   창 안 내용은 상대 크기(UDim2 scale)나 UI.fillGrid로 넓어진 만큼 채운다.
-- 반환: fit, get(지금 배율), onChange(fn(scale, size))
function UI.fitter(area)
	local items = {}
	local listeners = {}
	local current = 1
	local function update()
		local s = area.AbsoluteSize
		if s.X < 10 then
			return
		end
		current = UI.scaleFor(s)
		local winK = UI.windowScaleFor(s)
		for _, it in ipairs(items) do
			local k = current
			if it.w then
				k = math.min(winK, (s.X - 16) / it.w, (s.Y - 12) / it.h)
				if it.fill then
					local f = UI.WindowFill
					local W = math.max(it.w, math.min(s.X * f.X, UI.WindowMax.X) / k)
					local H = math.max(it.h, math.min(s.Y * f.Y, UI.WindowMax.Y) / k)
					it.obj.Size = UDim2.fromOffset(math.floor(W), math.floor(H))
				end
			end
			it.scale.Scale = k
		end
		for _, fn in ipairs(listeners) do
			fn(current, s)
		end
	end
	area:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	task.defer(update)
	local function fit(obj, w, h, fill)
		local sc = new("UIScale", { Scale = current, Parent = obj })
		table.insert(items, { scale = sc, w = w, h = h, obj = obj, fill = fill == true and w ~= nil })
		task.defer(update)
		return sc
	end
	return fit, function()
		return current
	end, function(fn)
		table.insert(listeners, fn)
		task.defer(update)
	end
end

---------------------------------------------------------------- 버튼
-- 두툼한 사탕 버튼: 진한 바닥(그림자) 위에 밝은 면이 올라가 있고, 누르면 면이 내려간다.
-- props: Name, Text, Color, Size, Position, AnchorPoint, LayoutOrder, ZIndex, TextSize, Round(동그라미), Icon(앞 글자), Parent
local DEPTH = 5
function UI.button(props)
	local color = props.Color or UI.C.yellow
	local z = props.ZIndex or 1
	local r = props.Round and "round" or (props.Radius or 16)
	-- 1218 반투명: 버튼 바탕(진한 그림자)은 투명, 아래 턱(Lip)만 따로 그려서 반투명 면 뒤로 진한 색이 비치지 않게
	local btn = new("TextButton", {
		Name = props.Name or "Button",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = UI.darker(color, 0.62),
		BackgroundTransparency = 1,
		Size = props.Size or UDim2.fromOffset(140, 52),
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		LayoutOrder = props.LayoutOrder or 0,
		ZIndex = z,
		Visible = props.Visible ~= false,
		Parent = props.Parent,
	}, { UI.corner(r), UI.stroke(UI.darker(color, 0.7), 2) }) -- 섬 마을: 진한 갈색 테두리 대신 같은 색 진하게
	-- 1222 사용자 "버튼 배경 가장자리를 깔끔한 둥근 네모로": 아래 턱(Lip)·위 반짝이(Shine)·그라데이션 없이 둥근 네모 한 칸
	local face = new("Frame", {
		Name = "Face",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color,
		BackgroundTransparency = UI.GLASS,
		ZIndex = z + 1,
		Parent = btn,
	}, { UI.corner(r) })
	UI.text({
		Name = "Label",
		Text = (props.Icon and (props.Icon .. " ") or "") .. (props.Text or ""),
		TextSize = props.TextSize or 20,
		TextColor3 = UI.C.white,
		Outline = UI.darker(color, 0.45),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextScaled = false,
		Size = UDim2.fromScale(1, 1),
		ZIndex = z + 2,
		Parent = face,
	})
	btn:SetAttribute("Color", color)
	btn:SetAttribute("Enabled", true)
	local function down(on)
		face.Position = on and UDim2.fromOffset(0, 2) or UDim2.new() -- 누르면 살짝 내려감
	end
	btn.MouseButton1Down:Connect(function()
		if btn:GetAttribute("Enabled") then
			down(true)
		end
	end)
	btn.MouseButton1Up:Connect(function()
		down(false)
	end)
	btn.MouseLeave:Connect(function()
		down(false)
	end)
	return btn
end

-- 버튼 글자·색·켜짐 바꾸기 (꺼지면 회색, 누르는 느낌 없음)
function UI.setButton(btn, opts)
	local face = btn:FindFirstChild("Face")
	if not face then
		return
	end
	local label = face:FindFirstChild("Label")
	if opts.Text ~= nil and label then
		label.Text = opts.Text
	end
	if opts.Color then
		btn:SetAttribute("Color", opts.Color)
	end
	if opts.Enabled ~= nil then
		btn:SetAttribute("Enabled", opts.Enabled)
	end
	local color = btn:GetAttribute("Enabled") and btn:GetAttribute("Color") or UI.C.grey
	face.BackgroundColor3 = color
	btn.BackgroundColor3 = UI.darker(color, 0.62)
	local lip = btn:FindFirstChild("Lip")
	if lip then
		lip.BackgroundColor3 = UI.darker(color, 0.62)
	end
	if label then
		local s = label:FindFirstChildOfClass("UIStroke")
		if s then
			s.Color = UI.darker(color, 0.45)
		end
	end
end

-- 빨간 동그라미 ✕ 닫기 버튼 (오른쪽 위 모서리에 걸쳐 놓기)
function UI.closeButton(parent, onClick, z)
	local b = UI.button({
		Name = "Close",
		Text = "X",
		Color = UI.C.red,
		Round = true,
		TextSize = 26,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -10, 0, 10),
		Size = UDim2.fromOffset(52, 54),
		ZIndex = z or 20,
		Parent = parent,
	})
	b.Face.Label.FontFace = UI.F.round
	-- 1227 사용자: X 흰 테두리 고리도 없음 (예전 Face에 흰 UIStroke 3)
	if onClick then
		b.Activated:Connect(onClick)
	end
	return b
end

-- 빨간 ! 알림 배지
function UI.badge(parent, z)
	local b = new("Frame", {
		Name = "Badge",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -4, 0, 4),
		Size = UDim2.fromOffset(24, 24),
		BackgroundColor3 = UI.C.red,
		ZIndex = (z or 1) + 5,
		Visible = false,
		Parent = parent,
	}, { UI.corner("round"), UI.stroke(UI.C.white, 2) })
	UI.text({ Text = "!", FontFace = UI.F.round, TextSize = 16, TextColor3 = UI.C.white, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = (z or 1) + 6, Parent = b })
	return b
end

---------------------------------------------------------------- 판·카드
-- 말랑한 덩어리 말풍선 (묶음 1220 사용자 "월드 위 작은 창을 둥글둥글한 비정형 원형으로, 갈색 테두리 없이"):
--   이미지 없이 같은 색 둥근 판(알약 1 + 타원 4)을 조금씩 어긋나게 겹쳐 울퉁불퉁 둥근 덩어리를 만든다. 테두리 없음.
--   props: Color(기본 크림), Transparency(0~1, 0보다 크면 CanvasGroup으로 한꺼번에 투명 → 겹친 곳이 진해지지 않음),
--          Seed(1~4, 덩어리 모양 바꾸기), ZIndex(판 높이, 내용은 이보다 위에), Size/Position/AnchorPoint, Parent.
--   반환: 판(Frame 또는 CanvasGroup). 내용은 판의 형제(같은 부모)나 판 위 ZIndex로 얹는다.
local BLOB_LUMPS = {
	-- { x, y, w, h } (부모 크기 비율, 조금 밖으로 나가도 됨)
	{ { 0.02, -0.06, 0.58, 0.8 }, { 0.42, 0.22, 0.6, 0.86 }, { 0.5, -0.1, 0.46, 0.62 }, { -0.02, 0.34, 0.5, 0.72 } },
	{ { 0.06, -0.08, 0.5, 0.74 }, { 0.36, 0.28, 0.62, 0.8 }, { 0.46, -0.04, 0.52, 0.66 }, { -0.03, 0.26, 0.46, 0.8 } },
	{ { -0.02, -0.02, 0.62, 0.7 }, { 0.48, 0.3, 0.54, 0.76 }, { 0.38, -0.09, 0.5, 0.6 }, { 0.04, 0.4, 0.52, 0.66 } },
	{ { 0.1, -0.07, 0.46, 0.7 }, { 0.3, 0.32, 0.66, 0.74 }, { 0.54, 0.0, 0.46, 0.7 }, { -0.02, 0.18, 0.42, 0.82 } },
}
function UI.blob(props)
	local color = props.Color or UI.C.cream
	local alpha = props.Transparency or 0
	local z = props.ZIndex or 1
	local holder = new(alpha > 0 and "CanvasGroup" or "Frame", {
		Name = props.Name or "Blob",
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		Position = props.Position or UDim2.new(),
		Size = props.Size or UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = z,
		Parent = props.Parent,
	})
	if alpha > 0 then
		holder.GroupTransparency = alpha
	end
	-- CanvasGroup은 밖으로 나간 부분을 자르므로, 덩어리는 판 안쪽 6% 여백 안에서 그림
	local m = alpha > 0 and 0.06 or 0
	local function part(x, y, w, h)
		new("Frame", {
			Position = UDim2.fromScale(m + x * (1 - 2 * m), m + y * (1 - 2 * m)),
			Size = UDim2.fromScale(w * (1 - 2 * m), h * (1 - 2 * m)),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			ZIndex = z,
			Parent = holder,
		}, { UI.corner("round") })
	end
	part(0.03, 0.1, 0.94, 0.8) -- 가운데 알약
	for _, l in ipairs(BLOB_LUMPS[((props.Seed or 1) - 1) % #BLOB_LUMPS + 1]) do
		part(l[1], math.max(l[2], alpha > 0 and 0 or l[2]), l[3], l[4])
	end
	return holder
end

-- 크림색 카드
function UI.card(props)
	local r = props.Radius or 16
	props.Radius = nil
	props.BackgroundColor3 = props.BackgroundColor3 or UI.C.cream
	props.BackgroundTransparency = props.BackgroundTransparency or UI.PANEL_GLASS
	local c = new("Frame", props, { UI.corner(r), UI.stroke(UI.C.line, 2) })
	return c
end

-- 나무 판 창: outer(나무 테두리) 안에 body(어두운 안쪽). 위 가운데 리본 제목판, 오른쪽 위 ✕.
-- 반환: outer, body, close
function UI.window(props)
	local z = props.ZIndex or 10
	local outer = new("Frame", {
		Name = props.Name or "Window",
		AnchorPoint = props.AnchorPoint or Vector2.new(0.5, 0.5),
		Position = props.Position or UDim2.fromScale(0.5, 0.53),
		Size = props.Size or UDim2.fromOffset(640, 400),
		BackgroundColor3 = UI.C.cream2, -- 1225: 안쪽 판을 없애서 바깥 판이 그 색 (크림 카드가 구분되게)
		BackgroundTransparency = UI.PANEL_GLASS,
		Visible = props.Visible == true,
		ZIndex = z,
		Parent = props.Parent,
	}, { UI.corner(28), UI.stroke(UI.C.softLine, 3) })
	-- (섬 마을 시안: 나무 결 없음)
	for i = 1, 0 do
		new("Frame", {
			Name = "Grain",
			Position = UDim2.new(0, 18, i / 4, 0),
			Size = UDim2.new(1, -36, 0, 2),
			BackgroundColor3 = UI.C.woodDark,
			BackgroundTransparency = 0.82,
			BorderSizePixel = 0,
			ZIndex = z,
			Parent = outer,
		})
	end
	local pad = props.Pad or 14
	local top = props.Title and 34 or pad
	local body = new("Frame", {
		Name = "Body",
		Position = UDim2.fromOffset(pad, top),
		Size = UDim2.new(1, -pad * 2, 1, -top - pad),
		BackgroundColor3 = UI.C.cream2,
		BackgroundTransparency = 1, -- 1225 사용자: 창 안쪽의 진한 아이보리 판 삭제 (자리·크기는 그대로, 내용 담는 틀로만)
		ZIndex = z + 1,
		Parent = outer,
	}, { UI.corner(20), UI.stroke(UI.C.softLine, 2) })
	if props.Title then
		-- 섬 마을: 청록 제목 띠 (둥근 알약, 흰 글씨)
		local plank = new("Frame", {
			Name = "Title",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0, 4),
			Size = UDim2.fromOffset(0, 50),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = UI.C.teal,
			ZIndex = z + 3,
			Parent = outer,
		}, {
			UI.corner(25),
			UI.stroke(UI.C.tealDark, 2.5),
			new("UIPadding", { PaddingLeft = UDim.new(0, 30), PaddingRight = UDim.new(0, 30) }),
		})
		UI.text({
			Name = "Text",
			Text = props.Title,
			TextSize = 28,
			TextColor3 = UI.C.white,
			Outline = UI.C.tealDark,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			ZIndex = z + 4,
			Parent = plank,
		})
	end
	local close = UI.closeButton(outer, props.OnClose, z + 5)
	return outer, body, close
end

-- 어두운 반투명 자원 알약 (아이콘 동그라미 + 숫자). 반환: pill, valueLabel, iconHolder
function UI.pill(props)
	local z = props.ZIndex or 1
	local pill = new("Frame", {
		Name = props.Name or "Pill",
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		Size = props.Size or UDim2.fromOffset(170, 40),
		BackgroundColor3 = UI.C.cream,
		BackgroundTransparency = UI.PANEL_GLASS, -- 1218: 홈 화면 칸도 불투명
		LayoutOrder = props.LayoutOrder or 0,
		ZIndex = z,
		Parent = props.Parent,
	}, { UI.corner(20), UI.stroke(UI.C.softLine, 2) }) -- 섬 마을: 크림 둥근 칸 (1222 더 둥글게)
	local icon = new("Frame", {
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
		Size = UDim2.fromOffset(46, 46),
		BackgroundColor3 = props.IconColor or UI.C.cream,
		ZIndex = z + 1,
		Parent = pill,
	}, { UI.corner(12), UI.stroke(UI.C.softLine, 2) }) -- 색 아이콘 칸 (둥근 네모)
	if props.Icon then
		UI.text({ Text = props.Icon, TextSize = 24, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = z + 2, Parent = icon })
	end
	local value = UI.text({
		Name = "Value",
		Text = props.Text or "0",
		FontFace = UI.F.round,
		TextSize = props.TextSize or 22,
		TextColor3 = UI.C.ink,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(30, 0),
		Size = UDim2.new(1, -36, 1, 0),
		ZIndex = z + 1,
		Parent = pill,
	})
	return pill, value, icon
end

-- 돈 글씨 (D78, 1214 사용자 "숫자 뒤 '원'만"): 1250 → "1,250", UI.won(1250) → "1,250원". 음수·소수도 받음 (소수는 반올림)
function UI.comma(n)
	n = math.floor((tonumber(n) or 0) + 0.5)
	local s = tostring(math.abs(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	return (n < 0 and "-" or "") .. s
end
function UI.won(n)
	return UI.comma(n) .. "원"
end

-- 금화 아이콘 (🪙 이모지는 Roblox 글꼴에 없어 네모로 나와서 직접 그림). D78부터 돈 표시에는 안 씀 (숫자 뒤 "원")
function UI.coin(parent, size, z)
	local c = new("Frame", {
		Name = "Coin",
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = UI.C.gold,
		ZIndex = z or 1,
		Parent = parent,
	}, { UI.corner("round"), UI.stroke(Color3.fromRGB(176, 112, 20), math.max(1.5, size / 14)), UI.gloss(0.25) })
	new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.6, 0.6),
		BackgroundTransparency = 1,
		ZIndex = (z or 1) + 1,
		Parent = c,
	}, { UI.corner("round"), UI.stroke(Color3.fromRGB(214, 150, 30), math.max(1, size / 18)) })
	return c
end

-- 연탄 아이콘 (2026-11-24 사용자 "서랍장에 연탄 그림 구멍 몇 개 뚫어서 더 연탄처럼"): 위에서 본 연탄 = 짙은 회색 동그라미 + 구멍.
--   size 36 이상이면 진짜 연탄처럼 19구멍(가운데 1 + 안쪽 6 + 바깥 12), 작으면 7구멍(가운데 1 + 6).
function UI.coal(parent, size, z)
	z = z or 1
	local c = new("Frame", {
		Name = "Coal",
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Color3.fromRGB(78, 74, 72),
		ZIndex = z,
		Parent = parent,
	}, { UI.corner("round"), UI.stroke(Color3.fromRGB(36, 34, 34), math.max(1.5, size / 16)), UI.gloss(0.18) })
	local holes = { { 0, 0 } }
	local rings = size >= 36 and { { 0.24, 6, 0 }, { 0.385, 12, 15 } } or { { 0.27, 6, 0 } }
	for _, ring in ipairs(rings) do
		for i = 0, ring[2] - 1 do
			local a = math.rad(ring[3] + 360 * i / ring[2])
			table.insert(holes, { ring[1] * math.cos(a), ring[1] * math.sin(a) })
		end
	end
	local hole = size >= 36 and 0.1 or 0.14
	for _, h in ipairs(holes) do
		new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5 + h[1], 0.5 + h[2]),
			Size = UDim2.fromScale(hole, hole),
			BackgroundColor3 = Color3.fromRGB(20, 18, 18),
			ZIndex = z + 1,
			Parent = c,
		}, { UI.corner("round") })
	end
	return c
end

-- 재료 아이콘 칸 채우기: 연탄은 직접 그린 그림, 나머지는 이모지 글자
function UI.ingredientIcon(ing, parent, textSize, z)
	if ing.id == "coal" then
		local s = math.floor(textSize * 1.3)
		local c = UI.coal(parent, s, z)
		c.AnchorPoint = Vector2.new(0.5, 0.5)
		c.Position = UDim2.fromScale(0.5, 0.5)
		return c
	end
	return UI.text({ Text = ing.icon, TextSize = textSize, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = z, Parent = parent })
end

-- 진행 막대 (초록 채움, 어두운 홈). 반환: back, fill, label
function UI.bar(props)
	local z = props.ZIndex or 1
	local back = new("Frame", {
		Name = props.Name or "Bar",
		Position = props.Position or UDim2.new(),
		AnchorPoint = props.AnchorPoint or Vector2.zero,
		Size = props.Size or UDim2.fromOffset(200, 16),
		BackgroundColor3 = UI.C.softLine, -- 섬 마을: 밝은 칸 (예전 진한 갈색)
		BackgroundTransparency = 0,
		ZIndex = z,
		Parent = props.Parent,
	}, { UI.corner("round") })
	local fill = new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = props.Color or UI.C.green,
		ZIndex = z + 1,
		Parent = back,
	}, { UI.corner("round"), UI.gloss(0.25) })
	local label = UI.text({
		Name = "Text",
		Text = "",
		FontFace = UI.F.round,
		TextSize = props.TextSize or 12,
		TextColor3 = UI.C.white,
		Outline = UI.C.woodDark,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = z + 2,
		Parent = back,
	})
	return back, fill, label
end

---------------------------------------------------------------- 소리
-- 배경 음악 (2026-11-24 사용자 고름): "Sunshine Strum" (DistroKid, 4분 8초). client/Bgm이 골목·가게에서 반복 재생.
-- volume = 평소, makingVolume = 제작 화면 동안 (조금 줄임), fade = 바뀔 때 초
UI.Bgm = {
	id = "rbxassetid://121626073601812",
	volume = 0.3,
	makingVolume = 0.12,
	fade = 1.2,
}
-- 물건을 샀을 때 코인 소리 (2026-11-24 사용자 요청). Roblox 라이선스 효과음만:
-- ProSoundEffects "Coin Throws 1 (SFX)" (동전 여러 개, 2.3초) → 앞 0.8초만 짧게 "짤랑"
local COIN_SOUND = "rbxassetid://9113849579"
local lastCoin = 0
function UI.coinSound()
	local now = os.clock()
	if now - lastCoin < 0.12 then
		return -- 연달아 누르면 한 번만
	end
	lastCoin = now
	local s = Instance.new("Sound")
	s.SoundId = COIN_SOUND
	s.Volume = 0.7
	s.PlaybackSpeed = 1.15
	s.Parent = game:GetService("SoundService")
	s:Play()
	task.delay(0.6, function()
		game:GetService("TweenService"):Create(s, TweenInfo.new(0.25), { Volume = 0 }):Play()
	end)
	task.delay(0.9, function()
		s:Destroy()
	end)
end

return UI
