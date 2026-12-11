-- 가게 성장 시험(1230) 규칙: 서버 StoreGrowthService·클라이언트 StoreGrowthDecor가 같이 씀
--   팔레트(재질 종류 MatGroup마다 고를 색), 시험 자리에 놓는 가구 목록, 가구 자리 검사·새 건물로 옮겨 넣기.
--   좌표 = 시험 자리(StoreGrowth 폴더 속성 SiteCFrame) 기준 로컬 스터드. 가구 = { id, key, x, z, r(0~3, 90°씩), hx, hz(r=0일 때 반 크기) }
--   건물 안쪽 범위 = 단계 정보 { cx, cz, sx, sz, floor, blocks = { {cx, cz, hx, hz} } } (모델 속성 InteriorSize·InteriorCenter)

local R = {}

R.MAX_STAGE = 5
R.SNAP = 0.5
R.GAP = 0.1 -- 가구끼리 띄우는 틈

-- 재질 종류 (3D 세션 모델 부품 속성 MatGroup). glass·other·black은 칠하지 않음 (glass는 Material=Glass 그대로, black은 1230 3차 사용자가 뺌)
R.GROUPS = {
	{ id = "wood.001", name = "나무" },
	{ id = "color1", name = "색 1" },
	{ id = "color2", name = "색 2" },
	{ id = "color3", name = "색 3" }, -- 1230 2차 사용자: color1~4로 세분화
	{ id = "color4", name = "색 4" },
	{ id = "wall", name = "벽" },
	-- 1260 사용자 "5단계 가게 내벽, 외벽 메테리얼 따로 분리함. 둘 다 꾸미기에서 따로 설정" (3D 세션 약속):
	--   바깥 벽 = MatGroup "wall" + 속성 DecorWall "Outer", 안쪽 벽 = MatGroup "wallInner" + DecorWall "Inner" (5단계 *_Inner).
	--   안쪽 벽을 안 골랐으면 "벽" 색을 따라감 (R.pick). 창에서 안쪽 벽 부품이 있는 건물이면 "벽" 버튼 이름이 "외벽", 옆에 "내벽"
	{ id = "wallInner", name = "내벽", split = "wall" },
	{ id = "light", name = "조명" },
	-- 1277 사용자 "꾸미기에서 파라솔 색상 색상1, 색상2로 교체해서 2단계 가게에서 파라솔 색상 원하는 컬러로": 갓 줄무늬 두 색.
	--   색 1 = 줄무늬 한쪽(+ 기둥), 색 2 = 다른 쪽. 갓에는 줄무늬 마스크 SurfaceAppearance(Assets.Decor1277.ParasolStripe)를 붙여 칠함
	{ id = "parasol", name = "파라솔 1" },
	{ id = "parasol2", name = "파라솔 2" },
	-- 1277 사용자 "유리진열장 테두리에 메탈 속성 색 바꿀 수 있게": 진열장 금속 테두리 (3D 부품 MatGroup "caseMetal", Material Metal 그대로 색만)
	{ id = "caseMetal", name = "진열장" },
}

-- 지금 건물에 그 재질 부품이 있을 때만 꾸미기 창에 버튼을 보임 (한 줄 9칸 넘지 않게). 파라솔 2는 갓(파라솔 1 부품)이 있으면 보임
R.ONLY_IF_PRESENT = { parasol = "parasol", parasol2 = "parasol", caseMetal = "caseMetal" }

