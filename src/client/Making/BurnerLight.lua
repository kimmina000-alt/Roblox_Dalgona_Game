-- 가스 버너 불 켜기 (묶음 1243, 사용자: "하얀색 동그라미 버튼 돌리면 녹색 동그라미 속 안쪽에 불 붙어서 붉어지게")
-- 녹이기(Steps/Melt) 맨 앞에서, 작업대가 버너(Station.Burner)이고 아직 불이 꺼져 있을 때만.
-- 묶음 1248 (사용자: "돌리는 버튼 저 화살표 방향으로 돌리면 점화되는 방식으로"): 손잡이를 누른 채 손잡이 둘레로
-- 시계 방향(손잡이 앞면에서 볼 때, 앞면이 카메라를 보면 화면에서도 시계 방향)으로 끌어야 돎. 반대로 끌면 막혀서 안 돌고 "딱" 걸리기만 함, 누르고만 있어도 안 돎.
-- 1248 고침 (사진 72): 시계 방향 = 손잡이 앞면(바깥쪽)에서 볼 때. 손잡이 앞면이 카메라를 안 보면(옆모습) 손잡이 둘레로
-- 원을 그리는 대신, 켜는 쪽으로 돌 때 손잡이 윗면이 화면에서 움직이는 쪽(Station:knobDragDir)으로 끌어야 돎. 반대쪽은 막힘.
-- 다 돌리면 "딸깍" + 그릇 안이 붉게 켜짐. 다 돌리기 전에 떼면 손잡이가 제자리로 돌아감. 불을 켜야 녹이기가 시작됨 (점수 공식은 그대로, 켜는 시간은 녹이기 기록 밖)

local Making = script.Parent
local Sfx = require(Making:WaitForChild("Sfx"))

local BurnerLight = {}

local TURN = math.rad(90) -- 이만큼 돌리면 켜짐
local DRAG_GAIN = 1.5 -- 손가락이 손잡이 둘레로 돈 각도의 이만큼 손잡이가 돎 (60° 끌면 다 돌아감)
local NEAR_PX = 14 -- 손잡이 화면 가운데에서 이보다 가까우면 방향을 못 잼
local BLOCK_DEG = 6 -- 반대로 이만큼 끌면 "막힘" 표시
local LINE_PX = 70 -- 옆모습 손잡이: 이만큼(px) 끌면 다 돌아감
local BLOCK_PX = 14 -- 옆모습 손잡이: 반대로 이만큼(px) 끌면 "막힘" 표시
local WIGGLE_T = 0.18 -- 막혔을 때 손잡이가 살짝 떨리는 시간
local BACK_SPEED = math.rad(360) -- 떼면 초당 이만큼 되돌아감
local GRAB_PX = 110 -- 손잡이 화면 위치에서 이 거리(px) 안을 누르면 잡음 (1243 시험: 넉넉하게)
local IGNITE_T = 0.4 -- 불이 붙어 밝아지는 시간

