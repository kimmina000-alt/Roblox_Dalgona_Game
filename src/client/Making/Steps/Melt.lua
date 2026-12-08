-- 2. 녹이기: 국자 안에서 원을 그리며 드래그 = 나무젓가락이 저음.
-- 국자 높이 = 화면 왼쪽 구역을 위아래로 끌기 (위 = 불에서 멀리, 아래 = 불 가까이. 너무 가까우면 탐).
-- STIR SPEED 게이지(SLOW / JUST RIGHT / FAST) + 온도. 너무 뜨거우면 갈색 → 검정 → Burnt(그 자리에서 끝).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("DalgonaConfig"))
local Scoring = require(Shared:WaitForChild("Scoring"))

local Making = script.Parent.Parent
local Stir = require(Making:WaitForChild("Stir"))
local Heat = require(Making:WaitForChild("Heat"))
local SugarLook = require(Making:WaitForChild("SugarLook"))
local Sfx = require(Making:WaitForChild("Sfx"))
local CameraRig = require(Making:WaitForChild("CameraRig"))
local BurnerLight = require(Making:WaitForChild("BurnerLight"))

local Melt = {}

local STIR_FACTOR = { 0.35, 1, 0.8 }

local function sampler(rec)
	local s = { interval = 0.2, acc = 0 }
	function s.push(dt, zone, temp)
		s.acc += dt
		if s.acc < s.interval then
			return
		end
		s.acc = 0
		table.insert(rec.samples, { zone, math.floor(temp + 0.5) })
		if #rec.samples >= Config.Server.maxSamples then
			-- 60개를 넘지 않게 절반으로 솎고 간격을 두 배로
			local kept = {}
			for i = 1, #rec.samples, 2 do
				table.insert(kept, rec.samples[i])
			end
			rec.samples = kept
			s.interval *= 2
		end
	end
	return s
end

