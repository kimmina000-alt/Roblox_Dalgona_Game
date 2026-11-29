-- 달고나 아이스크림 미니게임 "원 그려 퍼 올리기" (묶음 1209, GDD 24장 D73: 아이스크림 1 + 콘 1, 45, Lv12, 잘하면 ×1.2 · 못해도 그대로 팔림)
-- 위에서 내려다본 아이스크림 통. 점선 고리(목표 크기)를 따라 꾹 누른 채 한 바퀴 원을 그리면 주걱이 따라가며 아이스크림이 동글게 말려 올라옴.
-- 한 바퀴를 다 돌거나 손을 떼면 끝 → 공이 콘 위로 올라가고 달고나 조각을 뿌림.
--   local r = IceCream.play({ target = 0.65 })   -- target = 목표 원 크기 (통 반지름 대비, 서버가 줌)
--   r = { level = 그린 원 평균 크기(통 반지름 대비), round = 0~1 원에 가까운 정도(한 바퀴 못 채우면 그만큼 깎음), target, good, score, t, quit }
--   good = |level − target| ≤ GOOD_TOL and round ≥ ROUND_MIN (서버 DessertService가 같은 식으로 다시 판정 — 여기 값은 화면용)
-- 3D: ReplicatedStorage.Assets.Dessert의 IceTub(통) · IceScoop(주걱, 원점 = 퍼는 머리 가운데) · IceCone(콘, 원점 = 바닥) · IceBall(공) (3D 세션). 없으면 Part.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Sfx = require(script.Parent:WaitForChild("Sfx"))
local DessertUi = require(script.Parent:WaitForChild("DessertUi"))

local IceCream = {}

IceCream.GOOD_TOL = 0.08 -- 목표 크기와 이만큼 안
IceCream.ROUND_MIN = 0.75 -- 동그란 정도 이상
do
	local ok, G = pcall(function()
		return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GrowthConfig"))
	end)
	local m = ok and type(G) == "table" and type(G.Desserts) == "table" and type(G.Desserts.menu) == "table" and G.Desserts.menu.icecream
	if type(m) == "table" then
		IceCream.GOOD_TOL = tonumber(m.goodTol) or IceCream.GOOD_TOL
		IceCream.ROUND_MIN = tonumber(m.roundMin) or IceCream.ROUND_MIN
	end
end

local R = 1.6 -- 통 안 반지름 (stud)
local CAM_H = 8 -- 카메라 높이 (아이스크림 윗면에서)
local WAIT_MAX, DRAW_MAX = 6, 6
local C = {
	tub = Color3.fromRGB(150, 196, 222),
	cream = Color3.fromRGB(252, 238, 214),
	guide = Color3.fromRGB(116, 200, 66),
	scoop = Color3.fromRGB(196, 200, 206),
	cone = Color3.fromRGB(214, 160, 92),
	crumb = Color3.fromRGB(218, 156, 78),
}

-- 점수: 크기·동그란 정도를 반씩 (화면 표시용)
function IceCream.score(level, round, target)
	local diff = math.abs(level - target)
	local sizeS = math.clamp(1 - diff / 0.3, 0, 1)
	local s = math.floor((sizeS * 0.5 + math.clamp(round, 0, 1) * 0.5) * 100 + 0.5)
	return s, diff, diff <= IceCream.GOOD_TOL and round >= IceCream.ROUND_MIN
end

