-- 달고나 토스트 미니게임 "구워진 순간 탭" (묶음 1209, GDD 24장 D73: 식빵 1 + 버터 1, 40, Lv15, 잘하면 ×1.2 · 못해도 그대로 팔림)
-- 토스터에 식빵이 들어가 점점 노릇노릇 → 갈색 → 탐. 아래 굽기 막대가 차오르고 "딱 좋은" 초록 칸이 있음.
-- 알맞게 구워졌다 싶을 때 판(또는 스페이스)을 한 번 누르면 식빵이 톡 튀어 오르고, 버터가 녹고 달고나 조각을 뿌림.
--   local r = Toast.play({ gold = { 3.2, 4.1 }, burn = 6.5 })   -- 서버(game "toast")가 줌: 알맞은 구간(초) · 타는 초, start 응답을 받은 때부터
--   r = { level = 누른 시각(초, 시작부터), target(구간 가운데), diff, good (구간 안), score, t, quit }
--   서버 DessertService (feat/dessert-menu-1209): finish { t = level } → gold 안이면 잘함 (×1.2), burn을 넘기면 탄 토스트(그래도 팔림)
--   안 누르면 burn초에 저절로 튀어 오름 (탐). gold가 없으면 target ± GOOD_TOL, burn = target + BURN_AFTER
-- 3D: ReplicatedStorage.Assets.Dessert (3D 세션, MeshPart): Toaster 2.7 × 1.8 × 1.7 (원점 바닥, 윗면 빵 구멍 2개 z ±0.3, 앞 -Z),
--   ToastBread (Model: ToastBread_Crumb 속 — 텍스처 지우고 색으로 굽기 + ToastBread_Crust 테두리, 1.73 × 1.90 × 0.22, 피벗 = 아래 가운데),
--   ButterPat (또는 Butter). 예전 이름 Toast_Crumb·Toast_Crust MeshPart도 받음. 없으면 Part.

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
local INTRO = 0.6 -- 빵이 토스터로 내려가는 연출 시간 (굽기는 시작부터 셈 — 서버 시각과 같게)
local C = {
	raw = Color3.fromRGB(246, 230, 190), -- 생 식빵 (3D 세션 제안 색)
	gold = Color3.fromRGB(226, 176, 104), -- 딱 알맞음
	burnt = Color3.fromRGB(110, 70, 40), -- 탐
	crust = Color3.fromRGB(176, 120, 62),
	toaster = Color3.fromRGB(240, 170, 186),
	slot = Color3.fromRGB(60, 50, 52),
	glow = Color3.fromRGB(255, 120, 60),
	butter = Color3.fromRGB(255, 226, 120),
	crumb = Color3.fromRGB(218, 156, 78),
}

-- 구워진 정도 0(생) → 1(딱 알맞음, target) → 2(탐, burn)
local function doneness(t, target, burn)
	if t <= target then
		return math.clamp(t / target, 0, 1)
	end
	return 1 + math.clamp((t - target) / math.max(burn - target, 0.1), 0, 1)
end
local function breadColor(k)
	if k <= 1 then
		return C.raw:Lerp(C.gold, k)
	end
	return C.gold:Lerp(C.burnt, k - 1)
end

function Toast.score(level, target, tol)
	local diff = math.abs(level - target)
	return math.floor(math.clamp(100 - diff / 1.5 * 100, 0, 100) + 0.5), diff, diff <= (tol or Toast.GOOD_TOL)
end

