-- 달고나 라테 미니게임 "우유 붓기 멈추기" (묶음 1204, GDD 24장 D73: 디저트 바 라테, 5~8초, 잘하면 판매가 ×1.2 · 못해도 그대로 팔림)
-- 화면 가운데 판(ViewportFrame)에 유리컵 3D: 바닥에 커피가 깔려 있고, 컵 옆에 목표선(초록 띠).
-- 꾹 누르고 있으면 우유 주전자가 기울며 우유가 차오르고(점점 빨라짐), 손을 떼면 멈춤 (한 번만). 그 위에 달고나 거품을 얹고 결과.
-- 쓰기: local r = Latte.play({ target = 0.78, parent = PlayerGui })  -- 기다렸다가 결과를 돌려줌
--   r = { level (0~1.2, 1 넘으면 넘침), target, diff, good (|level − target| ≤ GOOD_TOL), score 0~100, t (걸린 초), quit }
--   서버(DessertAction "finish")가 같은 식으로 다시 판정 — 여기 값은 화면 보여 주기용.
-- 3D: ReplicatedStorage.Assets.Latte (또는 Assets.Dessert)의 Latte_Glass · Latte_Coffee · Latte_Milk · Latte_Foam · MilkJug
--   (3D 세션 tools/blender/dessert_bar.py → 레퍼런스/dessert_bar/dalgona_dessert_bar.glb, 원점 = 바닥 가운데,
--   층 원기둥은 높이 1 · 바닥 = 컵 안 바닥 0.12 → 코드가 Size.Y를 늘려 채움, 주전자 주둥이 = +X (손잡이 -X).
--   주둥이가 -X인 모델이면 MilkJug에 속성 SpoutDir = -1). 가져오기 전에는 Part 임시 모양.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local UI = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiStyle"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))

local Latte = {}

Latte.GOOD_TOL = 0.05 -- 목표선에서 이만큼 안이면 "딱 맞음" (서버 GrowthConfig G.Desserts.goodTol이 있으면 그 값)
do
	local ok, G = pcall(function()
		return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GrowthConfig"))
	end)
	if ok and type(G) == "table" and type(G.Desserts) == "table" and tonumber(G.Desserts.goodTol) then
		Latte.GOOD_TOL = tonumber(G.Desserts.goodTol)
	end
end
local COFFEE = 0.3 -- 처음 커피 높이 (컵 안 높이 비율)
local FOAM = 0.1 -- 거품 높이
local RATE0, RATE1, RAMP = 0.16, 0.42, 1.6 -- 붓는 빠르기 (초당 비율): 누른 직후 → RAMP초 뒤
local WAIT_MAX = 6 -- 이 시간 동안 안 누르면 저절로 끝 (커피만)
local POUR_MAX = 4.5 -- 한 번에 이만큼 넘게 누르고 있으면 저절로 멈춤
local LEVEL_MAX = 1.2

-- 컵 치수 (3D 세션 parts.txt): 높이 2, 안 바닥 0.12, 안 반지름 0.56 → 채울 수 있는 높이 1.88
local CUP_H, CUP_FLOOR, LAYER_R = 2.0, 0.12, 0.55
local INNER_H = CUP_H - CUP_FLOOR

local C = {
	coffee = Color3.fromRGB(110, 66, 38),
	milk = Color3.fromRGB(246, 236, 222),
	foam = Color3.fromRGB(218, 156, 78),
	glass = Color3.fromRGB(220, 236, 244),
	jug = Color3.fromRGB(196, 200, 206),
	line = Color3.fromRGB(116, 200, 66),
	bg = Color3.fromRGB(255, 246, 226),
}

local function asset(name)
	local a = ReplicatedStorage:FindFirstChild("Assets")
	for _, folder in ipairs({ "Latte", "Dessert" }) do
		local f = a and a:FindFirstChild(folder)
		local x = f and f:FindFirstChild(name, true)
		if x then
			return x
		end
	end
	return nil
end

local function part(parent, name, size, cf, color, props)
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
local function cyl(parent, name, h, r, cf, color, props)
	local p = part(parent, name, Vector3.new(h, r * 2, r * 2), cf * CFrame.Angles(0, 0, math.rad(90)), color, props)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- 에셋 하나 복제 (Model이면 첫 부품만 쓰지 않고 통째로). 원점(바닥 가운데)을 pos에