local rgb = Color3.fromRGB
-- 색 번호 0 = 원래 모습(모델 텍스처 그대로), 1~ = 아래 색
R.PALETTE = {
	["wood.001"] = { rgb(196, 140, 88), rgb(160, 104, 60), rgb(122, 78, 46), rgb(86, 56, 36), rgb(226, 190, 140), rgb(238, 222, 196), rgb(170, 120, 100), rgb(132, 150, 110), rgb(120, 150, 170) },
	color1 = { rgb(240, 96, 88), rgb(255, 150, 160), rgb(255, 190, 80), rgb(255, 226, 120), rgb(140, 210, 120), rgb(90, 190, 180), rgb(110, 160, 235), rgb(170, 130, 220), rgb(250, 246, 236), rgb(70, 70, 80) },
	color2 = { rgb(240, 96, 88), rgb(255, 150, 160), rgb(255, 190, 80), rgb(255, 226, 120), rgb(140, 210, 120), rgb(90, 190, 180), rgb(110, 160, 235), rgb(170, 130, 220), rgb(250, 246, 236), rgb(70, 70, 80) },
	color3 = { rgb(240, 96, 88), rgb(255, 150, 160), rgb(255, 190, 80), rgb(255, 226, 120), rgb(140, 210, 120), rgb(90, 190, 180), rgb(110, 160, 235), rgb(170, 130, 220), rgb(250, 246, 236), rgb(70, 70, 80) },
	color4 = { rgb(240, 96, 88), rgb(255, 150, 160), rgb(255, 190, 80), rgb(255, 226, 120), rgb(140, 210, 120), rgb(90, 190, 180), rgb(110, 160, 235), rgb(170, 130, 220), rgb(250, 246, 236), rgb(70, 70, 80) },
	wall = { rgb(250, 244, 230), rgb(246, 226, 200), rgb(255, 214, 214), rgb(255, 236, 186), rgb(214, 236, 200), rgb(200, 230, 228), rgb(206, 220, 246), rgb(226, 212, 240), rgb(200, 196, 190), rgb(150, 130, 120) },
	light = { rgb(255, 214, 140), rgb(255, 244, 214), rgb(255, 170, 110), rgb(255, 130, 150), rgb(255, 230, 110), rgb(150, 230, 140), rgb(120, 220, 240), rgb(150, 170, 255), rgb(210, 150, 255) },
	parasol = { rgb(240, 90, 80), rgb(255, 150, 160), rgb(255, 196, 70), rgb(140, 210, 120), rgb(80, 190, 200), rgb(90, 130, 230), rgb(170, 120, 220), rgb(250, 246, 236), rgb(60, 60, 70) },
	-- 1277 진열장 금속 테두리: 은색·어두운 강철·금·로즈골드·구리·검정·흰색·민트·분홍·파랑 (Metal 재질이라 금속 광택은 그대로)
	caseMetal = { rgb(200, 202, 206), rgb(70, 72, 76), rgb(212, 175, 90), rgb(214, 150, 130), rgb(190, 110, 70), rgb(35, 35, 38), rgb(236, 236, 232), rgb(120, 200, 185), rgb(240, 160, 185), rgb(110, 150, 220) },
}
R.PALETTE.parasol2 = R.PALETTE.parasol
-- 1277: 파라솔 두 색 중 하나만 골랐을 때 다른 쪽 색 (크림)
R.PARASOL_DEFAULT = rgb(250, 246, 236)

-- 텍스처(무늬)를 살린 채 색만 바꾸는 재질 (1230 3차 사용자 "나무는 나뭇결 살리고 색만"): SurfaceAppearance.Color로 물들임
R.KEEP_TEXTURE = { ["wood.001"] = true }

R.PALETTE.wallInner = R.PALETTE.wall

-- 나눠진 재질 → 따라갈 재질 (wallInner → wall)
R.SPLIT_OF = {}
for _, g in ipairs(R.GROUPS) do
	if g.split then
		R.SPLIT_OF[g.id] = g.split
	end
end

function R.color(group, idx)
	local list = R.PALETTE[group]
	return list and idx and list[idx]
end

-- 저장된 색 번호(colors = { [MatGroup] = 번호 })에서 그 재질에 쓸 번호. 내벽을 안 골랐으면(nil) 벽 번호를 따름.
-- 0 = 일부러 "기본"(원래 모습)을 고른 것 (벽 색을 따라가지 않음)
function R.pick(colors, group)
	local v = colors and colors[group]
	if v == nil and R.SPLIT_OF[group] then
		v = colors and colors[R.SPLIT_OF[group]]
	end
	return v
end

-- 1293 사용자 "4가지 지붕 스타일 개인 부지 가게에도 적용": 지붕 번호 0 = 기본(단계 모델 원래 지붕), 1~4 = 아래 (무료, 지붕마다 색 하나).
--   3D = ServerStorage.Assets.Roofs1293의 Model "Stage<n>_Roof<k>" (단계 모델과 같은 기준점), 단계 모델의 원래 지붕 부품 = 속성 RoofOrig true.
--   color = 꾸미기 창 카드 그림 색 (3D 모델 지붕 색과 같게)
R.ROOFS = {
	{ name = "슬레이트", color = rgb(189, 182, 168) },
	{ name = "기와", color = rgb(111, 147, 181) },
	{ name = "함석", color = rgb(217, 117, 106) },
	{ name = "초록 옥상", color = rgb(111, 174, 140) },
}

