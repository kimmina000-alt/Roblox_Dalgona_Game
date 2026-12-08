-- 도안 고르기 (제작 시작 전, 결과 화면의 "다른 도안")
-- 도안 카드 격자: 틀 모양(3D 미리 보기), 이름, 등급, 가격. 누르면 그 도안으로 시작.
-- 틀 메시는 ReplicatedStorage.Assets.Cutters. 목록·가격은 Shared.ShapeCatalog.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ShapeCatalog = require(Shared:WaitForChild("ShapeCatalog"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local Picker = {}

-- 2026-11-22 새 스타일(shared/UiStyle): 나무 판 + 크림 카드, 둥근 굵은 글꼴
local UI = require(Shared:WaitForChild("UiStyle"))
local CREAM = UI.C.cream
local INK = UI.C.ink
-- 1218 "모든 팝업·버튼 배경 반투명": 나무 판·도안 카드 바탕을 UiStyle.GLASS(0.3)만큼 비침. 미리 보기 칸·등급 띠는 그대로
-- 1225 사용자 "모든 UI 투명도 없음, 테두리 없음": 판·제목 띠·카드 테두리 없앰. 지금 고른 도안 카드는 테두리 대신 연한 청록 바탕
local PICKED = UI.C.tealLight or Color3.fromRGB(127, 211, 195)
local GLASS = 0 -- 1222 사용자 "만들기 화면 팝업 반투명 없애기": 도안 고르기 판·카드도 불투명 (예전 UI.GLASS)
-- 1219 "섬 마을" (UI 세션 fde1528): 크림 판 + 옅은 테두리 + 청록 제목 띠. UiStyle에 값이 없으면 시안 색
local TEAL = UI.C.teal or Color3.fromRGB(63, 184, 164)
local TEAL_D = UI.C.tealDark or Color3.fromRGB(42, 150, 132)
local LINE = UI.C.softLine or Color3.fromRGB(227, 214, 176)

local function new(class, props)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		if k ~= "Parent" then
			o[k] = v
		end
	end
	o.Parent = props.Parent
	return o
end

local function corner(parent, r)
	new("UICorner", { CornerRadius = UDim.new(0, r), Parent = parent })
end

-- 카드 안 3D 미리 보기: 틀 위에서 내려다봄 (모양 부분이 가운데, 손잡이는 아래로 잘림)
local function preview(parent, entry)
	local vpf = new("ViewportFrame", {
		Name = "Preview",
		BackgroundColor3 = Color3.fromRGB(226, 172, 96), -- 달고나 색 바탕
		Ambient = Color3.fromRGB(190, 190, 195),
		LightColor = Color3.fromRGB(255, 255, 255),
		LightDirection = Vector3.new(-0.4, -1, -0.6),
		Size = UDim2.new(1, -12, 1, -52),
		Position = UDim2.fromOffset(6, 6),
		ZIndex = 33,
		Parent = parent,
	})
	corner(vpf, 13)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Cutters")
	local tpl = folder and folder:FindFirstChild("Cutter_" .. entry.id)
	if tpl then
		local mesh = tpl:Clone()
		for _, c in ipairs(mesh:GetChildren()) do
			c:Destroy() -- 금속 광택 텍스처는 미리 보기에선 어둡게 나와서 뺌
		end
		mesh.Material = Enum.Material.SmoothPlastic
		mesh.Color = Color3.fromRGB(70, 60, 52)
		local c = entry.data.center
		mesh.CFrame = CFrame.new(c.X, 0, -c.Y) * CFrame.Angles(0, math.pi, 0)
		mesh.Parent = vpf
	end
	local cam = new("Camera", { FieldOfView = 22, Parent = vpf })
	cam.CFrame = CFrame.lookAt(Vector3.new(0, 5.75, 0), Vector3.zero, Vector3.new(0, 0, -1)) -- 1207: 모양 약 80% (4.6 → 5.75), 칸 여백
	vpf.CurrentCamera = cam
end

-- 돈 표시: 숫자 뒤 "원", 세 자리마다 쉼표 (D78, 묶음 1214. 값 ×25는 서버·설정이 함)
local function won(n)
	local s = tostring(math.floor((tonumber(n) or 0) + 0.5))
	local k
	repeat
		s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
	until k == 0
	return s .. "원"
end

-- 달고나빵 카드 (2026-11-27 사용자 "모양틀 고를 때 달고나빵 선택할 수 있게"): 틀 대신 봉긋한 빵 모양 미리 보기.
-- 고르면 동그라미(Common) 도안 항목에 bread = true를 얹은 항목을 돌려줌 → 붓고 나서 누르기 대신 설탕 뿌리기 (Steps/Bread)
local function breadEntry()
	local G = require(Shared:WaitForChild("GrowthConfig"))
	local base = ShapeCatalog.get("Circle") or ShapeCatalog.list[1]
	return setmetatable({ bread = true, name = "달고나빵", price = G.BreadBasePrice or 6 }, { __index = base })
end
local function breadPreview(parent)
	local vpf = new("ViewportFrame", {
		Name = "Preview",
		BackgroundColor3 = Color3.fromRGB(246, 226, 190),
		Ambient = Color3.fromRGB(200, 196, 190),
		LightColor = Color3.fromRGB(255, 255, 255),
		LightDirection = Vector3.new(-0.4, -1, -0.6),
		Size = UDim2.new(1, -12, 1, -52),
		Position = UDim2.fromOffset(6, 6),
		ZIndex = 33,
		Parent = parent,
	})
	corner(vpf, 13)
	local ok, look = pcall(function()
		return require(Shared:WaitForChild("DalgonaLook")).build({ s = "Circle", g = "Good", bread = true, id = 1 }, { diameter = 1.6, stick = false })
	end)
	if ok and look then
		look:PivotTo(CFrame.new())
		look.Parent = vpf
	end
	local cam = new("Camera", { FieldOfView = 30, Parent = vpf })
	cam.CFrame = CFrame.lookAt(Vector3.new(0, 2.6, 2.2), Vector3.new(0, 0.1, 0))
	vpf.CurrentCamera = cam
end

-- 도구가 모자랄 때 (GDD 25-3, 묶음 1214) MakingClient가 고르기 화면 없이 씀
Picker.breadEntry = breadEntry

-- 반환: ShapeCatalog 항목(달고나빵이면 bread = true), 또는 nil (중간에 나감)
function Picker.run(ctx, currentId)
	local ui = ctx.ui
	local chosen = nil

	local quality = ui.root:FindFirstChild("Quality")
	local qualityWas = quality and quality.Visible
	if quality then
		quality.Visible = false
	end
	ui:say("어떤 모양으로 만들까요?", "어려운 도안일수록 비싸게 팔려요")

	local dim = new("Frame", {
		Name = "CutterPickerDim",
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1, -- 1252 사용자 "도안 고르기 밑에 검은 배경 삭제" (틀만 남김, 지우기는 끝에서 그대로)
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 30,
		Parent = ui.root,
	})
	local panel = new("Frame", {
		Name = "CutterPicker",
		-- 1252 사용자 "높이 중앙 정렬": 화면 세로 가운데. 높이 0.74 → 위 끝이 "어떤 모양으로 만들까요?" 띠 아래 (폰 기준 460에서 약 60)
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0.94, 0, 0.74, 0),
		BackgroundColor3 = UI.C.cream,
		BackgroundTransparency = GLASS,
		ZIndex = 31,
		Parent = ui.root,
	})
	corner(panel, 36) -- 1222: 더 둥글게
	-- 제목 = 청록 띠 (둥근 알약, 흰 글씨)
	local title = new("TextLabel", {
		Text = "도안 고르기",
		FontFace = UI.F.heavy,
		TextSize = 24,
		TextColor3 = Color3.new(1, 1, 1),
		BackgroundColor3 = TEAL,
		BackgroundTransparency = GLASS,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(20, 8),
		Size = UDim2.fromOffset(0, 36),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = 32,
		Parent = panel,
	})
	corner(title, 18)
	new("UIPadding", { PaddingLeft = UDim.new(0, 22), PaddingRight = UDim.new(0, 22), Parent = title })
	UI.stroke(TEAL_D, 2.2, true).Parent = title
	new("TextLabel", {
		Text = "등급이 높을수록 선이 많고 어려워요",
		FontFace = UI.F.bold,
		TextSize = 16,
		TextColor3 = TEAL_D,
		BackgroundTransparency = 1,
		TextStrokeColor3 = UI.C.cream,
		TextStrokeTransparency = 0.3,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -18, 0, 8),
		Size = UDim2.new(0.5, -18, 0, 34),
		ZIndex = 32,
		Parent = panel,
	})
	local scroll = new("ScrollingFrame", {
		Name = "Grid",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(10, 50),
		Size = UDim2.new(1, -20, 1, -58),
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = TEAL,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ZIndex = 32,
		Parent = panel,
	})
	local cols = 6
	new("UIGridLayout", {
		CellSize = UDim2.new(1 / cols, -8, 0, 150),
		CellPadding = UDim2.fromOffset(8, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = scroll,
	})
	new("UIPadding", { PaddingBottom = UDim.new(0, 8), PaddingRight = UDim.new(0, 6), Parent = scroll })

	-- 맨 앞: 달고나빵 (틀 없이, 잠금 없음)
	do
		local G = require(Shared:WaitForChild("GrowthConfig"))
		local card = new("TextButton", { Name = "Bread", Text = "", AutoButtonColor = true, BackgroundColor3 = currentId == "Bread" and PICKED or CREAM, BackgroundTransparency = GLASS, LayoutOrder = 0, ZIndex = 32, Parent = scroll })
		corner(card, 20)
		breadPreview(card)
		new("TextLabel", { Text = "달고나빵", FontFace = UI.F.heavy, TextSize = 17, TextColor3 = INK, TextStrokeColor3 = CREAM, TextStrokeTransparency = 0.3, BackgroundTransparency = 1, Position = UDim2.new(0, 4, 1, -45), Size = UDim2.new(1, -8, 0, 20), ZIndex = 33, Parent = card })
		local tag = new("TextLabel", { Text = "틀 없음 · " .. won(G.BreadBasePrice or 6), FontFace = UI.F.heavy, TextSize = 13, TextColor3 = Color3.new(1, 1, 1), BackgroundColor3 = Color3.fromRGB(214, 150, 74), Position = UDim2.new(0, 8, 1, -24), Size = UDim2.new(1, -16, 0, 19), ZIndex = 33, Parent = card })
		corner(tag, 8)
		card.Activated:Connect(function()
			Sfx.play("pop", 0.6, 1.1)
			chosen = breadEntry()
		end)
	end
	for i, entry in ipairs(ShapeCatalog.list) do
		local g = ShapeCatalog.grade(entry.grade)
		local card = new("TextButton", {
			Name = entry.id,
			Text = "",
			AutoButtonColor = true,
			BackgroundColor3 = entry.id == currentId and PICKED or CREAM,
			BackgroundTransparency = GLASS,
			LayoutOrder = i,
			ZIndex = 32,
			Parent = scroll,
		})
		corner(card, 20)
		preview(card, entry)
		new("TextLabel", {
			Text = entry.name,
			FontFace = UI.F.heavy,
			TextSize = 17,
			TextScaled = false,
			TextColor3 = INK,
			TextStrokeColor3 = CREAM,
			TextStrokeTransparency = 0.3,
			BackgroundTransparency = 1,
			Position = UDim2.new(0, 4, 1, -45),
			Size = UDim2.new(1, -8, 0, 20),
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 33,
			Parent = card,
		})
		local tag = new("TextLabel", {
			Text = g.label .. " · " .. won(entry.price),
			FontFace = UI.F.heavy,
			TextSize = 13,
			TextColor3 = Color3.new(1, 1, 1),
			BackgroundColor3 = g.color,
			Position = UDim2.new(0, 8, 1, -24),
			Size = UDim2.new(1, -16, 0, 19),
			ZIndex = 33,
			Parent = card,
		})
		corner(tag, 8)
		-- 도안 해금 (성장 Phase 4, 2026-11-20): 서버가 준 목록(속성 UnlockedShapes)에 없으면 잠금
		local unlockedAttr = game:GetService("Players").LocalPlayer:GetAttribute("UnlockedShapes")
		local locked = type(unlockedAttr) == "string" and not table.find(string.split(unlockedAttr, ","), entry.id)
		if locked then
			local G = require(Shared:WaitForChild("GrowthConfig"))
			local need = G.UnlockLevel[entry.grade]
			local cover = new("TextLabel", {
				Text = need and ("🔒 Lv" .. need) or "🔒 도감",
				FontFace = UI.F.heavy,
				TextSize = 18,
				TextColor3 = Color3.new(1, 1, 1),
				BackgroundColor3 = Color3.fromRGB(40, 30, 24),
				BackgroundTransparency = 0.35,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 34,
				Parent = card,
			})
			corner(cover, 16)
		end
		card.Activated:Connect(function()
			if locked then
				return
			end
			Sfx.play("pop", 0.6, 1.1)
			chosen = entry
		end)
	end

	-- 1264: 골라 둔 도안(주문 창 [만들기]의 주문 도안 등)이 아래 줄이라 안 보이면 그 카드가 보이게 내림 (CanvasPosition = 화면 픽셀)
	local pickedCard = currentId and scroll:FindFirstChild(currentId)
	if pickedCard then
		task.defer(function()
			task.wait()
			if not pickedCard.Parent then
				return
			end
			local over = (pickedCard.AbsolutePosition.Y + pickedCard.AbsoluteSize.Y + 8) - (scroll.AbsolutePosition.Y + scroll.AbsoluteWindowSize.Y)
			if over > 0 then
				scroll.CanvasPosition = Vector2.new(0, scroll.CanvasPosition.Y + over)
			end
		end)
	end

	while not chosen do
		local dt = ctx.frame()
		if not dt then
			break
		end
	end
	dim:Destroy()
	panel:Destroy()
	if quality then
		quality.Visible = qualityWas
	end
	return chosen
end

return Picker
