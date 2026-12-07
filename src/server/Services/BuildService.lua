-- 건설(꾸미기) 모드 (D53 안 A, 2026-11-25 확정, GDD 15장, 판매 세션). 수치·물건 목록은 GrowthConfig.Build
-- 가게 안 물건을 2스터드 격자에 옮기고 90°씩 돌림. 손 작업대·공장 공정·문·벽에 붙은 것(걸이판·벽 선반)은 고정.
--   저장: d.layout = { [물건 key] = { x, z, r } } — 부지 기준 로컬 격자 좌표(정수, 1칸 = 2스터드, 물건 가운데) + 회전 0~3.
--         어느 부지를 배정받아도 같은 배치. 없으면 처음 자리(가게 3D 틀 그대로). [처음 배치로] = layout 비우기
--   서버 검사: 놓을 수 있는 범위(G.Build.area) 안, 다른 물건·고정물(작업대·공장 문 앞·벽 걸이판)과 안 겹침,
--             입구 → 진열 가구 옆 → 계산대까지 폭 4스터드 길이 막히지 않음 (2스터드 격자 BFS, 2×2칸 몸)
--   바꾸면: 그 부지 물건(가게 3D 노드)을 옮기고 기계 모습(MachineDisplay.sync)·알바 미니미(다시 세움)·알바 길(HelperPath) 다시.
--           진열 칸은 가구 부품 자리를 그때그때 읽어서(SalesService localBox) 따라감
--   가게를 임대한 뒤(G.shopOpen 또는 rented)에만. 노점 때는 안 됨
--
-- 화면 쪽 약속 (UI 세션 [꾸미기] 화면):
--   Remotes.BuildAction:InvokeServer("get") → { ok, layout, items = { [key] = { name, x, z, r, w, d, default = {x,z,r} } }, area = {x0,x1,z0,z1}, cell = 2 }
--       x, z = 지금 가운데 격자 좌표(부지 로컬 스터드 = 값 × 2), w, d = 차지하는 칸(회전 0일 때 가로·세로 격자 칸 수)
--   ("check", key, x, z, r) → { ok, reason } (초록/빨강 미리 보기, 저장 안 함)
--   ("place", key, x, z, r) → { ok, reason } (저장·적용)
--   ("reset") → { ok } (처음 배치로)
--   부지 모델 속성 LayoutVersion(숫자)이 바뀌면 배치가 바뀐 것

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local G = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GrowthConfig"))

local BuildService = {}

local B = G.Build
local CELL = B.cell
local Data, Economy, Plots
local MachineDisplay, HelperPath

local plotsInfo = {} -- [부지 번호] = { cf, items = { [key] = { nodes = { {inst, rel} }, c0 = Vector3(로컬 가운데), half = Vector3(로컬 반 크기) } } }
local applied = {} -- [player] = 적용한 부지 번호

local function pivotOf(inst)
	if inst:IsA("Model") then
		return inst:GetPivot()
	end
	return inst.CFrame
end

local function setPivot(inst, cf)
	if inst:IsA("Model") then
		inst:PivotTo(cf)
	else
		inst.CFrame = cf
	end
end

-- 부지 모델 안에서 물건 노드 찾기: Role 부품의 부모 노드(가게 3D 노드 Model) 또는 이름으로 찾은 부품
local function findNodes(model, def)
	local out = {}
	for _, role in ipairs(def.roles or {}) do
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") and d:GetAttribute("Role") == role then
				local node = d.Parent
				if node and node:IsA("Model") and node.Name ~= "ShopModel" and node ~= model then
					table.insert(out, node)
				else
					table.insert(out, d)
				end
				break
			end
		end
	end
	for _, name in ipairs(def.names or {}) do
		local p = model:FindFirstChild(name)
		if p then
			table.insert(out, p)
		end
	end
	return out
end

-- 노드들을 부지 축으로 본 상자 (가운데·반 크기)
local function boxOf(cf, nodes)
	local mn, mx = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, n in ipairs(nodes) do
		local parts = n:IsA("BasePart") and { n } or n:GetDescendants()
		for _, p in ipairs(parts) do
			if p:IsA("BasePart") then
				local l = cf:ToObjectSpace(p.CFrame)
				local h = p.Size / 2
				for _, sx in ipairs({ -1, 1 }) do
					for _, sz in ipairs({ -1, 1 }) do
						for _, sy in ipairs({ -1, 1 }) do
							local v = (l * CFrame.new(h.X * sx, h.Y * sy, h.Z * sz)).Position
							mn = Vector3.new(math.min(mn.X, v.X), math.min(mn.Y, v.Y), math.min(mn.Z, v.Z))
							mx = Vector3.new(math.max(mx.X, v.X), math.max(mx.Y, v.Y), math.max(mx.Z, v.Z))
						end
					end
				end
			end
		end
	end
	if mn.X == math.huge then
		return nil
	end
	return (mn + mx) / 2, (mx - mn) / 2
end

local function capture(i)
	if plotsInfo[i] then
		return plotsInfo[i]
	end
	local plot = Plots.plotAt(i)
	if not (plot and plot.model and plot.cframe) then
		return nil
	end
	local info = { cf = plot.cframe, items = {} }
	for _, def in ipairs(B.items) do
		local nodes = findNodes(plot.model, def)
		if #nodes > 0 then
			local c0, half = boxOf(plot.cframe, nodes)
			if c0 then
				local rec = { def = def, nodes = {}, c0 = c0, half = half }
				for _, n in ipairs(nodes) do
					table.insert(rec.nodes, { inst = n, rel = plot.cframe:ToObjectSpace(pivotOf(n)) })
				end
				info.items[def.key] = rec
			end
		end
	end
	plotsInfo[i] = info
	return info
end

-- 물건 하나가 차지하는 부지 로컬 사각형 (x0, x1, z0, z1): 자리 e(격자) 또는 처음 자리
-- 옮긴 자리 가운데 (부지 로컬 스터드)와 회전. 벽에 거는 물건(def.wall)은 벽을 따라 옆으로만: 깊이는 처음 그대로, 회전 없음
-- (2026-11-28: 격자로 반올림한 깊이로 옮기면 포스터가 벽 속 0.2 안으로 들어가 안 보였음)
local function placed(rec, e)
	if rec.def.wall then
		return e.x * CELL, rec.c0.Z, 0
	end
	return e.x * CELL, e.z * CELL, e.r or 0
end

