-- 3. 소다: ① 소다 통을 누를 때마다 젓가락이 콕 찍혀 한 겹씩 묻고(흰 껍질이 두꺼워짐), 국자를 누르면 톡톡 털어 넣음. 넣은 양 합계 = 양 (0.35~0.65가 알맞음)
--          ② 불에서 떼고 빠르게 젓기 (이번엔 FAST 쪽이 정답, 불 가까이 저으면 금방 탐) → 실제 영상처럼 3.5초 S곡선으로 부풀어 오름
--             (docs/MOTION_REFERENCE_ANALYSIS.md 7장: 느린 시작 1.1초 → 빠른 상승 1.5초 → 멈춤 0.9초 → 유지)
-- 점수: 넣은 타이밍(투명해진 직후) + 양 + 부푼 정도

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("DalgonaConfig"))
local Scoring = require(Shared:WaitForChild("Scoring"))

local Making = script.Parent.Parent
local Stir = require(Making:WaitForChild("Stir"))
local Heat = require(Making:WaitForChild("Heat"))
local Fx = require(Making:WaitForChild("Fx"))
local Sfx = require(Making:WaitForChild("Sfx"))
local FoamMesh = require(Making:WaitForChild("FoamMesh"))

local Soda = {}

-- 2026-11-20 "소다 완전 많이 묻힐 수 있게, 부풀어서 국자 넘치게": 넣을 수 있는 양 1.2 → 3 (서버 상한과 같음)
local HEAP_MAX = 3.0
local METER_MAX = 1.2 -- 소다 막대는 이 양에서 꽉 참 (초록 칸이 너무 작아지지 않게)
-- 찍을 때마다 한 겹씩 (사용자 요청 2026-11-19): 1번 찍으면 얇게, 2번이면 더 두껍게, 3번이면 더 두껍게
local DIP_LAYER = 0.17 -- 한 번 찍을 때 묻는 양 (1번 0.17 적음 · 2~3번 0.34~0.51 알맞음 · 4번 0.68 많음)
local LAYERS_MAX = 8 -- 한 번 들고 갈 때 최대 겹 수
local LOAD_MAX = DIP_LAYER * LAYERS_MAX
-- 젓가락 기울기는 화면 기준 (오른쪽, 위, 화면 아래쪽) 성분. 예전엔 세계 축 (X, Y, Z)였는데 작업대를 돌린 채 카메라가
-- 따라가면서(2026-11-23) 반대로 기울어짐 (2026-11-24 "소다 찍을 때 아직 방향 안 바뀜") → 카메라에서 축을 잼
local function STICK_DIR_NOW()
	return Stir.screenDir(0.35, 1, 0.55)
end
local function STICK_LEAN_NOW() -- 소다 넣을 때 젓가락 기울기 (눕혀서 끝에 묻은 소다가 위에서 보이게)
	return Stir.screenDir(0.45, 0.6, 0.66)
end
local STIR_LIFT = 1.3 -- 소다 젓기: 국자를 이 높이 넘게 들어야 함 (녹일 때보다 훨씬 위, 2026-11-20 "플레이어한테 더 높게 들라고")
local TAP_PX = 110 -- 소다 통·국자 화면 위치에서 이만큼 안을 누르면 그 도구
-- 영상 5·6번: 부푼 반죽은 밝은 땅콩버터 베이지, 젓가락이 지나간 자리에 결이 남음
local FOAM = Color3.fromRGB(206, 152, 96)
-- 1261 사용자 영상(3·4·8번)과 같은 화면에서 색을 재서 맞춤: 다 부푼 크림은 살짝 분홍빛(파랑 조금 더),
-- 너무 많이 넣으면 더 진하고 붉은 밤색 (영상 8번 부풀 때 약 140,62,34)
local FOAM_DARK = Color3.fromRGB(124, 72, 44)
local CREAM = Color3.fromRGB(228, 194, 158)

local function bubbles(S, on)
	local att = S.Bowl:FindFirstChild("FxBubbleAtt")
	if not att then
		att = Instance.new("Attachment")
		att.Name = "FxBubbleAtt"
		att.Position = Vector3.new(0.45, 0, 0)
		att.Parent = S.Bowl
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "Bubbles"
		pe.Color = ColorSequence.new(Color3.fromRGB(255, 240, 210))
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.08), NumberSequenceKeypoint.new(1, 0.18) })
		pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
		pe.Lifetime = NumberRange.new(0.3, 0.5)
		pe.Speed = NumberRange.new(0.3, 0.8)
		pe.SpreadAngle = Vector2.new(60, 60)
		pe.EmissionDirection = Enum.NormalId.Right
		pe.Shape = Enum.ParticleEmitterShape.Cylinder
		pe.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		pe.Rate = 40
		pe.Enabled = false
		pe.Parent = att
	end
	att.Bubbles.Enabled = on
end

-- ── 부풀기 (YTN 사이언스 영상 30~35초 프레임 분석) ──
-- 시계 u: 0 → 1 (빠르게 저으면 PUFF_TIME초). 높이는 S곡선: A(느린 시작) 15% · B(빠른 상승) 65% · C(멈춤) 20%
local PUFF_TIME = 3.5
local INTRO_TIME = 1.4 -- 소다를 넣고 처음 부풀기 시작할 때 설탕물 → 거품으로 서서히 바뀌는 시간
local HOLD_TIME = 0.6
local PUFF_DRIVE = { [1] = 0.08, [2] = 0.35, [3] = 1 } -- 젓는 속도 구간별 시계 속도
local CURVE = { { 0, 0, 0 }, { 0.314, 0.15, 0.9 }, { 0.743, 0.80, 1.3 }, { 1, 1, 0 } } -- (u, 높이, 기울기)
-- 영상 색 (가운데 평균 RGB)을 마지막 색에 대한 비율로: 29.4s → 30.6 → 31.4 → 32.2 → 33.0
local COLOR_RAMP = {
	{ 0, Vector3.new(121, 81, 28) / Vector3.new(162, 128, 63) },
	{ 0.34, Vector3.new(135, 96, 39) / Vector3.new(162, 128, 63) },
	{ 0.57, Vector3.new(149, 112, 50) / Vector3.new(162, 128, 63) },
	{ 0.8, Vector3.new(160, 125, 62) / Vector3.new(162, 128, 63) },
	{ 1, Vector3.one },
}

