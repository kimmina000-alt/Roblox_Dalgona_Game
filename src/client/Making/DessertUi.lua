-- 디저트 미니게임 공용 화면 (묶음 1209: 아이스크림·토스트. 라테는 Making/Latte가 따로 그림 — 같은 모양)
-- 화면 가운데 크림색 카드 + 제목·안내 + 3D 판(ViewportFrame, WorldModel) + 아래 숫자 줄·결과 줄.
--   local ui = DessertUi.new({ title, sub, parent })
--   ui.world (WorldModel), ui.cam (Camera), ui.vpf, ui.hold (판 전체를 덮는 투명 버튼), ui.meter, ui.result, ui.titleL, ui.subL
--   ui:pixelsPerStud(dist) — 카메라에서 dist만큼 떨어진 면에서 1 stud가 화면 몇 픽셀인지 (위에서 내려다볼 때 좌표 바꾸기용)
--   ui:center() — 3D 판 가운데의 화면 좌표 (IgnoreGuiInset 기준)
--   ui:done(text, good) — 결과 글자, 잠깐 보여 주고 사라짐 / ui:destroy()
-- 3D 에셋: ReplicatedStorage.Assets.Dessert (3D 세션). DessertUi.asset(name)으로 찾고, 없으면 각 게임이 Part로 대신.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local UI = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiStyle"))

local DessertUi = {}
DessertUi.__index = DessertUi

local VIEW_H = 300

function DessertUi.asset(name)
	local a = ReplicatedStorage:FindFirstChild("Assets")
	for _, folder in ipairs({ "Dessert", "Latte" }) do
		local f = a and a:FindFirstChild(folder)
		local x = f and f:FindFirstChild(name, true)
		if x then
			return x
		end
	end
	return nil
end

-- 에셋 복제해 원점(바닥 가운데)을 cf에. 없으면 nil
function DessertUi.clone(name, parent, cf)
	local src = DessertUi.asset(name)
	if not src then
		return nil
	end
	local c = src:Clone()
	if c:IsA("Model") then
		c:PivotTo(cf)
	elseif c:IsA("BasePart") then
		c.Anchored = true
		c.CFrame = cf * CFrame.new(0, c.Size.Y / 2, 0)
	end
	c.Parent = parent
	return c
end

