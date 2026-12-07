-- 완성된 달고나 겉모습 (2026-11-21 사용자: "진열대에 내가 만든 완성품 모양으로 진열", "손님은 그 완성품 들고 먹으면서 감")
-- 보관함 아이템(stock item) 하나로 작은 달고나 모델을 만든다. 서버·클라이언트 둘 다 씀 (Part만, 메시·EditableMesh 없음)
--   item.s = 도안 id, item.g = 등급, item.pk = 포장, item.plain = 민짜(모양 안 찍음), item.br = 쪼개짐(지금은 안 팔림),
--   item.bread = 달고나빵 (봉긋한 반죽 + 설탕 가루, 2026-11-27)
--   1257 등급 표시 (사용자 "등급 표시 방식"): g = "Perfect"면 반짝임, item.ck = 금 간 자리 각도 목록(도, 1~2개)이면 가장자리에서 들어오는 금 선.
--   정보 없는 옛 재고는 그대로(기본 모습). 세기는 DalgonaLook.FxLevel ("weak" / "mid" / "strong"), opts.fxLevel로 한 번만 바꿀 수도 있음
-- DalgonaLook.build(item, opts 또는 지름) → Model (PrimaryPart = "Disc", 피벗 = 원판 가운데)
--   opts.diameter (기본 1.0), opts.upright = true면 세워서(원판 면이 +Z, 막대는 아래), 아니면 눕혀서(면이 위 +Y, 막대는 +Z)
--   opts.stick (기본 true) 막대, opts.anchored (기본 true)
-- 모양 선은 CutterShapes 바깥선 + 안쪽 구멍 + 장식선을 꼭짓점 살려 간추린 짧은 선분으로 (2026-12-07, 합계 SEG_BUDGET개 이하)

local CutterShapes = require(script.Parent:WaitForChild("CutterShapes"))

local DalgonaLook = {}

local GOLD = Color3.fromRGB(214, 150, 74)
local GRADE_COLOR = {
	Perfect = Color3.fromRGB(226, 166, 84),
	Excellent = Color3.fromRGB(218, 154, 76),
	Good = GOLD,
	Normal = Color3.fromRGB(200, 136, 62),
	Poor = Color3.fromRGB(176, 112, 50),
	Burnt = Color3.fromRGB(64, 42, 30),
	Fail = Color3.fromRGB(190, 128, 60),
}
local GROOVE = Color3.fromRGB(110, 62, 26)
local STICK = Color3.fromRGB(232, 212, 172)
local BAG = Color3.fromRGB(245, 250, 255)
local TIE = Color3.fromRGB(226, 176, 52)
local CRACK = Color3.fromRGB(72, 40, 18)
local GLINT = Color3.fromRGB(255, 246, 214)
-- 1257 등급 표시 세기 (사용자 사진 확인 전까지 중간). glints = 반짝 별 개수, glintLen·glintW = 별 크기·굵기(지름 비율), twinkle = 반짝 알갱이 초당 개수,
-- shine = Perfect 원판 반사, crackLen = 금 길이(반지름 비율), crackW = 금 굵기(지름 비율), branch = 가지 금
local FX = {
	weak = { glints = 2, glintLen = 0.16, glintW = 0.018, twinkle = 0, shine = 0.03, crackLen = 0.38, crackW = 0.02, branch = false },
	mid = { glints = 3, glintLen = 0.24, glintW = 0.026, twinkle = 2, shine = 0.06, crackLen = 0.55, crackW = 0.028, branch = true },
	strong = { glints = 4, glintLen = 0.34, glintW = 0.034, twinkle = 5, shine = 0.1, crackLen = 0.72, crackW = 0.036, branch = true },
}
DalgonaLook.FxLevel = "mid"
local OUT_MAX = 60 -- 바깥선 선분 최대
local SEG_BUDGET = 80 -- 바깥선 + 안쪽 구멍 + 장식선 선분 합계 최대 (진열대 10칸 × 여러 가게라 부품 수를 아낌, 보통 도안은 10~40개)