-- 반환: true = 불 켜짐, nil = 그만둠(나가기)
function BurnerLight.run(ctx)
	local S, P, ui = ctx.station, ctx.pointer, ctx.ui
	if not (S.Burner and S.Knob) or S.burnerOn then
		S.burnerOn = true
		return true
	end
	local cam = workspace.CurrentCamera
	-- 옆모습 손잡이면 끄는 방향 (화면), 앞면이 보이면 nil = 둘레로 시계 방향
	local dir = S.knobDragDir and S:knobDragDir() or nil
	local word = "시계 방향으로"
	if dir then
		if math.abs(dir.Y) >= math.abs(dir.X) then
			word = dir.Y > 0 and "아래로" or "위로"
		else
			word = dir.X > 0 and "오른쪽으로" or "왼쪽으로"
		end
	end
	local lastP = nil
	ui:say("손잡이를 돌려 불을 켜요", "손잡이를 누른 채 " .. word .. " 돌려요")
	local angle = 0
	local grabbing = false
	local seen = P.presses
	local lastA = nil
	local ticked = 0
	local back = 0 -- 이번에 누른 동안 반대로 끈 양 (라디안)
	local wiggle = 0 -- 막힘 떨림 남은 시간
	S:setBurnerFire(0)
	while true do
		local dt = ctx.frame()
		if not dt then
			ui:setArrow(nil)
			S:turnKnob(0)
			return nil
		end
		-- 손잡이 부품(밸브 줄기+둥근 머리)의 가운데는 몸체 가장자리에 걸림 → 바깥쪽 둥근 머리 쪽을 가리키고 그 둘레를 잡음
		local kpos = S.Knob.Position
		local c = S.Glow and S.Glow.Position
		if c then
			local out = Vector3.new(kpos.X - c.X, 0, kpos.Z - c.Z)
			if out.Magnitude > 1e-3 then
				kpos += out.Unit * math.min(S.Knob.Size.X, S.Knob.Size.Z) * 0.35
			end
		end
		local kp = cam:WorldToScreenPoint(kpos)
		local ks = Vector2.new(kp.X, kp.Y)
		if P.down and P.presses ~= seen then
			seen = P.presses
			grabbing = (P.pos - ks).Magnitude <= GRAB_PX
			lastA = nil
			lastP = P.pos
			back = 0
			if not grabbing then
				ui:hint("손잡이를 눌러요")
			end
		end
		if grabbing and not P.down then
			grabbing = false
		end
		if grabbing and dir then
			-- 옆모습 손잡이: 켜는 쪽(dir)으로 끈 만큼 돎, 반대로 끌면 막힘
			local d = (P.pos - (lastP or P.pos)):Dot(dir)
			lastP = P.pos
			if d > 0 then
				angle = math.min(TURN, angle + d / LINE_PX * TURN)
				back = 0
			elseif d < 0 and back >= 0 then
				back -= d
				if back >= BLOCK_PX then
					back = -1
					wiggle = WIGGLE_T
					Sfx.play("metalClink", 0.25, 0.8)
					ui:hint("반대로는 안 돌아가요 · " .. word)
				end
			end
			local step = math.floor(angle / math.rad(30))
			if step > ticked then
				ticked = step
				Sfx.play("metalClink", 0.18, 2.2)
			end
		elseif grabbing then
			-- 손잡이 둘레로 끈 각도: 화면 y가 아래로 커지므로 atan2가 커지는 쪽 = 화면에서 시계 방향
			local v = P.pos - ks
			if v.Magnitude > NEAR_PX then
				local a = math.atan2(v.Y, v.X)
				if lastA then
					local d = (a - lastA + math.pi) % (2 * math.pi) - math.pi
					if d > 0 then
						angle = math.min(TURN, angle + d * DRAG_GAIN)
						back = 0
					elseif d < 0 and back >= 0 then
						-- 반대 방향: 손잡이는 그대로, 조금 이상 끌면 "딱" 걸리는 소리·떨림 + 안내 (누를 때마다 한 번)
						back -= d
						if back >= math.rad(BLOCK_DEG) then
							back = -1
							wiggle = WIGGLE_T
							Sfx.play("metalClink", 0.25, 0.8)
							ui:hint("반대로는 안 돌아가요 · 시계 방향으로")
						end
					end
				end
				lastA = a
			else
				lastA = nil
			end
			-- 돌리는 동안 "딸깍딸깍" (30°마다)
			local step = math.floor(angle / math.rad(30))
			if step > ticked then
				ticked = step
				Sfx.play("metalClink", 0.18, 2.2)
			end
		else
			angle = math.max(0, angle - BACK_SPEED * dt)
			ticked = math.floor(angle / math.rad(30))
		end
		-- 막혔을 때 반대쪽으로 살짝 떨림 (손잡이 걸린 느낌), 돌린 각도는 그대로
		local shake = 0
		if wiggle > 0 then
			wiggle = math.max(0, wiggle - dt)
			shake = -math.rad(4) * math.sin((1 - wiggle / WIGGLE_T) * math.pi * 3) * (wiggle / WIGGLE_T)
		end
		S:turnKnob(angle + shake)
		ui:setArrow(not grabbing and Vector2.new(ks.X, ks.Y) or nil, word .. " 돌려요")
		if angle >= TURN - 1e-3 then
			break
		end
	end
	ui:setArrow(nil)
	-- 불 붙음: "탁" + 그릇 안이 어두운 빨강에서 밝은 주홍으로
	Sfx.play("pop", 0.5, 0.7)
	S.burnerOn = true
	local t = 0
	while t < IGNITE_T do
		local dt = ctx.frame()
		if not dt then
			return nil
		end
		t += dt
		local f = math.clamp(t / IGNITE_T, 0, 1)
		S:setBurnerFire(0.8 * f * f + 0.2 * f)
		Sfx.loop("fire", 0.3 * f, 1.2)
	end
	return true
end

return BurnerLight
