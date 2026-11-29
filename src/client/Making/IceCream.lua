-- 달고나 아이스크림 미니게임 "원 그려 퍼 올리기" (묶음 1209, GDD 24장 D73: 아이스크림 1 + 콘 1, 45, Lv12, 잘하면 ×1.2 · 못해도 그대로 팔림)
-- 위에서 내려다본 아이스크림 통. 점선 고리(목표 크기)를 따라 꾹 누른 채 한 바퀴 원을 그리면 주걱이 따라가며 아이스크림이 동글게 말려 올라옴.
-- 한 바퀴를 다 돌거나 손을 떼면 끝 → 공이 콘 위로 올라가고 달고나 조각을 뿌림.
--   local r = IceCream.play({ target = 0.65 })   -- target = 점선 고리 크기 (통 반지름 대비). 서버(game "scoop")는 크기를 안 줘서 기본 0.65
--   r = { level = 그린 원 평균 크기, round = 0~1 원에 가까운 정도(한 바퀴 못 채우면 그만큼 깎음), score = 0~100 (크기 반 + 동그란 정도 반), good, t, quit }
--   서버 DessertService (feat/dessert-menu-1209): d40e68e = start가 target(원 크기)·goodTol을 주고 finish { level, round, t }
--     (|level − target| ≤ goodTol and round ≥ 0.75) / 3249c04 = finish { score = score / 100, t } (0.7 이상) — DessertClient가 고름
-- 3D: ReplicatedStorage.Assets.Dessert (3D 세션 레퍼런스/dessert_bar/dalgona_dessert_bar.glb, MeshPart):
--   IceTub 2.44 × 1.40 (원점 바닥, 아이스크림 윗면 ≈ 1.3) · IceScoop 2.0 × 0.65 × 0.6 (머리 = 가운데에서 +X 0.7, 손잡이 -X)
--   · IceCone 0.8 × 1.63 (뾰족한 끝 아래, 원점 바닥) · IceBall 약 0.96 × 0.84 (흰 칸 → 텍스처 지우고 색으로 맛). 없으면 Part.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Sfx = require(script.Parent:WaitForChild("Sfx"))
local DessertUi = require(script.Parent:WaitForChild("DessertUi"))

local IceCream = {}

IceCream.GOOD_SCORE = 70 -- 점수가 이 이상이면 잘함 (서버 G.Desserts.goodScore 0.7 × 100)
do
	local ok, G = pcall(function()
		return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GrowthConfig"))
	end)
	if ok and type(G) == "table" and type(G.Desserts) == "table" and tonumber(G.Desserts.goodScore) then
		IceCream.GOOD_SCORE = math.floor(tonumber(G.Desserts.goodScore) * 100 + 0.5)
	end
end

local TUB_R = 1.6 -- 임시 통 안 반지름 (stud). 3D 통이 있으면 그 크기로
local SCOOP_HEAD = 0.7 -- 3D 주걱: 머리 가운데 = 부품 가운데에서 +X (속성 HeadOffset이 있으면 그 값)
local FLAVORS = { Color3.fromRGB(250, 240, 210), Color3.fromRGB(246, 178, 196), Color3.fromRGB(150, 100, 70), Color3.fromRGB(186, 226, 204) } -- 바닐라·딸기·초코·민트
local WAIT_MAX, DRAW_MAX = 6, 6
local C = {
	tub = Color3.fromRGB(150, 196, 222),
	cream = Color3.fromRGB(252, 238, 214),
	guide = Color3.fromRGB(116, 200, 66),
	scoop = Color3.fromRGB(196, 200, 206),
	cone = Color3.fromRGB(214, 160, 92),
	crumb = Color3.fromRGB(218, 156, 78),
}

-- 점수 0~100: 점선 크기와 가까운 정도 반 + 동그란 정도 반 (서버에 score / 100으로 보냄)
function IceCream.score(level, round, target)
	local diff = math.abs(level - target)
	local sizeS = math.clamp(1 - diff / 0.3, 0, 1)
	local s = math.floor((sizeS * 0.5 + math.clamp(round, 0, 1) * 0.5) * 100 + 0.5)
	return s, diff, s >= IceCream.GOOD_SCORE
end