-- 꼭짓점을 살리는 간추리기 (Douglas-Peucker). 열린 선 pts[1..n]에서 남길 점 목록
local function simplifyOpen(pts, eps)
	local n = #pts
	if n <= 2 then
		return { table.unpack(pts) }
	end
	local keep = { [1] = true, [n] = true }
	local stack = { { 1, n } }
	while #stack > 0 do
		local seg = table.remove(stack)
		local i0, i1 = seg[1], seg[2]
		local a, b = pts[i0], pts[i1]
		local dx, dy = b[1] - a[1], b[2] - a[2]
		local L = math.sqrt(dx * dx + dy * dy)
		local best, bi = -1, nil
		for i = i0 + 1, i1 - 1 do
			local p = pts[i]
			local d
			if L < 1e-9 then
				d = math.sqrt((p[1] - a[1]) ^ 2 + (p[2] - a[2]) ^ 2)
			else
				d = math.abs(dx * (a[2] - p[2]) - dy * (a[1] - p[1])) / L
			end
			if d > best then
				best, bi = d, i
			end
		end
		if bi and best > eps then
			keep[bi] = true
			table.insert(stack, { i0, bi })
			table.insert(stack, { bi, i1 })
		end
	end
	local out = {}
	for i = 1, n do
		if keep[i] then
			table.insert(out, pts[i])
		end
	end
	return out
end

-- 닫힌 선: 서로 가장 먼 두 점에서 나눠 두 열린 선으로 간추림 (꼭짓점이 시작점이라 빠지는 일 없음)
local function simplifyClosed(pts, eps)
	local n = #pts
	if n <= 4 then
		return { table.unpack(pts) }
	end
	local i0, far = 1, -1
	for i = 1, n do -- 중심에서 가장 먼 점 (보통 꼭짓점)
		local d = pts[i][1] ^ 2 + pts[i][2] ^ 2
		if d > far then
			far, i0 = d, i
		end
	end
	local i1, far2 = i0, -1
	for i = 1, n do
		local d = (pts[i][1] - pts[i0][1]) ^ 2 + (pts[i][2] - pts[i0][2]) ^ 2
		if d > far2 then
			far2, i1 = d, i
		end
	end
	local function run(from, to) -- from → to 순서 (감아 돎)
		local r = {}
		local i = from
		while true do
			table.insert(r, pts[i])
			if i == to then
				break
			end
			i = i % n + 1
		end
		return r
	end
	local a = simplifyOpen(run(i0, i1), eps)
	local b = simplifyOpen(run(i1, i0), eps)
	local out = {}
	for i = 1, #a do
		table.insert(out, a[i])
	end
	for i = 2, #b - 1 do
		table.insert(out, b[i])
	end
	return out
end