local function rectOf(rec, e)
	local cx, cz, hx, hz = rec.c0.X, rec.c0.Z, rec.half.X, rec.half.Z
	if e then
		local r
		cx, cz, r = placed(rec, e)
		if r % 2 == 1 then
			hx, hz = hz, hx
		end
	end
	-- 아주 얇은 물건(포스터 두께 0)도 반 칸 두께로 (안 그러면 사각형이 비어 아무것과도 안 겹침, 2026-11-28)
	hx, hz = math.max(hx, CELL / 4), math.max(hz, CELL / 4)
	local pad = B.pad
	return { cx - hx + pad, cx + hx - pad, cz - hz + pad, cz + hz - pad }
end

local supportTop -- 아래 (작은 장식 높이)

local function overlap(a, b)
	return a[1] < b[2] and b[1] < a[2] and a[3] < b[4] and b[3] < a[4]
end

-- 고정물 사각형 (부지 로컬): 손 작업대(지금 모델 상자), 공장 문 앞, 벽 걸이판 등 (G.Build.fixedNames)
local function fixedRects(i)
	local plot = Plots.plotAt(i)
	local out = {}
	if not plot then
		return out
	end
	for _, name in ipairs(B.fixedNames) do
		local n = plot.model:FindFirstChild(name)
		-- 손 작업대는 가게 안 자리(AtInside)일 때만. 들어온 직후에는 아직 가게 밖 노점 자리(입구 앞)에 있다가
		-- PlotService가 곧 안으로 옮기는데, 그때 검사하면 "입구가 막혀요"로 저장된 배치가 처음 자리로 돌아갔음
		if n and not (name == "Workstation" and n:GetAttribute("AtInside") ~= true) then
			local c, h = boxOf(plot.cframe, { n })
			if c then
				local extra = B.fixedPad[name] or 0
				h = h * (B.fixedScale[name] or 1) -- 가게 안 손 작업대는 화면에서 1/2 크기 (ViewScale)
				table.insert(out, { c.X - h.X - extra, c.X + h.X + extra, c.Z - h.Z - extra, c.Z + h.Z + extra, name = name })
			end
		end
	end
	for _, def in ipairs(B.fixedRoles) do
		local nodes = findNodes(plot.model, { roles = { def } })
		local c, h = boxOf(plot.cframe, nodes)
		if c then
			table.insert(out, { c.X - h.X, c.X + h.X, c.Z - h.Z, c.Z + h.Z, name = def })
		end
	end
	return out
end

-- 입구에서 진열 가구·계산대 옆까지 폭 4스터드 길이 있나 (2스터드 격자, 몸 = 2×2칸). 반환: ok, 막힌 물건 key
local function pathOk(rects, targets)
	local A = B.walk
	local nx = math.floor((A.x1 - A.x0) / CELL)
	local nz = math.floor((A.z1 - A.z0) / CELL)
	local blocked = {}
	local function cellRect(ix, iz)
		local x0, z0 = A.x0 + ix * CELL, A.z0 + iz * CELL
		return { x0, x0 + CELL, z0, z0 + CELL }
	end
	for ix = 0, nx - 1 do
		blocked[ix] = {}
		for iz = 0, nz - 1 do
			local cr = cellRect(ix, iz)
			local b = false
			for _, r in ipairs(rects) do
				if overlap(cr, r) then
					b = true
					break
				end
			end
			-- 벽: 가게 앞선 안쪽은 건물 벽 안만 걸을 수 있음
			local cx, cz = (cr[1] + cr[2]) / 2, (cr[3] + cr[4]) / 2
			if cz > B.frontZ and math.abs(cx) > B.wallHalf then
				b = true
			end
			blocked[ix][iz] = b
		end
	end
	local function free(ix, iz) -- 몸 2×2칸
		if ix < 0 or iz < 0 or ix + 1 >= nx or iz + 1 >= nz then
			return false
		end
		return not (blocked[ix][iz] or blocked[ix + 1][iz] or blocked[ix][iz + 1] or blocked[ix + 1][iz + 1])
	end
	local sx = math.floor((B.entry.X - A.x0) / CELL)
	local sz = math.floor((B.entry.Z - A.z0) / CELL)
	if not free(sx, sz) then
		return false, "entry"
	end
	local seen = { [sx * 1000 + sz] = true }
	local q = { { sx, sz } }
	local head = 1
	while head <= #q do
		local c = q[head]
		head += 1
		for _, dxz in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
			local x, z = c[1] + dxz[1], c[2] + dxz[2]
			local k = x * 1000 + z
			if not seen[k] and free(x, z) then
				seen[k] = true
				table.insert(q, { x, z })
			end
		end
	end
	-- 물건마다: 그 사각형 옆(1칸 밖) 몸 자리에 닿을 수 있나
	for key, r in pairs(targets) do
		local reach = false
		local grown = { r[1] - CELL * 2.5, r[2] + CELL * 0.5, r[3] - CELL * 2.5, r[4] + CELL * 0.5 }
		for _, c in ipairs(q) do
			local x0, z0 = A.x0 + c[1] * CELL, A.z0 + c[2] * CELL
			local body = { x0, x0 + CELL * 2, z0, z0 + CELL * 2 }
			if overlap(body, grown) then
				reach = true
				break
			end
		end
		if not reach then
			return false, key
		end
	end
	return true
end

local function itemName(key)
	for _, def in ipairs(B.items) do
		if def.key == key then
			return def.name
		end
	end
	return key
end

-- 받침에 맞는 조사 ("와"/"과", "가"/"이"). 끝이 숫자면 읽는 소리로 (1 일, 3 삼 …)
local DIGIT_BATCHIM = { ["0"] = true, ["1"] = true, ["3"] = true, ["6"] = true, ["7"] = true, ["8"] = true }
local function hasBatchim(word)
	local last
	for _, cp in utf8.codes(word) do
		last = cp
	end
	if not last then
		return false
	end
	if last >= 0xAC00 and last <= 0xD7A3 then
		return (last - 0xAC00) % 28 ~= 0
	end
	return DIGIT_BATCHIM[utf8.char(last)] == true
end
local function josa(word, withBatchim, without)
	return word .. (hasBatchim(word) and withBatchim or without)
end

