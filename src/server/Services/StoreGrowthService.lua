-- 가게 성장 시험 (2026-12-02 묶음 1229 → 1230 5단계, 사용자 결정)
--   단독 시험용: 돈·레벨 조건 없음, 저장 안 함, 경제·가게 부지 6칸과 연결 안 함. 자리는 한 곳.
--   단계 (성장 버튼으로 차례로, ServerStorage.Assets.Store1230_Stage<n>, 기준점 = 바닥 가운데, 앞 = -Z, 속성 FootSize):
--     1 손 작업대(모양만)  2 작업대 + 파라솔  3 작은 나무 노점  4 중간 가게  5 큰 가게
--     1·2단계는 3D 세션 Store1230_Stage1·2 (작업대 복제 + 파라솔). 없으면 작업대 틀(Assets.WorkstationTemplate / Workspace.WorkstationLayout) 겉모습 복제 +
--     Assets.Store1230_ParasolTable의 파라솔(MatGroup=parasol 기둥 + 갓 Cone)로 여기서 만듦.
--   자리: Workspace.StoreGrowthSite(부품이나 모델) 바닥 가운데 (부품 방향 그대로, 문 = -Z), 없으면 (260, 0, -60).
--   Workspace.StoreGrowth 폴더: 지금 단계 모델 하나 + Furniture(놓은 가구) + 앞에 [성장]·[꾸미기] 버튼.
--   성장: 지금 모델에 속성 Leaving → 클라이언트가 가라앉힘, 새 모델은 속성 GrowAt과 함께 → StoreGrowthFx 연출·망치 소리.
--   꾸미기 (클라 StoreGrowthDecor, Remotes.StoreGrowthAction):
--     색: MatGroup마다 팔레트(shared/StoreGrowthRules) 번호. 단계가 바뀌어도 그대로 칠함. light는 그 색으로 빛남(Light 색도).
--         칠할 때 텍스처(TextureID)는 빼고 색만, 0번 = 원래 모습. Material(유리 Glass 등)은 건드리지 않음.
--     가구: Assets.Furniture.<key>를 건물 안쪽(모델 속성 InteriorSize·InteriorCenter)에 놓고 옮김. 커지면 상대 자리를 지키며 새 안쪽에 넣음.
--   간판: 부품 속성 SignBoard=true에 "<표시 이름>의 가게" (성장 버튼을 누른 사람).
--   손 작업대 (1235): 주인(성장을 누른 사람, 없으면 먼저 들어온 사람)의 진짜 손 작업대를 이 자리로 옮김 (PlotService.setGrowthPlace).
--     1단계 = 자리 바닥 가운데에 작업대째(내 화면 1/2, 모양만인 Stage1 모델은 숨김), 2~5단계 = 모델 속성 ToolBoard(기준점에서 나무판
--     윗면 가운데 CFrame, 3D 세션)에 도구만 (테이블은 숨김). 2단계 주황 파라솔 탁자, 3단계 노점 앞판, 4단계 유리장 옆 앞판, 5단계 창 앞판.
--   시험: Play 중 서버에서 workspace.StoreGrowth:SetAttribute("SetStage", 3) 하면 그 단계로 놓음.
--   1253 마을: Workspace.DalgonaVillage.Sites.Site1~6이 있으면 자리 6곳 (폴더 Workspace.StoreGrowthSites.StoreGrowth<i>, 주인 = 가게 부지 i번 주인).
--     그때 시험 명령은 workspace.StoreGrowthSites.StoreGrowth1:SetAttribute("SetStage", 3). 클라이언트는 StoreGrowthRules.folderFor(UserId)로 내 자리를 찾음.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local R = require(Shared:WaitForChild("StoreGrowthRules"))
local UI = require(Shared:WaitForChild("UiStyle"))
local PlotService = require(script.Parent:WaitForChild("PlotService"))
local G = require(Shared:WaitForChild("GrowthConfig"))

local StoreGrowth = {}
-- 1258 정식화 (사용자 Q3-A): 마을 자리(부지 i)면 주인 저장 storeStage·storeDecor를 불러와 놓고, 바뀔 때마다 저장.
-- 성장 조건 = G.StoreGrowth.stages[n] (레벨·돈). 예전 한 곳(Workspace.StoreGrowth)은 그대로 시험용(조건·저장 없음)
local Data, Economy

local DEFAULT_SITE = CFrame.new(260, 0, -60)
local LEAVE_TIME = 0.7 -- 예전 단계가 가라앉는 시간 (클라 연출과 맞춤)
local NEW_DELAY = 0.45 -- 예전 단계가 가라앉기 시작하고 새 단계를 놓기까지
local GROW_TIME = 2.6 -- 새 단계 연출 동안 버튼 잠금
local MAX_STAGE = R.MAX_STAGE

local function siteCFrame()
	local m = workspace:FindFirstChild("StoreGrowthSite")
	if m and m:IsA("BasePart") then
		local cf = m.CFrame
		return cf - cf.UpVector * (m.Size.Y / 2)
	elseif m and m:IsA("Model") then
		local cf, size = m:GetBoundingBox()
		return cf - Vector3.new(0, size.Y / 2, 0)
	end
	return DEFAULT_SITE
end

---------------------------------------------------------------- 1·2단계 임시 모델
local function stripGame(root)
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("LuaSourceContainer") or d:IsA("ProximityPrompt") or d:IsA("ClickDetector") or d:IsA("Sound") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	for k in pairs(root:GetAttributes()) do
		root:SetAttribute(k, nil)
	end
end

-- 바닥 가운데 기준점 + FootSize 넣기 (방향은 그대로)
local function setBase(m)
	local cf, size = m:GetBoundingBox()
	m.WorldPivot = cf - cf.UpVector * (size.Y / 2)
	m:SetAttribute("FootSize", size)
end

local function workstationLook()
	local assets = ServerStorage:FindFirstChild("Assets")
	local src = assets and assets:FindFirstChild("WorkstationTemplate") or workspace:FindFirstChild("WorkstationLayout")
	if not src then
		return nil
	end
	local m = Instance.new("Model")
	for _, c in ipairs(src:GetChildren()) do
		if c:IsA("BasePart") or c:IsA("Model") or c:IsA("Folder") then
			c:Clone().Parent = m
		end
	end
	stripGame(m)
	-- 작업대 방향: 틀 기준점 방향 그대로 (앞 = -Z)
	local pv = src:IsA("Model") and src:GetPivot() or CFrame.new()
	local cf, size = m:GetBoundingBox()
	m.WorldPivot = CFrame.new(cf.X, cf.Y - size.Y / 2, cf.Z) * pv.Rotation
	m:PivotTo(CFrame.new())
	setBase(m)
	m:PivotTo(CFrame.new())
	return m
