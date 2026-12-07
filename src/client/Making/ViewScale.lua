-- 가게 안 손 작업대를 내 화면에서만 작게 보이기 (2026-11-22 사용자: "가게 안에 있는 손 제작대 테이블 크기 전체적으로 1/2,
-- 달고나 만들 때 테이블 크기나 화면은 수정하지 말고"). 판매 세션이 만듦, 제작 세션 MakingClient·HelperLadles가 씀.
--  - 서버 작업대(크기·위치·속성 GrillTopY·Center 등)는 그대로. 내 화면에서만 부품 CFrame·Size를 바닥 가운데 기준으로 줄임
--  - 가게 안(AtInside)·노점(가게 밖) 모두 줄임 (2026-11-30 묶음 1212 사용자 새 계정 시험: 노점 작업대가 원래 크기라 "개크고",
--    편집 화면 틀·노점 진열 테이블 자리도 1/2 크기 기준). 예전엔 AtInside일 때만 줄였음
--  - 기준점 = 서버 속성 ViewOrigin (Vector3, 작업대 바닥 가운데, PlotService.placeWorkstation이 넣음)
--  - 줄인 동안 작업대에 내 화면 속성 ViewScale(숫자, 줄였으면 SCALE, 아니면 1)을 넣음 → HelperLadles가 Center를
--    ViewOrigin + (Center - ViewOrigin) * ViewScale 로 줄여 씀
--  - ViewScale.setFull(ws, true): 원래 크기로 (제작 시작: MakingClient가 setUnturned(true) 바로 앞에서 부름)
--    ViewScale.setFull(ws, false): 다시 줄임 (제작 끝: setUnturned(false) 바로 뒤)
--  - 서버가 줄인 동안 값을 바꾸면(연탄 setCoal, 새 부품, 작업대 옮김) 그 값을 원래 크기 값으로 기억하고 다시 줄임.
--    신호가 늦게 오므로(Deferred) 내가 넣은 값과 같으면 넘어감 (두 자리를 오가는 반복 방지)
--  - 알바생 국자(HelperLadle*)는 HelperLadles가 매 프레임 놓으므로 건드리지 않음

local SCALE = 0.5
-- 서버 PlotService.TABLE_PARTS와 같은 이름 (작업대 바로 아래 부품)
local TABLE_PARTS = { TableTop = true, TableTopLeft = true, TableTopRight = true, TableTopMid = true, TableLeg = true, HandTable = true, HandTableB = true }

local ViewScale = {}
ViewScale.SCALE = SCALE

-- 작업대마다 비율: 서버 속성 ViewScaleWant(가게 성장 나무판 폭에 맞춰 0.5보다 조금 작게, 1235)가 있으면 그것
local function scaleOf(ws)
	local w = ws:GetAttribute("ViewScaleWant")
	return (type(w) == "number" and w > 0 and w <= 1) and w or SCALE
end

local states = {} -- [ws] = { full, base = {[part] = {cf, size, att = {[att] = pos}, mesh = {[mesh] = {scale, offset}}}}, mine = {[part] = {cf, size}}, conns }

local function skip(ws, d)
	local a = d
	while a and a ~= ws do
		if a.Name:sub(1, 11) == "HelperLadle" then
			return true
		end
		a = a.Parent
	end
	return false
end

local function shouldScale(ws, st)
	return not st.full and typeof(ws:GetAttribute("ViewOrigin")) == "Vector3"
end

local function same(p, rec)
	return rec and (p.Position - rec.cf.Position).Magnitude < 1e-3 and p.CFrame.LookVector:Dot(rec.cf.LookVector) > 0.9999 and p.CFrame.UpVector:Dot(rec.cf.UpVector) > 0.9999 and (p.Size - rec.size).Magnitude < 1e-3
end

-- 지금 값(원래 크기라고 보고)을 기억. 값마다 따로 봄: 서버는 바뀐 값만 보내므로(예: 작업대를 옮기면 CFrame만),
-- 지금 값이 내가 넣은 값과 같으면 그 값은 서버가 안 바꾼 것 → 전에 기억한 원래 값을 그대로 씀 (2026-11-22 노점 전환 때 크기가 또 줄던 문제)
local function cfSame(a, b)
	return (a.Position - b.Position).Magnitude < 1e-3 and a.LookVector:Dot(b.LookVector) > 0.9999 and a.UpVector:Dot(b.UpVector) > 0.9999
end
local function remember(st, p)
	local old, m = st.base[p], st.mine[p]
	local keepCf = old and m and cfSame(p.CFrame, m.cf)
	local keepSize = old and m and (p.Size - m.size).Magnitude < 1e-3
	local b = { cf = keepCf and old.cf or p.CFrame, size = keepSize and old.size or p.Size, att = {}, mesh = {} }
	for _, c in ipairs(p:GetChildren()) do
		if c:IsA("Attachment") then
			b.att[c] = (old and m and old.att[c]) or c.Position
		elseif c:IsA("SpecialMesh") or c:IsA("BlockMesh") or c:IsA("CylinderMesh") then
			b.mesh[c] = (old and m and old.mesh[c]) or { scale = c.Scale, offset = c.Offset }
		end
	end
	st.base[p] = b
end

local function put(st, p, cf, size)
	st.mine[p] = { cf = cf, size = size }
	p.Size = size
	p.CFrame = cf
end

local function scalePart(ws, st, p)
	local b = st.base[p]
	if not b then
		return
	end
	local o = ws:GetAttribute("ViewOrigin")
	local S = scaleOf(ws)
	local pos = o + (b.cf.Position - o) * S
	put(st, p, CFrame.new(pos) * b.cf.Rotation, b.size * S)
	for a, v in pairs(b.att) do
		if a.Parent == p then
			a.Position = v * S
		end
	end
	for m, v in pairs(b.mesh) do
		if m.Parent == p then
			if m:IsA("SpecialMesh") and m.MeshType == Enum.MeshType.FileMesh then
				m.Scale = v.scale * S
			end
			m.Offset = v.offset * S
		end
	end
end

local function restorePart(st, p)
	local b = st.base[p]
	if not b then
		return
	end
	put(st, p, b.cf, b.size)
	for a, v in pairs(b.att) do
		if a.Parent == p then
			a.Position = v
		end
	end
	for m, v in pairs(b.mesh) do
		if m.Parent == p then
			m.Scale = v.scale
			m.Offset = v.offset
		end
	end
end

local hideWorkbenchDisplay -- 아래에서 정의

-- 내 화면에서만 숨기기. Glass 재질은 LocalTransparencyModifier를 무시해서(1235 3차 시험: 유리 받침 Acrylic8x가 계속 보임)
-- 숨기는 동안만 내 화면에서 SmoothPlastic으로 바꾸고 (속성 GlassWas) 보일 때 되돌림
local function localHide(d, hide)
	d.LocalTransparencyModifier = hide and 1 or 0
	if hide then
		if d.Material == Enum.Material.Glass then
			d:SetAttribute("GlassWas", true)
			d.Material = Enum.Material.SmoothPlastic
		end
	elseif d:GetAttribute("GlassWas") then
		d:SetAttribute("GlassWas", nil)
		d.Material = Enum.Material.Glass
	end
end

local function applyAll(ws, st)
	local on = shouldScale(ws, st)
	-- 내가 넣은 값이 아닌 부품 = 서버가 새로 보낸 원래 크기 값 (작업대를 옮기면 속성과 위치가 같이 옴, 순서는 모름)
	for p in pairs(st.base) do
		if p.Parent and not same(p, st.mine[p]) then
			remember(st, p)
		end
	end
	for p in pairs(st.base) do
		if p.Parent then
			if on then
				scalePart(ws, st, p)
			else
				restorePart(st, p)
			end
		else
			st.base[p] = nil
			st.mine[p] = nil
		end
	end
	st.scaled = on
	ws:SetAttribute("ViewScale", on and scaleOf(ws) or 1) -- 내 화면에서만 (HelperLadles가 씀)
	-- 가게 성장 시험 나무판 위 (1235, 서버 PlotService 속성 HideTable): 줄인 동안만 작업대 테이블을 안 보이게 → 도구만 판 위에.
	-- 제작 중(원래 크기)에는 테이블이 보여서 제작 화면은 예전과 같음
	-- 1236: 만드는 동안(full)도 숨김 — 배경은 키운 그 단계 가게의 판 (Making/StageScene)
	local hideTable = (on or st.full) and ws:GetAttribute("HideTable") == true
	for _, c in ipairs(ws:GetChildren()) do
		if c:IsA("BasePart") and TABLE_PARTS[c.Name] then
			localHide(c, hideTable)
		end
	end
	-- 작업대 앞 진열 벤치도 나무판 위에서는 숨김 (1235 시험: 작업대를 따라와 떠 있었음). 제작 중(full)에는 예전처럼 숨김
	pcall(hideWorkbenchDisplay, ws, st.full or hideTable)
end

-- 부품 하나 지켜보기: 내가 넣은 값이 아니면 서버(또는 다른 스크립트)가 바꾼 원래 크기 값
local function watch(ws, st, p)
	if st.base[p] or skip(ws, p) then
		return
	end
	remember(st, p)
	local function changed()
		if st.full or not st.scaled then
			return
		end
		if same(p, st.mine[p]) then
			return
		end
		remember(st, p)
		scalePart(ws, st, p)
	end
	table.insert(st.conns, p:GetPropertyChangedSignal("CFrame"):Connect(changed))
	table.insert(st.conns, p:GetPropertyChangedSignal("Size"):Connect(changed))
	if st.scaled then
		scalePart(ws, st, p)
	end
end

function ViewScale.track(ws)
	if states[ws] then
		return states[ws]
	end
	local st = { full = false, scaled = false, base = setmetatable({}, { __mode = "k" }), mine = setmetatable({}, { __mode = "k" }), conns = {} }
	states[ws] = st
	for _, d in ipairs(ws:GetDescendants()) do
		if d:IsA("BasePart") then
			watch(ws, st, d)
		end
	end
	table.insert(st.conns, ws.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") then
			watch(ws, st, d)
		end
	end))
	-- 가게 안·밖이 바뀌거나 기준점이 바뀌면(작업대를 옮김) 다시
	local function re()
		if st.full then
			return
		end
		applyAll(ws, st)
	end
	table.insert(st.conns, ws:GetAttributeChangedSignal("AtInside"):Connect(re))
	table.insert(st.conns, ws:GetAttributeChangedSignal("ViewOrigin"):Connect(re))
	table.insert(st.conns, ws:GetAttributeChangedSignal("HideTable"):Connect(re))
	table.insert(st.conns, ws:GetAttributeChangedSignal("ViewScaleWant"):Connect(re))
	table.insert(st.conns, ws.AncestryChanged:Connect(function(_, parent)
		if not parent then
			for _, c in ipairs(st.conns) do
				c:Disconnect()
			end
			states[ws] = nil
		end
	end))
	applyAll(ws, st)
	return st