-- 놓을 수 있는 범위 = G.Build.area + 물건들의 처음 자리 (2026-11-28: 새 가게 3D는 앞 방이 더 깊어서 냉장고·벽 선반·메뉴판·포스터의
-- 처음 자리가 area 뒤 끝(z 15) 밖 → 벽을 따라 옮기기만 해도 "가게 밖으로 나가요"였음). 화면(get)도 같은 범위로 빨강/초록
local function areaOf(info)
	local A = { x0 = B.area.x0, x1 = B.area.x1, z0 = B.area.z0, z1 = B.area.z1 }
	for _, rec in pairs(info.items) do
		-- 처음 자리 그대로 + 격자에 맞춘 처음 자리 (격자로 반올림하면 최대 반 칸 밀림)
		local snapped = { x = math.floor(rec.c0.X / CELL + 0.5), z = math.floor(rec.c0.Z / CELL + 0.5), r = 0 }
		for _, d0 in ipairs({ rectOf(rec, nil), rectOf(rec, snapped) }) do
			A.x0, A.x1 = math.min(A.x0, d0[1]), math.max(A.x1, d0[2])
			A.z0, A.z1 = math.min(A.z0, d0[3]), math.max(A.z1, d0[4])
		end
	end
	return A
end

-- 배치 layout이 괜찮나 (부지 i 기준). 반환: ok, 이유
local REQUIRE_PATH = false -- 손님·알바가 지나갈 폭 4 길을 검사할지 (전체, 2026-11-28 사용자: 끔)
-- pathKey = 지금 놓는(사는) 물건 key. 그 물건이 길 검사 가구(G.FurnitureShop pathCheck, D70 테이블보 진열 테이블)면
-- 입구에서 그 가구·계산대 앞까지 폭 4 길이 있어야 함. 들어올 때 저장 배치를 다시 볼 때는 안 봄 (예전 배치가 처음 자리로 돌아가지 않게)
local function validate(i, layout, pathKey)
	local info = capture(i)
	if not info then
		return false, "가게를 찾지 못했어요"
	end
	local rects, targets = {}, {}
	local fixed = fixedRects(i)
	local A = areaOf(info)
	for key, rec in pairs(info.items) do
		local e = layout[key]
		local r = rectOf(rec, e)
		if e then
			if r[1] < A.x0 or r[2] > A.x1 or r[3] < A.z0 or r[4] > A.z1 then
				return false, itemName(key) .. ": 가게 밖으로 나가요"
			end
			for _, f in ipairs((rec.def.wall or rec.def.small) and {} or fixed) do -- 벽에 거는 물건은 바닥 고정물과 높이가 달라 안 겹침 (작은 장식도 안 봄)
				if overlap(r, f) then
					return false, itemName(key) .. ((f.name == "Workstation" or f.name == "WorkbenchDisplay") and ": 손 작업대와 겹쳐요" or f.name == "FactoryDoor" and ": 공장 문 앞을 막아요" or ": 고정된 물건과 겹쳐요")
				end
			end
		end
		for k2, r2 in pairs(rects) do
			local sameLevel = (rec.def.wall == true) == (info.items[k2].def.wall == true) -- 벽 물건끼리·바닥 물건끼리만 겹침 검사
			local small = rec.def.small or info.items[k2].def.small -- 작은 장식(유리병)은 다른 가구 위에 올려 놓음
			if sameLevel and not small and overlap(r, r2) and (e or layout[k2]) then
				return false, string.format("%s %s 겹쳐요", josa(itemName(key), "과", "와"), josa(itemName(k2), "이", "가"))
			end
		end
		rects[key] = r
		if rec.def.needPath then
			targets[key] = r
		end
	end
	local all = {}
	for _, r in pairs(rects) do
		table.insert(all, r)
	end
	for _, f in ipairs(fixed) do
		table.insert(all, f)
	end
	-- 2026-11-28 사용자 "가구끼리 폭 4 거리 둬야 함? 겹치지만 않으면 설치 가능하게": 길 검사는 끔 (REQUIRE_PATH)
	local ok, bad = true, nil
	if REQUIRE_PATH then
		ok, bad = pathOk(all, targets)
	elseif pathKey and info.items[pathKey] and info.items[pathKey].def.pathCheck and rects[pathKey] then
		local t = { [pathKey] = rects[pathKey] }
		if rects.counter then
			t.counter = rects.counter
		end
		ok, bad = pathOk(all, t)
	end
	if not ok then
		return false, bad == "entry" and "입구가 막혀요" or (itemName(bad) .. " 앞으로 가는 길(폭 4)이 막혀요")
	end
	return true
end

-- 작은 장식이 놓일 높이 (부지 로컬 Y): 그 자리 아래에 있는 가장 높은 바닥 가구 윗면, 없으면 바닥
local FLOOR_Y = 0.45
supportTop = function(info, layout, selfKey, px, pz)
	local top = FLOOR_Y
	for k, rec in pairs(info.items) do
		if k ~= selfKey and not rec.def.small and not rec.def.wall and not rec.def.machine then
			local r = rectOf(rec, layout[k])
			if px > r[1] and px < r[2] and pz > r[3] and pz < r[4] then
				top = math.max(top, rec.c0.Y + rec.half.Y)
			end
		end
	end
	return top
end

---------------------------------------------------------------- 가구 상점에서 산 가구 (2026-11-30, G.FurnitureShop)
-- 산 가구 = 부지 모델 안 "Furn_<id>" (ServerStorage.Assets.Furniture.<asset> 복제, 기준점 = 바닥 가운데, 앞 = -Z).
-- 꾸미기 물건 key = "f<id>" 로 info.items에 같이 넣어 옮기기·돌리기·겹침 검사를 그대로 씀. 처음 자리(home)는 부지 가운데 바닥,
-- 벽 물건은 뒷벽(메뉴판·포스터가 붙은 벽) 높이 wallY. 실제 자리는 layout["f<id>"]
local FS = G.FurnitureShop

local function furnAsset(name)
	local a = ServerStorage:FindFirstChild("Assets")
	local f = a and a:FindFirstChild("Furniture")
	return f and f:FindFirstChild(name)
end

-- 유리병 3D(Assets.Furniture.bottle)를 아직 안 가져왔을 때: 유리 원통 + 뚜껑
local function partBottle()
	local m = Instance.new("Model")
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Shape = Enum.PartType.Cylinder
	body.Size = Vector3.new(1.1, 0.9, 0.9)
	body.CFrame = CFrame.new(0, 0.55, 0) * CFrame.Angles(0, 0, math.rad(90))
	body.Material = Enum.Material.Glass
	body.Transparency = 0.35
	body.Color = Color3.fromRGB(150, 200, 170)
	body.Parent = m
	local lid = Instance.new("Part")
	lid.Name = "Lid"
	lid.Shape = Enum.PartType.Cylinder
	lid.Size = Vector3.new(0.25, 0.7, 0.7)
	lid.CFrame = CFrame.new(0, 1.22, 0) * CFrame.Angles(0, 0, math.rad(90))
	lid.Material = Enum.Material.Wood
	lid.Color = Color3.fromRGB(170, 110, 70)
	lid.Parent = m
	m.WorldPivot = CFrame.new() -- 기준점 = 바닥 가운데 (PrimaryPart를 정하면 기준점이 몸통 가운데로 바뀌어 병이 눕고 떴음)
	return m