local function puffCurve(u)
	u = math.clamp(u, 0, 1)
	for i = 1, #CURVE - 1 do
		local a, b = CURVE[i], CURVE[i + 1]
		if u <= b[1] then
			local dx = b[1] - a[1]
			local t = (u - a[1]) / dx
			local t2, t3 = t * t, t * t * t
			return (2 * t3 - 3 * t2 + 1) * a[2] + (t3 - 2 * t2 + t) * dx * a[3] + (-2 * t3 + 3 * t2) * b[2] + (t3 - t2) * dx * b[3]
		end
	end
	return 1
end

local function rampAt(u)
	for i = 1, #COLOR_RAMP - 1 do
		local a, b = COLOR_RAMP[i], COLOR_RAMP[i + 1]
		if u <= b[1] then
			return a[2]:Lerp(b[2], (u - a[1]) / (b[1] - a[1]))
		end
	end
	return Vector3.one
end

local function scaleColor(c, v)
	return Color3.new(math.min(1, c.R * v.X), math.min(1, c.G * v.Y), math.min(1, c.B * v.Z))
end

local function smooth01(x, a, b)
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

-- 펑: 거품 조각이 사방으로 튀고 '뻥' 소리
local BURST_OVER = 0.6 -- 넘침 정도가 이 이상이면 (소다 약 0.95 이상) 터짐
local function burstFx(S, at, col)
	Sfx.play("pop", 0.9, 0.55)
	Sfx.play("crack", 0.25, 1.6)
	-- 동그란 거품 덩이들이 위·옆으로 튀었다가 떨어지며 작아짐 (파티클 기본 무늬는 별 모양이라 부품으로)
	local bits = {}
	for _ = 1, 26 do
		local a = math.random() * 2 * math.pi
		local up = 0.35 + math.random() * 0.9
		local sp = 2.2 + math.random() * 3.2
		local size = 0.06 + math.random() * 0.12 -- 1261 영상 8번: 작은 덩이들
		local part = Fx.ellipsoid(S:fxPart(S.Ladle, { Name = "FxBurstBit", Color = col:Lerp(Color3.new(1, 1, 1), math.random() * 0.15), Material = Enum.Material.SmoothPlastic, Size = Vector3.one * size, CFrame = CFrame.new(at) }))
		table.insert(bits, { part = part, v = Vector3.new(math.cos(a), up, math.sin(a)).Unit * sp, size = size })
	end
	task.spawn(function()
		local t, last = 0, os.clock()
		while t < 0.85 do
			task.wait()
			local now = os.clock()
			local dt = math.min(now - last, 0.05)
			last = now
			t += dt
			for _, b in ipairs(bits) do
				if b.part.Parent then
					b.v += Vector3.new(0, -20 * dt, 0)
					local k = 1 - (t / 0.85) ^ 2
					b.part.Size = Vector3.new(b.size * (1 + 0.3 * t), b.size * k, b.size * (1 + 0.3 * t)) * math.max(k, 0.05)
					b.part.CFrame = b.part.CFrame + b.v * dt
				end
			end
		end
		for _, b in ipairs(bits) do
			b.part:Destroy()
		end
	end)
end

local function newPuff(S, amount, baseThick, burn)
	local cfg = Config.Soda
	-- 넣은 소다 양에 따라 다르게 부풂 (사용자 요청 2026-11-19):
	--   적게: 덜 부풀고(낮고 작음) 진하고 번들번들 (기포가 적어 단단함)
	--   알맞게: 크림색으로 높고 둥글게
	--   많이: 국자 밖까지 크게 부풀었다가 가운데가 꺼지고, 진한 갈색 (쓴맛)
	local low = math.clamp((cfg.idealMin - amount) / cfg.idealMin, 0, 1)
	local high = math.clamp((amount - cfg.idealMax) / 0.45, 0, 1)
	local huge = math.clamp((amount - 1.1) / 1.6, 0, 1) -- 아주 많이: 국자 밖으로 흘러넘침
	local dark = math.max(high, 0.45 * low)
	local final = FOAM:Lerp(CREAM, 0.6 * (1 - low)):Lerp(FOAM_DARK, dark)
	-- 가만히 두거나 불에 가까워 탄 만큼 거품도 진하게 (2026-11-20)
	if burn and burn > 0 then
		final = final:Lerp(Color3.fromRGB(96, 50, 22), math.clamp(burn * 1.2, 0, 0.9))
	end
	local pf = {
		u = 0, hold = 0, done = false, final = final, yaw = math.random() * 6, baseThick = baseThick,
		-- 2026-11-20: 너무 많이 넣으면 훨씬 크게 부풀어 국자 밖으로 넘침
		size = 1 - 0.45 * low + 0.9 * high + 1.4 * huge, -- 높이 배율
		wide = 1 - 0.12 * low + 0.5 * high + 0.6 * huge, -- 지름 배율 (많으면 국자 밖으로)
		collapse = 0.3 * high * (1 - 0.7 * huge), -- 다 부푼 뒤 꺼지는 정도 (아주 많으면 넘친 채로 남음)
		over = math.clamp(0.7 * high + huge, 0, 1.6), -- 국자 테두리 밖으로 흘러내리는 정도
		glossy = low > 0.3, -- 적으면 끝까지 번들번들
	}
	-- 1261 사용자 "소다 더 적게 넣을 때는 3번보다 덜 부풀어 오르게": 위에서 보면 높이 차이가 안 보여서 1·2번은 지름도 줄임
	-- (3번 이상은 예전 그대로 = 사용자 영상). 2번 = 지름 85%, 1번 = 70%
	local few = math.clamp((3 - amount / DIP_LAYER) / 2, 0, 1)
	pf.wide *= 1 - 0.3 * few
	pf.size *= 1 - 0.25 * few
	local start = scaleColor(final, COLOR_RAMP[1][2])
	-- 서서히 바뀜 (사용자 요청 2026-11-19: 소다 넣고 너무 갑자기 변함): 처음 INTRO_TIME초 동안
	-- 맑은 갈색 설탕물에서 거품 색으로 물들고, 거품 덩이는 작고 투명하게 시작해 차오름
	pf.syrup = S.Contents.Color
	pf.intro = 0
	pf.t = 0
	-- 둥근 공 하나가 국자 속에서 부풀어 오름 (사용자 요청 2026-11-19: 주름 언덕 메시는 동그라미가 줄지어 보임).
	-- 공 가운데가 국자 안쪽 면에 있어서 위쪽 반구만 보임 = 매끈한 둥근 돔
	pf.foam = Fx.ellipsoid(S:fxPart(S.Ladle, { Name = "FxFoam", Color = pf.syrup, Material = Enum.Material.SmoothPlastic, Transparency = 1, Size = Vector3.one * 0.1 }))
	-- 넘친 반죽: 국자 테두리를 넘어 바깥으로 흘러내리는 방울 줄기
	pf.drips = {}
	-- 넘칠 만큼 넣었으면 3D 거품 메시 (돔 → 테두리 넘어 → 바깥 면 따라 흘러내림). 안 되면 아래 방울 부품
	if pf.over > 0 then
		pf.mesh = FoamMesh.new(S.Ladle, pf.syrup, math.random(1, 1e6))
		-- 너무 많이 넣음 (2026-11-20 "펑 터져서 흘러내리는 순서"): 크게 부풀었다가 → 펑 터지고 → 꺼지며 흘러내림
		pf.willBurst = pf.mesh ~= nil and pf.over >= BURST_OVER
		if pf.willBurst then
			pf.collapse = 0 -- 꺼지는 건 터질 때 따로
		end
	end
	if pf.over > 0 and not pf.mesh then
		local n = math.floor(4 + 5 * math.min(pf.over, 1))
		for i = 1, n do
			local part = Fx.ellipsoid(S:fxPart(S.Ladle, { Name = "FxFoamDrip", Color = pf.syrup, Material = Enum.Material.SmoothPlastic, Transparency = 1, Size = Vector3.one * 0.05 }))
			pf.drips[i] = { part = part, a = (i - 1) / n * 2 * math.pi + (math.random() - 0.5) * 0.5, len = 0.5 + 0.5 * math.random(), delay = 0.55 + 0.3 * math.random() }
		end
	end
	return pf
