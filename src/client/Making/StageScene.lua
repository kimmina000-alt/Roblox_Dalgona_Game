-- 가게 성장 단계 나무판 위에서 만들 때의 배경 (묶음 1236, 사용자 "3단계 만들기 화면 수정. 손제작대 테이블 지우고 3단계 3d 에셋에
-- 있는 테이블 부분이 배경이 되도록. 만들기 화면에서 전구 안 보이게 숨기기. … 만들기 화면에서 만들기 도구 가리는 것 없는지 확인 후 수정").
--   나무판 자리(서버 PlotService: 작업대 속성 HideTable, ViewOrigin = 판 윗면 가운데, ViewScaleWant = 내 화면 비율)에서는
--   평소 도구가 판 크기에 맞춰 줄어 보임(ViewScale). 만드는 동안은 도구가 원래 크기라, 내 화면에서만 그 단계 가게(Workspace.StoreGrowth의
--   Stage<n>·놓은 가구)를 같은 비율로 키움(기준 = 판 윗면 가운데) → 판 윗면 높이가 그대로이고 도구가 판 위에 놓인 모습 그대로 커짐.
--   판 윗면보다 위로 솟은 부품(전구·기둥·벽·지붕·차양·간판·판 위 소품)은 도구를 가리므로 내 화면에서 숨김(빛·글씨·효과도 끔).
--   만들기가 끝나면 모두 되돌림. 손 작업대 테이블은 ViewScale이 계속 숨김.
--   일반 가게 부지(HideTable 없음)에서는 아무것도 안 함.

local StageScene = {}
local SGR = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("StoreGrowthRules")) -- 1253 마을: 내 성장 자리 찾기

local MARGIN = 0.12 -- 판 윗면보다 이만큼 넘게 솟은 부품을 숨김 (키운 뒤 높이)
local NEAR = 150 -- 작업대 기준점이 성장 자리에서 이보다 멀면 (다른 곳) 안 함

local active = nil -- { models = { {m, pivot, scale} }, parts = { [part] = rec }, extras = { [inst] = rec } }

local function sceneModels(origin)
	local f = SGR.folderFor(game:GetService("Players").LocalPlayer.UserId)
	local list = {}
	if not f then
		return list
	end
	local function add(m)
		if m:IsA("Model") and not m:GetAttribute("Leaving") then
			local p = m:GetPivot().Position
			if (p - origin).Magnitude < NEAR then
				table.insert(list, m)
			end
		end
	end
	for _, c in ipairs(f:GetChildren()) do
		if c.Name:match("^Stage%d+$") then
			add(c)
		end
	end
	local furn = f:FindFirstChild("Furniture")
	if furn then
		for _, c in ipairs(furn:GetChildren()) do
			add(c)
		end
	end
	return list
end

local function topOf(p)
	local r, h = p.CFrame, p.Size / 2
	return p.Position.Y + math.abs(r.RightVector.Y) * h.X + math.abs(r.UpVector.Y) * h.Y + math.abs(r.LookVector.Y) * h.Z
end

local function hidePart(st, p)
	st.parts[p] = { ltm = p.LocalTransparencyModifier, glass = p.Material == Enum.Material.Glass, query = p.CanQuery }
	p.LocalTransparencyModifier = 1
	if p.Material == Enum.Material.Glass then
		p.Material = Enum.Material.SmoothPlastic -- Glass는 LocalTransparencyModifier를 무시함 (1235 3차 시험)
	end
	p.CanQuery = false
	for _, c in ipairs(p:GetDescendants()) do
		if c:IsA("Decal") then -- Texture도 Decal
			st.extras[c] = c.LocalTransparencyModifier
			c.LocalTransparencyModifier = 1
		elseif c:IsA("Light") or c:IsA("SurfaceGui") or c:IsA("BillboardGui") or c:IsA("ParticleEmitter") or c:IsA("Beam") or c:IsA("Fire") or c:IsA("Sparkles") then
			st.extras[c] = c.Enabled
			c.Enabled = false
		end
	end
end

-- 화로 구멍 속 탁자 (1241 2차 시험: 2~5단계 가게의 탁자·카운터 윗면이 화로 몸통을 뚫고 지나가 연탄 윗면보다 높음 →
-- 구멍 안에 탁자 윗면만 보이고 연탄 불이 안 보임. 1단계는 손 작업대 테이블에 화로가 박혀 있어 해당 없음).
-- 탁자는 배경이라 숨길 수 없어서, 만드는 동안 내 화면에서만 연탄(Briquette·BriquetteBurnt·Ember)을 그 윗면 위로 올리고
-- 윗면 높이에 재 색 원판(화로 안쪽 벽까지)을 깔아 구멍 둘레의 탁자를 가림. 서버가 연탄을 바꾸면(판 끝 setCoal) 다시 올림.
-- 끝나면 내가 올린 값 그대로일 때만 되돌림 (서버가 그 사이 바꿨으면 그 값이 맞음)
local COAL_PARTS = { "Briquette", "BriquetteBurnt", "Ember" }
local COAL_ABOVE = 0.1 -- 연탄 윗면을 탁자 윗면보다 이만큼 위로
local EMBER_ABOVE = 0.06 -- 연탄 속 불빛 판(Ember)을 탁자 윗면보다 이만큼 위로 (덮개 = 윗면 + 0.02)
local WALL_K = 0.3 -- 덮개 반지름 = 화로 몸통 폭 × 이 값 (안쪽 벽 반지름 약 0.29배보다 살짝 커서 벽 속에 묻힘)