end

local function backWallZ(info)
	local rec = info.items.menu or info.items.poster or info.items.shelf
	if rec then
		return rec.c0.Z + rec.half.Z
	end
	return B.area.z1 + 2
end

local function bump(i)
	local plot = Plots.plotAt(i)
	if plot and plot.model then
		plot.model:SetAttribute("FurnitureVersion", (plot.model:GetAttribute("FurnitureVersion") or 0) + 1)
	end
end

-- 테이블보 깅엄 색 (2026-12-03, G.ShopCloth.kinds): 가구 안 천 부품(table3_Cloth, 없으면 Cube.075)의 TextureID만 바꿈. 천이 없는 가구는 그냥 넘어감
local function applyCloth(m, kindId)
	local C = G.ShopCloth
	local kind = G.clothKind(kindId or C.defaultKind) or G.clothKind(C.defaultKind)
	if not (m and kind) then
		return false
	end
	local done = false
	for _, name in ipairs(C.clothParts) do
		local p = m:FindFirstChild(name, true)
		if p and p:IsA("MeshPart") then
			done = pcall(function()
				p.TextureID = kind.tex
			end) or done
			break -- 새 천(table3_Cloth)이 있으면 그것만
		end
	end
	return done
end

local function spawnFurn(i, info, f)
	local cat = G.furnitureItem(f.k)
	local plot = Plots.plotAt(i)
	if not (cat and plot) then
		return nil
	end
	if plot.model:GetAttribute("Village") then
		return nil -- 1258 (Q10 꾸미기 하나로): 마을 부지에서는 산 가구가 보관함에 있다가 성장 가게 [꾸미기]로 놓음 (StoreGrowthService)
	end
	local key = "f" .. tostring(f.id)
	if info.items[key] then
		return info.items[key]
	end
	local src = furnAsset(cat.asset) or (cat.fallbackAsset and furnAsset(cat.fallbackAsset)) -- 3D가 아직 없으면 비슷한 모양 (디저트 바 → 카운터)
	local m = src and src:Clone() or (cat.key == "bottle" and partBottle()) or nil
	if not m then
		warn("[Build] 가구 3D가 없어요: Assets.Furniture." .. tostring(cat.asset))
		return nil
	end
	m.Name = "Furn_" .. tostring(f.id)
	m:SetAttribute("FurnitureId", f.id)
	m:SetAttribute("FurnitureKey", f.k)
	if cat.key == "table3" then
		applyCloth(m, f.cloth)
		m:SetAttribute("Cloth", f.cloth or G.ShopCloth.defaultKind)
	end
	local _, size = m:GetBoundingBox()
	local home
	if cat.wall then
		home = CFrame.new(0, cat.wallY or 6, backWallZ(info) - size.Z / 2 - 0.03)
	else
		home = CFrame.new(0, FLOOR_Y, 0)
	end
	m:PivotTo(info.cf * home)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanTouch = false
			d.CanCollide = not cat.small and not cat.wall
		end
	end
	m.Parent = plot.model
	local c0, half = boxOf(info.cf, { m })
	local rec = {
		def = { key = key, name = cat.name, wall = cat.wall, small = cat.small, names = { m.Name }, furn = f.k, display = cat.display, pathCheck = cat.pathCheck },
		nodes = { { inst = m, rel = info.cf:ToObjectSpace(m:GetPivot()) } },
		c0 = c0,
		half = half,
	}
	info.items[key] = rec
	return rec
end

local function despawnFurn(i, info, onlyKey)
	for key, rec in pairs(info.items) do
		if rec.def.furn and (not onlyKey or key == onlyKey) then
			for _, n in ipairs(rec.nodes) do
				if n.inst.Parent then
					n.inst:Destroy()
				end
			end
			info.items[key] = nil
		end
	end
	bump(i)
end

local function spawnOwned(i, d)
	local info = capture(i)
	if not info then
		return
	end
	for _, f in ipairs(d.furniture or {}) do
		spawnFurn(i, info, f)
	end
	bump(i)
end

-- 파라솔·천막 색 (1216): G.FurnitureShop.stallColors 항목 (없거나 모르는 id면 "orig")
local function stallColorDef(id)
	for _, c in ipairs(FS.stallColors or {}) do
		if c.id == id then
			return c
		end
	end
	return { id = "orig", name = "원래 색" }
end
local function stallColorId(d, key)
	local t = d and type(d.stallColor) == "table" and d.stallColor
	return stallColorDef(t and t[key] or "orig").id
end
-- 에셋 안 속성 Tintable = true인 부품만 색을 바꿈 (원래 색은 부품 속성 OrigColor에 두고 "orig"면 되돌림)
local function applyStallColor(m, id)
	local def = stallColorDef(id)
	for _, p in ipairs(m:GetDescendants()) do
		-- 부품 안 SurfaceAppearance "Tint"가 있으면 그 Color에 곱해서 칠함. 다른 SA(예: "FabricShade", AlphaMode Overlay 주름 음영)는
		-- 그대로 두고 부품 Color를 바꿈 (3D 세션 1216: 투명한 곳으로 부품 Color가 보여 주름은 남고 색만 바뀜)
		local sa = p:IsA("BasePart") and p:GetAttribute("Tintable") and p:FindFirstChild("Tint")
		if sa and sa:IsA("SurfaceAppearance") then
			if sa:GetAttribute("OrigColor") == nil then
				local ok, c0 = pcall(function()
					return sa.Color
				end)
				sa:SetAttribute("OrigColor", ok and c0 or Color3.new(1, 1, 1))
			end
			pcall(function()
				sa.Color = def.color or sa:GetAttribute("OrigColor")
			end)
		elseif p:IsA("BasePart") and p:GetAttribute("Tintable") then
			if p:GetAttribute("OrigColor") == nil then
				p:SetAttribute("OrigColor", p.Color)
			end
			p.Color = def.color or p:GetAttribute("OrigColor")
			-- 그림(TextureID)이 색을 덮으면 색이 안 보여서, 색을 고르면 그림을 빼고 원래 색이면 되돌림
			if p:IsA("MeshPart") then
				if p:GetAttribute("OrigTexture") == nil then
					p:SetAttribute("OrigTexture", p.TextureID)
				end
				p.TextureID = def.color and "" or p:GetAttribute("OrigTexture")
			end
		end
	end
	m:SetAttribute("StallColor", def.id)