local function cloneAsset(name, parent, cf)
	local src = asset(name)
	if not src then
		return nil
	end
	local c = src:Clone()
	if c:IsA("Model") then
		c:PivotTo(cf)
	elseif c:IsA("BasePart") then
		c.Anchored = true
		-- 메시 부품의 원점 = 바닥 가운데 → 부품 가운데는 높이 반 위
		c.CFrame = cf * CFrame.new(0, c.Size.Y / 2, 0)
	end
	c.Parent = parent
	return c
end

-- 층 하나: 3D 원기둥 메시(높이 1)가 있으면 Size.Y만 바꾸고, 없으면 Part 원기둥
local function makeLayer(world, name, color)
	local src = asset(name)
	local p
	if src and src:IsA("BasePart") then
		p = src:Clone()
		p.Anchored = true
		p.Parent = world
		return { p = p, mesh = true }
	end
	p = cyl(world, name, 0.01, LAYER_R, CFrame.new(), color)
	return { p = p, mesh = false }
end

local function setLayer(L, y0, h)
	local p = L.p
	if h <= 0.005 then
		p.Transparency = 1
		return
	end
	p.Transparency = 0
	if L.mesh then
		p.Size = Vector3.new(p.Size.X, h, p.Size.Z)
		p.CFrame = CFrame.new(0, y0 + h / 2, 0)
	else
		p.Size = Vector3.new(h, LAYER_R * 2, LAYER_R * 2)
		p.CFrame = CFrame.new(0, y0 + h / 2, 0) * CFrame.Angles(0, 0, math.rad(90))
	end
end

-- 점수: 딱 맞으면 100, 목표에서 멀어질수록 줄어듦 (0.2 차이면 0), 넘치면 0
function Latte.score(level, target)
	local diff = math.abs(level - target)
	if level > 1 then
		return 0, diff, false
	end
	return math.floor(math.clamp(100 - diff / 0.2 * 100, 0, 100) + 0.5), diff, diff <= Latte.GOOD_TOL
end

