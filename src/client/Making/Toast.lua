-- 달고나 토스트 미니게임 "구워진 순간 탭" (묶음 1209, GDD 24장 D73: 식빵 1 + 버터 1, 40, Lv15, 잘하면 ×1.2 · 못해도 그대로 팔림)
-- 토스터에 식빵이 들어가 점점 노릇노릇 → 갈색 → 탐. 아래 굽기 막대가 차오르고 "딱 좋은" 초록 칸이 있음.
-- 알맞게 구워졌다 싶을 때 판(또는 스페이스)을 한 번 누르면 식빵이 톡 튀어 오르고, 버터가 녹고 달고나 조각을 뿌림.
--   local r = Toast.play({ target = 3.4 })   -- target = 딱 알맞게 구워지는 시각 (토스터에 넣은 뒤 초, 서버가 줌)
--   r = { level = 누른 시각(초), target, diff, good (|level − target| ≤ GOOD_TOL), score, t, quit }
--   안 누르면 target + BURN_AFTER초에 저절로 튀어 오름 (탐).
-- 3D: ReplicatedStorage.Assets.Dessert의 Toaster(원점 = 바닥 가운데, 빵 구멍 위가 +Y) · ToastBread(식빵 한 장, 원점 = 아래 가운데) · ButterPat (3D 세션). 없으면 Part.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local UI = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiStyle"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local DessertUi = require(script.Parent:WaitForChild("DessertUi"))

local Toast = {}

Toast.GOOD_TOL = 0.35 -- 목표 시각에서 이만큼(초) 안이면 "딱 알맞음"
do
	local ok, G = pcall(function()
		return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GrowthConfig"))
	end)
	local m = ok and type(G) == "table" and type(G.Desserts) == "table" and type(G.Desserts.menu) == "table" and G.Desserts.menu.toast
	if type(m) == "table" then
		Toast.GOOD_TOL = tonumber(m.goodTol) or Toast.GOOD_TOL
	end
end

local BURN_AFTER = 2.5 -- 목표보다 이만큼 지나도 안 누르면 저절로 튀어 오름
local INTRO = 0.6 -- 빵이 토스터에 내려가는 시간 (이 뒤부터 굽기 시작 = 0초)
local C = {
	raw = Color3.fromRGB(246, 230, 196), -- 생 식빵
	gold = Color3.fromRGB(222, 164, 82), -- 딱 알맞음
	burnt = Color3.fromRGB(70, 44, 28), -- 탐
	crust = Color3.fromRGB(176, 120, 62),
	toaster = Color3.fromRGB(240, 170, 186),
	slot = Color3.fromRGB(60, 50, 52),
	glow = Color3.fromRGB(255, 120, 60),
	butter = Color3.fromRGB(255, 226, 120),
	crumb = Color3.fromRGB(218, 156, 78),
}

-- 구워진 정도 0(생) → 1(딱 알맞음, target) → 2(탐)
local function doneness(t, target)
	if t <= target then
		return math.clamp(t / target, 0, 1)
	end
	return 1 + math.clamp((t - target) / BURN_AFTER, 0, 1)
end
local function breadColor(k)
	if k <= 1 then
		return C.raw:Lerp(C.gold, k)
	end
	return C.gold:Lerp(C.burnt, k - 1)
end

function Toast.score(level, target)
	local diff = math.abs(level - target)
	return math.floor(math.clamp(100 - diff / 1.5 * 100, 0, 100) + 0.5), diff, diff <= Toast.GOOD_TOL
end