end

-- 지금 노점 꾸미기(파라솔·천막)의 색 정보 (UI 세션 형식 1216): { kind, current, list = { { id, name, color, price = 0, owned = true } } }, 없으면 nil
local function stallColorInfo(d)
	local stage = tonumber(d and d.stallDecor) or 1
	local kind = nil
	for _, s2 in ipairs(FS.stall) do
		if s2.stage == stage then
			kind = s2.key
		end
	end
	if not kind then
		return nil
	end
	local list = {}
	for _, c in ipairs(FS.stallColors or {}) do
		table.insert(list, { id = c.id, name = c.name, color = c.color, price = 0, owned = true })
	end
	return { kind = kind, current = stallColorId(d, kind), list = list }
end

-- 노점 꾸미기 (파라솔·천막): 노점일 때만, 손 작업대 노점 자리(HandStationSpot) 위
local function syncStall(i, d)
	local plot = Plots.plotAt(i)
	if not (plot and plot.model) then
		return
	end
	local stage = (d and d.shop and d.shop.state == "stall") and (tonumber(d.stallDecor) or 1) or 0
	if plot.model:GetAttribute("StallDecorStage") == stage and (stage < 2 or plot.model:FindFirstChild("StallDecor")) then
		-- 같은 단계면 색만 맞춤 (1216)
		local cur = plot.model:FindFirstChild("StallDecor")
		local key = cur and cur:GetAttribute("StallKey")
		if cur and key and cur:GetAttribute("StallColor") ~= stallColorId(d, key) then
			applyStallColor(cur, stallColorId(d, key))
		end
		return
	end
	local old = plot.model:FindFirstChild("StallDecor")
	if old then
		old:Destroy()
	end
	plot.model:SetAttribute("StallDecorStage", stage)
	local def
	for _, s in ipairs(FS.stall) do
		if s.stage == stage then
			def = s
		end
	end
	local spot = plot.model:FindFirstChild("HandStationSpot")
	local src = def and furnAsset(def.asset)
	if not (src and spot) then
		return
	end
	local m = src:Clone()
	m.Name = "StallDecor"
	local base = CFrame.new(spot.Position - Vector3.new(0, spot.Size.Y / 2, 0)) * plot.cframe.Rotation
	-- 자리 = G.FurnitureShop.stall[].offset (파라솔 기둥은 진열 테이블 뒤 빈 곳, 천막은 작업대 가운데)
	local off = typeof(def.offset) == "Vector3" and def.offset or Vector3.zero
	m:PivotTo(base * CFrame.new(off))
	for _, p in ipairs(m:GetDescendants()) do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanTouch = false
			p.CanCollide = false
			-- 1216: 꾸미기에서 파라솔·천막을 눌러 색을 고름 (BuildClient가 마우스로 찾음) → 누를 수 있게
			p.CanQuery = true
		end
	end
	m:SetAttribute("StallKey", def.key)
	m:SetAttribute("StallDecor", def.key) -- UI 세션이 누른 모델을 알아봄 (1216)
	applyStallColor(m, stallColorId(d, def.key))
	-- 천막·파라솔 아래 영역 (1219, 제작 화면 세션 "천막 안에 들어가면 고정 카메라"): StallDecor 안 부품 "StallZone"
	-- = 지붕·천 아래 서 있을 수 있는 곳 (가로세로·높이 = G.FurnitureShop.stall[].zone, 바닥 = 땅, 가운데 = 꾸미기 피벗),
	-- 방향 = 부지 방향. 투명·안 부딪힘·안 눌림(CanQuery false). 제작 화면 세션은 상자 로컬 좌표로 안에 있는지 판정.
	-- 속성 Kind = "parasol" | "tent", PlotIndex, OwnerUserId (부지 주인). 노점이 아니거나 1단계(없음)면 StallDecor째 없음
	local zsize = typeof(def.zone) == "Vector3" and def.zone or select(2, m:GetBoundingBox())
	local zone = Instance.new("Part")
	zone.Name = "StallZone"
	zone.Size = zsize
	zone.CFrame = m:GetPivot() * CFrame.new(0, zsize.Y / 2, 0)
	zone.Transparency = 1
	zone.Anchored = true
	zone.CanCollide = false
	zone.CanTouch = false
	zone.CanQuery = false
	zone.CastShadow = false
	zone:SetAttribute("Kind", def.key)
	zone:SetAttribute("PlotIndex", i)
	zone:SetAttribute("OwnerUserId", plot.model:GetAttribute("OwnerUserId") or 0)
	zone.Parent = m
	m.Parent = plot.model
end
BuildService.syncStall = syncStall

-- 산 가구를 놓을 빈 자리 찾기 (가운데부터 바깥으로)
local function freeSpot(i, layout, key)
	local info = capture(i)
	local A = B.area
	local rec = info.items[key]
	local cands = {}
	for x = math.floor(A.x0 / CELL), math.ceil(A.x1 / CELL) do
		for z = math.floor(A.z0 / CELL), math.ceil(A.z1 / CELL) do
			table.insert(cands, { x = x, z = z })
		end
	end
	local cz = rec.def.wall and rec.c0.Z / CELL or (A.z0 + A.z1) / 2 / CELL
	table.sort(cands, function(a, b)
		return (a.x ^ 2 + (a.z - cz) ^ 2) < (b.x ^ 2 + (b.z - cz) ^ 2)
	end)
	for _, c in ipairs(cands) do
		local try = table.clone(layout)
		try[key] = { x = c.x, z = c.z, r = 0 }
		if validate(i, try, key) then
			return try
		end
	end
	return nil
end