end

-- true = 원래 크기 (제작 중), false = 다시 줄임
-- 작업대 앞 고정 진열 (D70, 부지 안 WorkbenchDisplay + 그 위 달고나 DisplayShelf.Look81~86)은 1/2 크기 작업대 앞에 놓여서,
-- 원래 크기로 만드는 동안에는 작업대와 겹침 → 내 화면에서만 숨김 (가게 안 자리일 때만)
local wbHidden = setmetatable({}, { __mode = "k" }) -- [plot] = 지금 숨김 여부
local wbWatch = setmetatable({}, { __mode = "k" }) -- [DisplayShelf] = ChildAdded 연결
local function hideWbItem(root, hide)
	if root:IsA("BasePart") then -- Rim8x·Slot8x는 부품 하나
		localHide(root, hide)
	end
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") then
			localHide(d, hide)
		end
	end
end
local function isWbItem(c)
	local i = tonumber(c.Name:match("^%a+(%d+)$"))
	return i and i >= 81 and i <= 86
end
function hideWorkbenchDisplay(ws, hide)
	local plot = ws.Parent
	if not plot then
		return
	end
	wbHidden[plot] = hide and true or nil
	-- 1248 시험: 진열하면 SalesService가 새 Look8x를 만듦 → 숨긴 뒤에 생긴 달고나가 나무판 뒤 공중에 떠 보였음. 새로 생기는 것도 같은 상태로
	local sh = plot:FindFirstChild("DisplayShelf")
	if sh and not wbWatch[sh] then
		wbWatch[sh] = sh.ChildAdded:Connect(function(c)
			if isWbItem(c) and wbHidden[plot] then
				task.defer(function()
					if c.Parent and wbHidden[plot] then
						hideWbItem(c, true)
					end
				end)
			end
		end)
	end
	local list = {}
	local wm = plot:FindFirstChild("WorkbenchDisplay")
	if wm then
		table.insert(list, wm)
	end
	local shelf = plot:FindFirstChild("DisplayShelf")
	if shelf then
		for _, c in ipairs(shelf:GetChildren()) do
			-- 진열 81~86: 달고나 Look8x, 유리 받침 Acrylic8x·Rim8x·자리 Slot8x (1235 2차 시험: Acrylic이 판 옆에 떠 보였음)
			if isWbItem(c) then
				table.insert(list, c)
			end
		end
	end
	for _, root in ipairs(list) do
		hideWbItem(root, hide)
	end