local function coalTop(br)
	local top = nil
	for _, n in ipairs({ "Briquette", "BriquetteBurnt" }) do
		local p = br:FindFirstChild(n)
		if p and p:IsA("BasePart") and p.Transparency < 1 then
			local y = p.Position.Y + p.Size.Y / 2
			top = top and math.max(top, y) or y
		end
	end
	return top
end

local function liftCoal(st)
	local c = st.coal
	local br = c.br
	if not br.Parent then
		return
	end
	-- 서버가 바꾼 값이면(내가 넣은 값이 아님) 그걸 새 원래 값으로
	for _, n in ipairs(COAL_PARTS) do
		local p = br:FindFirstChild(n)
		if p and p:IsA("BasePart") then
			local mine = c.set[p]
			if not (mine and (p.Position - mine.Position).Magnitude < 1e-3) then
				c.home[p] = p.CFrame
			end
		end
	end
	local top, ember = -math.huge, nil
	for p, cf in pairs(c.home) do
		if p.Name == "Ember" then
			ember = cf.Position.Y
		elseif p.Parent and p.Transparency < 1 then
			top = math.max(top, cf.Position.Y + p.Size.Y / 2)
		end
	end
	-- 연탄 윗면은 탁자 위로, 연탄 구멍 속 불빛 판(Ember)도 덮개보다 위로 (안 그러면 구멍 속이 덮개 색)
	if top == -math.huge then
		top = c.surface + COAL_ABOVE -- 보이는 연탄이 없음: 연탄 높이로는 안 올림
	end
	local lift = math.max(0, c.surface + COAL_ABOVE - top, ember and (c.surface + EMBER_ABOVE - ember) or 0)
	c.lift = lift
	for p, cf in pairs(c.home) do
		if p.Parent then
			local want = cf + Vector3.new(0, lift, 0)
			c.set[p] = want
			p.CFrame = want
		end
	end
end

local function enterCoal(ws, st)
	if ws:GetAttribute("Burner") then
		return -- 가스 버너(1243)는 테이블 위에 서 있어 연탄을 들어 올릴 일이 없음
	end
	local br = ws:FindFirstChild("Brazier")
	local coal = br and br:FindFirstChild("Briquette")
	local body = br and br:FindFirstChild("Body")
	local top = br and coalTop(br)
	if not (coal and body and top) then
		return
	end
	-- 화로 가운데 기둥을 지나는, 숨기지 않은 가게 부품 중 가장 높은 윗면 (연탄 바닥보다 높은 것만)
	local center = coal.Position
	local bottom = coal.Position.Y - coal.Size.Y / 2
	local surface = nil
	for _, rec in ipairs(st.models) do
		for _, d in ipairs(rec.m:GetDescendants()) do
			if d:IsA("BasePart") and not st.parts[d] and d.Transparency < 1 then
				local v = d.CFrame:PointToObjectSpace(center)
				local h = d.Size / 2
				local r, u, l = d.CFrame.RightVector, d.CFrame.UpVector, d.CFrame.LookVector
				-- 수평 방향으로 부품 안인지 (기울지 않은 판 기준: 위 방향 축은 빼고 봄)
				local inX = math.abs(r.Y) > 0.9 or math.abs(v.X) <= h.X
				local inY = math.abs(u.Y) > 0.9 or math.abs(v.Y) <= h.Y
				local inZ = math.abs(l.Y) > 0.9 or math.abs(v.Z) <= h.Z
				local t = topOf(d)
				if inX and inY and inZ and t > bottom then
					surface = surface and math.max(surface, t) or t
				end
			end
		end
	end
	if not surface or surface + 0.02 < top then
		return -- 연탄이 이미 위에 보임
	end
	st.coal = { br = br, surface = surface, home = {}, set = {}, lift = 0, conns = {} }
	liftCoal(st)
	local cover = Instance.new("Part")
	cover.Name = "StageHoleCover"
	cover.Shape = Enum.PartType.Cylinder
	cover.Anchored, cover.CanCollide, cover.CanQuery, cover.CanTouch, cover.CastShadow = true, false, false, false, false
	cover.TopSurface, cover.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	cover.Material = Enum.Material.Sand
	cover.Color = Color3.fromRGB(84, 74, 66) -- Station HoleFloor와 같은 재 색
	local d = 2 * WALL_K * math.min(body.Size.X, body.Size.Z)
	cover.Size = Vector3.new(0.04, d, d)
	cover.CFrame = CFrame.new(center.X, surface + 0.02, center.Z) * CFrame.Angles(0, 0, math.rad(90))
	cover.Parent = workspace.CurrentCamera -- 작업대 밖 (ViewScale이 안 건드림)
	st.coal.cover = cover
	for p in pairs(st.coal.home) do
		table.insert(st.coal.conns, p:GetPropertyChangedSignal("CFrame"):Connect(function()
			local mine = st.coal and st.coal.set[p]
			if mine and (p.Position - mine.Position).Magnitude > 1e-3 then
				task.defer(function()
					if active == st and st.coal then
						liftCoal(st)
					end
				end)
			end
		end))
	end
