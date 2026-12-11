-- 가게 성장 연출 (2026-12-02 묶음 1229, 서버 StoreGrowthService와 짝)
--   새 단계 모델(속성 GrowAt): 바닥 먼지가 일고 반짝이가 피어오름 → 부품이 아래에서 솟고(벽·기둥·탁자)
--   지붕·차양·파라솔 갓은 위에서 내려와 맞춰짐 (아래 부품부터 차례로, 살짝 넘쳤다 돌아오는 Back) → 마지막에 통통 튐.
--   예전 단계 모델(속성 Leaving): 땅으로 가라앉으며 사라짐.
--   1230: 지어지는 동안 뚝딱뚝딱 소리 (처음 나무 끄는 소리 + 부품 몇 개가 맞춰질 때 나무 툭툭).
--   부품 자리는 내 화면에서만 움직임 (서버 값은 그대로, 연출이 끝나면 원래 자리).

local RunService = game:GetService("RunService")
local SGR = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("StoreGrowthRules")) -- 1253 마을: 내 성장 자리 찾기
local TweenService = game:GetService("TweenService")
local GrowSkip = require(script.Parent:WaitForChild("Making"):WaitForChild("GrowSkip")) -- 1296: 제작을 시작하면 연출을 바로 끝냄

local FRESH = 3 -- GrowAt이 이 초보다 오래됐으면 (늦게 들어온 사람) 연출 없이 그대로
local PART_TIME = 0.5
local SPREAD = 1.2 -- 맨 아래 부품 ~ 맨 위 부품 시작 간격
local RISE = 9 -- 아래에서 솟는 깊이
local DROP = 16 -- 위에서 내려오는 높이
local LEAVE_TIME = 0.7

-- 지어질 때 소리 (1230 사용자 "건물 지어질 때 효과음" → 3차 "망치 말고 뚝딱뚝딱 지어지는 소리", Roblox 기본 제공 ProSoundEffects)
--   처음: 나무 끌어다 놓는 소리 "Wood Drag Railroad Tie 2" (3.1초), 부품이 맞춰질 때: 나무끼리 툭툭 "Wood Hits Wood 1·2·3"
local HAMMER_BURST = "rbxassetid://9120843043"
local HAMMER_HITS = { "rbxassetid://9120891273", "rbxassetid://9120891270", "rbxassetid://9120891455" }

local function playAt(part, id, volume, speed)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.7
	s.PlaybackSpeed = speed or 1
	s.RollOffMinDistance = 20
	s.RollOffMaxDistance = 160
	s.Parent = part
	s:Play()
	s.Ended:Connect(function()
		s:Destroy()
	end)
	task.delay(6, function()
		if s.Parent then
			s:Destroy()
		end
	end)
end

local function parts(m)
	local list = {}
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(list, d)
		end
	end
	return list
end

local function fxPart(cf, size)
	local p = Instance.new("Part")
	p.Name = "StoreGrowthFx"
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Transparency = 1
	p.Size = size
	p.CFrame = typeof(cf) == "Vector3" and CFrame.new(cf) or cf -- 1229 시험: dust·sparkles가 위치(Vector3)를 넘김
	p.Parent = workspace
	return p
end

local function dust(at, foot)
	local p = fxPart(at + Vector3.new(0, 0.5, 0), Vector3.new(foot.X, 1, foot.Z))
	local e = Instance.new("ParticleEmitter")
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	e.Color = ColorSequence.new(Color3.fromRGB(226, 205, 172), Color3.fromRGB(196, 176, 150))
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 2.5),
		NumberSequenceKeypoint.new(1, 6),
	})
	e.Lifetime = NumberRange.new(0.8, 1.4)
	e.Speed = NumberRange.new(3, 8)
	e.SpreadAngle = Vector2.new(70, 70)
	e.Acceleration = Vector3.new(0, -2, 0)
	e.Drag = 2
	e.RotSpeed = NumberRange.new(-60, 60)
	e.Rotation = NumberRange.new(0, 360)
	e.LightInfluence = 1
	e.Rate = 0
	e.Parent = p
	return p, e
end