end

function ViewScale.setFull(ws, on)
	if not ws then
		return
	end
	local st = states[ws] or ViewScale.track(ws)
	pcall(hideWorkbenchDisplay, ws, on)
	if on then
		st.full = true
		applyAll(ws, st) -- 기억한 원래 크기 값으로 (줄이지 않음)
	else
		st.full = false
		-- 제작 중에 서버·제작 화면이 바꾼 값까지 지금 값이 원래 크기 값
		for p in pairs(st.base) do
			if p.Parent then
				remember(st, p)
			end
		end
		applyAll(ws, st)
	end
end

-- 모든 가게 작업대를 지켜봄 (WorkstationScale.client.lua가 한 번 부름)
function ViewScale.start()
	local function hookPlot(plot)
		local function try(c)
			if c.Name == "Workstation" and c:IsA("Model") then
				task.defer(ViewScale.track, c)
			end
		end
		for _, c in ipairs(plot:GetChildren()) do
			try(c)
		end
		plot.ChildAdded:Connect(try)
	end
	task.spawn(function()
		local plots = workspace:WaitForChild("ShopPlots")
		for _, p in ipairs(plots:GetChildren()) do
			hookPlot(p)
		end
		plots.ChildAdded:Connect(hookPlot)
	end)
end

return ViewScale