end

local function exitCoal(st)
	local c = st.coal
	st.coal = nil
	if not c then
		return
	end
	for _, cn in ipairs(c.conns) do
		cn:Disconnect()
	end
	if c.cover then
		c.cover:Destroy()
	end
	for p, want in pairs(c.set) do
		if p.Parent and (p.Position - want.Position).Magnitude < 1e-3 then
			p.CFrame = want - Vector3.new(0, c.lift, 0)
		end
	end
	-- Station이 올린 연탄 바닥에 맞춰 깐 HoleFloor도 같이 내림
	local hf = c.br:FindFirstChild("HoleFloor")
	local coal = c.br:FindFirstChild("Briquette")
	if hf and coal and c.lift > 0 then
		local bottom = coal.Position.Y - coal.Size.Y / 2
		if hf.Position.Y > bottom + c.lift * 0.5 then
			hf.CFrame = hf.CFrame - Vector3.new(0, c.lift, 0)
		end
	end
end

function StageScene.enter(ws)
	if active or not ws or ws:GetAttribute("HideTable") ~= true then
		return
	end
	local o = ws:GetAttribute("ViewOrigin")
	if typeof(o) ~= "Vector3" then
		return
	end
	local want = ws:GetAttribute("ViewScaleWant")
	local s = (type(want) == "number" and want > 0 and want <= 1) and want or 0.5
	local k = 1 / s
	local st = { models = {}, parts = {}, extras = {}, collide = {} }
	for _, m in ipairs(sceneModels(o)) do
		local pivot, scale = m:GetPivot(), m:GetScale()
		local ok = pcall(function()
			m:ScaleTo(scale * k)
			m:PivotTo(CFrame.new(o + (pivot.Position - o) * k) * pivot.Rotation)
		end)
		if ok then
			table.insert(st.models, { m = m, pivot = pivot, scale = scale })
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") then
					-- 키운 가게가 내 캐릭터를 밀지 않게 (내 화면 물리만)
					st.collide[d] = d.CanCollide
					d.CanCollide = false
					if topOf(d) > o.Y + MARGIN then
						hidePart(st, d)
					end
				end
			end
		end
	end
	-- 출장 수레 (1252 사용자 "출장 나가서 제작할 때 천막에 화면 가려짐"): 수레 나무판 자리도 HideTable이지만 수레는 StoreGrowth 밖
	-- (workspace.Trips.Trip_<내 UserId>.Cart)이라 위에서 안 숨김. 판 윗면보다 솟은 수레 부품(파라솔 천막·기둥 등)을 내 화면에서만 숨김.
	-- 크기는 안 바꿈. 출장지 배경(Place)·손님(Customers)은 그대로 둠. 끝나면 exit가 같이 되돌림
	local trips = workspace:FindFirstChild("Trips")
	local trip = trips and trips:FindFirstChild("Trip_" .. game:GetService("Players").LocalPlayer.UserId)
	local cart = trip and trip:FindFirstChild("Cart")
	if cart then
		for _, d in ipairs(cart:GetDescendants()) do
			if d:IsA("BasePart") and not st.parts[d] and not d:IsDescendantOf(ws) and topOf(d) > o.Y + MARGIN then
				hidePart(st, d)
			end
		end
	end
	pcall(enterCoal, ws, st)
	active = st
end

function StageScene.exit()
	local st = active
	active = nil
	if not st then
		return
	end
	pcall(exitCoal, st)
	for p, rec in pairs(st.parts) do
		if p.Parent then
			p.LocalTransparencyModifier = rec.ltm
			if rec.glass then
				p.Material = Enum.Material.Glass
			end
			p.CanQuery = rec.query
		end
	end
	for c, v in pairs(st.extras) do
		if c.Parent then
			if c:IsA("Decal") then
				c.LocalTransparencyModifier = v
			else
				c.Enabled = v
			end
		end
	end
	for p, v in pairs(st.collide) do
		if p.Parent then
			p.CanCollide = v
		end
	end
	for _, rec in ipairs(st.models) do
		local m = rec.m
		if m.Parent then
			pcall(function()
				m:ScaleTo(rec.scale)
				m:PivotTo(rec.pivot)
			end)
		end
	end
end

-- full = true: 만들기 시작 (원래 크기 도구), false: 끝
function StageScene.set(ws, full)
	if full then
		StageScene.enter(ws)
	else
		StageScene.exit()
	end
end

return StageScene