function IceCream.play(opts)
	opts = opts or {}
	local target = math.clamp(tonumber(opts.target) or 0.65, 0.35, 0.85)
	local ui = DessertUi.new({ name = "IceCreamGame", title = "달고나 아이스크림", sub = "꾹 누른 채 초록 점선을 따라 한 바퀴 그려요", parent = opts.parent })
	local world, cam = ui.world, ui.cam
	-- 위에서 내려다봄: 화면 위 = -Z, 화면 오른쪽 = +X (높이는 통 크기를 잰 뒤 정함)
	local P, cyl = DessertUi.part, DessertUi.cyl

	-- 통 + 아이스크림 윗면 (y 0). 3D 통은 원점 바닥, 아이스크림 윗면 ≈ 1.3 → 1.3 내려 놓음
	local tub = DessertUi.clone("IceTub", world, CFrame.new(0, -1.3, 0))
	local R = TUB_R
	if tub then
		local size = tub:IsA("Model") and tub:GetExtentsSize() or tub.Size
		R = size.X / 2 * 0.86 -- 통 테두리 안쪽
	else
		cyl(world, "IceTub", 1.2, R + 0.18, CFrame.new(0, -0.62, 0), C.tub)
		cyl(world, "Cream", 0.1, R, CFrame.new(0, -0.05, 0), C.cream, { Material = Enum.Material.Sand })
	end
	-- 3D 통이 작으면(지름 2.4) 카메라를 더 가까이: 통이 판의 약 70%를 채우게
	local CAM_H = math.max(3.5, R * 2 / 0.7 / (2 * math.tan(math.rad(cam.FieldOfView) / 2)))
	cam.CFrame = CFrame.new(0, CAM_H, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
	-- 목표 점선 고리
	local dashes = 28
	for k = 0, dashes - 1 do
		local a = 2 * math.pi * k / dashes
		local rr = target * R
		P(world, "Guide", Vector3.new(0.05, 0.04, 2 * math.pi * rr / dashes * 0.55), CFrame.new(math.cos(a) * rr, 0.03, math.sin(a) * rr) * CFrame.Angles(0, -a, 0), C.guide, { Material = Enum.Material.Neon })
	end
	-- 콘 (오른쪽 아래, 통 밖)
	local coneAt = Vector3.new(R + 0.75, 0, R * 0.6)
	if not DessertUi.clone("IceCone", world, CFrame.new(coneAt - Vector3.new(0, 1.63, 0))) then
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
	local flavor = FLAVORS[math.random(#FLAVORS)]
	if not ball then
		ball = P(world, "IceBall", Vector3.new(0.9, 0.84, 0.9), CFrame.new(0, -5, 0), flavor, { Shape = Enum.PartType.Ball, Material = Enum.Material.Sand })
	elseif ball:IsA("MeshPart") then
		ball.TextureID = "" -- 흰 칸 텍스처를 지우고 색으로 맛
		ball.Color = flavor
	end
	local ballBase = ball:IsA("BasePart") and ball.Size or Vector3.one
	-- 주걱 부품 하나: 피벗이 머리 가운데로 맞춰져 있으면(PivotOffset, 3D 세션 최종) 그대로 PivotTo, 아니면 가운데에서 +X 0.7이 머리
	local pivoted = scoop:IsA("BasePart") and scoop.PivotOffset.Position.Magnitude > 0.01
	local headOff = (scoop:IsA("BasePart") and not pivoted) and (tonumber(scoop:GetAttribute("HeadOffset")) or SCOOP_HEAD) or 0
	local function setScoop(pos, k)
		-- 3D 주걱(부품 하나)은 머리가 가운데에서 +X로 떨어져 있음 → 머리가 손가락 자리에 오게
		if scoop:IsA("Model") then
			scoop:PivotTo(CFrame.new(pos.X, 0.2, pos.Z))
		elseif pivoted then
			scoop:PivotTo(CFrame.new(pos.X, 0.3, pos.Z))
		else
			scoop.CFrame = CFrame.new(pos.X - headOff, 0.3, pos.Z)
		end
		-- 공: 한 바퀴 비율 k만큼 자람 (주걱 머리 위)
		local s = 0.25 + 0.75 * math.clamp(k, 0, 1)
		if ball:IsA("BasePart") then
			ball.Size = ballBase * s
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
	if tonumber(opts.goodTol) then
		-- 서버가 크기 허용 폭을 주는 형식: 크기 + 동그란 정도로 판정 (서버와 같은 식)
		good = diff <= tonumber(opts.goodTol) and round >= (tonumber(opts.roundMin) or 0.75)
	end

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
		elseif round < 0.75 then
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
