-- 가스 버너 불 켜기 (묶음 1243, 사용자: "하얀색 동그라미 버튼 돌리면 녹색 동그라미 속 안쪽에 불 붙어서 붉어지게")
-- 녹이기(Steps/Melt) 맨 앞에서, 작업대가 버너(Station.Burner)이고 아직 불이 꺼져 있을 때만.
-- 손잡이를 누르고 있으면 돌아가고(누른 채 손잡이 둘레로 끌면 더 빨리), 다 돌리면 "딸깍" + 그릇 안이 붉게 켜짐.
-- 다 돌리기 전에 떼면 손잡이가 제자리로 돌아감. 불을 켜야 녹이기가 시작됨 (점수 공식은 그대로, 켜는 시간은 녹이기 기록 밖)

local Making = script.Parent
local Sfx = require(Making:WaitForChild("Sfx"))

local BurnerLight = {}

local TURN = math.rad(90) -- 이만큼 돌리면 켜짐
local HOLD_SPEED = math.rad(150) -- 누르고만 있어도 초당 이만큼 돎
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
	ui:say("손잡이를 돌려 불을 켜요", "손잡이를 누른 채 돌려요")
	local angle = 0
	local grabbing = false
	local seen = P.presses
	local lastA = nil
	local ticked = 0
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
			if not grabbing then
				ui:hint("손잡이를 눌러요")
			end
		end
		if grabbing and not P.down then
			grabbing = false
		end
		if grabbing then
			local add = HOLD_SPEED * dt
			-- 손잡이 둘레로 끌면 끈 각도만큼 더 (시계 방향)
			local v = P.pos - ks
			if v.Magnitude > 12 then
				local a = math.atan2(v.Y, v.X)
				if lastA then
					local d = (a - lastA + math.pi) % (2 * math.pi) - math.pi
					add += math.max(0, d)
				end
				lastA = a
			end
			angle = math.min(TURN, angle + add)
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
		S:turnKnob(angle)
		ui:setArrow(not grabbing and Vector2.new(ks.X, ks.Y) or nil, "손잡이")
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