local function sparkles(at, foot)
	local p = fxPart(at + Vector3.new(0, foot.Y / 2, 0), foot)
	local e = Instance.new("ParticleEmitter")
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.Color = ColorSequence.new(Color3.fromRGB(255, 240, 170), Color3.fromRGB(255, 255, 255))
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.4),
		NumberSequenceKeypoint.new(0.5, 1.1),
		NumberSequenceKeypoint.new(1, 0),
	})
	e.Lifetime = NumberRange.new(0.6, 1.2)
	e.Speed = NumberRange.new(1, 3)
	e.Acceleration = Vector3.new(0, 4, 0)
	e.Rate = 0
	e.Parent = p
	return p, e
end

-- 부품에 붙은 글씨판(이름 간판 OwnerSign)은 LocalTransparencyModifier로 안 숨겨져서 글씨만 먼저 떠 보임 (1295 사용자 "고쳐줘").
--   Enabled 대신 보이는 거리(MaxDistance)로 숨김: 성장 중에 제작을 시작하면 StageScene이 Enabled = false를 원래 값으로 기억해
--   나온 뒤에도 꺼진 채 남기 때문. 원래 꺼져 있던 글씨판도 그대로 꺼져 있음
local HIDE_DIST = 0.01

local function hideGuis(p)
	local list
	for _, g in ipairs(p:GetChildren()) do
		if g:IsA("SurfaceGui") then
			list = list or {}
			list[g] = g.MaxDistance -- 0 = 끝없이 보임
			g.MaxDistance = HIDE_DIST
		end
	end
	return list
end

local function showGuis(list)
	for g, dist in pairs(list or {}) do
		g.MaxDistance = dist
	end
end