-- 부지 i에 배치 적용 (layout 없으면 처음 자리)
local function apply(i, layout)
	local info = capture(i)
	local plot = Plots.plotAt(i)
	if not (info and plot) then
		return
	end
	layout = layout or {}
	local movedMachine = false
	for key, rec in pairs(info.items) do
		local e = layout[key]
		local T = CFrame.new()
		if e then
			local px, pz, pr = placed(rec, e)
			local dy = 0
			if rec.def.small then
				dy = supportTop(info, layout, key, px, pz) - (rec.c0.Y - rec.half.Y)
			end
			T = CFrame.new(px, dy, pz) * CFrame.Angles(0, math.rad(90 * pr), 0) * CFrame.new(-rec.c0.X, 0, -rec.c0.Z)
		end
		for _, n in ipairs(rec.nodes) do
			if n.inst.Parent then
				setPivot(n.inst, info.cf * T * n.rel)
			end
		end
		if rec.def.machine then
			movedMachine = true
		end
	end
	if movedMachine then
		MachineDisplay = MachineDisplay or require(script.Parent:WaitForChild("MachineDisplay"))
		pcall(MachineDisplay.sync, plot.model, false)
	end
	-- 알바 미니미는 다시 세움 (GrowthService syncHelpers가 Data.Changed 때 없는 미니미를 새 자리에 만듦), 알바 길도 다시
	for _, c in ipairs(plot.model:GetChildren()) do
		if c:IsA("Model") and c.Name:match("^Helper") then
			c:Destroy()
		end
	end
	HelperPath = HelperPath or require(script.Parent:WaitForChild("HelperPath"))
	HelperPath.clear()
	plot.model:SetAttribute("LayoutVersion", (plot.model:GetAttribute("LayoutVersion") or 0) + 1)
end

local function cleanLayout(raw, d)
	local out = {}
	if type(raw) ~= "table" then
		return out
	end
	local keys = {}
	for _, def in ipairs(B.items) do
		table.insert(keys, def.key)
	end
	for _, f in ipairs(d and d.furniture or {}) do
		table.insert(keys, "f" .. tostring(f.id))
	end
	for _, k in ipairs(keys) do
		local e = raw[k]
		if type(e) == "table" and tonumber(e.x) and tonumber(e.z) then
			out[k] = { x = math.floor(tonumber(e.x)), z = math.floor(tonumber(e.z)), r = math.floor(tonumber(e.r) or 0) % 4 }
		end
	end
	return out
end

-- 화면용 테이블보 색 목록: { { id, name, tex, price, owned } } (1203)
local function clothList(d)
	local out = {}
	local owned = type(d.clothOwned) == "table" and d.clothOwned or {}
	for _, k in ipairs(G.ShopCloth.kinds) do
		table.insert(out, { id = k.id, name = k.name, tex = k.tex, color = k.color, price = k.price, owned = owned[k.id] == true or (k.price or 0) <= 0 })
	end
	return out
end

local function canBuild(d)
	local shop = d.shop or {}
	return shop.state == "rented" or shop.state == "owned"
end