end

local function fallbackStage(n, assets)
	local ws = workstationLook()
	if not ws then
		return nil
	end
	ws.Name = "Store1230_Stage" .. n
	if n == 2 then
		local pt = assets:FindFirstChild("Store1230_Parasol") or assets:FindFirstChild("Store1230_ParasolTable") -- 1230 2차: 파라솔 세트 이름이 Store1230_Parasol로 바뀜
		if pt then
			local foot = ws:GetAttribute("FootSize")
			local pole
			local picked = {}
			for _, d in ipairs(pt:GetDescendants()) do
				if d:IsA("BasePart") and (d:GetAttribute("MatGroup") == "parasol" or d.Name:match("^Cone")) then
					table.insert(picked, d)
					if d:GetAttribute("MatGroup") == "parasol" then
						pole = d
					end
				end
			end
			-- 기둥을 작업대 오른쪽 옆에 세움 (갓은 같은 만큼 옮겨서 작업대 위를 덮음)
			local base = pt:GetPivot()
			local poleRel = pole and base:PointToObjectSpace(pole.Position) or Vector3.zero
			local shift = CFrame.new(foot.X / 2 + 1.2 - poleRel.X, 0, -poleRel.Z) * base:Inverse()
			for _, p in ipairs(picked) do
				local c = p:Clone()
				c:ClearAllChildren()
				for _, ch in ipairs(p:GetChildren()) do
					if ch:IsA("SurfaceAppearance") or ch:IsA("Light") then
						ch:Clone().Parent = c
					end
				end
				c.CFrame = shift * p.CFrame
				c.Anchored = true
				c:SetAttribute("MatGroup", "parasol")
				c.Parent = ws
			end
		end
		-- 기준점은 작업대 가운데 그대로 (파라솔이 옆에 붙어도 작업대가 자리 가운데), 크기만 다시
		local _, size = ws:GetBoundingBox()
		ws:SetAttribute("FootSize", size)
	end
	return ws
end

---------------------------------------------------------------- 단계 정보 (가구 안쪽 범위)
local WALL = 1.5 -- 안쪽 범위가 없는 건물(3단계~): FootSize에서 벽 두께만큼 뺌

local function stageInfo(m, site, n)
	-- 3D 세션 속성: 3~5단계 InteriorSize·InteriorCenter, 1~5단계 InnerSize·InnerOffset (같은 뜻: 안쪽 크기 · 기준점에서 안쪽 가운데)
	local inSize = m:GetAttribute("InteriorSize") or m:GetAttribute("InnerSize")
	local inC = m:GetAttribute("InteriorCenter") or m:GetAttribute("InnerOffset")
	local info
	if typeof(inSize) == "Vector3" and typeof(inC) == "Vector3" then
		info = { cx = inC.X, cz = inC.Z, sx = inSize.X, sz = inSize.Z, floor = inC.Y - inSize.Y / 2, blocks = {} }
		if n <= 2 then
			-- 노점: 범위에 작업대 자리도 들어 있어서 작업대(파라솔 말고) 상자는 막음
			local mn, mx
			local pv = m:GetPivot()
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") and d:GetAttribute("MatGroup") ~= "parasol" and d.Transparency < 1 then
					-- 돌아간 부품도 정확한 상자로 (1230 시험: 반지름으로 잡으면 너무 커서 작업대 둘레 3칸에 가구가 안 들어갔음)
					local cf = pv:ToObjectSpace(d.CFrame)
					local h = d.Size / 2
					local ex = math.abs(cf.RightVector.X) * h.X + math.abs(cf.UpVector.X) * h.Y + math.abs(cf.LookVector.X) * h.Z
					local ez = math.abs(cf.RightVector.Z) * h.X + math.abs(cf.UpVector.Z) * h.Y + math.abs(cf.LookVector.Z) * h.Z
					local lo, hi = Vector3.new(cf.X - ex, 0, cf.Z - ez), Vector3.new(cf.X + ex, 0, cf.Z + ez)
					mn = mn and mn:Min(lo) or lo
					mx = mx and mx:Max(hi) or hi
				end
			end
			if mn then
				local c, hs = (mn + mx) / 2, (mx - mn) / 2
				table.insert(info.blocks, { c.X, c.Z, hs.X, hs.Z })
			end
		end
	elseif n >= 3 then
		local cf, size = m:GetBoundingBox()
		local rel = m:GetPivot():PointToObjectSpace(cf.Position)
		local foot = m:GetAttribute("FootSize") or size
		info = { cx = rel.X, cz = rel.Z, sx = math.max(foot.X - WALL * 2, 2), sz = math.max(foot.Z - WALL * 2, 2), floor = 0, blocks = {} }
	else
		-- 노점(1·2단계): 작업대 둘레 바깥 마당, 작업대 자리는 막음
		local cf, size = m:GetBoundingBox()
		local rel = m:GetPivot():PointToObjectSpace(cf.Position)
		info = {
			cx = rel.X,
			cz = rel.Z,
			sx = size.X + 18,
			sz = size.Z + 18,
			floor = 0,
			blocks = { { rel.X, rel.Z, size.X / 2, size.Z / 2 } },
		}
	end
	-- 바닥 높이: 안쪽 가운데에서 아래로 쏴서 건물 바닥 윗면 (2스터드 넘게 높으면 카운터 등이라 무시)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { m }
	local from = site * Vector3.new(info.cx, info.floor + 2.5, info.cz)
	local res = workspace:Raycast(from, -site.UpVector * 4, rp)
	if res then
		local y = site:PointToObjectSpace(res.Position).Y
		if y > info.floor - 0.5 and y < info.floor + 2 then
			info.floor = y
		end
	end
	return info
end

---------------------------------------------------------------- 색·간판
local warnedSA = false