function Toast.play(opts)
	opts = opts or {}
	local target = math.clamp(tonumber(opts.target) or (2.6 + math.random() * 1.8), 1.5, 6)
	local ui = DessertUi.new({ name = "ToastGame", title = "달고나 토스트", sub = "노릇노릇해지면 눌러요 · 늦으면 타요!", parent = opts.parent })
	local world, cam = ui.world, ui.cam
	-- 앞에서 조금 위로 본 토스터
	cam.CFrame = CFrame.lookAt(Vector3.new(0, 3.6, -7.2), Vector3.new(0, 1.5, 0))
	local P = DessertUi.part

	-- 토스터 (몸통 + 빵 구멍 + 빨간 열선 빛)
	local toaster = DessertUi.clone("Toaster", world, CFrame.new())
	local glow
	if not toaster then
		P(world, "Toaster", Vector3.new(2.6, 1.8, 1.6), CFrame.new(0, 0.9, 0), C.toaster)
		P(world, "Slot", Vector3.new(1.9, 0.06, 0.34), CFrame.new(0, 1.81, 0), C.slot)
		P(world, "Lever", Vector3.new(0.12, 0.3, 0.3), CFrame.new(1.36, 1.2, 0), Color3.fromRGB(90, 90, 96))
		glow = P(world, "Glow", Vector3.new(1.8, 0.05, 0.28), CFrame.new(0, 1.79, 0), C.glow, { Material = Enum.Material.Neon, Transparency = 1 })
	else
		glow = P(world, "Glow", Vector3.new(1.8, 0.05, 0.28), CFrame.new(0, 1.83, 0), C.glow, { Material = Enum.Material.Neon, Transparency = 1 })
	end
	-- 식빵 (반쯤 들어간 자리 ~ 튀어 오른 자리). 원점 = 아래 가운데
	local bread = DessertUi.clone("ToastBread", world, CFrame.new(0, 3.2, 0))
	local crustPart
	if not bread then
		local m = Instance.new("Model")
		m.Name = "ToastBread"
		m.Parent = world
		crustPart = P(m, "Crust", Vector3.new(1.6, 1.5, 0.22), CFrame.new(0, 0.75, 0), C.crust)
		P(m, "Face", Vector3.new(1.44, 1.36, 0.24), CFrame.new(0, 0.72, 0), C.raw)
		m.WorldPivot = CFrame.new()
		m:PivotTo(CFrame.new(0, 3.2, 0))
		bread = m
	end
	-- 색을 바꿀 부품: 에셋이면 이름에 Crust가 없는 부품 모두, 임시면 Face
	local faces = {}
	for _, d in ipairs(bread:IsA("Model") and bread:GetDescendants() or { bread }) do
		if d:IsA("BasePart") and not d.Name:find("Crust") then
			table.insert(faces, d)
		end
	end
	local function setBread(y, k)
		local cf = CFrame.new(0, y, 0)
		if bread:IsA("Model") then
			bread:PivotTo(cf)
		else
			bread.CFrame = cf * CFrame.new(0, bread.Size.Y / 2, 0)
		end
		local col = breadColor(k)
		for _, f in ipairs(faces) do
			f.Color = col
		end
		if crustPart then
			crustPart.Color = C.crust:Lerp(C.burnt, math.clamp(k - 1, 0, 1))
		end
	end
	local DOWN_Y, UP_Y = 1.0, 2.0 -- 들어간 높이 · 튀어 오른 높이 (빵 아래 끝)

	-- 굽기 막대: 화면 아래, 초록 칸 = 목표 ± GOOD_TOL (막대 끝 = 목표 + BURN_AFTER)
	local total = target + BURN_AFTER
	local bar = UI.new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 86 + 300 - 34), Size = UDim2.new(1, -80, 0, 18), BackgroundColor3 = Color3.fromRGB(90, 70, 56), ZIndex = 6, Parent = ui.card }, { UI.corner(9) })
	UI.new("Frame", { Position = UDim2.fromScale((target - Toast.GOOD_TOL) / total, 0), Size = UDim2.fromScale(2 * Toast.GOOD_TOL / total, 1), BackgroundColor3 = Color3.fromRGB(116, 200, 66), ZIndex = 7, Parent = bar }, { UI.corner(6) })
	local fill = UI.new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.gold, BackgroundTransparency = 0.25, ZIndex = 8, Parent = bar }, { UI.corner(9) })

	local tapped, tapT = false, nil
	local conns = {}
	local t0 = os.clock()
	local function bakeT()
		return os.clock() - t0 - INTRO
	end
	local function tap()
		if tapped then
			return
		end
		local t = bakeT()
		if t < 0 then
			return
		end
		tapped, tapT = true, t
	end
	table.insert(conns, ui.hold.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			tap()
		end
	end))
	table.insert(conns, UserInputService.InputBegan:Connect(function(input, gp)
		if not gp and input.KeyCode == Enum.KeyCode.Space then
			tap()
		end
	end))

	local quit = false
	Sfx.play("metalClink", 0.4, 0.8) -- 레버 내리는 소리
	while true do
		RunService.RenderStepped:Wait()
		if not ui.gui.Parent then
			quit = true
			break
		end
		local t = bakeT()
		if t < 0 then
			-- 빵이 토스터로 내려감
			local a = (t + INTRO) / INTRO
			setBread(3.2 + (DOWN_Y - 3.2) * a * a, 0)
		else
			local k = doneness(t, target)
			setBread(DOWN_Y, k)
			glow.Transparency = 0.35 + 0.25 * math.sin(os.clock() * 6)
			fill.Size = UDim2.fromScale(math.clamp(t / total, 0, 1), 1)
			ui.meter.Text = k < 0.6 and "굽는 중…" or (k < 0.92 and "거의 다 됐어요" or (k <= 1.12 and "노릇노릇!" or "타요!"))
			Sfx.loop("fire", 0.25, 1)
		end
		if tapped or t >= total then
			if not tapped then
				tapT = t
			end
			break
		end
	end
	Sfx.loop("fire", 0, 1)
	glow.Transparency = 1
	local elapsed = os.clock() - t0
	for _, c in ipairs(conns) do
		c:Disconnect()
	end
	local level = tapT or 0
	local score, diff, good = Toast.score(level, target)

	if not quit then
		-- 톡 튀어 오름 + 버터 + 달고나 조각
		Sfx.play("pop", 0.6, 1)
		local k = doneness(level, target)
		for i = 1, 10 do
			local a = i / 10
			setBread(DOWN_Y + (UP_Y - DOWN_Y) * math.sin(a * math.pi / 2) + math.sin(a * math.pi) * 0.4, k)
			task.wait(0.02)
		end
		local topY = UP_Y + 1.5
		if not DessertUi.clone("ButterPat", world, CFrame.new(0, topY, 0)) then
			P(world, "ButterPat", Vector3.new(0.4, 0.14, 0.3), CFrame.new(0, topY + 0.06, 0), C.butter)
		end
		for i = 1, 5 do
			P(world, "Crumb", Vector3.new(0.12, 0.06, 0.1), CFrame.new((i - 3) * 0.2, topY + 0.04, 0) * CFrame.Angles(0, i, 0), C.crumb)
		end
		local why = level < target and "조금 덜 구워졌어요" or "조금 탔어요"
		if not good and level >= total - 0.05 then
			why = "타 버렸어요"
		end
		ui:done(good and "노릇노릇 딱 좋아요! 팁 ×1.2" or (why .. " · 그대로 팔려요"), good, good and "완벽한 토스트!" or nil)
	end
	ui:destroy()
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

return Toast