local function action(player, what, key, x, z, r)
	local d = Data.get(player)
	local _, i = Plots.get(player)
	if not (d and i) then
		return { ok = false, reason = "불러오는 중이에요" }
	end
	local layout = cleanLayout(d.layout, d)
	if what == "get" then
		local info = capture(i)
		local items = {}
		for k, rec in pairs(info and info.items or {}) do
			local e = layout[k]
			local def0 = { x = math.floor(rec.c0.X / CELL + 0.5), z = math.floor(rec.c0.Z / CELL + 0.5), r = 0 }
			items[k] = {
				name = rec.def.name,
				x = e and e.x or def0.x,
				z = e and e.z or def0.z,
				r = e and e.r or 0,
				w = math.max(1, math.floor(rec.half.X * 2 / CELL + 0.5)),
				d = math.max(1, math.floor(rec.half.Z * 2 / CELL + 0.5)),
				default = def0,
				names = rec.def.furn and rec.def.names or nil, -- 산 가구: 화면이 부지 안 이 이름으로 찾음
				wall = rec.def.wall or nil,
				furn = rec.def.furn,
				cloth = rec.def.furn == "table3" and (rec.nodes[1] and rec.nodes[1].inst:GetAttribute("Cloth")) or nil, -- 테이블보 색 (1203)
			}
		end
		-- 1222 사용자 사진 10·11 "노점에서 파라솔을 바꾸려고 꾸미기를 누르면 가게 안 가구(작은 탁자 3 등)가 골라짐":
		-- 가게를 빌리기 전(노점)에는 옮길 가구 목록을 비워서 화면(BuildClient itemAt)이 가게 가구를 못 고르게 함 →
		-- 누르면 파라솔·천막(StallDecor)만 골라짐 (색 바꾸기). canBuild = 가구를 옮기고 살 수 있는지
		local cb = canBuild(d)
		if not cb then
			items = {}
		elseif G.displayCompact(d) then
			-- 1222: 새 가게는 붙은 작은 탁자 3개가 숨겨져 있어서 꾸미기에서도 뺌
			for k in pairs(G.CompactHiddenBuild or {}) do
				items[k] = nil
			end
		end
		return { ok = true, layout = layout, items = items, area = info and areaOf(info) or B.area, cell = CELL, cloth = clothList(d), stallColor = stallColorInfo(d), canBuild = cb }
	end
	if what == "shop" then
		local owned = {}
		for _, f in ipairs(d.furniture or {}) do
			owned[f.k] = (owned[f.k] or 0) + 1
		end
		local list = {}
		for _, it in ipairs(FS.items) do
			-- price = 다음에 살 값 (D70 테이블보 진열 테이블은 몇 번째냐에 따라), level = 그 해금 레벨 (1이면 제한 없음), slots = 진열 칸 수
			local price, level = G.furnitureNext(d, it)
			table.insert(list, {
				key = it.key, name = it.name, price = price or it.price, level = level or 1, max = it.max, owned = owned[it.key] or 0,
				wall = it.wall, small = it.small, display = it.display ~= nil, slots = it.display and it.display.cols * it.display.rows or nil,
				locked = level ~= nil and (d.level or 1) < level or nil,
			})
		end
		local stall = {}
		for _, s2 in ipairs(FS.stall) do
			table.insert(stall, { stage = s2.stage, key = s2.key, name = s2.name, price = s2.price })
		end
		return { ok = true, items = list, stall = stall, stallStage = tonumber(d.stallDecor) or 1, stallColor = { parasol = stallColorId(d, "parasol"), tent = stallColorId(d, "tent") }, coins = d.coins, canBuild = canBuild(d), refund = FS.refund, cloth = clothList(d) }
	end
	-- 파라솔·천막 색 (1216, 무료): BuildAction("stallColor", "parasol" | "tent") = 정보 { ok, key, name, colors = { { id, name, color } }, current }
	--                              BuildAction("stallColor", key, 색 id) = 바꾸기 { ok, key, color }. 노점에서 그 꾸미기를 산 뒤에만
	if what == "stallColor" then
		-- UI 세션 형식 (1216): ("stallColor", 색 id) 하나 = 지금 꾸미기(파라솔 또는 천막) 색 바꾸기 → { ok, reason, stallColor = 새 정보 }. 값은 무료라 사기 없음
		if type(key) == "string" and key ~= "parasol" and key ~= "tent" then
			local info = stallColorInfo(d)
			if not info then
				return { ok = false, reason = "파라솔이나 천막을 먼저 사요" }
			end
			local r1 = action(player, "stallColor", info.kind, key)
			if not r1.ok then
				return r1
			end
			return { ok = true, key = info.kind, color = r1.color, stallColor = stallColorInfo(Data.get(player)) }
		end
		local def
		for _, s2 in ipairs(FS.stall) do
			if s2.key == key then
				def = s2
			end
		end
		if not def then
			return { ok = false, reason = "파라솔·천막만 색을 바꿀 수 있어요" }
		end
		if (tonumber(d.stallDecor) or 1) < def.stage then
			return { ok = false, reason = def.name .. "을(를) 먼저 사요" }
		end
		if x == nil then
			local colors = {}
			for _, c in ipairs(FS.stallColors or {}) do
				table.insert(colors, { id = c.id, name = c.name, color = c.color })
			end
			return { ok = true, key = def.key, name = def.name, colors = colors, current = stallColorId(d, def.key) }
		end
		local c = type(x) == "string" and stallColorDef(x)
		if not (c and c.id == x) then
			return { ok = false, reason = "없는 색이에요" }
		end
		Data.update(player, function(dd)
			dd.stallColor = type(dd.stallColor) == "table" and dd.stallColor or {}
			dd.stallColor[def.key] = c.id
		end)
		syncStall(i, Data.get(player))
		return { ok = true, key = def.key, color = c.id }
	end
	if what == "buyStall" then
		if not (d.shop and d.shop.state == "stall") then
			return { ok = false, reason = "노점일 때만 써요" }
		end
		local stage = (tonumber(d.stallDecor) or 1) + 1
		local def
		for _, s2 in ipairs(FS.stall) do
			if s2.stage == stage then
				def = s2
			end
		end
		if not def then
			return { ok = false, reason = "노점 꾸미기를 다 샀어요" }
		end
		if d.coins < def.price then
			return { ok = false, reason = string.format("%s이 필요해요", G.won(def.price)) }
		end
		Data.update(player, function(dd)
			dd.coins -= def.price
			dd.stallDecor = stage
		end)
		syncStall(i, d)
		Economy.push(player)
		return { ok = true, name = def.name }
	end
	if not canBuild(d) then
		return { ok = false, reason = "가게를 임대하면 꾸밀 수 있어요" }
	end
	-- UI 세션 형식 (claude/ui-story-cloth-1203): ("cloth", key) = 정보, ("clothSet", key, 색) = 바꾸기, ("clothBuy", key, 색) = 사고 바로 바꾸기
	if what == "clothSet" then
		what = "cloth"
	elseif what == "clothBuy" then
		local kind = type(x) == "string" and G.clothKind(x)
		local owned = kind and ((kind.price or 0) <= 0 or (type(d.clothOwned) == "table" and d.clothOwned[kind.id] == true))
		if kind and not owned then
			local r1 = action(player, "buyCloth", kind.id)
			if not r1.ok then
				return r1
			end
			d = Data.get(player)
		end
		what = "cloth"
	end
	if what == "cloth" and x == nil and type(key) == "string" then
		local id = tonumber(key:match("^f(%d+)$"))
		local cur = nil
		for _, ff in ipairs(d.furniture or {}) do
			if ff.id == id and ff.k == "table3" then
				cur = ff.cloth or G.ShopCloth.defaultKind
			end
		end
		if not cur then
			return { ok = false, reason = "테이블보 진열 테이블만 바꿀 수 있어요" }
		end
		return { ok = true, colors = clothList(d), current = cur, price = (G.ShopCloth.kinds[2] or {}).price or 5000 }
	end
	-- 테이블보 색 사기 (1203): BuildAction("buyCloth", 색 id). 색마다 한 번
	if what == "buyCloth" then
		local kind = type(key) == "string" and G.clothKind(key)
		if not kind then
			return { ok = false, reason = "없는 색이에요" }
		end
		if (kind.price or 0) <= 0 or (type(d.clothOwned) == "table" and d.clothOwned[kind.id]) then
			return { ok = false, reason = "이미 있는 색이에요" }
		end
		if d.coins < kind.price then
			return { ok = false, reason = string.format("%s이 필요해요", G.won(kind.price)) }
		end
		Data.update(player, function(dd)
			dd.coins -= kind.price
			dd.clothOwned = type(dd.clothOwned) == "table" and dd.clothOwned or {}
			dd.clothOwned[kind.id] = true
		end)
		Economy.push(player)
		return { ok = true, kind = kind.id, name = kind.name, cloth = clothList(Data.get(player)) }
	end
	-- 테이블보 색 바꾸기 (1203): BuildAction("cloth", "f<가구 번호>", 색 id). 산 색(분홍은 기본)만
	if what == "cloth" then
		local id = type(key) == "string" and tonumber(key:match("^f(%d+)$"))
		local kind = type(x) == "string" and G.clothKind(x)
		if not (id and kind) then
			return { ok = false, reason = "잘못된 요청" }
		end
		local f = nil
		for _, ff in ipairs(d.furniture or {}) do
			if ff.id == id then
				f = ff
			end
		end
		if not (f and f.k == "table3") then
			return { ok = false, reason = "테이블보 진열 테이블만 바꿀 수 있어요" }
		end
		local owned = (kind.price or 0) <= 0 or (type(d.clothOwned) == "table" and d.clothOwned[kind.id] == true)
		if not owned then
			return { ok = false, reason = string.format("%s 테이블보를 먼저 사요 (%s)", kind.name, G.won(kind.price)) }
		end
		Data.update(player, function(dd)
			for _, ff in ipairs(dd.furniture or {}) do
				if ff.id == id then
					ff.cloth = kind.id
				end
			end
		end)
		local plot = Plots.plotAt(i)
		local m = plot and plot.model:FindFirstChild("Furn_" .. id)
		if m then
			applyCloth(m, kind.id)
			m:SetAttribute("Cloth", kind.id)
		end
		return { ok = true, key = key, kind = kind.id }
	end
	if what == "buy" then
		local cat = type(key) == "string" and G.furnitureItem(key)
		if not cat then
			return { ok = false, reason = "없는 가구예요" }
		end
		local n = 0
		for _, f in ipairs(d.furniture or {}) do
			if f.k == cat.key then
				n += 1
			end
		end
		local price, needLv = G.furnitureNext(d, cat)
		if n >= (cat.max or 99) or not price then
			return { ok = false, reason = string.format("%s: %d개까지 살 수 있어요", cat.name, cat.max) }
		end
		if (d.level or 1) < (needLv or 1) then
			return { ok = false, reason = string.format("%s %d번째는 Lv%d부터 살 수 있어요", cat.name, n + 1, needLv) }
		end
		if d.coins < price then
			return { ok = false, reason = string.format("%s이 필요해요", G.won(price)) }
		end
		local info = capture(i)
		local f = { id = d.nextFurnId or 1, k = cat.key }
		local rec = spawnFurn(i, info, f)
		if not rec then
			return { ok = false, reason = "가구 3D를 아직 못 불러왔어요" }
		end
		local try = freeSpot(i, layout, rec.def.key)
		if not try then
			despawnFurn(i, info, rec.def.key)
			return { ok = false, reason = cat.pathCheck and "손님 길을 막지 않고 놓을 빈자리가 없어요" or "가게에 놓을 빈자리가 없어요" }
		end
		Data.update(player, function(dd)
			dd.coins -= price
			dd.furniture = dd.furniture or {}
			table.insert(dd.furniture, f)
			dd.nextFurnId = f.id + 1
			dd.layout = try
		end)
		apply(i, try)
		Economy.push(player)
		return { ok = true, key = rec.def.key, name = cat.name }
	end
	if what == "sell" then
		local info = capture(i)
		local rec = type(key) == "string" and info and info.items[key]
		if not (rec and rec.def.furn) then
			return { ok = false, reason = "산 가구만 팔 수 있어요" }
		end
		local cat = G.furnitureItem(rec.def.furn)
		local back = cat and G.furnitureRefund(d, cat) or 0
		local id = tonumber(key:sub(2))
		local try = table.clone(layout)
		try[key] = nil
		local first, last = G.furnSlotRange(id)
		Data.update(player, function(dd)
			for j = #(dd.furniture or {}), 1, -1 do
				if dd.furniture[j].id == id then
					table.remove(dd.furniture, j)
				end
			end
			for _, it in ipairs(dd.stock or {}) do -- 판 진열 가구(미니 카운터·테이블보 진열 테이블)에 진열된 달고나는 보관함으로
				if it.sl and it.sl >= first and it.sl <= last then
					it.sl = nil
				end
			end
			dd.coins += back
			dd.layout = try
		end)
		despawnFurn(i, info, key)
		apply(i, try)
		Economy.push(player)
		return { ok = true, coins = back }
	end
	if what == "reset" then
		-- 원래 가구는 처음 자리로, 산 가구는 빈자리를 다시 찾아 줌
		local fresh = {}
		local info = capture(i)
		for k, rec in pairs(info and info.items or {}) do
			if rec.def.furn then
				fresh = freeSpot(i, fresh, k) or fresh
			end
		end
		Data.update(player, function(dd)
			dd.layout = fresh
		end)
		apply(i, fresh)
		Economy.push(player)
		return { ok = true }
	end
	if what ~= "check" and what ~= "place" then
		return { ok = false, reason = "잘못된 요청" }
	end
	local info = capture(i)
	if type(key) ~= "string" or not (info and info.items[key]) then
		return { ok = false, reason = "옮길 수 없는 물건이에요" }
	end
	x, z, r = tonumber(x), tonumber(z), tonumber(r)
	if not (x and z) then
		return { ok = false, reason = "잘못된 자리" }
	end
	local try = table.clone(layout)
	try[key] = { x = math.floor(x), z = math.floor(z), r = math.floor(r or 0) % 4 }
	local ok, why = validate(i, try, key)
	if not ok or what == "check" then
		return { ok = ok, reason = why }
	end
	apply(i, try)
	Data.update(player, function(dd)
		dd.layout = try
	end)
	Economy.push(player)
	return { ok = true }