-- 지붕 번호로 맞는 값이면 그 번호(0~4), 아니면 nil
function R.roofId(v)
	if v == 0 or (type(v) == "number" and R.ROOFS[v]) then
		return v
	end
	return nil
end

-- 시험 자리에 놓을 수 있는 가구 (ServerStorage.Assets.Furniture.<asset>, 바닥에 놓는 것만)
R.FURNITURE = {
	{ key = "stool", name = "손님 의자" },
	{ key = "table1", name = "진열 테이블 1" },
	{ key = "table2", name = "진열 테이블 2" },
	{ key = "table3", name = "테이블보 테이블" },
	{ key = "table4", name = "진열 테이블 4" },
	{ key = "miniCounter", name = "미니 카운터" },
	{ key = "counter", name = "카운터" },
	{ key = "dessertBar", name = "디저트 바" },
	{ key = "drawer", name = "장식 서랍장" },
	{ key = "aSign", name = "입간판" },
}
R.MAX_FURNITURE = 24

function R.furnName(key)
	for _, f in ipairs(R.FURNITURE) do
		if f.key == key then
			return f.name
		end
	end
	return key
end

function R.half(f, r)
	r = r or f.r or 0
	if r % 2 == 1 then
		return f.hz, f.hx
	end
	return f.hx, f.hz
end

local function snap(v)
	return math.floor(v / R.SNAP + 0.5) * R.SNAP
end
R.snap = snap

local function hit(ax, az, ahx, ahz, bx, bz, bhx, bhz)
	return math.abs(ax - bx) < ahx + bhx + R.GAP - 1e-4 and math.abs(az - bz) < ahz + bhz + R.GAP - 1e-4
end

-- 자리 검사: ok, 이유
function R.check(info, list, f, x, z, r)
	local hx, hz = R.half(f, r)
	if math.abs(x - info.cx) + hx > info.sx / 2 + 1e-4 or math.abs(z - info.cz) + hz > info.sz / 2 + 1e-4 then
		return false, "가게 안쪽에만 놓을 수 있어요"
	end
	for _, b in ipairs(info.blocks or {}) do
		if hit(x, z, hx, hz, b[1], b[2], b[3], b[4]) then
			return false, "작업대와 겹쳐요"
		end
	end
	for _, o in ipairs(list) do
		if o.id ~= f.id then
			local ohx, ohz = R.half(o)
			if hit(x, z, hx, hz, o.x, o.z, ohx, ohz) then
				return false, "다른 가구와 겹쳐요"
			end
		end
	end
	return true
end

-- 범위 안으로 당기기 (가구가 범위보다 크면 가운데)
local function clampIn(info, f, x, z, r)
	local hx, hz = R.half(f, r)
	local mx, mz = math.max(info.sx / 2 - hx, 0), math.max(info.sz / 2 - hz, 0)
	-- 칸에 맞춘 뒤에도 범위 안 (1230 시험: 가장자리에서 반올림이 범위 밖으로 밀어 서버가 거절했음)
	local function fitIn(v, c, m)
		local lo = math.ceil((c - m) / R.SNAP - 1e-6) * R.SNAP
		local hi = math.floor((c + m) / R.SNAP + 1e-6) * R.SNAP
		if lo > hi then
			return snap(c)
		end
		return math.clamp(snap(v), lo, hi)
	end
	return fitIn(x, info.cx, mx), fitIn(z, info.cz, mz)
end
R.clampIn = clampIn

-- (x, z) 근처 빈자리 찾기: 가까운 칸부터 링으로. 못 찾으면 nil
function R.findSpot(info, list, f, x, z, r)
	local maxRing = math.ceil(math.max(info.sx, info.sz) / R.SNAP)
	for ring = 0, maxRing do
		local best, bestD
		for i = -ring, ring do
			for j = -ring, ring do
				if math.max(math.abs(i), math.abs(j)) == ring then
					local px, pz = clampIn(info, f, x + i * R.SNAP, z + j * R.SNAP, r)
					if R.check(info, list, f, px, pz, r) then
						local d = (px - x) ^ 2 + (pz - z) ^ 2
						if not bestD or d < bestD then
							best, bestD = { px, pz }, d
						end
					end
				end
			end
		end
		if best then
			return best[1], best[2]
		end
	end
	return nil
end