end

local function drawPuff(S, pf, dt, speed)
	local u = pf.u
	local h = puffCurve(u)
	pf.intro = math.min(1, (pf.intro or 1) + dt / INTRO_TIME)
	pf.t = (pf.t or 0) + dt
	local intro = pf.intro * pf.intro * (3 - 2 * pf.intro)
	local R = S.bowlRadius - 0.08
	local Hf = 2 * R * Fx.HEIGHT.FoamPuff
	-- 덩어리 → 둥근 돔: 높이(Y)는 많이, 지름(X/Z)은 조금. 마지막엔 국자 테두리를 살짝 넘음. 튀거나 꺼지지 않음
	local height = Hf * (0.42 + 0.58 * h) * (1 + (pf.size - 1) * h)
	-- 1261 영상: 부풀기 10%쯤엔 공이 국자 테두리의 약 70% (예전 0.84는 처음부터 너무 큼), 다 부풀면 예전과 같음 (1.04)
	local diam = 2 * R * (0.74 + 0.3 * h) * (1 + (pf.wide - 1) * h)
	if pf.done and pf.collapse > 0 then
		-- 너무 많이 넣음: 크게 부풀었다가 꺼짐
		local c = math.min(pf.hold / HOLD_TIME, 1)
		height *= 1 - pf.collapse * c
		diam *= 1 + 0.05 * c
	end
	local base = Vector3.new(S.Bowl.Position.X, S:contentsTopY() - 0.04, S.Bowl.Position.Z)
	if not pf.done then
		pf.yaw += math.min(speed, 20) * dt * 0.04
	end
	-- 색: 영상 비율 그대로 (+33% 밝아짐, 대부분 빠른 상승 구간). 유지 단계에서 아주 살짝 진해짐
	local col = scaleColor(pf.final, rampAt(u))
	if pf.done then
		col = col:Lerp(Color3.new(0, 0, 0), 0.03 * math.min(pf.hold / HOLD_TIME, 1))
	end
	if pf.syrup then
		col = pf.syrup:Lerp(col, intro)
	end
	S:setContents({ Color = col, thickness = pf.baseThick * (1 + 0.8 * h) })
	local foam = pf.foam
	foam.Color = col
	foam.Transparency = 0.7 * (1 - intro)
	-- 처음엔 작게, 다 부풀 때까지 살짝 숨 쉬듯 (부드러운 반죽 느낌)
	local breathe = pf.done and 0 or 0.025 * math.sin(pf.t * 6)
	height *= (0.35 + 0.65 * intro) * (1 + breathe)
	diam *= (0.75 + 0.25 * intro) * (1 - breathe * 0.4)
	-- 광택 → 무광: 빠르게 부풀기 시작하면 고운 결이 있는 재질로
	-- 끝까지 매끈한 둥근 덩이 (사용자 요청 2026-11-19: 중간에 모래 재질로 바뀌면 모래알 같음)
	foam.Material = Enum.Material.SmoothPlastic
	if foam:IsA("MeshPart") then
		local mh = height * (1.15 - 0.1 * h)
		foam.Size = Vector3.new(diam * (0.95 + 0.03 * h), math.max(mh, 0.01), diam * (0.85 + 0.1 * h)) -- 커질수록 둥글게
		foam.CFrame = CFrame.new(base + Vector3.new(0, foam.Size.Y / 2, 0)) * CFrame.Angles(0, pf.yaw, 0)
	else
		foam.Size = Vector3.new(diam, height * 2, diam)
		foam.CFrame = CFrame.new(base)
	end
	-- 넘침 3D: 거품이 테두리 높이에 닿을 즈음부터 공 대신 메시로 바뀌어 테두리를 넘어 흘러내림
	if pf.mesh then
		local runK = pf.done and 1 or smooth01(h, 0.4, 1)
		local show = smooth01(h, 0.25, 0.4)
		local rimY = S.Bowl.Position.Y + S.bowlHalf
		local Rb = S.bowlRadius
		local ov = math.min(pf.over, 1.3)
		local rawApex = math.max(base.Y + foam.Size.Y - rimY, 0.04)
		-- 넘치는 거품은 위로 솟기보다 옆으로 퍼져 흘러내림: 돔 높이에 상한
		local low = Rb * (0.7 + 0.3 * math.min(ov, 1))
		local apex = math.clamp(rawApex, 0.04, low)
		local domeR = math.max(Rb * 0.92, Rb + (diam / 2 - Rb) * 0.3)
		local sheet = 0.03 + 0.11 * math.min(ov, 1) * runK
		local run = ov * runK
		if pf.willBurst then
			-- 1261 영상 8번: 부풀기 60%에 벌써 국자보다 약 1.2배로 커지고, 터진 뒤에도 그 크기의 둥근 돔으로 남음
			-- (예전엔 끝에야 1.15배, 터진 뒤엔 더 작아짐)
			local hd = math.min(1, h / 0.6)
			local dFull = 2 * R * (0.74 + 0.3 * hd) * (1 + (pf.wide - 1) * hd)
			domeR = math.max(Rb * 0.95, Rb + (dFull / 2 - Rb) * 0.33)
			if not pf.burstT then
				-- ① 터지기 전: 국자 위로 크게 부풀어 오름 (아직 안 흘러내림, 팽팽해서 살짝 떨림)
				-- 1261 영상 8번: 국자 위에 동그란 공처럼 솟음 (돔 높이 ≈ 반지름의 0.9배)
				apex = math.clamp(math.max(rawApex * 1.15, domeR * 0.9 * smooth01(h, 0.1, 0.6)), 0.04, Rb * 1.6)
				apex *= 1 + 0.02 * math.sin((pf.t or 0) * 40) * smooth01(h, 0.7, 0.95)
				sheet, run = 0.03 + 0.04 * h, 0
				if h >= 0.97 or (pf.done and h > 0.75) then
					-- ② 펑!
					pf.burstT = 0
					pf.apexAtBurst = apex
					pf.justBurst = true
					burstFx(S, Vector3.new(S.Bowl.Position.X, rimY + apex, S.Bowl.Position.Z), col)
				end
			else
				-- ③ 터진 뒤: 0.25초 만에 푹 꺼지고, 꺼진 거품이 테두리를 넘어 흘러내림
				pf.burstT += dt
				local k = smooth01(pf.burstT, 0, 0.25)
				-- 1261 영상 8번: 터진 뒤에도 둥근 돔이 크게 남음 (조금만 꺼짐)
				apex = pf.apexAtBurst + (math.max(low * 0.7, pf.apexAtBurst * 0.8) - pf.apexAtBurst) * k
				sheet = 0.03 + 0.11 * math.min(ov, 1) * smooth01(pf.burstT, 0.05, 0.35)
				run = ov * smooth01(pf.burstT, 0.12, 1.5)
			end
		end
		-- 돔 가장자리가 테두리 밖이면 덮은 거품 두께를 그만큼 두껍게 (1252에서 가져옴: 안 하면 국자 테두리가 돔을 뚫고 주황 줄로 보임).
		-- 터지는 양(8번)은 빼기: 두꺼운 말림 때문에 공이 네모나게 보임 (영상은 동그란 공)
		if not pf.willBurst then
			sheet = math.max(sheet, (domeR - Rb + 0.03) / 0.75)
		end
		pf.mesh:update(Vector3.new(S.Bowl.Position.X, rimY, S.Bowl.Position.Z), Rb, S.bowlHalf * 2, apex, domeR, sheet, run)
		pf.mesh.part.Color = col
		if pf.burstT then
			-- 1261 영상 8번: 펑 터진 뒤 남은 돔은 밝은 캐러멜색 (부풀 때보다 R·G가 밝아짐)
			pf.mesh.part.Color = col:Lerp(scaleColor(col, Vector3.new(1.15, 1.25, 1.05)), smooth01(pf.burstT, 0, 0.8))
		end
		pf.mesh.part.Transparency = show > 0.02 and foam.Transparency or 1
		if show > 0.02 then
			foam.Transparency = 1
		end
	end
	-- 넘침: 거품이 국자보다 커지면(빠른 상승 뒤쪽부터) 테두리 밖으로 반죽이 흘러내림
	local edgeR = math.max(diam / 2 * 0.93, S.bowlRadius + 0.04)
	for _, d in ipairs(pf.drips) do
		local k = math.clamp((h - d.delay) / (1 - d.delay), 0, 1)
		if pf.done then
			k = 1
		end
		local L = (0.15 + 0.75 * d.len) * math.min(pf.over, 1.3) * k * k * (3 - 2 * k)
		local part = d.part
		if L < 0.04 then
			part.Transparency = 1
		else
			local w = 0.26 + 0.1 * d.len
			local out = Vector3.new(math.cos(d.a), 0, math.sin(d.a))
			local top = base + out * edgeR + Vector3.new(0, 0.06, 0)
			part.Color = col
			part.Transparency = foam.Transparency
			part.Size = Vector3.new(w, L + w * 0.5, w * 0.8)
			-- 위는 테두리에 붙고 아래로 늘어지며 바깥으로 살짝 기욺
			part.CFrame = CFrame.lookAt(top, top + out) * CFrame.new(0, -L / 2 + w * 0.2, -w * 0.3) * CFrame.Angles(math.rad(12), 0, 0)
		end
	end