local function grow(m)
	if GrowSkip.isSkipped(m) then
		return
	end
	local list = parts(m)
	if #list == 0 then
		return
	end
	local pivot = m:GetPivot()
	local baseScale = m:GetScale() -- 1230: 3D 모델 배율이 1이 아님(Stage1·2 = 2, 3~5 = 5) → 튀기는 크기는 이 배율에 곱함
	local foot = m:GetAttribute("FootSize") or Vector3.new(20, 12, 20)

	-- 모두 숨기고 원래 자리 기억
	local info = {}
	for _, p in ipairs(list) do
		local bottom = p.Position.Y - p.Size.Y / 2 - pivot.Y
		local h = math.clamp(bottom / math.max(foot.Y, 1), 0, 1)
		-- 위쪽 넓은 부품(지붕·차양·파라솔 갓·간판판)은 위에서, 나머지는 아래에서
		local fromTop = h > 0.45 and math.max(p.Size.X, p.Size.Z) > p.Size.Y
		table.insert(info, { part = p, home = p.CFrame, h = h, fromTop = fromTop, guis = hideGuis(p) })
		p.LocalTransparencyModifier = 1
	end
	table.sort(info, function(a, b)
		return a.h < b.h
	end)

	local dustPart, dustE = dust(pivot.Position, foot)
	local sparkPart, sparkE = sparkles(pivot.Position, foot)
	dustE:Emit(45)
	sparkE.Rate = 45
	playAt(dustPart, HAMMER_BURST, 0.45)

	-- 바로 끝내기 (1296): 움직이던 것을 멈추고 완성된 모습으로. 남은 예약은 done을 보고 아무것도 안 함
	local done = false
	local tweens = {}
	local conn
	GrowSkip.began(m, function()
		done = true
		for _, tw in ipairs(tweens) do
			tw:Cancel()
		end
		if conn then
			conn:Disconnect()
			if m.Parent then
				m:ScaleTo(baseScale)
			end
		end
		for _, e in ipairs(info) do
			showGuis(e.guis)
			e.part.CFrame = e.home
			e.part.LocalTransparencyModifier = 0
		end
		dustPart:Destroy()
		sparkPart:Destroy()
	end)

	local last = 0
	for i, e in ipairs(info) do
		local delay = e.h * SPREAD + (i % 3) * 0.04
		last = math.max(last, delay)
		task.delay(delay, function()
			if done then
				return
			end
			showGuis(e.guis) -- 판이 나타나는 순간 글씨도
			local p = e.part
			if not p.Parent then
				return
			end
			p.CFrame = e.home + Vector3.new(0, e.fromTop and DROP or -RISE, 0)
			p.LocalTransparencyModifier = 0
			-- 부품이 맞춰질 때 가끔 탕! (전부 치면 시끄러워서 몇 개만)
			if i % math.max(math.floor(#info / 6), 1) == 0 and dustPart.Parent then
				playAt(dustPart, HAMMER_HITS[(i % #HAMMER_HITS) + 1], 0.55, 0.95 + (i % 3) * 0.05)
			end
			local style = e.fromTop and Enum.EasingStyle.Bounce or Enum.EasingStyle.Back
			local tw = TweenService:Create(p, TweenInfo.new(PART_TIME, style, Enum.EasingDirection.Out), { CFrame = e.home })
			table.insert(tweens, tw)
			tw:Play()
		end)
	end

	-- 다 맞춰지면 통통 튀기 (기준점 = 바닥 가운데라 바닥에 붙은 채 커졌다 작아짐)
	task.delay(last + PART_TIME + 0.05, function()
		if done then
			return
		end
		sparkE.Rate = 0
		for _, e in ipairs(info) do
			showGuis(e.guis) -- 글씨가 숨은 채 남지 않게 한 번 더
		end
		if not m.Parent then
			GrowSkip.ended(m)
			return
		end
		for _, e in ipairs(info) do
			e.part.CFrame = e.home
			e.part.LocalTransparencyModifier = 0
		end
		dustE:Emit(25)
		sparkE:Emit(40)
		local keys = { { 0, 1 }, { 0.12, 1.08 }, { 0.26, 0.95 }, { 0.38, 1.03 }, { 0.5, 1 } }
		local t0 = os.clock()
		conn = RunService.RenderStepped:Connect(function()
			local t = os.clock() - t0
			local s = 1
			if t >= keys[#keys][1] or not m.Parent then
				conn:Disconnect()
				GrowSkip.ended(m)
				if m.Parent then
					m:ScaleTo(baseScale)
				end
				return
			end
			for k = 1, #keys - 1 do
				local a, b = keys[k], keys[k + 1]
				if t >= a[1] and t < b[1] then
					local u = (t - a[1]) / (b[1] - a[1])
					u = u * u * (3 - 2 * u)
					s = a[2] + (b[2] - a[2]) * u
					break
				end
			end
			m:ScaleTo(baseScale * s)
		end)
	end)

	task.delay(last + PART_TIME + 2.5, function()
		dustPart:Destroy()
		sparkPart:Destroy()
	end)
end

local function leave(m)
	local pivot = m:GetPivot()
	local foot = m:GetAttribute("FootSize") or Vector3.new(20, 12, 20)
	local dustPart, dustE = dust(pivot.Position, foot)
	dustE:Emit(30)
	local ti = TweenInfo.new(LEAVE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	for _, p in ipairs(parts(m)) do
		TweenService:Create(p, ti, {
			CFrame = p.CFrame - Vector3.new(0, foot.Y * 0.6, 0),
			Transparency = 1,
		}):Play()
		-- 간판 글씨도 판과 같이 흐려짐 (1295: 판은 투명한데 글씨만 또렷하게 남았음)
		for _, g in ipairs(p:GetChildren()) do
			if g:IsA("SurfaceGui") then
				for _, t in ipairs(g:GetDescendants()) do
					if t:IsA("TextLabel") then
						TweenService:Create(t, ti, { TextTransparency = 1 }):Play()
					elseif t:IsA("UIStroke") then
						TweenService:Create(t, ti, { Transparency = 1 }):Play()
					end
				end
			end
		end
	end
	task.delay(2, function()
		dustPart:Destroy()
	end)
end

local function watchModel(m)
	if not m:IsA("Model") then
		return
	end
	local function check()
		if m:GetAttribute("Leaving") then
			leave(m)
			return true
		end
	end
	local at = m:GetAttribute("GrowAt")
	if at and workspace:GetServerTimeNow() - at < FRESH then
		-- 부품이 스트리밍으로 들어올 틈을 조금 줌
		task.defer(function()
			task.wait(0.05)
			grow(m)
		end)
	end
	if not check() then
		local conn
		conn = m:GetAttributeChangedSignal("Leaving"):Connect(function()
			if check() then
				conn:Disconnect()
			end
		end)
	end
end

local function watchFolder(f)
	for _, c in ipairs(f:GetChildren()) do
		watchModel(c)
	end
	f.ChildAdded:Connect(watchModel)
end

SGR.onFolder(watchFolder) -- 1253: 마을 자리 6곳 모두 (다른 사람 가게가 크는 모습도)