function DessertUi.part(parent, name, size, cf, color, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

-- 세운 원기둥 (Part 원기둥은 X축이 길이)
function DessertUi.cyl(parent, name, h, r, cf, color, props)
	local p = DessertUi.part(parent, name, Vector3.new(h, r * 2, r * 2), cf * CFrame.Angles(0, 0, math.rad(90)), color, props)
	p.Shape = Enum.PartType.Cylinder
	return p
end

function DessertUi.new(opts)
	opts = opts or {}
	local parent = opts.parent or game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
	local self = setmetatable({}, DessertUi)
	self.gui = UI.new("ScreenGui", { Name = opts.name or "DessertGame", DisplayOrder = 70, ResetOnSpawn = false, IgnoreGuiInset = true, Parent = parent })
	self.dim = UI.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, Parent = self.gui })
	local card = UI.card({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(360, 470), Parent = self.dim })
	self.card = card
	-- 글씨엔 크림 외곽선 (1218). 카드 바탕은 1222부터 불투명
	card.BackgroundTransparency = 0 -- 1222 사용자 "팝업 반투명 없애기, 모서리 더 둥글게"
	do
		local cr = card:FindFirstChildOfClass("UICorner")
		if cr then
			cr.CornerRadius = UDim.new(0, 28)
		end
		-- 1225 사용자 "테두리 없음": UI.card가 붙이는 테두리를 뺌
		for _, st in ipairs(card:GetChildren()) do
			if st:IsA("UIStroke") then
				st:Destroy()
			end
		end
	end
	local scaler = UI.new("UIScale", { Scale = 1, Parent = card })
	local cam0 = workspace.CurrentCamera
	local vp = cam0 and cam0.ViewportSize or Vector2.new(800, 600)
	scaler.Scale = math.clamp(math.min(vp.X / 400, vp.Y / 520), 0.55, 1.3)
	-- 1219 "섬 마을": 위쪽 청록 제목 띠 (위 모서리만 둥글게), 제목은 흰 글씨
	-- 1234 사용자 "녹색 머리칸 위쪽에 아이보리 보이는 거 정리": 카드 바탕은 투명, 위 청록(카드와 같은 반지름 28, 높이 2R)
	-- + 아래 아이보리 몸통으로 나눠 그려 둥근 모서리에 두 색이 겹쳐 비치는 틈이 없게 (Making/Ui _head와 같은 방식)
	do
		local teal = UI.C.teal or Color3.fromRGB(63, 184, 164)
		local R, h = 28, 44
		local paper = card.BackgroundColor3
		card.BackgroundTransparency = 1
		UI.new("Frame", { Name = "Head", Size = UDim2.new(1, 0, 0, 2 * R), BackgroundColor3 = teal, BorderSizePixel = 0, ZIndex = 1, --[[ 1234 시험: ZIndex 0이면 Global 화면에서 어둠막(dim, 1) 아래로 깔려 어두운 초록 ]] Parent = card }, { UI.corner(R) })
		UI.new("Frame", { Name = "Body", Position = UDim2.fromOffset(0, h), Size = UDim2.new(1, 0, 1, -h), BackgroundColor3 = paper, BorderSizePixel = 0, ZIndex = 1, Parent = card }, { UI.corner(R) })
		UI.new("Frame", { Name = "BodyTop", Position = UDim2.fromOffset(0, h), Size = UDim2.new(1, 0, 0, R), BackgroundColor3 = paper, BorderSizePixel = 0, ZIndex = 1, Parent = card })
	end
	self.titleL = UI.text({ Outline = UI.C.tealDark or Color3.fromRGB(42, 150, 132), TextColor3 = UI.C.white, ZIndex = 2, Text = opts.title or "", TextSize = 26, FontFace = UI.F.round, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 32), Parent = card })
	self.subL = UI.text({ Outline = UI.C.cream, Text = opts.sub or "", TextSize = 16, TextColor3 = UI.C.soft, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(14, 46), Size = UDim2.new(1, -28, 0, 38), Parent = card })
	self.vpf = UI.new("ViewportFrame", { Position = UDim2.fromOffset(20, 86), Size = UDim2.new(1, -40, 0, VIEW_H), BackgroundColor3 = card.BackgroundColor3, Ambient = Color3.fromRGB(190, 180, 170), LightColor = Color3.fromRGB(255, 248, 236), LightDirection = Vector3.new(-0.4, -1, -0.6), Parent = card }, { UI.corner(14) })
	self.world = Instance.new("WorldModel")
	self.world.Parent = self.vpf
	self.cam = Instance.new("Camera")
	self.cam.FieldOfView = 32
	self.cam.Parent = self.vpf
	self.vpf.CurrentCamera = self.cam
	self.hold = UI.new("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = self.vpf })
	self.meter = UI.text({ Outline = UI.C.cream, Text = "", TextSize = 20, FontFace = UI.F.round, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.new(0, 0, 1, -76), Size = UDim2.new(1, 0, 0, 30), Parent = card })
	self.result = UI.text({ Outline = UI.C.cream, Text = "", TextSize = 22, FontFace = UI.F.round, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, Position = UDim2.new(0, 10, 1, -46), Size = UDim2.new(1, -20, 0, 40), Parent = card })
	return self
end

-- 3D 판 가운데 (화면 좌표, IgnoreGuiInset 기준 = 화면 맨 위가 0)
function DessertUi:center()
	return self.vpf.AbsolutePosition + self.vpf.AbsoluteSize / 2
end

-- 카메라에서 dist 떨어진 면의 1 stud = 몇 화면 픽셀 (세로 시야 기준, UIScale까지 반영된 AbsoluteSize)
function DessertUi:pixelsPerStud(dist)
	local h = self.vpf.AbsoluteSize.Y
	return h / (2 * dist * math.tan(math.rad(self.cam.FieldOfView) / 2))
end

-- 입력 좌표(InputObject.Position, 위 메뉴 줄 아래 기준) → IgnoreGuiInset 화면 좌표
function DessertUi.screenOf(input)
	local inset = game:GetService("GuiService"):GetGuiInset()
	return Vector2.new(input.Position.X, input.Position.Y) + inset
end

function DessertUi:done(text, good, title)
	self.result.Text = text
	if good then
		self.result.TextColor3 = Color3.fromRGB(70, 150, 40)
	end
	if title then
		self.titleL.Text = title
	end
	self.subL.Text = ""
	task.wait(1.3)
	TweenService:Create(self.dim, TweenInfo.new(0.2), { BackgroundTransparency = 1 }):Play()
	task.wait(0.1)
end

function DessertUi:destroy()
	if self.gui then
		self.gui:Destroy()
	end
end

return DessertUi