end

-- 부푼 반죽 위 젓가락 결 (영상 5·6번): 젓가락이 지나간 자리에 진한 줄이 남았다가 1.5초에 걸쳐 메워짐
local STREAK_N, STREAK_LIFE = 48, 1.5
local function foamStreaks(S, pf, tip, dt, state)
	local foam = pf.foam
	local diam = foam.Size.X
	local height = foam.Size.Y / 2
	local base = foam.Position
	local function surfaceY(x, z)
		local r = Vector3.new(x - base.X, 0, z - base.Z).Magnitude / math.max(diam / 2, 1e-3)
		return base.Y + height * math.sqrt(math.max(0, 1 - r * r)) + 0.004
	end
	-- 젓가락 끝이 국자(부푼 반죽) 밖이면 결을 남기지 않음 (2026-11-20: 결이 국자 밖 허공에 생김)
	local bowlR = math.min(diam / 2, S.bowlRadius) * 0.88
	local bowlC = S.Bowl.Position
	if tip and Vector3.new(tip.X - bowlC.X, 0, tip.Z - bowlC.Z).Magnitude > bowlR then
		tip = nil
	end
	if tip and state.last and (Vector3.new(tip.X - state.last.X, 0, tip.Z - state.last.Z)).Magnitude > 0.04 then
		local a, b = state.last, tip
		local part = state.parts[state.next]
		if not part then
			part = S:fxPart(S.fx, { Name = "FxFoamStreak", Material = Enum.Material.SmoothPlastic, Transparency = 1, Size = Vector3.new(0.04, 0.008, 0.05) })
			state.parts[state.next] = part
		end
		local mid = (a + b) / 2
		local y = surfaceY(mid.X, mid.Z)
		part:SetAttribute("T", 0)
		part.Size = Vector3.new(0.05, 0.008, (Vector3.new(b.X - a.X, 0, b.Z - a.Z)).Magnitude + 0.03)
		part.CFrame = CFrame.lookAt(Vector3.new(mid.X, y, mid.Z), Vector3.new(b.X, y, b.Z))
		state.next = state.next % STREAK_N + 1
		state.last = tip
	elseif tip and not state.last then
		state.last = tip
	elseif not tip then
		state.last = nil
	end
	local dark = foam.Color:Lerp(Color3.fromRGB(120, 72, 32), 0.28)
	for _, part in ipairs(state.parts) do
		local t = (part:GetAttribute("T") or 99) + dt
		part:SetAttribute("T", t)
		if t < STREAK_LIFE then
			local k = t / STREAK_LIFE
			part.Color = dark
			part.Transparency = 0.2 + 0.8 * k
		elseif part.Transparency < 1 then
			part.Transparency = 1
		end
	end