-- 1277 파라솔 두 색: 갓(MatGroup parasol인 Cone… 메시)에 줄무늬 마스크 SurfaceAppearance(AlphaMode Overlay)를 붙임.
--   마스크 흰 조각 = SurfaceAppearance.Color(색 1), 투명 조각 = 부품 Color(색 2). 둘 다 안 골랐으면 떼고 원래 모습.
--   마스크 = ServerStorage.Assets.Decor1277.ParasolStripe (3D 세션이 넣음, 2단계 갓 UV 기준 8조각 번갈아, 레퍼런스/tex_1277)
local warnedStripe = false
local function isCanopy(d)
	return d:IsA("MeshPart") and (d:GetAttribute("ParasolCanopy") == true or d.Name:match("^Cone") ~= nil)
end
local function paintCanopy(d, colors)
	local c1 = R.color("parasol", R.pick(colors, "parasol"))
	local c2 = R.color("parasol2", R.pick(colors, "parasol2"))
	local sa = d:FindFirstChild("ParasolStripe")
	if not (c1 or c2) then
		if sa then
			sa:Destroy()
		end
		d.Color = d:GetAttribute("OrigColor")
		d.TextureID = d:GetAttribute("OrigTex") or d.TextureID
		return
	end
	if not sa then
		local assets = ServerStorage:FindFirstChild("Assets")
		local holder = assets and assets:FindFirstChild("Decor1277")
		local tpl = holder and holder:FindFirstChild("ParasolStripe")
		if tpl then
			sa = tpl:Clone()
			sa.Name = "ParasolStripe"
			sa.Parent = d
		elseif not warnedStripe then
			warnedStripe = true
			warn("[StoreGrowth] Assets.Decor1277.ParasolStripe 없음 → 파라솔 갓은 색 1 한 색으로")
		end
	end
	if sa then
		pcall(function()
			sa.Color = c1 or R.PARASOL_DEFAULT
		end)
		d.Color = c2 or R.PARASOL_DEFAULT
	else
		d.Color = c1 or c2
		d.TextureID = ""
	end
end

local function paint(m, colors)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			local g = d:GetAttribute("MatGroup")
			local c = g and R.color(g, R.pick(colors, g)) -- 1260: 내벽(wallInner)은 안 골랐으면 벽 색
			if g and R.PALETTE[g] then
				if d:GetAttribute("OrigColor") == nil then
					d:SetAttribute("OrigColor", d.Color)
					if d:IsA("MeshPart") then
						d:SetAttribute("OrigTex", d.TextureID)
					end
				end
				if g == "parasol" and isCanopy(d) then
					paintCanopy(d, colors)
				elseif R.KEEP_TEXTURE[g] then
					-- 나뭇결 살리고 색만 (1230 3차): SurfaceAppearance.Color로 물들임. 3D 세션이 넣은 SurfaceAppearance가 있으면 그걸,
					-- 없으면 TextureID로 하나 만들어 봄 (ColorMap을 코드로 못 넣으면 텍스처 그대로 두고 칠하지 않음)
					local sa = d:FindFirstChildOfClass("SurfaceAppearance")
					if not sa and d:IsA("MeshPart") and d.TextureID ~= "" and c then
						local okMake = pcall(function()
							local n = Instance.new("SurfaceAppearance")
							n.Name = "TintSA"
							n.ColorMap = d.TextureID
							n.Parent = d
							sa = n
						end)
						if not okMake and not warnedSA then
							warnedSA = true
							warn("[StoreGrowth] SurfaceAppearance를 코드로 만들 수 없음 → 나무는 텍스처 그대로 (3D 세션이 넣어 주면 칠해짐)")
						end
					end
					if sa then
						pcall(function()
							sa.Color = c or Color3.new(1, 1, 1)
						end)
					elseif not (d:IsA("MeshPart") and d.TextureID ~= "") then
						-- 그림 없는 나무 부품(작업대 Part·HandTable·3·4단계 간판판): 색을 그대로 바꿈
						d.Color = c or d:GetAttribute("OrigColor")
					end
				elseif c then
					d.Color = c
					if d:IsA("MeshPart") then
						d.TextureID = ""
					end
				else
					d.Color = d:GetAttribute("OrigColor")
					if d:IsA("MeshPart") then
						d.TextureID = d:GetAttribute("OrigTex") or d.TextureID
					end
				end
				if g == "light" then
					for _, l in ipairs(d:GetDescendants()) do
						if l:IsA("Light") then
							if l:GetAttribute("OrigColor") == nil then
								l:SetAttribute("OrigColor", l.Color)
							end
							l.Color = c or l:GetAttribute("OrigColor")
						end
					end
				end
			end
		end
	end
end

-- 간판판이 여러 조각이면 가장 큰 판에만 글씨 (1230 Stage4 Cube.045/Cube.0462, Stage5 Cube.0932/Cube.109)
local function setSign(m, ownerName)
	local best, bestA
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") and d:GetAttribute("SignBoard") then
			local a = d.Size.X * d.Size.Y
			if not bestA or a > bestA then
				best, bestA = d, a
			end
		end
	end
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") and d:GetAttribute("SignBoard") then
			local gui = d:FindFirstChild("OwnerSign")
			if d ~= best then
				if gui then
					gui:Destroy()
				end
			else
				if not gui then
					gui = Instance.new("SurfaceGui")
					gui.Name = "OwnerSign"
					gui.Face = Enum.NormalId.Front -- 앞 = -Z (모델 앞). 속성 SignFace가 있으면 그 면
					local sf = d:GetAttribute("SignFace")
					if typeof(sf) == "EnumItem" then
						gui.Face = sf
					elseif type(sf) == "string" then
						pcall(function()
							gui.Face = Enum.NormalId[sf]
						end)
					end
					gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
					gui.PixelsPerStud = 40
					gui.LightInfluence = 0.3
					gui.Parent = d
					local t = Instance.new("TextLabel")
					t.Name = "Text"
					t.BackgroundTransparency = 1
					t.AnchorPoint = Vector2.new(0.5, 0.5)
					t.Position = UDim2.fromScale(0.5, 0.5)
					t.Size = UDim2.fromScale(0.86, 0.7)
					t.FontFace = UI.F.heavy
					t.TextScaled = true
					t.TextColor3 = UI.C.ink
					t.Parent = gui
					local st = Instance.new("UIStroke")
					st.Color = UI.C.white
					st.Thickness = 3
					st.Parent = t
				end
				-- 이름이 비면(성장 버튼 없이 단계가 바뀜·주인 없음) 빈 판 대신 기본 글 (1251: 멀리서 빈 판으로 보였던 원인)
				gui.Text.Text = (ownerName and ownerName ~= "") and (ownerName .. "의 가게") or "달고나 가게"
			end
		end
	end