end

function BuildService.init(dataService, economyService, plotService)
	Data, Economy, Plots = dataService, economyService, plotService
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local fn = remotes:FindFirstChild("BuildAction")
	if not fn then
		fn = Instance.new("RemoteFunction")
		fn.Name = "BuildAction"
		fn.Parent = remotes
	end
	local last = {}
	fn.OnServerInvoke = function(player, what, key, x, z, r)
		if what ~= "check" and what ~= "shop" and last[player] and os.clock() - last[player] < 0.25 then
			return { ok = false, reason = "천천히!" }
		end
		last[player] = os.clock()
		local ok, res = pcall(action, player, what, key, x, z, r)
		if not ok then
			warn("[Build]", res)
			return { ok = false, reason = "오류가 났어요" }
		end
		return res
	end
	-- 처음 자리는 서버 시작 때 (주인이 오기 전, 틀 그대로) 잼
	task.defer(function()
		for i = 1, G.Plots.count do
			pcall(capture, i)
		end
	end)
	-- 들어오면 저장된 배치를 그 부지에, 나가면 처음 자리로
	Data.Changed:Connect(function(player)
		local d = Data.get(player)
		local _, i = Plots.get(player)
		if d and i then
			pcall(syncStall, i, d) -- 노점 꾸미기는 데이터가 바뀔 때마다 (가게를 임대하면 치움)
		end
		if applied[player] then
			return
		end
		if d and i then
			applied[player] = i
			pcall(spawnOwned, i, d)
			local layout = cleanLayout(d.layout, d)
			if next(layout) then
				-- 저장 뒤 틀이 바뀌었을 수 있어서 다시 검사, 안 맞으면 처음 자리
				if not validate(i, layout) then
					layout = {}
				end
				apply(i, layout)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		local i = applied[p]
		applied[p] = nil
		last[p] = nil
		if i then
			local info = plotsInfo[i]
			if info then
				pcall(despawnFurn, i, info)
			end
			pcall(apply, i, {})
			local plot = Plots.plotAt(i)
			local sd = plot and plot.model and plot.model:FindFirstChild("StallDecor")
			if sd then
				sd:Destroy()
			end
			if plot and plot.model then
				plot.model:SetAttribute("StallDecorStage", nil)
			end
		end
	end)
end

return BuildService