end

-- 미리 보기·테스트용 (Studio Edit에서 부풀기 장면 세우기)
Soda.newPuff = newPuff
Soda.drawPuff = drawPuff

function Soda.run(ctx)
	local S, P, ui, st = ctx.station, ctx.pointer, ctx.ui, ctx.state
	local cfg = Config.Soda
	local mcfg = Config.Melt
	local rec = { t0 = ctx.now(), delay = 0, amount = 0, fastFrac = 0, puff = 0, samples = {} }
	local spoon = S.SodaSpoon
	local rest = S.rest.SodaSpoon
	local stir = Stir.new()

	local phase = "drop"
	local seenPress = P.presses
	local carrying = false
	local dips = 0
	local spots = {}
	local tipPowder = nil
	local load = 0 -- 지금 젓가락 끝에 묻은 소다 양
	local stickTip = nil -- 소다 넣을 때 젓가락 끝 자리
	local anim = nil -- 찍기·털기 움직임
	local press0 = nil -- 이번 누름 시작 (클릭인지 끌기인지)
	local stirTip = nil
	local streaks = { parts = {}, next = 1 }
	local falling = {}
	local firstDrop = nil
	local puffed = false
	local puff = nil
	local drive, idle = 0, 0
	local tStir, tFast = 0, 0
	local rampDone, tRamp = false, 0 -- 1263: 처음 빠르게까지 올리는 가속 구간(Config.Soda.rampForgive초까지)은 "느리게 저은 시간"으로 안 셈 (서버 recomputeSoda와 같은 규칙)
	local sampleAcc = 0
	local baseThick = S.Contents.Size.X
	local idleS = 0

	ui:say("나무젓가락 끝에 소다를 묻혀 국자에 톡!", "소다통을 눌러 찍어요")
	-- 소다 넣는 동안 왼쪽 구역(국자 높이)은 소다 통·젓가락 근처를 빼고 (2026-11-20: 그 근처 클릭은 젓가락 쪽)
	P.sideZone = not st.gas and Heat.sideZoneExcept(function(pos)
		local cam = workspace.CurrentCamera
		local function near(w, px)
			local v = cam:WorldToScreenPoint(w)
			return (Vector2.new(v.X, v.Y) - pos).Magnitude < px
		end
		if near(S.SodaTub.Soda.Position, TAP_PX) then
			return true
		end
		local tip = stickTip
		if tip then
			for k = 0, 4 do
				if near(tip + STICK_LEAN_NOW() * 2.75 * (k / 4), 70) then
					return true
				end
			end
		end
		return false
	end) or nil -- 가스화로(1265-4)는 높이 조절 없음
	-- 소다통 바로 위 안내 (2026-11-20 사용자 요청): 화면 글씨를 통 위에 붙임 (소다를 털어 넣을 때까지)
	local function tubTip(on)
		if on then
			local v, vis = workspace.CurrentCamera:WorldToScreenPoint(S.SodaTub.Soda.Position + Vector3.new(0, 0.5, 0))
			ui:setWorldTip(vis and "소다통을 눌러 찍어요 ↓" or nil, Vector2.new(v.X, v.Y))
		else
			ui:setWorldTip(nil)
		end
	end
	-- 정량 소다 (D63, 2026-11-26: 3단계 기계는 오른쪽 기둥에서 정해진 양이 국자에 이미 들어옴 — MachineMake가 st.sodaPreset을 넣음).
	-- 찍기 단계 없이 바로 빠르게 젓기. 손 작업대는 st.sodaPreset이 없어서 지금과 똑같음
	if st.sodaPreset then
		rec.amount = st.sodaPreset
		dips = 1
		firstDrop = st.sodaAt or ctx.now()
		rec.delay = firstDrop - (st.meltDoneAt or firstDrop)
		st.sodaPreset, st.sodaAt = nil, nil
		phase = "stir"
		P.sideZone = not st.gas and Heat.sideZoneFor(ui) or nil
		local bowl = S.Bowl.Position
		local spot = Fx.mesh("SodaMound", S.Ladle, { Name = "FxSoda", Color = Color3.fromRGB(252, 252, 252), Material = Enum.Material.Sand })
		if spot and spot:IsA("MeshPart") then
			Fx.placeDome(spot, Vector3.new(bowl.X, S:contentsTopY() - 0.01, bowl.Z), 0.45, 0.45 * Fx.HEIGHT.SodaMound * 0.6, 0)
			table.insert(spots, spot)
		end
		ui:say("빠르게 저어요!", st.gas and "FAST 쪽이 정답" or "FAST 쪽이 정답 · 불에서 떼고 저어요")
	end

	while true do
		local dt = ctx.frame()
		if not dt then
			bubbles(S, false)
			P.sideZone = nil
			tubTip(false)
			return nil
		end

		-- 국자는 아직 불 위: 오래 끌면 탐 (너무 늦게 넣음). 높이는 왼쪽 막대로
		local danger = Heat.control(st, P, ui, S)
		-- 소다 넣고 저을 때는 플레이어가 국자를 더 높이 들어야 함 (2026-11-20: 저절로 들리지 않게, 화살표·글씨로 안내)
		-- 가스화로(1265-4)는 높이를 안 들어도 됨
		st.wantLift = not st.gas and puffed and st.h < STIR_LIFT
		S.Ladle:PivotTo(S:ladleAt(st.h))
		Heat.flame(S, st.h)
		Heat.step(st, dt)
		-- 소다를 넣기 전에 아무것도 안 하고 오래 두면 탐 (2026-11-20, 녹이기와 같은 시간)
		if P.down or P.side.down or puffed then
			idleS = 0
		else
			idleS += dt
			if idleS > Heat.IDLE_BURN then
				st.burn = math.min(1, st.burn + dt / Heat.IDLE_BURN_T)
				ui:hint("가만히 두면 타요! 소다를 넣어요")
				-- 국자 속 시럽도 타는 만큼 진하게
				S:setContents({ Color = S.Contents.Color:Lerp(Color3.fromRGB(70, 35, 15), math.min(1, dt / Heat.IDLE_BURN_T * 1.5)) })
			end
		end
		if danger then
			ui:hint("불에 너무 가까워요! 손잡이를 위로 끌어 국자를 올려요")
		end
		if st.burn >= 1 then
			bubbles(S, false)
			P.sideZone = nil
			tubTip(false)
			ui:setHeight(false)
			ctx.markBurnt()
			ui:hint("너무 늦었어요, 타 버렸어요…")
			rec.t1 = ctx.now()
			return rec
		end
		Heat.smoke(S, st.burn > 0.03, st.burn)

		if phase == "drop" then
			-- 소다 넣기 (사용자 요청 2026-11-19): 클릭(탭) 한 번이면 젓가락이 소다 통에 콕 찍혀 한 겹 묻고,
			-- 국자를 클릭하면 국자 위로 가서 톡톡 털어 넣음. 통을 여러 번 누를수록 흰 소다가 두껍게 묻음 = 양.
			-- 다 넣었으면 국자 안에서 원을 그리며 끌면 젓기로 넘어감
			local tubPos = S.SodaTub.Soda.Position
			local bowl = S.Bowl.Position
			local cam = workspace.CurrentCamera
			if not stickTip then
				stickTip = bowl + S:dir(0.9, 0.6, 0.6)
			end
			-- (사용자 요청 2026-11-19) 젓가락 손잡이를 잡고 끌어 설탕 묻은 끝을 소다 통에 가져다 댄 뒤 클릭하면 콕 찍혀 소다가 묻음.
			-- 끌기 = 젓가락 옮기기, 짧게 클릭 = 지금 끝이 있는 곳(소다 통 / 국자)에서 찍기·털기
			local tubSize = S.SodaTub.Soda.Size
			local tubR = math.max(tubSize.X, tubSize.Z) / 2
			local function overTub(p)
				return Vector3.new(p.X - tubPos.X, 0, p.Z - tubPos.Z).Magnitude < tubR + 0.5
			end
			local function overLadle(p)
				return Vector3.new(p.X - bowl.X, 0, p.Z - bowl.Z).Magnitude < S.bowlRadius + 0.15
			end
			local function tapAt(p)
				if overTub(p) then
					if load < LOAD_MAX - 1e-3 then
						anim = { kind = "dip", t = 0, from = stickTip, done = false }
					else
						ui:hint("더는 안 묻어요 · 젓가락을 국자로 옮겨 클릭해 털어 넣어요")
					end
					return true
				elseif overLadle(p) then
					if load > 0.005 then
						anim = { kind = "shake", t = 0, from = stickTip, done = false }
					elseif dips == 0 then
						ui:hint("먼저 소다통을 눌러 소다를 묻혀요")
					end
					return true
				end
				return false
			end
			if P.down and P.presses ~= seenPress and not anim then
				seenPress = P.presses
				carrying = true
				-- 상대 이동: 누른 자리에서 끈 만큼만 젓가락이 움직임 (손잡이를 눌러도 끝이 튀지 않아서, 끝을 통에 올려 둔 채 손잡이를 누르면 그 자리에서 찍힘)
				local hy = math.max(tubPos.Y + 0.35, S:contentsTopY() + 0.35)
				press0 = { pos = P.pos, t = os.clock(), moved = false, anchor = P.toPlane(hy), tip0 = stickTip }
				stir = Stir.new()
			end
			if carrying and press0 and (P.pos - press0.pos).Magnitude > 22 then
				press0.moved = true
			end
			if carrying and not P.down then
				carrying = false
				if press0 and not press0.moved and os.clock() - press0.t < 0.6 then
					-- 클릭: 소다 통을 누르면 통에서 찍기 (2026-11-20 "소다통 클릭"), 아니면 젓가락 끝이 있는 곳(통·국자)에서.
					-- 그것도 아니면 국자 근처를 누른 경우 털어 넣기
					local tubS = cam:WorldToScreenPoint(tubPos)
					local ladleS = cam:WorldToScreenPoint(Vector3.new(bowl.X, S:contentsTopY(), bowl.Z))
					local dTub = (P.pos - Vector2.new(tubS.X, tubS.Y)).Magnitude
					local dLadle = (P.pos - Vector2.new(ladleS.X, ladleS.Y)).Magnitude
					-- 순서: 소다통을 누름 → 찍기, 국자를 누름 → 털기, 그 밖 → 젓가락 끝이 있는 곳에서
					if dTub < TAP_PX and dTub <= dLadle then
						tapAt(tubPos)
					elseif dLadle < TAP_PX * 1.3 then
						tapAt(bowl)
					elseif not tapAt(stickTip) then
						ui:hint("소다통을 눌러 찍어요")
					end
				end
				press0 = nil
			end
			local tip = stickTip
			if anim then
				anim.t += dt
				if anim.kind == "dip" then
					-- 통 위로 옮겨 가서(0.18초) 콕 찍고(0.12초) 올라옴(0.12초)
					-- 끝이 이미 통 위에 있으면 그 자리에서 콕
					local at = overTub(anim.from) and Vector3.new(anim.from.X, tubPos.Y, anim.from.Z) or tubPos
					local above = at + Vector3.new(0, 0.4, 0)
					local bottom = at + Vector3.new(0, 0.02, 0)
					local t = anim.t
					if t < 0.18 then
						tip = anim.from:Lerp(above, 1 - (1 - t / 0.18) ^ 2)
					elseif t < 0.3 then
						tip = above:Lerp(bottom, (t - 0.18) / 0.12)
					else
						if not anim.done then
							anim.done = true
							load = math.min(LOAD_MAX, load + DIP_LAYER)
							ui:buzz(0.25, 0.05)
							Sfx.play("stirCrystal", 0.6, 1.4)
							-- 하얀 가루가 폭 튐 (묻은 게 확실히 보이게)
							local burst = S:fxPart(S.fx, { Name = "FxSodaPuff", Transparency = 1, Size = Vector3.one * 0.1, CFrame = CFrame.new(bottom + Vector3.new(0, 0.05, 0)) })
							local pe = Instance.new("ParticleEmitter")
							pe.Color = ColorSequence.new(Color3.new(1, 1, 1))
							pe.LightEmission = 0.3
							pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.08), NumberSequenceKeypoint.new(1, 0.02) })
							pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
							pe.Lifetime = NumberRange.new(0.3, 0.5)
							pe.Speed = NumberRange.new(1, 2.2)
							pe.SpreadAngle = Vector2.new(70, 70)
							pe.EmissionDirection = Enum.NormalId.Top
							pe.Acceleration = Vector3.new(0, -6, 0)
							pe.Rate = 0
							pe.Parent = burst
							pe:Emit(18)
							task.delay(0.8, function()
								burst:Destroy()
							end)
							ui:toast(string.format("소다 묻음 %d번", math.floor(load / DIP_LAYER + 0.5)), 0.6)
						end
						tip = bottom:Lerp(above, math.min((t - 0.3) / 0.12, 1))
						if t > 0.42 then
							anim = nil
						end
					end
				else
					-- 국자 위로 옮겨 가서(0.2초) 톡톡 두 번 털면 소다가 떨어짐
					local over = Vector3.new(bowl.X + 0.15, S:contentsTopY() + 0.45, bowl.Z + 0.1)
					local t = anim.t
					if t < 0.2 then
						tip = anim.from:Lerp(over, 1 - (1 - t / 0.2) ^ 2)
					else
						local k = (t - 0.2) / 0.3
						tip = over + Vector3.new(0, -0.12 * math.abs(math.sin(k * math.pi * 2)), 0)
						if k > 0.5 and not anim.done and tipPowder then
							anim.done = true
							dips += 1
							local amt = load
							rec.amount = math.min(HEAP_MAX, rec.amount + load)
							load = 0
							if not firstDrop then
								firstDrop = ctx.now()
								rec.delay = firstDrop - (st.meltDoneAt or firstDrop)
							end
							local flat = Vector3.new(tip.X - bowl.X, 0, tip.Z - bowl.Z)
							if flat.Magnitude > S.bowlRadius - 0.3 then
								flat = flat.Unit * (S.bowlRadius - 0.3)
							end
							-- 젓가락 끝의 소다가 설탕물 위로 툭 떨어짐 (떨어진 뒤 흰 점이 됨)
							table.insert(falling, { part = tipPowder, from = tipPowder.Position, to = Vector3.new(bowl.X + flat.X, S:contentsTopY(), bowl.Z + flat.Z), t = 0, amt = amt })
							tipPowder = nil
							ui:buzz(0.35, 0.06)
							if rec.amount > cfg.idealMax then
								ui:hint("소다가 너무 많아요 (쓴맛, 너무 부풀다 꺼져요)")
							end
						end
						if k >= 1 then
							anim = nil
						end
					end
				end
				stickTip = tip
				Stir.placeChopsticksAt(S, tip, tip + STICK_LEAN_NOW() * 2.75)
			elseif carrying then
				-- 손가락 = 젓가락 손잡이. 끝은 소다 통 위면 통 바로 위, 국자 위면 설탕물 위, 아니면 떠 있음
				local hoverY = math.max(tubPos.Y + 0.35, S:contentsTopY() + 0.35)
				local t2
				if press0 and press0.anchor then
					local d = P.toPlane(hoverY) - press0.anchor
					t2 = Vector3.new(press0.tip0.X + d.X, hoverY, press0.tip0.Z + d.Z)
				else
					t2 = Stir.grip(hoverY)
				end
				if overTub(t2) then
					-- 젓가락 끝만 소다 통 안 가루 속에 살짝 잠김 (2026-11-20: 끝만 통에 넣고 손잡이를 누르면 찍힘)
					t2 = Vector3.new(t2.X, tubPos.Y - 0.02, t2.Z)
				elseif overLadle(t2) then
					t2 = Vector3.new(t2.X, S:contentsTopY() + 0.2, t2.Z)
				end
				stickTip = stickTip:Lerp(t2, 1 - math.exp(-25 * dt))
				Stir.placeChopsticksAt(S, stickTip, Stir.handleFor(stickTip))
				-- 소다를 다 넣은 빈 젓가락으로 국자 안을 원 그리며 끌면 젓기로
				local spd = stir:update(dt)
				if load <= 0.005 and dips > 0 and overLadle(stickTip) and spd > 2.5 then
					phase = "stir"
					P.sideZone = not st.gas and Heat.sideZoneFor(ui) or nil
					tubTip(false)
					carrying = false
					press0 = nil
					ui:say("빠르게 저어요!", st.gas and "FAST 쪽이 정답" or "FAST 쪽이 정답 · 불에서 떼고 저어요")
				end
			else
				Stir.placeChopsticksAt(S, tip, tip + STICK_LEAN_NOW() * 2.75)
			end
			-- 젓가락 끝에 묻은 흰 소다 (겹이 많을수록 두껍고 길게, 위에서도 잘 보이게 굵게)
			if load > 0.005 and not tipPowder then
				-- 영상 4번: 젓가락 끝에 동글게 뭉쳐 붙은 하얀 소다 덩어리
				tipPowder = Fx.ellipsoid(S:fxPart(S.fx, { Name = "FxSodaTip", Color = Color3.fromRGB(255, 255, 255), Material = Enum.Material.Sand, Size = Vector3.new(0.1, 0.1, 0.1) }))
			end
			if tipPowder then
				local layers = load / DIP_LAYER
				local len = 0.2 + 0.1 * layers
				local d = 0.13 + 0.05 * layers
				local dir = S.stickDir or STICK_DIR_NOW()
				local center = stickTip + dir * (len / 2 - 0.02)
				tipPowder.Size = Vector3.new(len, d, d)
				tipPowder.CFrame = CFrame.lookAt(center, center + dir) * CFrame.Angles(0, math.rad(90), 0) -- 원기둥 축(X) = 젓가락 방향
				tipPowder.Transparency = 0
			end
			for i = #falling, 1, -1 do
				local f = falling[i]
				f.t += dt
				local k = math.min(f.t / 0.22, 1)
				f.part.CFrame = CFrame.new(f.from:Lerp(f.to, k * k))
				if k >= 1 then
					f.part:Destroy()
					table.remove(falling, i)
					Sfx.play("sodaDrop", 0.5, 1.2)
					local spot = Fx.mesh("SodaMound", S.Ladle, { Name = "FxSoda", Color = Color3.fromRGB(252, 252, 252), Material = Enum.Material.Sand })
						or S:fxPart(S.Ladle, { Name = "FxSoda", Shape = Enum.PartType.Ball, Color = Color3.fromRGB(252, 252, 252), Material = Enum.Material.Sand, Size = Vector3.new(0.2, 0.06, 0.2) })
					local base = f.to - Vector3.new(0, 0.01, 0)
					if spot:IsA("MeshPart") then
						local sd = 0.16 + 0.22 * math.sqrt((f.amt or DIP_LAYER) / (DIP_LAYER * 3)) -- 많이 찍을수록 큰 흰 점
						Fx.placeDome(spot, base, sd, sd * Fx.HEIGHT.SodaMound * 0.6, math.random() * 6)
					else
						spot.CFrame = CFrame.new(base)
					end
					table.insert(spots, spot)
				end
			end
			local sub
			if load > 0.005 then
				sub = string.format("%d번 찍었어요 · 더 클릭하면 두껍게 · 국자로 옮겨 클릭하면 톡톡 털어 넣어요", math.floor(load / DIP_LAYER + 0.5))
			elseif dips == 0 then
				sub = "소다통을 눌러 찍어요 · 누를수록 두껍게 · 초록 칸까지"
			else
				sub = rec.amount < cfg.idealMin and "조금 더 넣어요 (초록 칸까지) · 다 넣었으면 국자 안을 끌어 저어요" or "다 넣었으면 국자 안을 끌어 원을 그리며 저어요"
			end
			ui:say("나무젓가락 끝에 소다를 묻혀 국자에 톡!", sub)
			tubTip(dips == 0 and load < LOAD_MAX - 1e-3)
			ui:setMeter(true, math.min(1, (rec.amount + load) / METER_MAX), cfg.idealMin / METER_MAX, cfg.idealMax / METER_MAX, string.format("%d번", math.floor((rec.amount + load) / DIP_LAYER + 0.5)), "소다")
		else
			if tipPowder then
				tipPowder:Destroy()
				tipPowder = nil
			end
			for _, f in ipairs(falling) do
				f.part:Destroy()
			end
			table.clear(falling)
			S:springTo(spoon, rest, dt, 22)
			local speed = stir:update(dt)
			local zone = Stir.zone(speed, mcfg.slow, cfg.fastMin)
			local target = 0
			if stir.active then
				local t, hnd = Stir.grip(S:contentsTopY()) -- 2026-11-20 "젓가락 위로 안 올라가게": 다시 손가락 쪽(아래)으로 기운 젓가락, 끝은 손가락 위 1.0
				Stir.placeChopsticks(S, t, hnd)
				stirTip = t
				if zone == 3 or tRamp >= (Config.Soda.rampForgive or 0) then
					rampDone = true
				end
				if not rampDone then
					tRamp += dt
				else
					tStir += dt
					if zone == 3 then
						tFast += dt
					end
				end
				sampleAcc += dt
				if sampleAcc >= (Config.Soda.sampleEvery or 0.15) and #rec.samples < Config.Server.maxSamples then
					sampleAcc = 0
					table.insert(rec.samples, { zone })
				end
				target = PUFF_DRIVE[zone] or 0
				if zone < 3 and not (puff and puff.done) then
					ui:hint("더 빠르게! 쉬지 말고 저어요")
				end
				-- 소다 넣은 뒤엔 불에서 떼고 저어야 함: 불 가까이 저으면 금방 탐 (실제 영상 1:31)
				if puffed and st.h < 0.8 and not st.gas then -- 가스화로(1265-4)는 불 온도가 늘 적정이라 안 탐
					st.burn = math.min(1, st.burn + dt * 0.2 * (0.8 - st.h) / 0.65)
					ui:hint("불에서 떼고 저어요! 손잡이를 위로 끌어 국자를 올려요")
				end
				if not puffed and speed > 3 then
					puffed = true
					for _, spot in ipairs(spots) do
						TweenService:Create(spot, TweenInfo.new(0.3), { Transparency = 1 }):Play()
					end
					ui:buzz(0.6, 0.12)
					puff = newPuff(S, rec.amount, baseThick, st.burn)
				end
			end
			if puffed then
				-- 젓는 세기가 부풀기 시계를 밀어 줌 (빠르게 = 3.5초, 느리면 늘어남)
				drive += (target - drive) * (1 - math.exp(-dt / 0.3))
				if not puff.done then
					puff.u = math.min(1, puff.u + drive * dt / PUFF_TIME)
					if target < 0.2 then
						idle += dt
					else
						idle = 0
					end
					if puff.u >= 1 then
						puff.done = true
					elseif idle > 1.2 and puff.u > 0.25 then
						-- 너무 일찍 멈춤: 덜 부푼 채로 굳음
						puff.done = true
						ui:hint("덜 부풀었어요… 더 오래 빠르게 저어야 해요")
					end
				else
					puff.hold += dt
				end
				rec.puff = puffCurve(puff.u)
				drawPuff(S, puff, dt, speed)
				if puff.justBurst then
					puff.justBurst = false
					ui:buzz(1, 0.25)
					ui:hint("펑! 소다를 너무 많이 넣어서 터졌어요")
				end
				foamStreaks(S, puff, stir.active and stirTip or nil, dt, streaks)
				-- 부푸는 동안 보글보글
				Sfx.loop("foamBubble", puff.done and 0 or 0.45, 0.9 + 0.25 * rec.puff)
			end
			Sfx.stir(puffed and "stirCream" or "stirLiquid", speed, stir.active)
			ui:setGauge(true, speed, mcfg.slow, cfg.fastMin, "STIR FAST! · 빠르게")
			ui:setMeter(true, rec.puff, 0.95, 1, string.format("%d%%", math.floor(rec.puff * 100)), "거품")
			rec.fastFrac = tStir > 0 and tFast / tStir or 0
			if st.wantLift then
				ui:say("국자를 더 높이 들어요!", "손잡이를 위로 끌어 불에서 멀리 · 그리고 빠르게 저어요")
			else
				ui:say("빠르게 저어요!", string.format("부풀기 %d%% · 크림처럼 될 때까지", math.floor(rec.puff * 100)))
			end
			-- 터졌으면 흘러내리는 걸 다 보여 준 뒤에 넘어감
			local burstWait = puff and puff.burstT ~= nil and puff.burstT < 1.7
			if puff and puff.done and puff.hold >= HOLD_TIME and not burstWait then
				break
			end
		end
		if not firstDrop then
			rec.delay = ctx.now() - (st.meltDoneAt or rec.t0)
		end
		ctx.live("soda", Scoring.soda(rec))
	end

	bubbles(S, false)
	P.sideZone = nil
	st.wantLift = false
	tubTip(false)
	ui:setHeight(false)
	Sfx.stopStir()
	Sfx.stop("foamBubble")
	Sfx.stop("fire") -- 소다 다음부터는 불을 안 씀
	ui:setGauge(false)
	ui:setMeter(false)
	spoon:PivotTo(rest)
	S:setHeap("SodaSpoon", 1)
	st.batterColor = S.Contents.Color
	ui:buzz(0.4, 0.08)
	ui:say("크림처럼 됐어요! 부어요", "")
	rec.t1 = ctx.now()
	return rec
end

return Soda