-- 도안 → 선 목록 { { pts, closed, inner } }, r = 바깥선 최대 거리 (원판 반지름 비율 맞춤용)
local outlineCache = {}
local function outlineFor(id)
	if outlineCache[id] ~= nil then
		return outlineCache[id] or nil
	end
	local shape = nil
	for _, s in ipairs(CutterShapes) do
		if s.id == id then
			shape = s
			break
		end
	end
	if not shape or not shape.outline or #shape.outline < 3 then
		outlineCache[id] = false
		return nil
	end
	local r = 0
	for _, p in ipairs(shape.outline) do
		r = math.max(r, math.sqrt(p[1] * p[1] + p[2] * p[2]))
	end
	local function segCount(pts, closed)
		return closed and #pts or (#pts - 1)
	end
	-- 바깥선: 오차를 키워 가며 OUT_MAX개 안으로 (별·하트 같은 작은 도안은 원래 점 그대로)
	local eps = r * 0.015
	local outer
	for _ = 1, 30 do
		outer = simplifyClosed(shape.outline, eps)
		if #outer <= OUT_MAX then
			break
		end
		eps *= 1.2
	end
	local lines = { { pts = outer, closed = true, inner = false } }
	local total = #outer
	-- 안쪽 구멍(닫힘) + 장식선(closed 표시). 너무 작은 조각은 뺌
	local pieces = {}
	local function addPiece(pts, closed)
		if #pts < 2 then
			return
		end
		local x0, x1, y0, y1 = math.huge, -math.huge, math.huge, -math.huge
		for _, p in ipairs(pts) do
			x0, x1 = math.min(x0, p[1]), math.max(x1, p[1])
			y0, y1 = math.min(y0, p[2]), math.max(y1, p[2])
		end
		local size = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
		if size >= r * 0.05 then
			table.insert(pieces, { pts = pts, closed = closed, size = size })
		end
	end
	for _, h in ipairs(shape.holes or {}) do
		addPiece(h, true)
	end
	for _, l in ipairs(shape.lines or {}) do
		local pts = {}
		for _, p in ipairs(l) do
			table.insert(pts, p)
		end
		addPiece(pts, l.closed == true)
	end
	table.sort(pieces, function(x, y)
		return x.size > y.size
	end)
	-- 모든 조각을 같은 비율로 간추려 예산 안에 넣음 (양쪽 눈처럼 짝이 한쪽만 빠지지 않게). 그래도 넘치면 가장 작은 조각부터 뺌
	while #pieces > 0 do
		local fits, got = false, nil
		local f = 0.05
		for _ = 1, 8 do
			got = {}
			local n = 0
			for _, pc in ipairs(pieces) do
				local e = math.max(r * 0.012, pc.size * f)
				local q = pc.closed and simplifyClosed(pc.pts, e) or simplifyOpen(pc.pts, e)
				if not (pc.closed and #q < 3) then
					table.insert(got, { pts = q, closed = pc.closed, inner = true })
					n += segCount(q, pc.closed)
				end
			end
			if total + n <= SEG_BUDGET then
				fits = true
				break
			end
			f *= 1.4
		end
		if fits then
			for _, g in ipairs(got) do
				table.insert(lines, g)
			end
			break
		end
		table.remove(pieces)
	end
	outlineCache[id] = { lines = lines, r = r }
	return outlineCache[id]
end

local function part(parent, name, size, cf, color, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

function DalgonaLook.build(item, opts)
	if type(opts) == "number" then
		opts = { diameter = opts } -- build(item, 지름) 으로도 부름 (진열대 칸 약 1.2, 손님 손 약 1.0)
	end
	opts = opts or {}
	local D = opts.diameter or 1.0
	local R = D / 2
	local T = math.max(0.05, D * 0.08) -- 두께
	local anchored = opts.anchored ~= false
	local m = Instance.new("Model")
	m.Name = "DalgonaLook"
	local color = GRADE_COLOR[item and item.g or ""] or GOLD
	-- 눕힌 기준(면이 +Y)으로 만들고, 세우려면 마지막에 통째로 돌림
	local base = CFrame.new()
	local disc = part(m, "Disc", Vector3.new(T, D, D), base * CFrame.Angles(0, 0, math.rad(90)), color, { Shape = Enum.PartType.Cylinder, Anchored = anchored })
	-- 가장자리 살짝 진한 띠 (구운 테두리)
	part(m, "Rim", Vector3.new(T * 0.9, D * 1.02, D * 1.02), base * CFrame.new(0, -T * 0.08, 0) * CFrame.Angles(0, 0, math.rad(90)), color:Lerp(Color3.new(0.3, 0.17, 0.08), 0.25), { Shape = Enum.PartType.Cylinder, Anchored = anchored })
	-- 달고나빵 (2026-11-27): 누르지 않은 봉긋한 반죽 + 위에 하얀 설탕 가루, 막대·모양 없음
	if item and item.bread then
		local dome = part(m, "BreadDome", Vector3.new(D * 0.92, T * 5, D * 0.92), base * CFrame.new(0, T / 2, 0), color:Lerp(Color3.fromRGB(196, 120, 52), 0.35), { Anchored = anchored })
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = dome
		local rng = Random.new(#tostring(item.id or "") + 7)
		for i = 1, 22 do
			local a = rng:NextNumber(0, 2 * math.pi)
			local r = math.sqrt(rng:NextNumber()) * R * 0.72
			local k = 1 - (r / (R * 0.92)) ^ 2
			local y = T / 2 + T * 2.5 * math.sqrt(math.max(k, 0)) + 0.004
			local sz = math.max(0.015, D * 0.03)
			part(m, "BreadSugar", Vector3.new(sz, sz * 0.6, sz), base * CFrame.new(math.cos(a) * r, y, math.sin(a) * r) * CFrame.Angles(0, a, 0), Color3.fromRGB(252, 252, 250), { Anchored = anchored })
		end
	end
	-- 찍힌 모양 홈 (민짜·탄 것·달고나빵은 없음)
	if item and not item.plain and not item.bread and item.g ~= "Burnt" then
		local o = outlineFor(item.s or "")
		if o and o.r > 0 then
			local k = R * 0.72 / o.r
			local w = math.max(0.02, D * 0.035)
			local y = T / 2 + 0.004
			for _, l in ipairs(o.lines) do
				local lw = l.inner and w * 0.8 or w
				local n = #l.pts
				for i = 1, (l.closed and n or n - 1) do
					local a, b = l.pts[i], l.pts[i % n + 1]
					-- 모양 좌표: x 오른쪽, y 위쪽(눕힌 원판에서는 -Z)
					local pa = Vector3.new(a[1] * k, y, -a[2] * k)
					local pb = Vector3.new(b[1] * k, y, -b[2] * k)
					local len = (pb - pa).Magnitude
					if len > 1e-3 then
						-- 양 끝을 선 굵기만큼 늘려 꺾인 꼭짓점이 비지 않게
						part(m, "Groove", Vector3.new(lw, 0.01, len + lw), base * CFrame.lookAt((pa + pb) / 2, pb), GROOVE, { Anchored = anchored })
					end
				end
			end
		end
	end
	-- 1257 등급 표시: Perfect 반짝임, 금 간 자리 (탄 것·달고나빵은 없음)
	if item and not item.bread and item.g ~= "Burnt" then
		local fx = FX[opts.fxLevel or DalgonaLook.FxLevel] or FX.mid
		local seed = 0
		for c in tostring(item.id or item.s or ""):gmatch(".") do
			seed = (seed * 31 + string.byte(c)) % 1000003
		end
		local rng = Random.new(seed + 1257)
		local y = T / 2 + 0.006
		if item.g == "Perfect" then
			disc.Reflectance = fx.shine
			-- 반짝 별 (빛줄기 두 개를 엇갈려): 원판 가장자리 쪽에 고르게
			local a0 = rng:NextNumber(0, 2 * math.pi)
			local gw = math.max(0.012, D * fx.glintW)
			for i = 1, fx.glints do
				local a = a0 + (i - 1) * 2 * math.pi / fx.glints + rng:NextNumber(-0.4, 0.4)
				local rr = R * rng:NextNumber(0.45, 0.78)
				local L = D * fx.glintLen * (i == 1 and 1 or rng:NextNumber(0.6, 0.85))
				local at = CFrame.new(math.cos(a) * rr, y, math.sin(a) * rr)
				part(m, "Glint", Vector3.new(gw, 0.008, L), base * at, GLINT, { Anchored = anchored, Material = Enum.Material.Neon })
				part(m, "Glint", Vector3.new(gw, 0.008, L * 0.7), base * at * CFrame.Angles(0, math.rad(90), 0), GLINT, { Anchored = anchored, Material = Enum.Material.Neon })
			end
			if fx.twinkle > 0 then
				local pe = Instance.new("ParticleEmitter")
				pe.Name = "Twinkle"
				pe.Color = ColorSequence.new(GLINT)
				pe.LightEmission = 1
				pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, D * 0.09), NumberSequenceKeypoint.new(1, 0) })
				pe.Lifetime = NumberRange.new(0.5, 0.8)
				pe.Rate = fx.twinkle
				pe.Speed = NumberRange.new(0)
				pe.Rotation = NumberRange.new(0, 360)
				pe.Shape = Enum.ParticleEmitterShape.Box
				pe.LockedToPart = true
				pe.Parent = disc
			end
		end
		if type(item.ck) == "table" then
			local cw = math.max(0.014, D * fx.crackW)
			local function seg(p0, p1, w)
				local len = (p1 - p0).Magnitude
				if len > 1e-3 then
					part(m, "Crack", Vector3.new(w, 0.01, len + w), base * CFrame.lookAt((p0 + p1) / 2, p1), CRACK, { Anchored = anchored })
				end
			end
			for n, deg in ipairs(item.ck) do
				if n > 2 or type(deg) ~= "number" then
					break
				end
				-- 모양 좌표와 같게: 각도 0 = 오른쪽, 90 = 위 (눕힌 원판 -Z)
				local a = math.rad(deg)
				local dir = Vector3.new(math.cos(a), 0, -math.sin(a))
				local side = Vector3.new(-dir.Z, 0, dir.X)
				local up = Vector3.new(0, y, 0)
				local steps = 4
				local prev = dir * R * 0.99 + up
				local mid
				for k = 1, steps do
					local depth = R * (0.99 - fx.crackLen * k / steps)
					local jit = rng:NextNumber(-1, 1) * R * (k < steps and 0.07 or 0.03)
					local nxt = dir * depth + side * jit + up
					seg(prev, nxt, cw * (1 - 0.15 * k))
					if k == 2 then
						mid = nxt
					end
					prev = nxt
				end
				if fx.branch and mid then
					local s2 = rng:NextNumber() < 0.5 and 1 or -1
					local bdir = (dir * -0.8 + side * s2 * 0.6).Unit
					seg(mid, mid + bdir * R * fx.crackLen * 0.4, cw * 0.6)
				end
			end
		end
	end
	-- 막대 (원판 아래쪽 = 눕힌 기준 +Z 쪽으로 나옴)
	if opts.stick ~= false and not (item and item.bread) then
		local L = D * 0.9
		part(m, "Stick", Vector3.new(D * 0.1, T * 0.5, L), base * CFrame.new(0, 0, R * 0.45 + L / 2), STICK, { Anchored = anchored, Material = Enum.Material.Wood })
	end
	-- 포장: 투명 비닐 + 금색 빵끈 (막대 쪽 목에서 묶음)
	if item and item.pk then
		part(m, "Bag", Vector3.new(D * 1.18, T * 2.4, D * 1.3), base * CFrame.new(0, 0, D * 0.05), BAG, { Anchored = anchored, Transparency = 0.62, Reflectance = 0.15 })
		part(m, "Tie", Vector3.new(D * 0.28, T * 2.8, D * 0.06), base * CFrame.new(0, 0, R + D * 0.12), TIE, { Anchored = anchored, Material = Enum.Material.Metal })
	end
	-- 피벗 = 원판 가운데·눕힌 기준 방향 (원판 부품은 원기둥이라 돌려 놓았으므로 PivotOffset으로 되돌림)
	disc.PivotOffset = disc.CFrame:Inverse() * base
	m.PrimaryPart = disc
	if opts.upright then
		-- 세움: 원판 면이 +Z를 보고 막대는 아래로
		m:PivotTo(CFrame.Angles(math.rad(90), 0, 0))
		disc.PivotOffset = disc.CFrame:Inverse() -- 세운 자세를 새 기준(피벗 = 회전 없음)으로
	end
	if not anchored then
		-- 같이 움직이게 원판에 붙임 (손에 들 때)
		for _, p in ipairs(m:GetChildren()) do
			if p:IsA("BasePart") and p ~= disc then
				local wc = Instance.new("WeldConstraint")
				wc.Part0 = disc
				wc.Part1 = p
				wc.Parent = p
			end
		end
	end
	return m
end

return DalgonaLook
