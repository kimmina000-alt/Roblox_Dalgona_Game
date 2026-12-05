-- 작업대 부품 찾기, 제자리 자세 기억, 리셋, 스프링 복귀 도우미
-- 클라이언트에서 바꾸는 위치·색은 이 플레이어 화면에서만 보인다 (Phase 1 혼자 테스트용).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Station = {}
Station.__index = Station

local MOVABLE = { "Ladle", "WoodSpoon", "SodaSpoon", "Presser", "Cutter", "Chopsticks" }
local CutterRig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CutterRig"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DalgonaConfig"))
local Fx = require(script.Parent:WaitForChild("Fx"))

-- m = 쓸 작업대 모델 (17b: 내 가게 작업대, MakingClient가 Workstations.mine()으로 찾아 넘김)
function Station.new(m)
	m = m or workspace:WaitForChild("DalgonaWorkstation")
	local self = setmetatable({}, Station)
	self.model = m
	-- 작업대 방향 (2026-11-21: 가게마다 작업대를 180° 돌려 놓을 수 있음). 작업대 기준 오프셋은 S:dir로 세계 방향으로
	local pv = m:GetPivot()
	self.rot = pv - pv.Position
	for _, name in ipairs(MOVABLE) do
		self[name] = m:WaitForChild(name)
	end
	self.Brazier = m:WaitForChild("Brazier")
	self.Plate = m:WaitForChild("IronPlate")
	self.Ring = m:WaitForChild("SugarRing")
	self.WhiteBowl = m:WaitForChild("SugarBowlWhite")
	self.BrownBowl = m:WaitForChild("SugarBowlBrown")
	self.SodaTub = m:WaitForChild("SodaTub")
	self.Prompt = m:WaitForChild("TableTop"):WaitForChild("PromptAtt"):WaitForChild("MakePrompt")
	self.Bowl = self.Ladle:WaitForChild("Bowl")
	self.Contents = self.Ladle:WaitForChild("Contents")
	self.Flame = self.Brazier:WaitForChild("Briquette"):WaitForChild("FireAtt"):WaitForChild("Flame")
	-- 가스 버너 (묶음 1243, 서버 WorkstationBuilder.setBurner): 화로 대신 버너. 손잡이를 돌려 불을 켜야 녹이기 시작
	local burner = m:GetAttribute("Burner") == true and self.Brazier:FindFirstChild("Burner")
	if burner then
		self.Burner = burner
		self.Knob = burner:FindFirstChild("BurnerKnob", true)
		self.Glow = burner:FindFirstChild("BurnerGlow", true)
		local bn = self.Knob and self.Knob:GetAttribute("RestBody")
		self.KnobBody = type(bn) == "string" and burner:FindFirstChild(bn, true) or nil
		self.knobRest = self.Knob and self:knobRestCF()
		self.burnerOn = false
	end

	self.grillTop = self.Brazier:GetAttribute("GrillTopY") or (self.Bowl.Position.Y - 0.825)
	-- 실제 철망(Grill 부품) 윗면이 더 높으면 그 값 (2026-11-22: 화로를 옮긴 뒤 속성이 1칸 낮게 남아 국자가 철망 밑으로 내려갔음)
	for _, d in ipairs(self.Brazier:GetDescendants()) do
		if d:IsA("BasePart") and d.Name == "Grill" and not self.Burner then -- 버너면 숨긴 철망은 안 봄 (국자는 버너 위)
			self.grillTop = math.max(self.grillTop, d.Position.Y + d.Size.Y / 2)
		end
	end
	self.plateTop = self.Plate.Position.Y + self.Plate.Size.Y / 2
	self.ringCenter = Vector3.new(self.Ring.Position.X, self.plateTop, self.Ring.Position.Z)
	self.ringRadius = self.Ring.Size.Y / 2
	self.bowlRadius = self.Bowl.Size.Y / 2
	self.bowlHalf = self.Bowl.Size.X / 2
	-- 국자 속 내용물(설탕·설탕물·거품)이 깔리는 높이 (Bowl 중심 기준, 위로 +).
	-- Bowl 원기둥 윗면(테두리 높이)이 아니라 국자 메시 그릇 안쪽 중간 깊이: 메시 그릇 바닥이 Bowl 중심보다 0.33 아래,
	-- 테두리 반지름 0.85 → 이 높이에서 안쪽 반지름 약 0.72 = 내용물 원판(1.42)과 맞음 (사용자 지적 2026-11-18: 설탕과 국자 위치가 안 맞음)
	self.floor = self.bowlHalf - 0.25

	self.rest = {}
	for _, name in ipairs(MOVABLE) do
		self.rest[name] = self[name]:GetPivot()
	end
	-- 국자는 기본으로 연탄 위 철망에 놓여 있음 (사용자 요청 2026-11-19: 저절로 중간 높이에 떠 있지 않고, 플레이어가 들어야 함)
	self.rest.Ladle = self:ladleAt(Config.Melt.hMin)
	-- 가게 안 작업대가 내 화면에서 줄어 있을 때(ViewScale, 만들기 전)는 국자를 옮기지 않음: 옮기면 ViewScale이 그 자리를
	-- 서버(원래 크기) 값으로 알고 한 번 더 줄여서 국자가 철망 가운데에서 밀려남 (2026-11-23 "국자가 철망 위쪽으로 치우침").
	-- 만들기 시작하면 원래 크기로 돌린 뒤 Station을 다시 만들어 그때 놓음
	local vs = m:GetAttribute("ViewScale")
	if vs == nil or vs == 1 then
		self.Ladle:PivotTo(self.rest.Ladle)
		-- 보이는 누름판 메시를 판정용 원판(Disc) 가운데에 맞춤: 편집 틀에서 메시만 옆으로 밀리면 누를 때 달고나와
		-- 비켜나 보임 (2026-11-23 "누름판이 달고나와 살짝 옆으로"). 높이는 그대로
		self:centerLadleMesh()
		self:coverBrazierHole()
		local disc, pm = self.Presser:FindFirstChild("Disc"), self.Presser:FindFirstChild("Mesh")
		if disc and pm and pm:IsA("BasePart") then
			local off = pm.Position - disc.Position
			if Vector3.new(off.X, 0, off.Z).Magnitude > 0.05 then
				pm.CFrame = pm.CFrame - Vector3.new(off.X, 0, off.Z)
			end
		end
		-- 버너 손잡이를 몸체 옆 제자리로 (예전 판이 줄인 화면에서 남긴 자리가 있어도 바로잡음)
		self:turnKnob(0)
	end
	-- 소다 통 숟가락은 안 씀 (사용자 요청 2026-11-19: 소다컵에 숟가락 삭제). 모델은 남겨 두고 이 화면에서만 숨김
	for _, p in ipairs(self.SodaSpoon:GetDescendants()) do
		if p:IsA("BasePart") then
			p.LocalTransparencyModifier = 1
		end
	end
	-- 젓가락은 부품마다 따로 움직여서(Stir) 모델째 되돌리면 테이블 위 포장 젓가락이 밀려남 → 부품별로 기억
	self.chopRest = {}
	for _, p in ipairs(self.Chopsticks:GetChildren()) do
		if p:IsA("BasePart") then
			self.chopRest[p] = p.CFrame
		end
	end
	self.contentsRest = {
		Size = self.Contents.Size,
		CFrame = self.Bowl.CFrame:ToObjectSpace(self.Contents.CFrame),
		Color = self.Contents.Color,
		Material = self.Contents.Material,
		Transparency = self.Contents.Transparency,
	}
	-- 국자 속 내용물 윗면 (1229 두 번째: 붓기에서 국자를 기울이면 반죽 원기둥 아래쪽이 국자 바깥으로 삐져나와 보임).
	-- 그릇은 아래로 갈수록 좁아서 원기둥 하나로는 윗면 지름(테두리에 맞게)과 아래쪽(벽 안)을 같이 맞출 수 없음 →
	-- Contents(두께 = 반죽 양, 붓기·소다가 읽음)는 바닥 지름으로 줄이고, 윗면에 얇은 원판 ContentsTop을 따로 얹어 테두리까지 채움.
	-- 색·재질·투명도는 setContents/reset 때 Contents를 따라감. 국자 모델 안이라 같이 기울고 붓기 숨기기도 같이 됨
	local top = self.Ladle:FindFirstChild("ContentsTop")
	if not top then
		top = Instance.new("Part")
		top.Name = "ContentsTop"
		top.Shape = Enum.PartType.Cylinder
		top.Anchored, top.CanCollide, top.CanQuery, top.CanTouch, top.CastShadow = true, false, false, false, false
		top.TopSurface, top.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		top.Parent = self.Ladle
	end
	self.ContentsTop = top
	self:fitContents()
	self.heaps = {
		WoodSpoon = { part = self.WoodSpoon:WaitForChild("Heap") },
		SodaSpoon = { part = self.SodaSpoon:WaitForChild("Heap") },
	}
	for _, h in pairs(self.heaps) do
		h.size = h.part.Size
		h.color = h.part.Color
	end
	-- 나무 숟가락 위 설탕: 동그란 공 대신 그릇 더미와 같은 메시로 "납작하고 가운데만 살짝 솟은" 모양 (사용자 요청 2026-11-19)
	local ball = self.heaps.WoodSpoon.part
	local tpl = self.WhiteBowl:FindFirstChild("SugarHeapMesh")
	if tpl then
		local m = self.WoodSpoon:FindFirstChild("HeapMound") or tpl:Clone() -- Station을 또 만들어도 하나만
		m.Name = "HeapMound"
		m.Anchored, m.CanCollide, m.CanQuery, m.CanTouch, m.CastShadow = true, false, false, false, false
		local d = math.max(ball.Size.X, ball.Size.Z) * 1.1
		Fx.placeDome(m, ball.Position - Vector3.new(0, ball.Size.Y * 0.3, 0), d, d * 0.22, 0)
		m.Color = ball.Color
		m.Parent = self.WoodSpoon
		ball.LocalTransparencyModifier = 1
		self.heaps.WoodSpoon = {
			part = m,
			mound = true,
			size = m.Size,
			color = ball.Color,
			-- 숟가락 기준 바닥 자리 (숟가락이 움직이고 기울어도 같이 따라감)
			baseLocal = self.WoodSpoon:GetPivot():ToObjectSpace(m.CFrame * CFrame.new(0, -m.Size.Y / 2, 0)),
			model = self.WoodSpoon,
		}
	end

	-- 누름판 반투명용: 원래 보이는 부품과 투명도
	self.presserParts = {}
	for _, p in ipairs(self.Presser:GetDescendants()) do
		if p:IsA("BasePart") and p.Transparency < 1 then
			self.presserParts[p] = p.Transparency
		end
	end

	local fx = workspace:FindFirstChild("MakingFx")
	if not fx then
		fx = Instance.new("Folder")
		fx.Name = "MakingFx"
		fx.Parent = workspace
	end
	self.fx = fx
	return self