function IceCream.play(opts)
	opts = opts or {}
	local target = math.clamp(tonumber(opts.target) or (0.55 + math.random() * 0.2), 0.35, 0.85)
	local ui = DessertUi.new({ name = "IceCreamGame", title = "달고나 아이스크림", sub = "꾹 누른 채 초록 점선을 따라 한 바퀴 그려요", parent = opts.parent })
	local world, cam = ui.world, ui.cam
	-- 위에서 내려다봄: 화면 위 = -Z, 화면 오른쪽 = +X
	cam.CFrame = CFrame.new(0, CAM_H, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
	local P, cyl = DessertUi.part, DessertUi.cyl

	-- 통 + 아이스크림 윗면 (y 0)
	if not DessertUi.clone("IceTub", world, CFrame.new(0, -1.2, 0)) then
		cyl(world, "IceTub", 1.2, R + 0.18, CFrame.new(0, -0.62, 0), C.tub)
	end
	cyl(world, "Cream", 0.1, R, CFrame.new(0, -0.05, 0), C.cream, { Material = Enum.Material.Sand })
	-- 목표 점선 고리
	local dashes = 28
	for k = 0, dashes - 1 do
		local a = 2 * math.pi * k / dashes
		local rr = target * R
		P(world, "Guide", Vector3.new(0.05, 0.04, 2 * math.pi * rr / dashes * 0.55), CFrame.new(math.cos(a) * rr, 0.03, math.sin(a) * rr) * CFrame.Angles(0, -a, 0), C.guide, { Material = Enum.Material.Neon })
	end
	-- 콘 (오른쪽 아래, 통 밖)
	local coneAt = Vector3.new(R + 1.0, 0, R * 0.6)
	if not DessertUi.clone("IceCone", world, CFrame.new(coneAt - Vector3.new(0, 1.6, 0))) then
		local cone = P(world, "IceCone", Vector3.new(0.9, 0.9, 0.9), CFrame.new(coneAt + Vector3.new(0, -0.2, 0)), C.cone, { Shape = Enum.PartType.Ball })
		cone.Material = Enum.Material.Wood
	end
	-- 주걱 + 말려 올라오는 공
	local scoop = DessertUi.clone("IceScoop", world, CFrame.new(0, 0.2, R + 0.8))
	if not scoop then
		local m = Instance.new("Model")
		m.Name = "IceScoop"
		m.Parent = world
		local head = P(m, "Head", Vector3.new(0.6, 0.18, 0.6), CFrame.new(0, 0.2, 0), C.scoop, { Shape = Enum.PartType.Cylinder, Material = Enum.Material.Metal })
		head.CFrame = CFrame.new(0, 0.2, 0) * CFrame.Angles(0, 0, math.rad(90))
		P(m, "Handle", Vector3.new(0.14, 0.12, 1.4), CFrame.new(0, 0.3, 0.85), Color3.fromRGB(150, 96, 60), { Material = Enum.Material.Wood })
		m.WorldPivot = CFrame.new(0, 0.2, 0) -- PrimaryPart는 안 정함 (돌려 놓은 원기둥 기준이면 통째로 눕음)
		m:PivotTo(CFrame.new(0, 0.2, R + 0.8))
		scoop = m
	end
	local ball = DessertUi.clone("IceBall", world, CFrame.new(0, -5, 0))
	if not ball then
		ball = P(world, "IceBall", Vector3.new(0.1, 0.1, 0.1), CFrame.new(0, -5, 0), C.cream, { Shape = Enum.PartType.Ball, Material = Enum.Material.Sand })
	end
	local function setScoop(pos, k)
		local cf = CFrame.new(pos.X, 0.2, pos.Z)
		if scoop:IsA("Model") then
			scoop:PivotTo(cf)
		else
			scoop.CFrame = cf
		end
		-- 공: 한 바퀴 비율 k만큼 자람 (주걱 위)
		local s = 0.25 + 0.75 * math.clamp(k, 0, 1)
		if ball:IsA("BasePart") then
			ball.Size = Vector3.new(0.9, 0.9, 0.9) * s
			ball.CFrame = CFrame.new(pos.X, 0.35 + 0.3 * s, pos.Z)
		else
			ball:ScaleTo(math.max(0.05, s))
			ball:PivotTo(CFrame.new(pos.X, 0.35 + 0.3 * s, pos.Z))
		end
	end

	-- 화면 좌표 → 통 기준 (X, Z) stud
	local pps = ui:pixelsPerStud(CAM_H)
	local function toWorld(sp)
		local c = ui:center()
		return Vector3.new((sp.X - c.X) / pps, 0, (sp.Y - c.Y) / pps)
	end

	local down, started, finished = false, false, false
	local radii, swept, lastA = {}, 0, nil
	local last = nil
	local conns = {}
	local function feed(sp)
		local w = toWorld(sp)
		last = w
		local r = Vector2.new(w.X, w.Z).Magnitude
		if r < 0.15 then
			return -- 가운데 근처는 각도가 튐
		end
		local a = math.atan2(w.Z, w.X)
		if lastA then
			local d = a - lastA
			if d > math.pi then
				d -= 2 * math.pi
			elseif d < -math.pi then
				d += 2 * math.pi
			end
			swept += d
		end
		lastA = a
		table.insert(radii, r / R)
		if math.abs(swept) >= 2 * math.pi then
			finished = true
		end
	end
	local function isPress(input)
		return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
	end
	table.insert(conns, ui.hold.InputBegan:Connect(function(input)
		if isPress(input) and not finished then
			down, started = true, true
			feed(DessertUi.screenOf(input))
		end
	end))
	table.insert(conns, UserInputService.InputChanged:Connect(function(input)
		if down and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			feed(DessertUi.screenOf(input))
		end
	end))
	table.insert(conns, UserInputService.InputEnded:Connect(function(input)
		if down and isPress(input) then
			down = false
			finished = true
		end
	end))

	local t0 = os.clock()
	local drawT = 0
	local quit = false
	while true do
		local dt = RunService.RenderStepped:Wait()
		if not ui.gui.Parent then
			quit = true
			break
		end
		local t = os.clock() - t0
		if down then
			drawT += dt
			Sfx.loop("stirCream", 0.4, 1)
		else
			Sfx.loop("stirCream", 0, 1)
		end
		local k = math.abs(swept) / (2 * math.pi)
		setScoop(last or Vector3.new(0, 0, R + 0.8), started and k or 0)
		ui.meter.Text = started and string.format("%d%% 한 바퀴", math.floor(math.min(k, 1) * 100)) or ""
		if finished or (not started and t > WAIT_MAX) or drawT > DRAW_MAX then
			break
		end
	end
	Sfx.loop("stirCream", 0, 1)
	local elapsed = os.clock() - t0
	for _, c in ipairs(conns) do
		c:Disconnect()
	end

	-- 결과: 평균 크기, 동그란 정도 (반지름 흔들림이 적을수록 + 한 바퀴를 다 채울수록)
	local n = #radii
	local mean, sd = 0, 0
	for _, r in ipairs(radii) do
		mean += r
	end
	mean = n > 0 and mean / n or 0
	for _, r in ipairs(radii) do
		sd += (r - mean) ^ 2
	end
	sd = n > 1 and math.sqrt(sd / n) or 1
	local cover = math.clamp(math.abs(swept) / (2 * math.pi), 0, 1)
	local round = mean > 0 and math.clamp(1 - (sd / mean) * 3, 0, 1) * cover or 0
	local score, diff, good = IceCream.score(mean, round, target)

	if not quit then
		-- 공을 콘 위로 + 달고나 조각
		local from = last or Vector3.zero
		for i = 1, 12 do
			local a = i / 12
			local p = from:Lerp(coneAt, a) + Vector3.new(0, math.sin(a * math.pi) * 0.8, 0)
			if ball:IsA("BasePart") then
				ball.CFrame = CFrame.new(p.X, 0.6 + p.Y, p.Z)
			else
				ball:PivotTo(CFrame.new(p.X, 0.6 + p.Y, p.Z))
			end
			task.wait(0.03)
		end
		for i = 1, 6 do
			local a = math.random() * math.pi * 2
			P(world, "Crumb", Vector3.new(0.12, 0.06, 0.1), CFrame.new(coneAt + Vector3.new(math.cos(a) * 0.25, 1.05, math.sin(a) * 0.25)) * CFrame.Angles(0, a, 0), C.crumb)
		end
		Sfx.play(good and "stepDone" or "pop", 0.5, 1.1)
		local why
		if cover < 0.95 then
			why = "한 바퀴를 다 못 그렸어요"
		elseif round < IceCream.ROUND_MIN then
			why = "조금 찌그러졌어요"
		elseif mean < target then
			why = "조금 작아요"
		else
			why = "조금 커요"
		end
		ui:done(good and "동글동글! 팁 ×1.2" or (why .. " · 그대로 팔려요"), good, good and "완벽한 아이스크림!" or nil)
	end
	ui:destroy()
	return {
		level = math.floor(mean * 1000 + 0.5) / 1000,
		round = math.floor(round * 1000 + 0.5) / 1000,
		target = target,
		diff = diff,
		good = good,
		score = score,
		t = elapsed,
		quit = quit,
	}
end

return IceCream