function Toast.play(opts)
	opts = opts or {}
	local gold = type(opts.gold) == "table" and tonumber(opts.gold[1]) and tonumber(opts.gold[2]) and opts.gold or nil
	local target, tol, total
	if gold then
		target, tol = (gold[1] + gold[2]) / 2, math.abs(gold[2] - gold[1]) / 2
	else
		target, tol = math.clamp(tonumber(opts.target) or (2.6 + math.random() * 1.8), 1.5, 6), Toast.GOOD_TOL
	end
	total = tonumber(opts.burn) or (target + BURN_AFTER)
	local ui = DessertUi.new({ name = "ToastGame", title = "달고나 토스트", sub = "노릇노릇해지면 눌러요 · 늦으면 타요!", parent = opts.parent })
	local world, cam = ui.world, ui.cam
	-- 앞에서 조금 위로 본 토스터
	cam.CFrame = CFrame.lookAt(Vector3.new(0, 3.6, -7.2), Vector3.new(0, 1.5, 0))
	local P = DessertUi.part

	-- 토스터 (몸통 + 빵 구멍 2줄 z ±0.3 + 빨간 열선 빛). 빵은 앞 구멍(z -0.3, 카메라 쪽)에
	local SLOT_Z = -0.3
	local toaster = DessertUi.clone("Toaster", world, CFrame.new())
	if not toaster then
		P(world, "Toaster", Vector3.new(2.7, 1.8, 1.7), CFrame.new(0, 0.9, 0), C.toaster)
		for _, z in ipairs({ -0.3, 0.3 }) do
			P(world, "Slot", Vector3.new(1.9, 0.06, 0.26), CFrame.new(0, 1.81, z), C.slot)
		end
		P(world, "Lever", Vector3.new(0.12, 0.3, 0.3), CFrame.new(-1.41, 1.2, 0), Color3.fromRGB(90, 90, 96))
	end
	local glows = {}
	for _, z in ipairs({ -0.3, 0.3 }) do
		table.insert(glows, P(world, "Glow", Vector3.new(1.8, 0.05, 0.22), CFrame.new(0, 1.83, z), C.glow, { Material = Enum.Material.Neon, Transparency = 1 }))
	end
	-- 식빵 (반쯤 들어간 자리 ~ 튀어 오른 자리). 원점 = 아래 가운데
	local bread, crustPart
	-- 3D 식빵 Model ToastBread (ToastBread_Crumb + ToastBread_Crust, 피벗 = 아래 가운데, 3D 세션 최종)
	local model = DessertUi.asset("ToastBread")
	if model and model:IsA("Model") then
		bread = DessertUi.clone("ToastBread", world, CFrame.new(0, 3.2, SLOT_Z))
	end
	-- (예전 이름) 따로 있는 MeshPart Toast_Crumb + Toast_Crust
	local crumbSrc, crustSrc = DessertUi.asset("Toast_Crumb"), DessertUi.asset("Toast_Crust")
	if not bread and crumbSrc and crumbSrc:IsA("BasePart") then
		-- 3D 식빵: 속(Crumb, 텍스처 지우고 색으로 굽기) + 테두리(Crust, 그대로). 둘 다 가운데 기준 → 아래 가운데를 원점으로 묶음
		local m = Instance.new("Model")
		m.Name = "ToastBread"
		m.Parent = world
		for _, src in ipairs({ crumbSrc, crustSrc }) do
			if src and src:IsA("BasePart") then
				local c = src:Clone()
				c.Anchored = true
				c.CFrame = CFrame.new(0, crumbSrc.Size.Y / 2, 0) * (src.CFrame - src.Position)
				if src == crumbSrc and c:IsA("MeshPart") then
					c.TextureID = ""
				end
				c.Parent = m
			end
		end
		m.WorldPivot = CFrame.new()
		m:PivotTo(CFrame.new(0, 3.2, SLOT_Z))
		bread = m
	end
	if not bread then
		local m = Instance.new("Model")
		m.Name = "ToastBread"
		m.Parent = world
		crustPart = P(m, "Crust", Vector3.new(1.6, 1.5, 0.22), CFrame.new(0, 0.75, 0), C.crust)
		P(m, "Face", Vector3.new(1.44, 1.36, 0.24), CFrame.new(0, 0.72, 0), C.raw)
		m.WorldPivot = CFrame.new()
		m:PivotTo(CFrame.new(0, 3.2, SLOT_Z))
		bread = m
	end
	-- 색을 바꿀 부품: 이름에 Crust가 없는 부품 모두 (3D = ToastBread_Crumb, 임시 = Face). 메시 흰 칸 텍스처는 지워야 색이 보임
	local faces = {}
	for _, d in ipairs(bread:IsA("Model") and bread:GetDescendants() or { bread }) do
		if d:IsA("BasePart") and not d.Name:find("Crust") then
			if d:IsA("MeshPart") then
				d.TextureID = ""
			end
			table.insert(faces, d)
		end
	end
	local function setBread(y, k)
		local cf = CFrame.new(0, y, SLOT_Z)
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
	local DOWN_Y, UP_Y = 0.45, 1.5 -- 들어간 높이 · 튀어 오른 높이 (빵 아래 끝, 토스터 윗면 1.8)

	-- 굽기 막대: 화면 아래, 초록 칸 = 알맞은 구간 (막대 끝 = burn)
	local bar = UI.new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 86 + 300 - 34), Size = UDim2.new(1, -80, 0, 18), BackgroundColor3 = Color3.fromRGB(90, 70, 56), ZIndex = 6, Parent = ui.card }, { UI.corner(9) })
	UI.new("Frame", { Position = UDim2.fromScale((target - tol) / total, 0), Size = UDim2.fromScale(2 * tol / total, 1), BackgroundColor3 = Color3.fromRGB(116, 200, 66), ZIndex = 7, Parent = bar }, { UI.corner(6) })
	local fill = UI.new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.gold, BackgroundTransparency = 0.25, ZIndex = 8, Parent = bar }, { UI.corner(9) })

	local tapped, tapT = false, nil
	local conns = {}
	local t0 = os.clock()
	local function bakeT()
		return os.clock() - t0 -- 서버도 start 응답부터 셈
	end
	local function tap()
		if tapped then
			return
		end
		tapped, tapT = true, bakeT()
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
		local k = doneness(t, target, total)
		if t < INTRO then
			-- 빵이 토스터로 내려감 (굽기는 이미 시작)
			local a = t / INTRO
			setBread(3.2 + (DOWN_Y - 3.2) * a * a, k)
		else
			setBread(DOWN_Y, k)
		end
		for _, g in ipairs(glows) do
			g.Transparency = 0.35 + 0.25 * math.sin(os.clock() * 6)
		end
		fill.Size = UDim2.fromScale(math.clamp(t / total, 0, 1), 1)
		ui.meter.Text = k < 0.6 and "굽는 중…" or (k < 0.92 and "거의 다 됐어요" or (k <= 1.12 and "노릇노릇!" or "타요!"))
		Sfx.loop("fire", 0.25, 1)
		if tapped or t >= total then
			if not tapped then
				tapT = t
			end
			break
		end
	end
	Sfx.loop("fire", 0, 1)
	for _, g in ipairs(glows) do
		g.Transparency = 1
	end
	local elapsed = os.clock() - t0
	for _, c in ipairs(conns) do
		c:Disconnect()
	end
	local level = tapT or 0
	local score, diff, good = Toast.score(level, target, tol)

	if not quit then
		-- 톡 튀어 오름 + 버터 + 달고나 조각
		Sfx.play("pop", 0.6, 1)
		local k = doneness(level, target, total)
		for i = 1, 10 do
			local a = i / 10
			setBread(DOWN_Y + (UP_Y - DOWN_Y) * math.sin(a * math.pi / 2) + math.sin(a * math.pi) * 0.4, k)
			task.wait(0.02)
		end
		-- 버터·달고나 조각은 빵 앞면(카메라 쪽)에 붙임
		local face = CFrame.new(0, UP_Y + 1.0, SLOT_Z - 0.13) * CFrame.Angles(math.rad(90), 0, 0)
		if not (DessertUi.clone("Butter", world, face) or DessertUi.clone("ButterPat", world, face)) then
			P(world, "Butter", Vector3.new(0.5, 0.12, 0.34), face, C.butter)
		end
		for i = 1, 5 do
			P(world, "Crumb", Vector3.new(0.12, 0.06, 0.1), CFrame.new((i - 3) * 0.24, UP_Y + 0.55 + (i % 2) * 0.5, SLOT_Z - 0.14) * CFrame.Angles(math.rad(90), i, 0), C.crumb)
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