end

-- 작업대 기준 방향(x 오른쪽, z 플레이어 쪽) → 세계 방향
function Station:dir(x, y, z)
	return self.rot:VectorToWorldSpace(Vector3.new(x, y, z))
end

-- 국자 받침 높이 h (철망 위 거리) → 국자 피벗
function Station:ladleAt(h, tilt)
	local rest = self.rest.Ladle
	local y = self.grillTop + h + self.bowlHalf
	local cf = CFrame.new(rest.Position.X, y, rest.Position.Z) * (rest - rest.Position)
	if tilt then
		cf = cf * CFrame.Angles(0, 0, tilt)
	end
	return cf
end

-- 국자 메시 그릇 안쪽 반지름 (2026-12-02 묶음 1229 "달고나 반죽 국자랑 위치 안 맞음", 사진 req-1229-ladle-batter):
-- Studio에서 국자 메시를 정밀 충돌(PreciseConvexDecomposition)로 복제해 Bowl 축에서 8방향 레이캐스트로 잰 값.
-- { Bowl 중심에서 축 방향 높이, 안쪽 반지름 } 둘 다 테두리 반지름(bowlRadius 0.85) 비율. 바닥은 약 -0.22
local INNER = {
	{ -0.14, 0.54 },
	{ -0.07, 0.66 },
	{ 0.0, 0.755 },
	{ 0.07, 0.78 },
	{ 0.14, 0.80 },
	{ 0.21, 0.825 },
	{ 0.28, 0.845 },
	{ 0.33, 0.86 },
}
function Station:innerRadius(h)
	local k = self.bowlRadius
	local x = h / k
	if x <= INNER[1][1] then
		return INNER[1][2] * k
	end
	for i = 2, #INNER do
		local a, b = INNER[i - 1], INNER[i]
		if x <= b[1] then
			return (a[2] + (b[2] - a[2]) * (x - a[1]) / (b[1] - a[1])) * k
		end
	end
	return INNER[#INNER][2] * k
end

-- 보이는 국자 메시를 판정용 원기둥(Bowl) 가운데에 맞춤 (1229): 서버가 붙일 때 쓴 "그릇 중심 = 길이의 30.5% 끝쪽" 값이
-- 실제와 달라 반죽 원판이 손잡이 반대쪽 테두리로 삐져나와 보였음.
-- 1차(4eb06cd)는 레이캐스트로 잰 32.3%를 썼는데 방향이 반대라 더 틀어짐 (정밀 충돌도 오목한 그릇 안쪽은 제대로 안 잡힘).
-- 3차: Play 붓기 화면에서 메시를 직접 옮겨 보며 맞춘 값 28.7% (테두리가 반죽 둘레에 고르게 보임).
-- 서버 값도 같이 고쳤지만(WorkstationBuilder MESH_BOWL_Z), 이미 Studio에 저장된 작업대도 맞게 내 화면에서 옮김. 높이는 그대로
local MESH_BOWL_Z = 0.287
function Station:centerLadleMesh()
	local mesh, bowl = self.Ladle:FindFirstChild("Mesh"), self.Bowl
	if not (mesh and mesh:IsA("BasePart") and bowl) then
		return
	end
	local dy = bowl.Size.X / 2 + 0.08 - mesh.Size.Y / 2
	local c = mesh.CFrame:PointToWorldSpace(Vector3.new(0, -dy, -mesh.Size.Z * MESH_BOWL_Z))
	local axis = bowl.CFrame.RightVector -- 원기둥 축 = 국자 위쪽
	local off = c - bowl.Position
	off -= axis * off:Dot(axis)
	if off.Magnitude > 0.01 and off.Magnitude < self.bowlRadius * 0.5 then
		mesh.CFrame = mesh.CFrame - off
	end
end

-- 내용물 원기둥은 바닥 높이의 국자 안쪽 지름, 윗면 원판은 윗면 높이의 안쪽 지름 (둘 다 벽에서 조금 띄움)
local TOP_T = 0.02
function Station:fitContents()
	local c, top = self.Contents, self.ContentsTop
	local v = c.Size.X
	local hTop = self.Bowl.CFrame:PointToObjectSpace(c.CFrame * Vector3.new(v / 2, 0, 0)).X
	local dBot = 2 * (self:innerRadius(hTop - v) - 0.03)
	c.Size = Vector3.new(v, dBot, dBot)
	if top then
		local dTop = 2 * (self:innerRadius(hTop) - 0.03)
		top.Size = Vector3.new(TOP_T, dTop, dTop)
		top.CFrame = c.CFrame * CFrame.new(v / 2 - TOP_T / 2, 0, 0)
		top.Color, top.Material = c.Color, c.Material
		-- 붓기가 국자를 숨긴 동안(속성 PourOrigT)은 그쪽이 투명도를 맡음
		if top:GetAttribute("PourOrigT") == nil then
			top.Transparency = c.Transparency
		else
			top:SetAttribute("PourOrigT", c.Transparency)
		end
	end
end

-- 화로 구멍 바닥 (1238 사용자 폰 사진: 녹이기 화면에서 연탄이 없거나 작을 때 화로 가운데 구멍으로 테이블 윗면이 보임).
-- 화로는 바닥이 뚫린 메시라서, 테이블 윗면 바로 위에 어두운 재 색 원판을 깔아 가림 (내 화면에서만, 한 번 만들고 다시 씀)
-- 1241 (사용자 사진 62·63 "검은색 원 뭐야?"): 처음엔 TableTop 윗면에 화로 폭 0.7배로 깔았는데, TableTop은 화로 아래 판이 아니라
-- 화로가 박힌 상판(윗면 = 화로 테두리 근처)이라 판이 연탄 윗면보다 위에 떠서 연탄을 다 덮거나(62) 연탄 둘레로 검은 고리가 보였음(63).
-- → 연탄(Briquette) 바닥 높이에, 연탄과 같은 지름으로 깜. 화로 안쪽은 아래로 갈수록 좁아서(바닥 근처 안쪽 반지름 약 0.9 < 연탄 1.35)
--   판 가장자리는 화로 벽 속에 묻혀 안 보이고, 연탄이 작아져도(setCoal은 바닥을 그대로 두고 높이만 줄임) 구멍 아래는 재 색 바닥으로 보임.
-- 연탄 아래쪽이므로 연탄 불은 그대로 보임
function Station:coverBrazierHole()
	if self.Burner then
		-- 버너는 테이블 위에 서 있어 구멍이 없음. 연탄일 때 깐 바닥이 남아 있으면 지움
		-- (1250: 버너 작업대는 홈을 판으로 메워서, 남은 바닥이 테이블 아래 땅바닥에 회색 원판으로 보였음)
		local old = self.Brazier and self.Brazier:FindFirstChild("HoleFloor")
		if old then
			old:Destroy()
		end
		return
	end
	local br = self.Brazier
	local coal = br and br:FindFirstChild("Briquette")
	if not (coal and coal:IsA("BasePart")) then
		return
	end
	local bottom = coal.Position.Y - coal.Size.Y / 2
	local burnt = br:FindFirstChild("BriquetteBurnt")
	if burnt and burnt:IsA("BasePart") then
		bottom = math.min(bottom, burnt.Position.Y - burnt.Size.Y / 2)
	end
	local d = math.max(coal.Size.X, coal.Size.Z)
	local floor = br:FindFirstChild("HoleFloor")
	if not floor then
		floor = Instance.new("Part")
		floor.Name = "HoleFloor"
		floor.Shape = Enum.PartType.Cylinder
		floor.Anchored, floor.CanCollide, floor.CanQuery, floor.CanTouch, floor.CastShadow = true, false, false, false, false
		floor.TopSurface, floor.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		floor.Parent = br
	end
	-- 재·숯 색 (어두운 회갈색)
	floor.Material = Enum.Material.Sand
	floor.Color = Color3.fromRGB(84, 74, 66)
	floor.Size = Vector3.new(0.04, d, d)
	floor.CFrame = CFrame.new(coal.Position.X, bottom + 0.03, coal.Position.Z) * CFrame.Angles(0, 0, math.rad(90))
end

-- ── 가스 버너 (묶음 1243) ──
-- 손잡이가 도는 축: 손잡이가 납작한 원기둥이면 그 축(가장 얇은 쪽, 에셋 손잡이 = Studio GasBurner Cylinder2 · 만든 주황 손잡이 모두),
-- 아니면 버너 가운데(그릇 불빛 판)에서 손잡이 쪽 수평 방향
-- 손잡이 제자리: 서버가 넣은 몸체 기준 상대 위치(RestRel, 원래 크기 몸체 폭 RestBodyX)를 지금 몸체에 맞춰 계산.
-- 절대 CFrame을 기억해 두면 내 화면 줄이기(ViewScale) 때 줄인 값을 원래 값으로 잘못 알아 손잡이가 몸체 속으로 들어감 (1243 시험)
function Station:knobRestCF()
	local b, rel, bx = self.KnobBody, self.Knob:GetAttribute("RestRel"), self.Knob:GetAttribute("RestBodyX")
	if b and typeof(rel) == "CFrame" and type(bx) == "number" and bx > 0 then
		return b.CFrame * (CFrame.new(rel.Position * (b.Size.X / bx)) * rel.Rotation)
	end
	return self.knobRest or self.Knob.CFrame
end

function Station:knobAxis()
	self.knobRest = self:knobRestCF()
	local cf, sz = self.knobRest, self.Knob.Size
	local dims = { { sz.X, cf.RightVector }, { sz.Y, cf.UpVector }, { sz.Z, cf.LookVector } }
	table.sort(dims, function(a, b)
		return a[1] < b[1]
	end)
	if dims[1][1] < dims[2][1] * 0.8 then
		return dims[1][2]
	end
	local c = self.Glow and self.Glow.Position or (self.Burner:GetBoundingBox()).Position
	local v = self.knobRest.Position - c
	v = Vector3.new(v.X, 0, v.Z)
	return v.Magnitude > 1e-3 and v.Unit or self.knobRest.RightVector
end

-- 손잡이를 a(라디안)만큼 돌린 모습 (0 = 제자리)
function Station:turnKnob(a)
	if not (self.Knob and self.knobRest) then
		return
	end
	-- 내 화면에서 줄인 동안(만들기 밖)은 손대지 않음: 건드리면 ViewScale이 그 값을 원래 크기로 알고 한 번 더 줄임
	local vs = self.model:GetAttribute("ViewScale")
	if not (vs == nil or vs == 1) then
		return
	end
	local axis = self:knobFrontAxis() -- knobRest도 지금 몸체 기준으로 새로 잼
	local p = self.knobRest.Position
	self.Knob.CFrame = CFrame.new(p) * CFrame.fromAxisAngle(axis, -a) * (self.knobRest - p)
end

-- 손잡이 축을 손잡이 앞면(바깥쪽)으로 향하게 → 각도 a(+)는 앞면에서 보면 시계 방향
-- (1248 사진 72: 화살표는 손잡이 앞면에서 볼 때 시계 방향). 앞면 = 줄기(KnobStem)에서 손잡이 쪽,
-- 줄기가 없으면 버너 가운데에서 손잡이 쪽. 축이 그 방향과 거의 수직이면(앞면을 못 정함) 카메라 쪽으로
function Station:knobFrontAxis()
	local axis = self:knobAxis()
	local p = self.knobRest.Position
	local stem = self.Burner and self.Burner:FindFirstChild("KnobStem", true)
	local out
	if stem and stem:IsA("BasePart") and (p - stem.Position).Magnitude > 1e-3 then
		out = (p - stem.Position).Unit
	else
		local c = self.Glow and self.Glow.Position or (self.Burner:GetBoundingBox()).Position
		local v = Vector3.new(p.X - c.X, 0, p.Z - c.Z)
		out = v.Magnitude > 1e-3 and v.Unit or nil
	end
	if out and math.abs(axis:Dot(out)) >= 0.5 then
		return axis:Dot(out) < 0 and -axis or axis
	end
	local cam = workspace.CurrentCamera
	if cam and axis:Dot(cam.CFrame.Position - p) < 0 then
		axis = -axis
	end
	return axis
end

-- 켜는 쪽으로 돌릴 때 화면에서 손잡이 윗면(카메라 쪽 가장자리)이 움직이는 방향 (화면 단위 벡터).
-- 손잡이 앞면이 카메라를 보고 있으면 nil (그때는 손잡이 둘레로 원을 그려 돌림)
function Station:knobDragDir()
	local cam = workspace.CurrentCamera
	if not (cam and self.Knob and self.knobRest) then
		return nil
	end
	local axis = self:knobFrontAxis()
	local p = self.knobRest.Position
	local toCam = cam.CFrame.Position - p
	if toCam.Magnitude < 1e-3 or math.abs(axis:Dot(toCam.Unit)) > 0.7 then
		return nil
	end
	local r = toCam - axis * axis:Dot(toCam)
	r = r.Unit * math.max(self.Knob.Size.X, self.Knob.Size.Y, self.Knob.Size.Z) * 0.5
	local v = (-axis):Cross(r) -- 각도 a가 커질 때(축 둘레로 -a) 윗면이 움직이는 쪽
	local s0 = cam:WorldToScreenPoint(p + r)
	local s1 = cam:WorldToScreenPoint(p + r + v * 0.1)
	local d = Vector2.new(s1.X - s0.X, s1.Y - s0.Y)
	return d.Magnitude > 1e-4 and d.Unit or nil
end

-- 그릇 안 불빛 (0 = 꺼짐, 1 = 가장 셈): 어두운 빨강 → 밝은 주홍
function Station:setBurnerFire(f)
	local g = self.Glow
	if not g then
		return
	end
	f = math.clamp(f, 0, 1)
	g.Transparency = f <= 0.001 and 1 or (0.35 - 0.3 * f)
	g.Color = Color3.fromRGB(170, 28, 14):Lerp(Color3.fromRGB(255, 86, 36), f)
	local light = g:FindFirstChild("BurnerLight")
	if light then
		light.Enabled = f > 0.001
		light.Brightness = 2.4 * f
	end
end

function Station:contentsTopY()
	local c = self.Contents
	if c.Transparency >= 1 then
		return self.Bowl.Position.Y + self.floor + 0.03
	end
	return c.Position.Y + c.Size.X / 2
end

-- 국자 안 내용물 모양: thickness 두께, color, material, transparency
function Station:setContents(props)
	local c = self.Contents
	-- 국자가 비면 3D 거품도 같이 사라짐 (붓기)
	if (props.thickness and props.thickness < 0.05) or props.Transparency == 1 then
		local foam = self.Ladle:FindFirstChild("FxFoam")
		if foam then
			foam:Destroy()
		end
	end
	for k, v in pairs(props) do
		if k == "thickness" then
			-- 지름은 아래 fitContents가 맞춤 (1229). 두께(Size.X)는 그대로 둬서 붓기·소다가 읽는 반죽 양은 같음
			c.Size = Vector3.new(v, c.Size.Y, c.Size.Z)
			-- 바닥(국자 윗면)을 기준으로 위로 쌓이게
			local base = self.Bowl.CFrame * CFrame.new(self.floor + v / 2, 0, 0)
			c.CFrame = base
		else
			c[k] = v
		end
	end
	self:fitContents()
end

function Station:setHeap(name, amount01, color)
	local h = self.heaps[name]
	local a = math.clamp(amount01, 0, 1)
	h.part.Transparency = a <= 0.001 and 1 or 0
	if h.mound then
		-- 줄어들 때 납작하게 퍼진 채로 얇아짐 (바닥은 숟가락 면에 붙어 있음)
		local sz = Vector3.new(h.size.X * (0.6 + 0.4 * a), h.size.Y * (0.3 + 0.7 * a), h.size.Z * (0.6 + 0.4 * a))
		h.part.Size = sz
		h.part.CFrame = h.model:GetPivot() * h.baseLocal * CFrame.new(0, sz.Y / 2, 0)
		if color then
			h.part.Color = color
		end
		return
	end
	h.part.Size = h.size * (0.35 + 0.65 * a)
	if color then
		h.part.Color = color
	end
end

function Station:clearFx()
	Sfx.stopAll()
	self.fx:ClearAllChildren()
	-- 국자 그릇(Bowl) 안에 붙은 효과(탄 연기 FxSmokeAtt 등)까지 지움: 바로 아래만 보면 "다시 하기" 뒤에도
	-- 탄 연기가 계속 나옴 (2026-11-24 "태워서 다시 도전하면 탄 국자")
	for _, d in ipairs(self.Ladle:GetDescendants()) do
		if d.Parent and d.Name:sub(1, 2) == "Fx" then
			d:Destroy()
		end
	end
end

-- keepPlaces = true: 도구 자리는 그대로 두고 모습(국자 내용물·설탕 더미·효과·고른 젓가락)만 되돌림.
-- 작업대가 옮겨진 뒤 다시 잴 때 씀 (옛 자리로 도구를 끌어오지 않게)
function Station:reset(keepPlaces)
	self:clearFx()
	if not keepPlaces then
		for name, cf in pairs(self.rest) do
			if name ~= "Chopsticks" then
				self[name]:PivotTo(cf)
			end
		end
		self:restChopsticks()
	end
	local c = self.Contents
	local r = self.contentsRest
	c.Size = r.Size
	c.CFrame = self.Bowl.CFrame * r.CFrame
	c.Color = r.Color
	c.Material = r.Material
	c.Transparency = r.Transparency
	self:fitContents()
	for name, h in pairs(self.heaps) do
		h.part.Size = h.size
		h.part.Color = h.color
		h.part.Transparency = 0
	end
	self.Flame.Rate = 30
	if self.Burner then
		self:turnKnob(0)
		self:setBurnerFire(0)
		self.burnerOn = false
	end
	self:presserSeeThrough(false)
	self:hidePresser(false)
	local chosen = self.Chopsticks:FindFirstChild("Chosen")
	if chosen then
		chosen:Destroy()
	end
	for _, p in ipairs(self.Chopsticks:GetChildren()) do
		if p.Name:sub(1, 7) == "Wrapped" then
			p.LocalTransparencyModifier = 0
		end
	end
end

-- 국자 손잡이를 잡은 플레이어 손 (사용자 요청 2026-11-18). 국자 모델 안에 넣어서 국자와 같이 움직임.
-- 손등이 손잡이 위, 네 손가락은 먼 쪽으로 감아 아래로, 엄지는 위쪽 가까운 쪽, 팔은 손잡이 끝에서 화면 앞쪽으로 빠짐.
-- 색은 아바타 피부색. 손잡이 위치는 국자 메시(LadleMesh) 꼭짓점으로 잰 값: 메시 로컬 (0, 0.2, 1.6~1.95)
local HAND_GRIP = Vector3.new(0, 0.2, 1.45) -- 손바닥 가운데 (국자 메시 로컬)
local HS = 1.8 -- 손 크기 (손잡이 폭 0.45에 맞춤)
local SLEEVE = Color3.fromRGB(238, 234, 226)

local function skinColor(player)
	local ch = player and player.Character
	local hand = ch and (ch:FindFirstChild("RightHand") or ch:FindFirstChild("Right Arm"))
	if hand and hand:IsA("BasePart") then
		return hand.Color
	end
	local bc = ch and ch:FindFirstChildOfClass("BodyColors")
	if bc then
		return bc.RightArmColor3
	end
	return Color3.fromRGB(234, 184, 146)
end

-- 플레이어 캐릭터의 진짜 오른팔(손·아래팔·위팔)을 복제해 국자 손잡이에 얹음 (사용자 요청: 만든 손 말고 캐릭터 손).
-- 캐릭터째 복제해서 피부색·셔츠가 그대로 보이고, 오른팔 말고는 숨김. 실패하면 부품으로 만든 손.
local ARM_KEEP = { RightUpperArm = true, RightLowerArm = true, RightHand = true, ["Right Arm"] = true }

-- 국자 손잡이 잡는 자리를 국자 피벗 회전만 뺀 기준(제자리 회전 rest 기준)으로: 붓기에서 손가락이 이 점을 잡음
-- 국자 손잡이 잡는 자리 (세계 좌표, 지금 국자 자세 그대로)
function Station:ladleHandleWorld()
	local mesh = self.Ladle:FindFirstChild("Mesh")
	if mesh then
		return (mesh.CFrame * CFrame.new(HAND_GRIP)).Position
	end
	local g = self.Ladle:FindFirstChild("Grip") or self.Ladle:FindFirstChild("Handle")
	return g and g.Position or (self.Ladle:GetPivot().Position - self:dir(1.6, 0, 0))
end

function Station:ladleGripLocal()
	local mesh = self.Ladle:FindFirstChild("Mesh")
	local pv = self.Ladle:GetPivot()
	local world
	if mesh then
		world = (mesh.CFrame * CFrame.new(HAND_GRIP)).Position
	else
		local g = self.Ladle:FindFirstChild("Grip") or self.Ladle:FindFirstChild("Handle")
		world = g and g.Position or (pv.Position - self:dir(1.6, 0, 0))
	end
	local rot = self.rest.Ladle - self.rest.Ladle.Position
	return rot:VectorToObjectSpace(world - pv.Position)
end

function Station:attachHand(player)
	self:removeHand()
	local ch = player and player.Character
	local mesh = self.Ladle:FindFirstChild("Mesh")
	if not ch or not mesh or not ch:FindFirstChildOfClass("Humanoid") then
		return self:attachPartHand(player)
	end
	local was = ch.Archivable
	ch.Archivable = true
	local ok, copy = pcall(function()
		return ch:Clone()
	end)
	ch.Archivable = was
	if not ok or not copy then
		return self:attachPartHand(player)
	end
	copy.Name = "PlayerHand"
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("LuaSourceContainer") or d:IsA("Sound") or d:IsA("JointInstance") or d:IsA("WeldConstraint") or d:IsA("ForceField") then
			d:Destroy()
		end
	end
	for _, c in ipairs(copy:GetChildren()) do
		if c:IsA("Accessory") then
			c:Destroy()
		elseif c:IsA("BasePart") then
			c.Anchored, c.CanCollide, c.CanQuery, c.CanTouch, c.Massless = true, false, false, false, true
			c.CastShadow = ARM_KEEP[c.Name] == true
			if not ARM_KEEP[c.Name] then
				c.Transparency = 1
				for _, d in ipairs(c:GetChildren()) do
					if d:IsA("Decal") then
						d:Destroy() -- 얼굴 등
					end
				end
			end
		end
	end
	local hum = copy:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		hum.RequiresNeck = false
		hum.BreakJointsOnDeath = false
	end
	-- 배치: 손바닥이 손잡이 위에 엎어짐(손 -X = 아래), 팔은 손잡이 끝 너머 화면 앞쪽 위로 (손 Y = 어깨 쪽)
	local grip = mesh.CFrame * CFrame.new(HAND_GRIP)
	local ax = mesh.CFrame:VectorToWorldSpace(Vector3.zAxis)
	ax = Vector3.new(ax.X, 0, ax.Z).Unit
	local up = Vector3.yAxis
	local side = ax:Cross(up)
	if side.Z < 0 then
		side = -side
	end
	local dir = (ax * 0.8 + up * 0.18 + side * 0.55).Unit -- 거의 수평으로 (카메라 쪽으로 솟으면 화면을 가림)
	local xAxis = (up - dir * up:Dot(dir)).Unit
	local function put(p, center)
		p.CFrame = CFrame.fromMatrix(center, xAxis, dir)
	end
	local hand, lower, upper = copy:FindFirstChild("RightHand"), copy:FindFirstChild("RightLowerArm"), copy:FindFirstChild("RightUpperArm")
	local base = grip.Position + up * 0.04
	if hand and lower and upper then
		local hc = base + xAxis * (hand.Size.X / 2) + dir * (hand.Size.Y * 0.15)
		put(hand, hc)
		local lc = hc + dir * (hand.Size.Y / 2 + lower.Size.Y / 2 - 0.12)
		put(lower, lc)
		put(upper, lc + dir * (lower.Size.Y / 2 + upper.Size.Y / 2 - 0.12))
	else
		local arm = copy:FindFirstChild("Right Arm") -- R6: 팔 한 덩어리
		if not arm then
			copy:Destroy()
			return self:attachPartHand(player)
		end
		put(arm, base + xAxis * (arm.Size.X / 2) + dir * (arm.Size.Y / 2 - 0.25))
	end
	copy.Parent = self.Ladle
	self.hand = copy
end

-- (대신) 부품으로 만든 손
function Station:attachPartHand(player)
	self:removeHand()
	local mesh = self.Ladle:FindFirstChild("Mesh")
	local frame
	if mesh then
		frame = mesh.CFrame * CFrame.new(HAND_GRIP)
	else
		-- 메시가 없으면 손잡이 부품(Grip/Handle) 기준
		local g = self.Ladle:FindFirstChild("Grip") or self.Ladle:FindFirstChild("Handle")
		if not g then
			return
		end
		frame = g.CFrame * CFrame.Angles(0, math.rad(-90), 0)
	end
	-- 손 좌표: X = 손잡이 끝 쪽, Y = 위, Z = 화면 앞(카메라) 쪽
	local ax = frame.LookVector * -1 -- 메시 로컬 +Z (손잡이 끝 방향)
	if mesh then
		ax = mesh.CFrame:VectorToWorldSpace(Vector3.zAxis)
	end
	ax = Vector3.new(ax.X, 0, ax.Z).Unit
	local up = Vector3.yAxis
	local side = ax:Cross(up)
	if side.Z < 0 then
		side = -side
	end
	local o = frame.Position
	local skin = skinColor(player)
	local model = Instance.new("Model")
	model.Name = "PlayerHand"
	local function at(x, y, z)
		return o + (ax * x + up * y + side * z) * HS
	end
	local function part(shape, size, cf, color)
		local p = Instance.new("Part")
		p.Shape = shape
		p.Size = size
		p.CFrame = cf
		p.Color = color or skin
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end
	-- 원기둥을 두 점 사이에 (원기둥 축 = 부품 X)
	local function rod(a, b, d, color)
		local len = (b - a).Magnitude
		return part(Enum.PartType.Cylinder, Vector3.new(len, d, d), CFrame.lookAt((a + b) / 2, b) * CFrame.Angles(0, math.rad(90), 0), color)
	end
	local basis = CFrame.fromMatrix(o, ax, up)
	-- 손등 (둥근 타원체)
	part(Enum.PartType.Ball, Vector3.new(0.72, 0.26, 0.58) * HS, basis + up * 0.13 * HS)
	-- 네 손가락: 손등 먼 쪽 끝에서 손잡이를 감아 아래로, 끝은 손잡이 밑
	for i, x in ipairs({ -0.24, -0.08, 0.08, 0.23 }) do
		local d = ((i == 4) and 0.11 or 0.13) * HS
		local top = at(x, 0.15, -0.24)
		local bend = at(x, -0.02, -0.3)
		local tip = at(x * 0.95, -0.1, -0.12)
		rod(top, bend, d)
		rod(bend, tip, d * 0.92)
		part(Enum.PartType.Ball, Vector3.one * d * 0.95, CFrame.new(tip))
	end
	-- 엄지: 손잡이 위 가까운 쪽, 그릇 쪽을 향해
	local t0 = at(0.12, 0.16, 0.2)
	local t1 = at(-0.22, 0.1, 0.24)
	rod(t0, t1, 0.15 * HS)
	part(Enum.PartType.Ball, Vector3.one * 0.15 * HS, CFrame.new(t1))
	-- 손목·팔: 손잡이 끝 너머로, 화면 앞쪽 위로 빠짐 (손목 쪽은 피부, 그 뒤는 소매)
	local wrist = at(0.38, 0.14, 0.04)
	local dir = (ax * 0.8 + up * 0.35 + side * 0.55).Unit
	rod(wrist - dir * 0.1, wrist + dir * 1.6, 0.36 * HS)
	rod(wrist + dir * 1.5, wrist + dir * 4.5, 0.44 * HS, SLEEVE)
	model.Parent = self.Ladle
	self.hand = model
end

function Station:removeHand()
	if self.hand then
		self.hand:Destroy()
		self.hand = nil
	end
end

-- 누름판은 누를 때도 금속 그대로 보인다 (사용자 요청: 반투명 안 함). 부르는 쪽은 그대로 둠
-- 누름판 통째로 숨기기 (2026-11-20 "반죽 부을 때 철판 옆에 뜨는 거 삭제"). 광택 메시(SurfaceAppearance)는
-- LocalTransparencyModifier로 다 안 숨겨져서 Transparency·그림자·외곽선을 직접 끔. false면 원래대로
function Station:hidePresser(on)
	for p, t in pairs(self.presserParts) do
		p.Transparency = on and 1 or t
		if p:GetAttribute("OrigShadow") == nil then
			p:SetAttribute("OrigShadow", p.CastShadow)
		end
		p.CastShadow = not on and p:GetAttribute("OrigShadow") or false
	end
	local outline = self.Presser:FindFirstChild("ToonOutline")
	if outline then
		outline.Enabled = not on
	end
end

function Station:presserSeeThrough(on)
	for p, t in pairs(self.presserParts) do
		p.Transparency = t
	end
end

-- 젓가락 내려놓기: 부품마다 처음 자리로 (고른 한 짝은 Stick1 자리에)
function Station:restChopsticks()
	for p, cf in pairs(self.chopRest) do
		if p.Parent then
			p.CFrame = cf
		end
	end
	local chosen = self.Chopsticks:FindFirstChild("Chosen")
	if chosen then
		chosen.CFrame = self.Chopsticks.Stick1.CFrame * CFrame.Angles(math.rad(90), 0, 0) * (chosen:GetAttribute("Fix") and CFrame.Angles(0, 0, math.rad(90)) * CFrame.Angles(math.pi, 0, 0) or CFrame.new())
	end
end

-- 고른 나무젓가락 한 짝으로 젓기 (테이블 위 포장된 젓가락은 숨김)
function Station:useChopstick(pair, side)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local cs = assets and assets:FindFirstChild("Chopsticks")
	local tpl = cs and cs:FindFirstChild(("Stick%d%s"):format(pair, side))
	if not tpl then
		return
	end
	for _, p in ipairs(self.Chopsticks:GetChildren()) do
		if p.Name:sub(1, 7) == "Wrapped" then
			p.LocalTransparencyModifier = 1
		end
	end
	local old = self.Chopsticks:FindFirstChild("Chosen")
	if old then
		old:Destroy()
	end
	local c = tpl:Clone()
	c.Name = "Chosen"
	-- 길이를 X로 눕힌 메시(나뭇결용)는 90° 세워서 예전과 같은 방향으로
	c:SetAttribute("Fix", c.Size.X > c.Size.Y * 2)
	c.CFrame = self.Chopsticks.Stick1.CFrame * CFrame.Angles(math.rad(90), 0, 0) * (c:GetAttribute("Fix") and CFrame.Angles(0, 0, math.rad(90)) * CFrame.Angles(math.pi, 0, 0) or CFrame.new())
	c.Parent = self.Chopsticks
end

-- 프레임마다 목표 자세로 다가감 (rate 25 ≈ 0.12초에 95%)
function Station.approach(current, target, dt, rate)
	return current:Lerp(target, 1 - math.exp(-(rate or 25) * dt))
end

function Station:springTo(model, target, dt, rate)
	local cur = model:GetPivot()
	model:PivotTo(Station.approach(cur, target, dt, rate))
	return (cur.Position - target.Position).Magnitude < 0.01
end

-- 작은 부품 만들기 (효과용, 이 클라이언트에만 있음)
function Station:fxPart(parent, props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = parent or self.fx
	return p
end

-- 쏟아지는 알갱이 파티클 (숟가락에 붙임)
function Station:pourEmitter(model, color)
	local att = model.PrimaryPart:FindFirstChild("PourAtt")
	local pe = att:FindFirstChild("Pour")
	if not pe then
		pe = Instance.new("ParticleEmitter")
		pe.Name = "Pour"
		-- 고운 알갱이 줄기: 작고 많이, 크기가 제각각
		pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.045, 0.015), NumberSequenceKeypoint.new(1, 0.03, 0.01) })
		pe.Lifetime = NumberRange.new(0.35, 0.5)
		pe.Speed = NumberRange.new(0.3, 0.9)
		pe.SpreadAngle = Vector2.new(14, 14)
		pe.Acceleration = Vector3.new(0, -30, 0)
		pe.Rotation = NumberRange.new(0, 360)
		pe.RotSpeed = NumberRange.new(-200, 200)
		pe.Rate = 260
		pe.EmissionDirection = Enum.NormalId.Left
		pe.LightInfluence = 1
		pe.Enabled = false
		pe.Parent = att
	end
	pe.Color = ColorSequence.new(color)
	return pe
end

-- 고른 도안으로 모양 틀 바꿔 끼우기 (이 플레이어 화면에서만). 틀은 제자리에서 바꾼다.
function Station:setCutter(id)
	self.Cutter:PivotTo(self.rest.Cutter)
	return CutterRig.apply(self.Cutter, id)
end

return Station