function Latte.play(opts)
	opts = opts or {}
	local target = math.clamp(tonumber(opts.target) or (0.7 + math.random() * 0.18), 0.45, 0.92)
	local parent = opts.parent or game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")

	-- 화면
	local gui = UI.new("ScreenGui", { Name = "LatteGame", DisplayOrder = 70, ResetOnSpawn = false, IgnoreGuiInset = true, Parent = parent })
	local dim = UI.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45, Parent = gui })
	local card = UI.card and UI.card({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(360, 470), Parent = dim })
		or UI.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(360, 470), BackgroundColor3 = C.bg, Parent = dim }, { UI.corner(18) })
	card.BackgroundTransparency = 0 -- 1222 불투명, 모서리 더 둥글게 (DessertUi와 같게)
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
	UI.new("UISizeConstraint", { MaxSize = Vector2.new(360, 470), Parent = card })
	local scaler = UI.new("UIScale", { Scale = 1, Parent = card })
	local function fit()
		local cam = workspace.CurrentCamera
		local vp = cam and cam.ViewportSize or Vector2.new(800, 600)
		scaler.Scale = math.clamp(math.min(vp.X / 400, vp.Y / 520), 0.55, 1.3)
	end
	fit()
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
	local title = UI.text({ Outline = UI.C.tealDark or Color3.fromRGB(42, 150, 132), TextColor3 = UI.C.white, ZIndex = 2, Text = "달고나 라테", TextSize = 26, FontFace = UI.F.round, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 32), Parent = card })
	local sub = UI.text({ Outline = UI.C.cream, Text = "꾹 누르면 우유가 나와요 · 초록 선에서 손을 떼요", TextSize = 16, TextColor3 = UI.C.soft or Color3.fromRGB(120, 100, 80), TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(14, 46), Size = UDim2.new(1, -28, 0, 38), Parent = card })
	local vpf = UI.new("ViewportFrame", { Position = UDim2.fromOffset(20, 86), Size = UDim2.new(1, -40, 0, 300), BackgroundColor3 = card.BackgroundColor3, Ambient = Color3.fromRGB(190, 180, 170), LightColor = Color3.fromRGB(255, 248, 236), LightDirection = Vector3.new(-0.4, -1, -0.6), Parent = card }, { UI.corner(14) })
	local world = Instance.new("WorldModel")
	world.Parent = vpf
	local cam = Instance.new("Camera")
	cam.FieldOfView = 32
	cam.CFrame = CFrame.lookAt(Vector3.new(0.4, 2.1, -7.4), Vector3.new(0.4, 1.05, 0))
	cam.Parent = vpf
	vpf.CurrentCamera = cam
	local hold = UI.new("TextButton", { Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = vpf })
	local meter = UI.text({ Outline = UI.C.cream, Text = "", TextSize = 20, FontFace = UI.F.round, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.new(0, 0, 1, -76), Size = UDim2.new(1, 0, 0, 30), Parent = card })
	local result = UI.text({ Outline = UI.C.cream, Text = "", TextSize = 22, FontFace = UI.F.round, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, Position = UDim2.new(0, 10, 1, -46), Size = UDim2.new(1, -20, 0, 40), Parent = card })

	-- 3D: 컵 · 층 · 목표선 · 주전자
	local glass = cloneAsset("Latte_Glass", world, CFrame.new())
	if not glass then
		-- 임시 유리컵: 투명 원기둥 + 바닥
		cyl(world, "Latte_Glass", CUP_H, 0.6, CFrame.new(0, CUP_H / 2, 0), C.glass, { Transparency = 0.6, Material = Enum.Material.Glass })
		cyl(world, "GlassFloor", CUP_FLOOR, 0.6, CFrame.new(0, CUP_FLOOR / 2, 0), C.glass, { Transparency = 0.3 })
	end
	local coffee = makeLayer(world, "Latte_Coffee", C.coffee)
	local milk = makeLayer(world, "Latte_Milk", C.milk)
	local foam = makeLayer(world, "Latte_Foam", C.foam)
	local function yOf(frac)
		return CUP_FLOOR + frac * INNER_H
	end
	setLayer(coffee, CUP_FLOOR, COFFEE * INNER_H)
	setLayer(milk, yOf(COFFEE), 0)
	setLayer(foam, 0, 0)
	-- 목표선: 컵 바깥 초록 고리 (허용 폭만큼 두께) + 가는 진한 선
	local band = cyl(world, "TargetBand", Latte.GOOD_TOL * 2 * INNER_H, 0.66, CFrame.new(0, yOf(target), 0), C.line, { Transparency = 0.55, Material = Enum.Material.Neon })
	cyl(world, "TargetLine", 0.03, 0.665, CFrame.new(0, yOf(target), 0), Color3.fromRGB(60, 140, 30), { Material = Enum.Material.Neon })
	-- 주전자: 컵 옆(+X) 위, 주둥이가 컵(-X) 쪽을 보게. 모델 주둥이 = +X (기본, 3D 세션 최종) → 180° 돌림, -X면 그대로
	local src = asset("MilkJug")
	local spout = (src and tonumber(src:GetAttribute("SpoutDir"))) or 1
	local jugHome = CFrame.new(1.25, CUP_H + 0.15, 0) * (spout > 0 and CFrame.Angles(0, math.pi, 0) or CFrame.new())
	local jug = cloneAsset("MilkJug", world, jugHome)
	if not jug then
		local m = Instance.new("Model")
		m.Name = "MilkJug"
		m.Parent = world
		local body = cyl(m, "Body", 1.2, 0.5, jugHome * CFrame.new(0, 0.6, 0), C.jug, { Material = Enum.Material.Metal })
		part(m, "Spout", Vector3.new(0.5, 0.18, 0.24), jugHome * CFrame.new(0.6, 1.05, 0) * CFrame.Angles(0, 0, math.rad(20)), C.jug, { Material = Enum.Material.Metal }) -- 임시 주전자도 주둥이 +X
		m.PrimaryPart = body
		m.WorldPivot = jugHome
		jug = m
	end
	local function setJug(tilt)
		-- 주둥이 쪽(모델 +X = 화면에선 컵 쪽)으로 기울임: 주전자 원점 기준 Z축 회전
		-- 주둥이를 아래로: 모델 +X 주둥이면 Z축 음의 각, -X 주둥이면 양의 각
		local cf = jugHome * CFrame.Angles(0, 0, math.rad(spout > 0 and -tilt or tilt))
		if jug:IsA("Model") then
			jug:PivotTo(cf)
		else
			jug.CFrame = cf * CFrame.new(0, jug.Size.Y / 2, 0)
		end
	end
	local stream = cyl(world, "MilkStream", 1, 0.06, CFrame.new(), C.milk, { Transparency = 1 })

	-- 입력: 판 아무 데나 꾹 (마우스·터치)
	local down, pressedOnce, released = false, false, false
	local conns = {}
	table.insert(conns, hold.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if not released then
				down = true
				pressedOnce = true
			end
		end
	end))
	table.insert(conns, hold.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			if down then
				down = false
				released = true
			end
		end
	end))
	-- 키보드: 스페이스로도
	table.insert(conns, game:GetService("UserInputService").InputBegan:Connect(function(input, gp)
		if not gp and input.KeyCode == Enum.KeyCode.Space and not released then
			down, pressedOnce = true, true
		end
	end))
	table.insert(conns, game:GetService("UserInputService").InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Space and down then
			down, released = false, true
		end
	end))

	-- 붓기
	local level = COFFEE
	local t0 = os.clock()
	local pourT, tilt = 0, 0
	local quit = false
	while true do
		local dt = RunService.RenderStepped:Wait()
		local t = os.clock() - t0
		if not gui.Parent then
			quit = true
			break
		end
		if down then
			pourT += dt
			local rate = RATE0 + (RATE1 - RATE0) * math.clamp(pourT / RAMP, 0, 1)
			level = math.min(LEVEL_MAX, level + rate * dt)
			Sfx.loop("pourGlug", 0.45, 0.9 + pourT * 0.15)
			if pourT > POUR_MAX or level >= LEVEL_MAX then
				down, released = false, true
			end
		else
			Sfx.loop("pourGlug", 0, 1)
		end
		tilt += ((down and 48 or 0) - tilt) * math.clamp(dt * 10, 0, 1)
		setJug(tilt)
		local shown = math.min(level, 1)
		setLayer(milk, yOf(COFFEE), (shown - COFFEE) * INNER_H)
		-- 우유 줄기: 주둥이 아래에서 우유 윗면까지
		if down then
			local top = CUP_H + 0.9
			local bottom = yOf(shown)
			stream.Transparency = 0.05
			stream.Size = Vector3.new(top - bottom, 0.12, 0.12)
			stream.CFrame = CFrame.new(0.15, (top + bottom) / 2, 0) * CFrame.Angles(0, 0, math.rad(90))
		else
			stream.Transparency = 1
		end
		local pct = math.floor(shown * 100 + 0.5)
		meter.Text = level > 1 and "넘쳤어요!" or string.format("%d%%  (목표 %d%%)", pct, math.floor(target * 100 + 0.5))
		if released and tilt < 3 then
			break
		end
		if not pressedOnce and t > WAIT_MAX then
			break
		end
	end
	Sfx.loop("pourGlug", 0, 1)
	stream.Transparency = 1
	local elapsed = os.clock() - t0
	for _, c in ipairs(conns) do
		c:Disconnect()
	end

	-- 달고나 거품 얹기 + 결과
	local score, diff, good = Latte.score(level, target)
	if not quit then
		local top = yOf(math.min(level, 1))
		for k = 1, 10 do
			setLayer(foam, top, FOAM * INNER_H * k / 10)
			task.wait(0.03)
		end
		band.Transparency = good and 0.2 or 0.7
		if level > 1 then
			result.Text = "넘쳤어요 · 그대로 팔려요"
		elseif good then
			result.Text = "딱 맞아요! 팁 ×1.2"
			result.TextColor3 = Color3.fromRGB(70, 150, 40)
			Sfx.play("stepDone", 0.5, 1.1)
		else
			result.Text = (level < target and "조금 모자라요" or "조금 많아요") .. " · 그대로 팔려요"
		end
		sub.Text = ""
		title.Text = good and "완벽한 라테!" or "달고나 라테"
		task.wait(1.3)
		TweenService:Create(dim, TweenInfo.new(0.2), { BackgroundTransparency = 1 }):Play()
		task.wait(0.1)
	end
	gui:Destroy()
	return {
		level = math.floor(level * 1000 + 0.5) / 1000,
		target = target,
		diff = diff,
		good = good,
		score = score,
		t = elapsed,
		quit = quit,
	}
end

return Latte