function Melt.run(ctx)
	local S, P, ui, st = ctx.station, ctx.pointer, ctx.ui, ctx.state
	-- 국자를 들어 올려도 화면 가운데에 (사용자 요청 2026-11-19). 아래 게이지에 덜 가리게 아주 살짝 위
	CameraRig.track(function()
		return S.Bowl.Position - Stir.screenUp() * 0.3
	end)
	-- 가스 버너(1243)면 먼저 손잡이를 돌려 불을 켬 (켜는 시간은 녹이기 기록 밖)
	if S.Burner and not S.burnerOn then
		if not BurnerLight.run(ctx) then
			return nil
		end
	end
	local cfg = Config.Melt
	local rec = { t0 = ctx.now(), green = 0, tempOk = 0, scorch = 0, burn = 0, burnt = false, samples = {} }
	local stir = Stir.new()
	local samp = sampler(rec)
	-- 2026-11-20 "만들기 시작할 때 국자 위치 연탄 바로 위로 리셋": 판마다 국자는 연탄 위 철망에서 시작 (들어 올리는 건 플레이어)
	st.h = cfg.hMin
	st.wantLift = false
	st.grace = 5 -- 처음 5초는 타지 않음 (그 사이 들어 올리기)
	st.temp = st.temp or 30
	st.burn = 0
	st.melt = 0
	st.gas = S.Burner ~= nil -- 가스화로(화로 Lv5, 1262-2): 온도 자동 유지 · 빨리 녹음 (Heat.fireTemp)
	rec.gas = st.gas -- 1265-4: 결과 화면 도움말(Scoring.tip)이 "국자를 초록 높이로" 대신 가스화로 문구를 씀
	local tTotal, tGreen, tOkCount, tOkAll = 0, 0, 0, 0
	local hotSeen = false
	local started = false
	local elapsed = 0
	local look = SugarLook.new(S, st)
	local stage = "가루"
	local tip = nil

	Stir.placeChopsticks(S, S.Bowl.Position)
	-- 가스화로(1265-4)는 높이 조절이 없어서 왼쪽 구역도 그냥 젓기
	P.sideZone = not st.gas and Heat.sideZoneFor(ui) or nil
	ui:say("국자 안에서 원을 그리며 저어요", st.gas and "가스화로가 온도를 알아서 맞춰요" or "국자 손잡이를 위아래로 끌면 국자 높이가 바뀌어요")
	local idle = 0 -- 아무것도 안 하고 있던 시간 (오래 두면 눌어붙어 탐)

	while true do
		local dt = ctx.frame()
		if not dt then
			look:destroy()
			P.sideZone = nil
			return nil
		end
		elapsed += dt
		local speed = stir:update(dt)
		local zone = Stir.zone(speed, cfg.slow, cfg.fast)
		if stir.active then
			started = true
		end
		local danger = Heat.control(st, P, ui, S)
		S.Ladle:PivotTo(S:ladleAt(st.h))
		tip = nil
		if stir.active then
			local t, hnd = Stir.grip(S:contentsTopY()) -- 2026-11-20 "젓가락 위로 안 올라가게": 다시 손가락 쪽(아래)으로 기운 젓가락, 끝은 손가락 위 1.0
			tip = Stir.placeChopsticks(S, t, hnd)
		elseif started then
			Stir.placeChopsticks(S, S.Chopsticks.Stick1.Position + S.Chopsticks.Stick1.CFrame.LookVector * 1.3)
		end

		Heat.step(st, dt)
		Heat.flame(S, st.h)
		-- 가만히 오래 두면 (불에서 멀어도) 바닥이 눌어붙어 탐 (2026-11-20): IDLE_BURN초부터 타기 시작해 IDLE_BURN_T초 뒤 다 탐
		if stir.active or P.side.down then
			idle = 0
		else
			idle += dt
			if idle > Heat.IDLE_BURN then
				st.burn = math.min(1, st.burn + dt / Heat.IDLE_BURN_T)
				-- (1238 사용자: 녹이기 안내는 "너무 빨라요"·"너무 가까워요"만)
			end
		end

		if stir.active then -- 저을 때만 속도 비율을 잼 (손을 잠깐 떼는 건 눌어붙음 감점으로만)
			tTotal += dt
			if zone == 2 then
				tGreen += dt
			end
			samp.push(dt, zone, st.temp)
		end
		if st.temp >= cfg.tempLow - 5 then
			hotSeen = true
		end
		if hotSeen then
			tOkAll += dt
			if st.temp >= cfg.tempLow - 5 and st.temp <= cfg.tempHigh + 3 then
				tOkCount += dt
			end
		end

		if st.temp >= 140 then
			local rate = cfg.rate * math.clamp((st.temp - 130) / 40, 0, 1.3) * STIR_FACTOR[zone]
			if not stir.active then
				rate *= 0.3
			end
			if st.gas then
				rate *= cfg.gasMeltMul
			end
			st.melt = math.min(1, st.melt + rate * dt)
		end
		if st.temp > 160 and zone == 1 and started then
			rec.scorch += dt * 0.15
		end
		-- 1238 사용자 (폰 사진): 빨간 줄은 "너무 빨라요"만. 불에 가까우면 국자 아래 "너무 가까워요! 위로 들어요"(Ui:setHeight)가 알려 줌
		if zone == 3 and stir.active and not (danger or st.temp > cfg.tempHigh + 1) then
			ui:hint("너무 빨라요! 초록에 맞춰요")
		end

		-- 보이는 변화 4단계: 가루 → 결정 → 반쯤 녹음 → 맑은 호박색 액체 (SugarLook). 타면 갈색 → 검정 + 연기
		local p = st.melt
		stage = look:update(dt, p, tip, st.burn)
		Sfx.stir(stage == "가루" and "stirDry" or (stage == "결정" and "stirCrystal" or "stirLiquid"), speed, stir.active)
		Heat.smoke(S, st.burn > 0.03, st.burn)

		ui:setGauge(true, speed, cfg.slow, cfg.fast)
		ui:setMeter(true, (st.temp - 20) / 220, (cfg.tempLow - 20) / 220, (cfg.tempHigh - 20) / 220, string.format("%d°", math.floor(st.temp + 0.5)), "온도")
		rec.green = tTotal > 0 and tGreen / tTotal or 0
		rec.tempOk = tOkAll > 0 and tOkCount / tOkAll or 1
		rec.burn = st.burn
		ctx.live("melt", Scoring.melt(rec))
		ui:say("국자 안에서 원을 그리며 저어요", string.format("녹은 정도 %d%%", math.floor(p * 100))) -- 1231 사용자: "녹은 정도"만 (단계 이름·높이 안내는 뺌)
		if not started and elapsed > 1.5 then
			ui:say("국자 안에서 원을 그리며 저어요", "손가락으로 국자 위에 동그라미를 그려요")
		end

		if st.burn >= 1 then
			rec.burnt = true
			break
		end
		if st.melt >= 1 then
			break
		end
	end

	ui:setGauge(false)
	ui:setMeter(false)
	Sfx.stopStir()
	P.sideZone = nil
	ui:setHeight(false)
	for _, g in ipairs(st.grains) do
		g.Transparency = 1
	end
	if st.pile then
		st.pile.Transparency = 1
	end
	look:finish(st.burn, tip)
	rec.burn = st.burn
	if rec.burnt then
		Heat.smoke(S, true, 1)
		ui:hint("타 버렸어요…")
		ui:say("앗, 까맣게 탔어요", "다음엔 불에서 조금 띄워서 저어요")
	else
		ui:buzz(0.4, 0.08)
		ui:say("다 녹았어요! 바로 소다!", "투명해진 직후가 가장 좋아요")
	end
	st.meltDoneAt = ctx.now()
	CameraRig.track(nil)
	rec.t1 = ctx.now()
	return rec
end

return Melt