end

---------------------------------------------------------------- 지붕 (1293, 번호 뜻은 StoreGrowthRules.ROOFS)
local ROOF_NAME = "RoofStyle" -- 단계 모델 안에 넣는 새 지붕 모델 이름
local warnedRoof = {}

local function roofTemplate(n, k)
	local assets = ServerStorage:FindFirstChild("Assets")
	local holder = assets and assets:FindFirstChild("Roofs1293")
	return holder and holder:FindFirstChild("Stage" .. n .. "_Roof" .. k)
end

-- 지붕을 바꿀 수 있는 단계인지 (새 지붕 모델이 하나라도 있으면). 1·2단계는 지붕이 없음
local function hasRoof(n)
	for k = 1, #R.ROOFS do
		if roofTemplate(n, k) then
			return true
		end
	end
	return false
end

-- 원래 지붕 부품(속성 RoofOrig) 숨기기·되돌리기 (부품에 붙은 그림·글씨·빛도)
local function showOrigRoof(m, show)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") and d:GetAttribute("RoofOrig") then
			if not show and d:GetAttribute("RoofT") == nil then
				d:SetAttribute("RoofT", d.Transparency)
				d:SetAttribute("RoofC", d.CanCollide)
				d:SetAttribute("RoofQ", d.CanQuery)
				d.Transparency = 1
				d.CanCollide = false
				d.CanQuery = false
			elseif show and d:GetAttribute("RoofT") ~= nil then
				d.Transparency = d:GetAttribute("RoofT")
				d.CanCollide = d:GetAttribute("RoofC")
				d.CanQuery = d:GetAttribute("RoofQ")
				d:SetAttribute("RoofT", nil)
				d:SetAttribute("RoofC", nil)
				d:SetAttribute("RoofQ", nil)
			end
			for _, c in ipairs(d:GetDescendants()) do
				if c:IsA("Decal") then -- Texture도 Decal
					if not show and c:GetAttribute("RoofT") == nil then
						c:SetAttribute("RoofT", c.Transparency)
						c.Transparency = 1
					elseif show and c:GetAttribute("RoofT") ~= nil then
						c.Transparency = c:GetAttribute("RoofT")
						c:SetAttribute("RoofT", nil)
					end
				end
			end
		end
	end
end

