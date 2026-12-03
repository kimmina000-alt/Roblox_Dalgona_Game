-- 가게 성장 단계 나무판 위에서 만들 때의 배경 (묶음 1236, 사용자 "3단계 만들기 화면 수정. 손제작대 테이블 지우고 3단계 3d 에셋에
-- 있는 테이블 부분이 배경이 되도록. 만들기 화면에서 전구 안 보이게 숨기기. … 만들기 화면에서 만들기 도구 가리는 것 없는지 확인 후 수정").
--   나무판 자리(서버 PlotService: 작업대 속성 HideTable, ViewOrigin = 판 윗면 가운데, ViewScaleWant = 내 화면 비율)에서는
--   평소 도구가 판 크기에 맞춰 줄어 보임(ViewScale). 만드는 동안은 도구가 원래 크기라, 내 화면에서만 그 단계 가게(Workspace.StoreGrowth의
--   Stage<n>·놓은 가구)를 같은 비율로 키움(기준 = 판 윗면 가운데) → 판 윗면 높이가 그대로이고 도구가 판 위에 놓인 모습 그대로 커짐.
--   판 윗면보다 위로 솟은 부품(전구·기둥·벽·지붕·차양·간판·판 위 소품)은 도구를 가리므로 내 화면에서 숨김(빛·글씨·효과도 끔).
--   만들기가 끝나면 모두 되돌림. 손 작업대 테이블은 ViewScale이 계속 숨김.
--   일반 가게 부지(HideTable 없음)에서는 아무것도 안 함.

local StageScene = {}

local MARGIN = 0.12 -- 판 윗면보다 이만큼 넘게 솟은 부품을 숨김 (키운 뒤 높이)
local NEAR = 150 -- 작업대 기준점이 성장 자리에서 이보다 멀면 (다른 곳) 안 함

local active = nil -- { models = { {m, pivot, scale} }, parts = { [part] = rec }, extras = { [inst] = rec } }

local function sceneModels(origin)
	local f = workspace:FindFirstChild("StoreGrowth")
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
	active = st
end

function StageScene.exit()
	local st = active
	active = nil
	if not st then
		return
	end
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