-- 단계가 바뀔 때: 예전 안쪽 가운데 기준 상대 자리를 지키며 새 안쪽에 넣고 안 겹치게. list를 바꿔서 돌려줌
--   못 넣은 가구는 돌려서도 해 보고, 그래도 안 되면 가운데로 당긴 자리(겹칠 수 있음)에 둠
function R.carry(oldInfo, newInfo, list)
	local placed = {}
	-- 안쪽 가운데에 가까운 것부터 (가운데 가구가 자리를 먼저 잡음)
	local order = table.clone(list)
	table.sort(order, function(a, b)
		local da = (a.x - oldInfo.cx) ^ 2 + (a.z - oldInfo.cz) ^ 2
		local db = (b.x - oldInfo.cx) ^ 2 + (b.z - oldInfo.cz) ^ 2
		return da < db
	end)
	for _, f in ipairs(order) do
		local rx, rz = f.x - oldInfo.cx, f.z - oldInfo.cz
		-- 새 범위가 작으면 상대 거리도 줄임 (가게 안 배치 모양을 비율로 유지)
		local kx = math.min(1, newInfo.sx / math.max(oldInfo.sx, 1))
		local kz = math.min(1, newInfo.sz / math.max(oldInfo.sz, 1))
		local tx, tz = newInfo.cx + rx * kx, newInfo.cz + rz * kz
		local done = false
		for _, r in ipairs({ f.r, (f.r + 1) % 4 }) do
			local px, pz = R.findSpot(newInfo, placed, f, tx, tz, r)
			if px then
				f.x, f.z, f.r = px, pz, r
				done = true
				break
			end
		end
		if not done then
			-- 자리가 모자라면: 가구끼리는 겹쳐도 작업대 위만은 피함, 그것도 안 되면 범위 안으로만
			-- (노점 1단계는 작업대 둘레가 3스터드뿐이라 큰 탁자는 안 들어감 → 범위를 넓혀 작업대 바로 옆 바깥에 둠)
			local px, pz = R.findSpot(newInfo, {}, f, tx, tz, f.r)
			if not px then
				local wide = table.clone(newInfo)
				wide.sx, wide.sz = newInfo.sx + 16, newInfo.sz + 16
				px, pz = R.findSpot(wide, placed, f, tx, tz, f.r)
			end
			if px then
				f.x, f.z = px, pz
			else
				f.x, f.z = clampIn(newInfo, f, tx, tz, f.r)
			end
		end
		table.insert(placed, f)
	end
	return list
end

-- 가게 성장 자리 폴더 (1253 마을): 예전 시험 자리 Workspace.StoreGrowth + 마을 부지 자리 Workspace.StoreGrowthSites.StoreGrowth<i>
function R.folders()
	local list = {}
	local f = workspace:FindFirstChild("StoreGrowth")
	if f and f:IsA("Folder") then
		table.insert(list, f)
	end
	local s = workspace:FindFirstChild("StoreGrowthSites")
	if s then
		for _, c in ipairs(s:GetChildren()) do
			if c:IsA("Folder") then
				table.insert(list, c)
			end
		end
	end
	return list
end

-- 그 사람(UserId)의 성장 자리 폴더. 마을 자리 중 주인이 그 사람인 것, 없으면 예전 한 곳(Workspace.StoreGrowth, 누구나), 없으면 nil
function R.folderFor(userId)
	local legacy
	for _, f in ipairs(R.folders()) do
		if f:GetAttribute("OwnerUserId") == userId then
			return f
		end
		if f.Name == "StoreGrowth" and f.Parent == workspace then
			legacy = f
		end
	end
	return legacy
end

-- 성장 자리 폴더가 생기면 부름 (지금 있는 것도). fn(folder)
function R.onFolder(fn)
	for _, f in ipairs(R.folders()) do
		task.spawn(fn, f)
	end
	local function watch(parent)
		parent.ChildAdded:Connect(function(c)
			if c:IsA("Folder") and (c.Name == "StoreGrowth" or parent ~= workspace) then
				fn(c)
			end
		end)
	end
	local s = workspace:FindFirstChild("StoreGrowthSites")
	if s then
		watch(s)
	end
	workspace.ChildAdded:Connect(function(c)
		if c:IsA("Folder") and c.Name == "StoreGrowth" then
			fn(c)
		elseif c:IsA("Folder") and c.Name == "StoreGrowthSites" then
			for _, f in ipairs(c:GetChildren()) do
				if f:IsA("Folder") then
					task.spawn(fn, f)
				end
			end
			watch(c)
		end
	end)
end

return R