-- 단계 모델 m에 지붕 k 씌우기 (0·nil = 원래 지붕). 새 지붕 모델이 없으면 원래 지붕 + 경고 한 번
local function applyRoof(m, n, k)
	local old = m:FindFirstChild(ROOF_NAME)
	if old then
		old:Destroy()
	end
	local tpl
	if k and k > 0 and hasRoof(n) then
		tpl = roofTemplate(n, k)
		if not tpl and not warnedRoof[n .. "_" .. k] then
			warnedRoof[n .. "_" .. k] = true
			warn(string.format("[StoreGrowth] Assets.Roofs1293.Stage%d_Roof%d 없음 → 원래 지붕", n, k))
		end
	end
	if not tpl then
		showOrigRoof(m, true)
		return
	end
	local roof = tpl:Clone()
	roof.Name = ROOF_NAME
	for _, d in ipairs(roof:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
		end
	end
	roof:PivotTo(m:GetPivot())
	showOrigRoof(m, false)
	roof.Parent = m
end

-- 가게 n단계 겉모습 하나 (게임 put()과 편집 화면 미리보기 tools/studio/edit_preview_village.lua가 같이 씀, 1280)
local function buildLook(template, n, site, colors, ownerName, roof)
	local m = template:Clone()
	m.Name = "Stage" .. n
	m:PivotTo(site)
	applyRoof(m, n, roof) -- 칠하기 전에: 새 지붕의 나무 테두리(Trim, MatGroup wood.001)도 고른 나무 색으로
	paint(m, colors)
	-- 1260 시험: 5단계 안쪽 벽(*_Inner)은 바깥 벽 바로 안쪽 얇은 그림 판인데 충돌 모양이 창문 구멍까지 막아
	-- 가게 안에서 옆 창문(WindowA·B) 클릭이 안 됨 → 겉모습만 (부딪힘은 바깥 벽이 함)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") and R.SPLIT_OF[d:GetAttribute("MatGroup") or ""] then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		end
	end
	setSign(m, ownerName)
	return m
end

-- 마을 가게 자리 부품(DalgonaVillage.Sites.Site<i>) → 가게 기준 CFrame (바닥 가운데)
local function villageSiteCFrame(sp)
	return sp.CFrame - sp.CFrame.UpVector * (sp.Size.Y / 2)
end

-- 1280 사용자 "편집 모드랑 플레이 모드 맵 동일하게": 주인 없는 자리의 가게 모습 (게임 시작 때와 같음 = 1단계, 꾸밈 색 없음, 간판 "달고나 가게")
function StoreGrowth.previewLook(index, n)
	local village = workspace:FindFirstChild("DalgonaVillage")
	local sp = village and village:FindFirstChild("Sites") and village.Sites:FindFirstChild("Site" .. index)
	local assets = ServerStorage:FindFirstChild("Assets")
	n = n or 1
	local template = assets and (assets:FindFirstChild("Store1230_Stage" .. n) or (n <= 2 and fallbackStage(n, assets)))
	if not (sp and sp:IsA("BasePart") and template) then
		return nil
	end
	return buildLook(template, n, villageSiteCFrame(sp), {}, "")
end

---------------------------------------------------------------- 시작
function StoreGrowth.init(dataService, economyService)
	Data = dataService
	Economy = economyService
	-- 작업대 틀이 Workspace → ServerStorage로 옮겨지는 동안 기다릴 수 있어서 따로 돌림 (ServerMain을 막지 않게)
	task.spawn(StoreGrowth.start)
end

function StoreGrowth.start()
	local assets = ServerStorage:FindFirstChild("Assets")
	if not assets then
		warn("[StoreGrowth] ServerStorage.Assets 없음 → 끔")
		return
	end
	local templates = {}
	for i = 1, MAX_STAGE do
		templates[i] = assets:FindFirstChild("Store1230_Stage" .. i)
		if not templates[i] and i <= 2 then
			for _ = 1, 20 do
				templates[i] = fallbackStage(i, assets)
				if templates[i] then
					break
				end
				task.wait(0.5)
			end
			if templates[i] then
				print("[StoreGrowth] Store1230_Stage" .. i .. " 없음 → 작업대 복제로 임시 모델")
			end
		end
		if not templates[i] then
			warn("[StoreGrowth] ServerStorage.Assets.Store1230_Stage" .. i .. " 없음 → 끔")
			return
		end
	end
	local furnAssets = assets:FindFirstChild("Furniture")

	-- 1253 사용자 "마을 맵: 달고나 가게 = 성장 시험 건물, 개인 부지에서 손 제작대부터 5단계까지": 자리가 여러 곳일 수 있음.
	--   마을(Workspace.DalgonaVillage.Sites.Site<i>)이 있으면 부지 i마다 자리 하나 (주인 = 가게 부지 i번 주인, PlotService),
	--   폴더 = Workspace.StoreGrowthSites.StoreGrowth<i>. 없으면 예전처럼 Workspace.StoreGrowth 한 곳 (주인 = 성장을 누른 사람).
	local function makeSite(site, parent, folderName, plotIndex)
		local S = {}
		local folder = Instance.new("Folder")
		folder.Name = folderName
		folder:SetAttribute("SiteCFrame", site)
		if plotIndex then
			folder:SetAttribute("PlotIndex", plotIndex)
		end
		S.folder = folder
		S.plotIndex = plotIndex

		local function promptAt(name)
			local p = Instance.new("Part")
			p.Name = name
			p.Anchored = true
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
			p.Transparency = 1
			p.Size = Vector3.new(1, 1, 1)
			p.Parent = folder
			return p
		end
		local promptPart = promptAt("PromptPart")
		local decorPart = promptAt("DecorPart")

		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "GrowPrompt"
		prompt.ActionText = "성장"
		prompt.ObjectText = ""
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 14
		prompt.RequiresLineOfSight = false
		-- 1236 사용자 "화면 가운데 뜨는 성장·꾸미기 버튼을 오른쪽 버튼으로": 세상 안 버튼은 안 띄움 (Parent 없음).
		-- 성장 = 오른쪽 [성장] 창의 가게 단계 줄 → Remotes.StoreGrowthAction("grow"), 꾸미기 = 오른쪽 [꾸미기] 버튼 → StoreGrowthDecor 창

		local furnFolder = Instance.new("Folder")
		furnFolder.Name = "Furniture"
		furnFolder.Parent = folder

		folder.Parent = parent

		local current
		local stage = 0
		local busy = false
		local info -- 지금 단계 안쪽 범위
		local colors = {} -- [MatGroup] = 팔레트 번호
		local roof = 0 -- 1293 지붕 번호 (R.ROOFS, 0 = 원래 지붕). 지붕 없는 1·2단계에서도 기억함
		local ownerName = ""
		local items = {} -- 놓은 가구 { id, key, x, z, r, hx, hz, model }
		local nextId = 1
		local version = 0
		local owner -- 손 작업대를 이 자리로 옮긴 사람 (1235)
		local ownerTry = 0

		local function bump()
			version += 1
			folder:SetAttribute("Version", version)
		end

		-- 1258: 주인 저장에 지금 단계·꾸미기 적기 (마을 자리만)
		local loading = false
		local function persist()
			if loading or not (Data and plotIndex and owner and owner.Parent) then
				return
			end
			local furn = {}
			for _, f in ipairs(items) do
				table.insert(furn, { key = f.key, x = f.x, z = f.z, r = f.r, hx = f.hx, hz = f.hz, fid = f.fid })
			end
			local cols = {}
			for g, v in pairs(colors) do
				cols[g] = v
			end
			local n = stage
			local roofId = roof
			pcall(Data.update, owner, function(d)
				d.storeStage = n
				d.storeDecor = { colors = cols, furn = furn, roof = roofId > 0 and roofId or nil } -- roof 없음 = 기본 지붕 (1293)
			end)
		end

		local function furnCFrame(f)
			return site * CFrame.new(f.x, info.floor, f.z) * CFrame.Angles(0, f.r * math.pi / 2, 0)
		end

		local spawnItem -- 아래 (가구 모델 만들기)
		local function clearItems()
			for _, f in ipairs(items) do
				if f.model then
					f.model:Destroy()
				end
			end
			table.clear(items)
		end

		local function placeFurniture()
			for _, f in ipairs(items) do
				if f.model then
					f.model:PivotTo(furnCFrame(f))
				end
			end
		end

		-- 모양만인 1단계 모델: 주인 작업대가 그 자리에 있으면 숨김 (충돌도)
		local function showLook(m, show)
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") then
					if not show then
						if d:GetAttribute("LookT") == nil then
							d:SetAttribute("LookT", d.Transparency)
							d:SetAttribute("LookC", d.CanCollide)
						end
						d.Transparency = 1
						d.CanCollide = false
					elseif d:GetAttribute("LookT") ~= nil then
						d.Transparency = d:GetAttribute("LookT")
						d.CanCollide = d:GetAttribute("LookC")
						d:SetAttribute("LookT", nil)
						d:SetAttribute("LookC", nil)
					end
				end
			end
		end

		-- 주인 손 작업대를 지금 단계 자리로 (가게 부지를 아직 못 받았으면 잠시 뒤 다시)
		local function syncTools()
			ownerTry += 1
			local try = ownerTry
			local p, m, n = owner, current, stage
			if not (p and p.Parent and m) then
				return
			end
			local spot
			if n <= 1 then
				spot = { cf = m:GetPivot(), floor = true }
			else
				local b = m:GetAttribute("ToolBoard")
				if typeof(b) == "CFrame" then
					-- size = 나무판 크기(도구를 그 폭에 맞춰 조금 줄임), stand = 판 밑이 빈 2단계 파라솔 탁자: 화로 몸통을 가리는 받침 (1235 2차)
					spot = { cf = m:GetPivot() * b, size = m:GetAttribute("ToolBoardSize"), ground = m:GetPivot().Y, stand = n == 2 }
				else
					warn("[StoreGrowth] Store1230_Stage" .. n .. " 속성 ToolBoard 없음 → 작업대는 바닥에")
					spot = { cf = m:GetPivot() * CFrame.new(0, 0, -(m:GetAttribute("FootSize") or Vector3.new(0, 0, 20)).Z / 2 - 6), floor = true }
				end
			end
			task.spawn(function()
				for _ = 1, 60 do
					if try ~= ownerTry or owner ~= p or not p.Parent then
						return
					end
					if PlotService.setGrowthPlace(p, spot) and PlotService.workstation(p) then
						if n <= 1 then
							showLook(m, false)
						end
						return
					end
					task.wait(1)
				end
			end)
		end

		local place -- 아래
		-- 1258: 주인 저장(storeStage·storeDecor)대로 놓기. 저장을 아직 못 불러왔으면 잠시 기다림
		local function loadOwner(p)
			task.spawn(function()
				local d
				for _ = 1, 60 do
					if owner ~= p or not p.Parent then
						return
					end
					d = Data.get(p)
					if d then
						break
					end
					task.wait(0.5)
				end
				if not d or owner ~= p then
					return
				end
				loading = true
				clearItems()
				table.clear(colors)
				local dec = type(d.storeDecor) == "table" and d.storeDecor or {}
				for g, v in pairs(type(dec.colors) == "table" and dec.colors or {}) do
					if type(g) == "string" and R.PALETTE[g] and tonumber(v) then
						colors[g] = math.floor(tonumber(v))
					end
				end
				roof = R.roofId(dec.roof) or 0 -- 1293 전 저장은 값이 없음 = 기본
				busy = false
				info = nil -- 예전 단계 가구를 옮기지 않게 (저장된 자리 그대로)
				place(math.clamp(math.floor(tonumber(d.storeStage) or 1), 1, MAX_STAGE), false)
				-- 놓은 가구 = 산 가구(furniture) 중 하나 (fid). 팔았거나 없는 가구면 빼고, 같은 가구를 두 번 놓지 않음
				local owned, used = {}, {}
				for _, of in ipairs(type(d.furniture) == "table" and d.furniture or {}) do
					if type(of) == "table" and of.id ~= nil then
						owned[of.id] = of.k
					end
				end
				for _, e in ipairs(type(dec.furn) == "table" and dec.furn or {}) do
					if type(e) == "table" and #items < R.MAX_FURNITURE and e.fid ~= nil and owned[e.fid] == e.key and not used[e.fid] then
						used[e.fid] = true
						spawnItem(e.key, tonumber(e.x), tonumber(e.z), tonumber(e.r), tonumber(e.hx), tonumber(e.hz), e.fid)
					end
				end
				loading = false
				bump()
			end)
		end

		function S.setOwner(p)
			if owner == p then
				return
			end
			if owner and owner.Parent then
				PlotService.setGrowthPlace(owner, nil) -- 원래 가게 자리로
			end
			local hadOwner = owner ~= nil
			owner = p
			folder:SetAttribute("OwnerUserId", p and p.UserId or nil)
			-- 간판 이름 = 지금 주인 (예전엔 성장 버튼을 누를 때만 넣어서, 단계를 SetStage로 바꾸거나 주인이 바뀌면 간판 글이 없었음, 1251)
			ownerName = p and p.DisplayName or ""
			if current then
				setSign(current, ownerName)
			end
			if current and stage <= 1 then
				showLook(current, true)
			end
			syncTools()
			if plotIndex and Data then
				if p then
					loadOwner(p)
				elseif hadOwner then
					-- 주인이 나감: 빈 1단계로 (저장은 주인 데이터에 남음)
					clearItems()
					table.clear(colors)
					roof = 0
					busy = false
					place(1, false)
					bump()
				end
			end
		end
		function S.owner()
			return owner
		end

		function place(n, animate)
			n = math.clamp(n, 1, MAX_STAGE)
			local old = current
			if old then
				current = nil
				old.Name = "Leaving"
				old:SetAttribute("Leaving", workspace:GetServerTimeNow())
				task.delay(LEAVE_TIME + 0.1, function()
					old:Destroy()
				end)
			end
			stage = n
			folder:SetAttribute("Stage", n)
			prompt.Enabled = false

			local function put()
				local m = buildLook(templates[n], n, site, colors, ownerName, roof)
				if animate then
					m:SetAttribute("GrowAt", workspace:GetServerTimeNow())
				end
				m.Parent = folder
				current = m
				local newInfo = stageInfo(m, site, n)
				if info then
					R.carry(info, newInfo, items)
				end
				info = newInfo
				folder:SetAttribute("FloorY", info.floor)
				placeFurniture()
				syncTools()
				local foot = m:GetAttribute("FootSize") or Vector3.new(20, 10, 20)
				promptPart.CFrame = site * CFrame.new(-3, 4, -foot.Z / 2 - 2)
				decorPart.CFrame = site * CFrame.new(3, 4, -foot.Z / 2 - 2)
				prompt.ObjectText = string.format("가게 %d단계", n)
				bump()
				if n < MAX_STAGE then
					task.delay(animate and GROW_TIME or 0, function()
						if stage == n and current == m then
							prompt.Enabled = true
						end
					end)
				end
			end
			if old and animate then
				task.delay(NEW_DELAY, put)
			else
				put()
			end
		end
		S.place = place

		-- 성장 (예전 세상 안 [성장] 버튼, 1236부터 오른쪽 [성장] 창의 가게 단계 줄): 다음 단계로
		function S.growBy(player)
			if stage >= MAX_STAGE then
				return false, "가장 큰 가게예요"
			end
			if busy then
				return false, "가게가 크는 중이에요"
			end
			-- 1258: 마을 자리 = 정식 (레벨·돈 조건, 돈 빼고 저장)
			local need = plotIndex and Data and G.StoreGrowth and G.StoreGrowth.stages[stage + 1]
			if plotIndex and Data then
				if owner ~= player then
					return false, "내 가게 자리가 아니에요"
				end
				local d = Data.get(player)
				if not d then
					return false, "저장을 불러오는 중이에요"
				end
				if need then
					if (d.level or 1) < need.level then
						return false, string.format("Lv%d부터 키울 수 있어요", need.level)
					end
					if (d.coins or 0) < need.price then
						return false, string.format("%s이 필요해요", G.won(need.price))
					end
					Data.update(player, function(dd)
						dd.coins -= need.price
					end)
					if Economy and Economy.push then
						pcall(Economy.push, player)
					end
				end
			end
			busy = true
			ownerName = player.DisplayName
			S.setOwner(player)
			place(stage + 1, true)
			persist()
			task.delay(NEW_DELAY + GROW_TIME, function()
				busy = false
			end)
			return true
		end
		prompt.Triggered:Connect(function(player)
			if not plotIndex or owner == player then
				S.growBy(player)
			end
		end)

		folder:GetAttributeChangedSignal("SetStage"):Connect(function()
			local n = tonumber(folder:GetAttribute("SetStage"))
			if n then
				folder:SetAttribute("SetStage", nil)
				busy = false
				place(n, true)
				persist()
			end
		end)

		---------------------------------------------------------------- 꾸미기 요청
		-- 1258 (Q10 꾸미기 하나로): 마을 자리 = 산 가구 중 아직 안 놓은 것(보관함)만 놓을 수 있음. 반환: { [fid] = key }
		local function storageOf()
			local d = owner and Data and Data.get(owner)
			if not d then
				return {}
			end
			local used = {}
			for _, f in ipairs(items) do
				if f.fid ~= nil then
					used[f.fid] = true
				end
			end
			local out = {}
			for _, of in ipairs(type(d.furniture) == "table" and d.furniture or {}) do
				if type(of) == "table" and of.id ~= nil and not used[of.id] then
					out[of.id] = of.k
				end
			end
			return out
		end

		function S.state()
			local list = {}
			for _, f in ipairs(items) do
				table.insert(list, { id = f.id, key = f.key, x = f.x, z = f.z, r = f.r, hx = f.hx, hz = f.hz })
			end
			local catalog = {}
			local store = nil
			if plotIndex and Data then
				store = {} -- [key] = 보관함 개수
				for _, key in pairs(storageOf()) do
					store[key] = (store[key] or 0) + 1
				end
			end
			for _, c in ipairs(R.FURNITURE) do
				if furnAssets and furnAssets:FindFirstChild(c.key) and (not store or (store[c.key] or 0) > 0) then
					table.insert(catalog, c.key)
				end
			end
			return {
				ok = true,
				stage = stage,
				maxStage = MAX_STAGE,
				busy = busy,
				info = info,
				colors = colors,
				roof = roof,
				hasRoof = hasRoof(stage), -- 1293: 지붕을 고를 수 있는 단계면 꾸미기 창에 [지붕]
				furn = list,
				catalog = catalog,
				store = store, -- 1258: 마을 자리면 { [가구 key] = 보관함 개수 } (가구는 가구 상점에서 삼)
				need = plotIndex and Data and G.StoreGrowth and G.StoreGrowth.stages[stage + 1] or nil, -- 1258: 다음 단계 조건 { level, price }
			}
		end
		local state = S.state

		local function findItem(id)
			for i, f in ipairs(items) do
				if f.id == id then
					return f, i
				end
			end
		end

		local function fail(reason)
			local s = state()
			s.ok = false
			s.reason = reason
			return s
		end
		S.fail = fail

		-- 가구 하나 놓기 (꾸미기 "add"·저장 불러오기 같이 씀). 자리 x, z = 자리 기준 로컬, r = 0~3
		function spawnItem(key, x, z, r, hx, hz, fid)
			local tpl = type(key) == "string" and furnAssets and furnAssets:FindFirstChild(key)
			if not (tpl and x and z and info) then
				return nil
			end
			local f = {
				id = nextId,
				key = key,
				x = x,
				z = z,
				r = math.floor(r or 0) % 4,
				hx = hx or R.SNAP,
				hz = hz or R.SNAP,
				fid = fid, -- 1258: 산 가구 번호 (d.furniture[].id)
			}
			nextId += 1
			local m = tpl:Clone()
			m.Name = "F" .. f.id
			m:SetAttribute("FurnId", f.id)
			m:SetAttribute("FurnKey", key)
			for _, p in ipairs(m:GetDescendants()) do
				if p:IsA("BasePart") then
					p.Anchored = true
				end
			end
			f.model = m
			table.insert(items, f)
			m:PivotTo(furnCFrame(f))
			m.Parent = furnFolder
			return f
		end

		function S.handle(player, what, a, b, c, d)
			if not info then
				return { ok = false, reason = "준비 중" }
			end
			if what == "get" then
				return state()
			elseif what == "grow" then -- 1236: 오른쪽 [성장] 창에서
				local ok, why = S.growBy(player)
				if not ok then
					return fail(why)
				end
				local s = state()
				s.stage = math.min(stage, MAX_STAGE) -- place가 바로 바꾸지 않아도 됨 (화면은 folder 속성 Stage를 봄)
				return s
			elseif what == "color" then
				local g, idx = a, tonumber(b)
				if type(g) ~= "string" or not R.PALETTE[g] or not idx then
					return fail("없는 색")
				end
				idx = math.floor(idx)
				if idx < 0 or idx > #R.PALETTE[g] then
					return fail("없는 색")
				end
				-- 1260: 내벽은 "기본"(0)도 적어 둠 (안 적으면 벽 색을 따라감)
				if R.SPLIT_OF[g] then
					colors[g] = idx
				else
					colors[g] = idx > 0 and idx or nil
				end
				-- 1260: 내벽이 없는 단계(1~4)에서 벽을 고르면 내벽 기록을 지움 → 5단계가 되면 안쪽·바깥 벽 둘 다 그 색
				if g == "wall" and current then
					local split = false
					for _, d in ipairs(current:GetDescendants()) do
						if d:IsA("BasePart") and R.SPLIT_OF[d:GetAttribute("MatGroup") or ""] then
							split = true
							break
						end
					end
					if not split then
						for sg in pairs(R.SPLIT_OF) do
							colors[sg] = nil
						end
					end
				end
				if current then
					paint(current, colors)
				end
				bump()
				persist()
				return state()
			elseif what == "roof" then -- 1293: a = 지붕 번호 (0 = 기본)
				local k = R.roofId(a)
				if not k then
					return fail("없는 지붕")
				end
				if not hasRoof(stage) then
					return fail("이 단계에는 지붕이 없어요")
				end
				if busy or not current then
					return fail("가게가 크는 중이에요") -- 성장 연출이 부품 자리를 움직이는 동안은 안 바꿈
				end
				if k ~= roof then
					roof = k
					applyRoof(current, stage, roof)
					paint(current, colors) -- 새 지붕 나무 테두리도 고른 색
					bump()
					persist()
				end
				return state()
			elseif what == "add" then
				local key = a
				local tpl = type(key) == "string" and furnAssets and furnAssets:FindFirstChild(key)
				local known = false
				for _, cdef in ipairs(R.FURNITURE) do
					known = known or cdef.key == key
				end
				if not (tpl and known) then
					return fail("없는 가구")
				end
				if #items >= R.MAX_FURNITURE then
					return fail("가구는 " .. R.MAX_FURNITURE .. "개까지")
				end
				local _, size = tpl:GetBoundingBox()
				local probe = {
					id = 0,
					key = key,
					r = 0,
					hx = math.ceil(size.X / 2 / R.SNAP) * R.SNAP,
					hz = math.ceil(size.Z / 2 / R.SNAP) * R.SNAP,
				}
				local fid = nil
				if plotIndex and Data then
					for id, k in pairs(storageOf()) do
						if k == key and (fid == nil or id < fid) then
							fid = id
						end
					end
					if fid == nil then
						return fail("보관함에 없는 가구예요 (가구 상점에서 사요)")
					end
				end
				local x, z = R.findSpot(info, items, probe, info.cx, info.cz, 0)
				if not x then
					return fail("놓을 빈자리가 없어요")
				end
				local f = spawnItem(key, x, z, 0, probe.hx, probe.hz, fid)
				if not f then
					return fail("없는 가구")
				end
				bump()
				persist()
				local s = state()
				s.id = f.id
				return s
			elseif what == "move" then
				local f = findItem(tonumber(a))
				local x, z, r = tonumber(b), tonumber(c), tonumber(d)
				if not (f and x and z and r) then
					return fail("없는 가구")
				end
				r = math.floor(r) % 4
				x, z = R.snap(x), R.snap(z)
				local ok, reason = R.check(info, items, f, x, z, r)
				if not ok then
					return fail(reason)
				end
				f.x, f.z, f.r = x, z, r
				f.model:PivotTo(furnCFrame(f))
				bump()
				persist()
				return state()
			elseif what == "remove" then
				local f, i = findItem(tonumber(a))
				if not f then
					return fail("없는 가구")
				end
				table.remove(items, i)
				f.model:Destroy()
				bump()
				persist()
				return state()
			end
			return fail("모르는 요청")
		end

		place(1, false)
		return S
	end

	---------------------------------------------------------------- 자리 만들기
	local sites = {}
	local village = workspace:FindFirstChild("DalgonaVillage")
	local vSites = village and village:FindFirstChild("Sites")
	if vSites then
		local parent = Instance.new("Folder")
		parent.Name = "StoreGrowthSites"
		parent.Parent = workspace
		for i = 1, 6 do
			local sp = vSites:FindFirstChild("Site" .. i)
			if sp and sp:IsA("BasePart") then
				local cf = villageSiteCFrame(sp)
				sp.Transparency = 1
				sp.CanCollide = false
				sp.CanQuery = false
				sp.CanTouch = false
				table.insert(sites, makeSite(cf, parent, "StoreGrowth" .. i, i))
			end
		end
	end
	local legacy = #sites == 0
	if legacy then
		table.insert(sites, makeSite(siteCFrame(), workspace, "StoreGrowth", nil))
	end

	-- 그 사람 자리: 마을 = 내 부지 번호 자리, 예전 한 곳 = 그 자리
	local function siteOf(player)
		if legacy then
			return sites[1]
		end
		for _, s in ipairs(sites) do
			if s.owner() == player then
				return s
			end
		end
		return nil
	end

	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	local fn = Instance.new("RemoteFunction")
	fn.Name = "StoreGrowthAction"
	fn.Parent = remotes

	local last = {}
	fn.OnServerInvoke = function(player, what, a, b, c, d)
		local s = siteOf(player)
		if not s then
			return { ok = false, reason = "마을 가게 자리가 아직 없어요" }
		end
		local now = os.clock()
		if what ~= "get" and last[player] and now - last[player] < 0.05 then
			return s.fail("천천히 눌러 주세요")
		end
		last[player] = now
		return s.handle(player, what, a, b, c, d)
	end

	if legacy then
		local s = sites[1]
		Players.PlayerRemoving:Connect(function(p)
			last[p] = nil
			if s.owner() == p then
				s.setOwner(nil)
				s.setOwner(Players:GetPlayers()[1] ~= p and Players:GetPlayers()[1] or Players:GetPlayers()[2])
			end
		end)
		-- 주인이 없으면 먼저 들어온 사람 (혼자 시험할 때 성장을 누르기 전부터 1단계 작업대가 여기)
		Players.PlayerAdded:Connect(function(p)
			if not s.owner() then
				s.setOwner(p)
			end
		end)
		if not s.owner() and Players:GetPlayers()[1] then
			s.setOwner(Players:GetPlayers()[1])
		end
		local site = siteCFrame()
		print(string.format("[StoreGrowth] 성장 시험 가게 1단계 (%.0f, %.0f, %.0f), 5단계까지", site.X, site.Y, site.Z))
		return
	end

	-- 마을: 가게 부지 i번 주인 = 마을 자리 i 주인 (부지를 받을 때까지 기다림)
	local function bySite(i)
		for _, s in ipairs(sites) do
			if s.plotIndex == i then
				return s
			end
		end
	end
	local function attach(p)
		task.spawn(function()
			for _ = 1, 120 do
				if not p.Parent then
					return
				end
				local _, i = PlotService.get(p)
				if i then
					local s = bySite(i)
					if s and s.owner() ~= p then
						local o = s.owner()
						if o and o ~= p then
							s.setOwner(nil)
						end
						s.setOwner(p)
					end
					return
				end
				task.wait(0.5)
			end
		end)
	end
	Players.PlayerAdded:Connect(attach)
	for _, p in ipairs(Players:GetPlayers()) do
		attach(p)
	end
	Players.PlayerRemoving:Connect(function(p)
		last[p] = nil
		for _, s in ipairs(sites) do
			if s.owner() == p then
				s.setOwner(nil) -- 1258: 빈 1단계로 (단계·꾸미기는 그 사람 저장에 남음)
				if not Data then
					s.place(1, false)
				end
			end
		end
	end)
	print(string.format("[StoreGrowth] 마을 가게 자리 %d곳 (DalgonaVillage.Sites), 1~5단계 시험", #sites))
end

return StoreGrowth
