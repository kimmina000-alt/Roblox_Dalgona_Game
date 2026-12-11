-- 가게 부지 6칸 (Phase 2, 2026-11-20)
-- 들어오면 빈 부지 하나를 배정하고, 나가면 돌려받는다. 부지마다:
--  - 이름 간판 (앞, 골목 쪽)
--  - 손 작업대 자리 (D10: 끝까지 남음)
--  - 기계 1자리 (D10: 설비 2~4단계를 여기서 교체)
--  - 가게 뒤 공장 문 자리 (D11: 지금은 문만, 누르면 "준비 중")
-- 손 작업대 (17b, 2026-11-21): 부지를 배정하면 그 부지의 작업대 자리에 WorkstationBuilder로 작업대를 만들고
-- StallDecor 꾸미기(1단계·PackArea)를 붙인다. 반환하면 치운다. 두 세션이 같이 쓰는 규칙:
--   모델 = 부지 안 "Workstation", 속성 OwnerUserId = 주인, 연탄 CoalLeft는 작업대마다 따로.
-- 스폰 앞 공용 DalgonaWorkstation은 그대로 둔다 (사용자 결정 대기). 수치·위치는 GrowthConfig.Plots.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local G = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GrowthConfig"))
local P = G.Plots
local WorkstationBuilder = require(script.Parent:WaitForChild("WorkstationBuilder"))
local StallDecor = require(script.Parent:WaitForChild("StallDecor"))

local PlotService = {}

local plots = {} -- [i] = { model, owner, cframe, signLabel }
local byPlayer = {} -- [player] = i
local notify = nil -- function(player, text)

local WOOD = Color3.fromRGB(176, 124, 80)
local DARK_WOOD = Color3.fromRGB(110, 72, 44)
local FLOOR = Color3.fromRGB(226, 208, 176)
local EMPTY_TEXT = "빈 가게"

local function part(parent, name, size, cf, color, material, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local function spotLabel(parent, text)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 20
	gui.LightInfluence = 0.5
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = text
	t.TextScaled = true
	t.Font = Enum.Font.GothamBold
	t.TextColor3 = Color3.fromRGB(90, 60, 40)
	t.TextTransparency = 0.25
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.3, 0)
	pad.PaddingBottom = UDim.new(0.3, 0)
	pad.Parent = t
	t.Parent = gui
	gui.Parent = parent
end

-- 바닥에 그린 자리 표시 (밟고 지나갈 수 있음)
local function spot(m, name, cf, size, color, text)
	-- Top 면 글씨는 부품의 Z축을 따라 써진다: 90° 돌리고 X·Z 크기를 바꿔서 골목(앞) 쪽에서 가로로 읽히게
	local p = part(m, name, Vector3.new(size.Z, size.Y, size.X), cf * CFrame.new(0, size.Y / 2 + P.size.Y, 0) * CFrame.Angles(0, math.pi * 0.5, 0), color, Enum.Material.SmoothPlastic, {
		CanCollide = false,
		Transparency = 0.35,
	})
	spotLabel(p, text)
	return p
end

---------------------------------------------------------------- 편집 화면에서 고친 부지 모양 (2026-11-22 사용자 "부지 수정할 수 있게")
-- Studio 편집 모드 Workspace.PlotLayout(부지 하나, 속성 PlotCFrame = 그 부지의 기준 CFrame)을 틀로 씀.
-- 서버는 지금처럼 코드로 6칸을 만든 뒤, 부품마다 붙인 속성 LayoutKey(경로#번째)로 틀의 같은 부품을 찾아
-- 위치(부지 기준)·크기·색·재질·투명도를 6칸 모두에 옮김. 틀에서 지운 부품은 지우고(꼭 필요한 부품은 숨김),
-- 틀에 새로 넣은 부품(LayoutKey 없음)은 6칸 모두에 복제. 진열대·작업대·공장 부지·기계는 다른 코드가 붙여서 틀 밖.

local KEEP_ALWAYS = { HandStationSpot = true, HandStationInside = true, Floor = true, Entry = true, Sign = true, Shutter = true, Header = true, RentPaper = true, MachineSlot = true, MachineSlot2 = true, MachineSlot3 = true, MachineSlot4 = true, Door = true }
local layoutTemplate = nil -- { model, cf }

local Layout = require(script.Parent:WaitForChild("LayoutTemplate"))
-- 나중에 다른 코드가 붙이는 묶음 중 틀로 고칠 수 있는 것 (틀 PlotLayout 안 같은 이름 자식, PlotService.applyChild로 옮김)
local CHILD_LAYOUTS = { DisplayShelf = true }

local function keepPart(d)
	return KEEP_ALWAYS[d.Name] or d.Name:match("^Slot%d+$") ~= nil
end

local function findLayoutTemplate()
	local src = workspace:FindFirstChild("PlotLayout")
	if src then
		-- 게임에서는 보이지 않게 ServerStorage로 옮겨 둠 (편집 모드의 원본은 그대로)
		local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
		src.Parent = assets or game:GetService("ServerStorage")
	else
		local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
		src = assets and assets:FindFirstChild("PlotLayout")
	end
	local cf = src and src:GetAttribute("PlotCFrame")
	if src and typeof(cf) == "CFrame" then
		return { model = src, cf = cf }
	end
	return nil
end

-- "손 작업대 자리" 바닥 판은 게임에서 안 보이게 (2026-11-24 사용자: 빈 가게에도 삭제). 작업대 놓는 자리로만 씀
local function hideSpotPlate(m)
	local spot = m:FindFirstChild("HandStationSpot")
	if spot then
		spot.Transparency = 1
		spot.CanCollide = false
		for _, c in ipairs(spot:GetDescendants()) do
			if c:IsA("SurfaceGui") or c:IsA("BillboardGui") then
				c.Enabled = false
			end
		end
	end
end

-- 틀(templateCF 기준)의 모양을 부지 plotCF로 옮김 (나중에 붙는 묶음 CHILD_LAYOUTS는 빼고)
local function applyLayout(m, plotCF)
	local T = layoutTemplate
	if not T then
		return
	end
	Layout.apply(m, T.model, T.cf, plotCF, {
		keep = keepPart,
		skip = function(tp)
			local a = tp
			while a.Parent and a.Parent ~= T.model do
				a = a.Parent
			end
			return CHILD_LAYOUTS[a.Name] == true or a:GetAttribute("CloneWhole") == true
		end,
	})
	-- 통째로 넣는 모델 (속성 CloneWhole, 예: 사용자 가게 3D ShopModel, 2026-11-23): 계층·효과 그대로 복제해 같은 자리 관계로
	for _, c in ipairs(T.model:GetChildren()) do
		if c:IsA("Model") and c:GetAttribute("CloneWhole") and not m:GetAttribute("VillagePlot") then
			local copy = c:Clone()
			copy:PivotTo(plotCF * T.cf:ToObjectSpace(c:GetPivot()))
			copy.Parent = m
		end
	end
end

-- 다른 코드가 부지에 붙인 묶음(child, 예: 진열대 DisplayShelf)을 틀의 같은 이름 자식 모양으로. 부지 Parent 전에 불러도 됨
function PlotService.applyChild(plotModel, child)
	Layout.tag(plotModel, child)
	local T = layoutTemplate
	local tc = T and T.model:FindFirstChild(child.Name)
	local cf = plotModel:GetAttribute("PlotCFrame")
	if tc and typeof(cf) == "CFrame" then
		Layout.apply(child, tc, T.cf, cf, { keep = keepPart })
	end
	-- 1258 마을: 골목 진열대 몸통은 안 보이게 (진열 칸 Slot·Rim은 놓일 때만 보이니 그대로)
	if plotModel:GetAttribute("Village") and child.Name == "DisplayShelf" then
		for _, d in ipairs(child:GetDescendants()) do
			if d:IsA("BasePart") and not (d.Name:match("^Slot%d+$") or d.Name:match("^Rim%d+$")) then
				d.Transparency = 1
				d.CanCollide = false
				d.CanQuery = false
			elseif d:IsA("SurfaceGui") then
				d.Enabled = false
			end
		end
	end
end

-- 부지 번호의 방향 (buildPlot과 같은 계산): 남쪽 줄은 180° (앞 = 세계 +Z), 북쪽 줄은 0°
local function plotRotation(index)
	local slot = P.slots and P.slots[index]
	if slot and slot[2] == "N" then
		return CFrame.new()
	end
	return CFrame.Angles(0, math.pi, 0)
end
-- 작업대 틀이 그려진 가게(1번)의 방향
local function templatePlotRotation()
	return plotRotation(1)
end

---------------------------------------------------------------- 1258 마을 부지 (사용자 "새로 지은 마을로 모든 기능 옮기기")
-- 부지 i = Workspace.DalgonaVillage.Sites.Site<i> (윗면 가운데, 앞 -Z = 광장). 매번 부품을 읽어 마을을 옮겨도 따라감 (Q4)
local function villageFolder()
	local v = P.villageSites and workspace:FindFirstChild("DalgonaVillage")
	return v
end
local function villageSite(index)
	local v = villageFolder()
	local sites = v and v:FindFirstChild("Sites")
	local s = sites and sites:FindFirstChild("Site" .. index)
	return (s and s:IsA("BasePart")) and s or nil
end
local function villageSpot(name)
	local v = villageFolder()
	local spots = v and v:FindFirstChild("Spots")
	local s = spots and spots:FindFirstChild(name)
	return (s and s:IsA("BasePart")) and s or nil
end
-- 부품 바닥 가운데 CFrame (방향 그대로)
local function bottomOf(p)
	return p.CFrame * CFrame.new(0, -p.Size.Y / 2, 0)
end
local function topOf(p)
	return p.CFrame * CFrame.new(0, p.Size.Y / 2, 0)
end
PlotService.villageSite = villageSite
PlotService.villageSpot = villageSpot

local function hideTree(root)
	local list = root:GetDescendants()
	table.insert(list, root)
	for _, d in ipairs(list) do
		if d:IsA("BasePart") then
			d.Transparency = 1
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
		elseif d:IsA("SurfaceGui") or d:IsA("BillboardGui") then
			d.Enabled = false
		elseif d:IsA("ProximityPrompt") then
			d.Enabled = false
		elseif d:IsA("Decal") or d:IsA("Texture") then
			d.Transparency = 1
		elseif d:IsA("Light") or d:IsA("ParticleEmitter") or d:IsA("Beam") then
			d.Enabled = false
		end
	end
end

-- 마을 부지에서 골목 가게 몸체 정리 (Q1-A: 가게 = 성장 단계 모델). 기능 부품(자리 표시·진열 칸·공장 문)은 남기고,
-- 리어카 자리·입구는 마을 Spots로 옮김. 간판 글 = 마을 Spots.Sign<i>의 OwnerLabel (Q8: 간판 하나)
-- 공장 문(모델 FactoryDoor, 문짝 Door)을 마을 Spots.FactoryDoor<i> 자리에 (게임 fitVillage와 편집 화면 미리보기 edit_preview_village.lua가 같이 씀, 1280)
function PlotService.fitVillageDoor(door, index)
	local fd = villageSpot("FactoryDoor" .. index)
	local panel = door and door:FindFirstChild("Door")
	if door and door:IsA("Model") and fd and panel and panel:IsA("BasePart") then
		local panelBottom = panel.CFrame * CFrame.new(0, -panel.Size.Y / 2, 0)
		local rel = panelBottom:ToObjectSpace(door:GetPivot())
		door:PivotTo(bottomOf(fd) * rel)
		return true
	end
	return false
end

local VILLAGE_HIDE = { Floor = true, Fence = true, SignPost = true, Sign = true, ParasolPole = true, ParasolCanopy = true, ShopBuilding = true }
local function fitVillage(m, index, cf, site)
	m:SetAttribute("Village", true)
	for _, c in ipairs(m:GetChildren()) do
		if VILLAGE_HIDE[c.Name] then
			hideTree(c)
		end
	end
	local entry = m:FindFirstChild("Entry")
	local es = villageSpot("Entry" .. index)
	if entry then
		if es then
			entry.CFrame = topOf(es) * CFrame.new(0, entry.Size.Y / 2, 0)
		else
			-- 부지 앞 가장자리 밖 광장 쪽, 가게를 봄 (앞 -Z → 뒤로 돌림)
			entry.CFrame = cf * CFrame.new(0, entry.Size.Y / 2, -(site.Size.Z / 2) - (P.villageEntryOut or 6)) * CFrame.Angles(0, math.pi, 0)
		end
		entry:SetAttribute("Facing", true) -- teleport: LookVector 방향을 봄
	end
	-- 공장 문 = 마을 Spots.FactoryDoor<i> (문짝 Door 바닥 가운데를 자리에, 앞 = 자리 LookVector). 공장 부지(FactoryDisplay)는 이 문 뒤에 놓임
	PlotService.fitVillageDoor(m:FindFirstChild("FactoryDoor"), index)
	-- 기계 자리 2·3·4단계 = 마을 Spots.MachineSlot<i>_2/_3/_4 (옛 하나짜리 MachineSlot은 2단계 자리)
	for _, st in ipairs({ 2, 3, 4 }) do
		local ms = villageSpot("MachineSlot" .. index .. "_" .. st)
		if ms then
			for _, name in ipairs(st == 2 and { "MachineSlot2", "MachineSlot" } or { "MachineSlot" .. st }) do
				local sp = m:FindFirstChild(name)
				if sp and sp:IsA("BasePart") then
					sp.CFrame = bottomOf(ms) * CFrame.new(0, sp.Size.Y / 2, 0)
				end
			end
		end
	end
	local cart = m:FindFirstChild("CartStandSpot", true)
	local cs = villageSpot("Cart" .. index)
	if cart and cart:IsA("BasePart") and cs then
		cart.CFrame = bottomOf(cs) * CFrame.new(0, cart.Size.Y / 2, 0)
	end
	local ss = villageSpot("Sign" .. index)
	local label = ss and ss:FindFirstChild("OwnerLabel", true)
	if label and label:IsA("TextLabel") then
		return label
	end
	return nil
end

local function buildPlot(index, parent)
	local cf
	local slot = P.slots and P.slots[index]
	local site = villageSite(index)
	if site then
		cf = topOf(site) -- 부지 윗면 가운데, 앞 -Z = 광장
	elseif slot then
		-- 마주 보는 두 줄 (2026-11-23): 남쪽 줄은 앞이 +Z, 북쪽 줄은 앞이 -Z. 가게 안 모든 것은 이 CFrame 기준
		if slot[2] == "N" then
			cf = CFrame.new(slot[1] * P.spacing, 0, P.rowZNorth)
		else
			cf = CFrame.new(slot[1] * P.spacing, 0, P.rowZ) * CFrame.Angles(0, math.pi, 0)
		end
	else
		local x = (index - (P.count + 1) / 2) * P.spacing
		cf = CFrame.new(x, 0, P.rowZ) * CFrame.Angles(0, math.pi, 0) -- 로컬 -Z(앞) = 월드 +Z (스폰 쪽)
	end
	local m = Instance.new("Model")
	m.Name = "Plot" .. index
	m:SetAttribute("PlotIndex", index)
	m:SetAttribute("OwnerUserId", 0)
	if site then
		m:SetAttribute("VillagePlot", true) -- 골목 가게 3D(ShopModel)는 복제 안 함 (applyLayout)
	end

	local floor = part(m, "Floor", P.size, cf * CFrame.new(0, P.size.Y / 2, 0), FLOOR, Enum.Material.WoodPlanks)
	m.PrimaryPart = floor
	-- 낮은 울타리 (앞은 입구로 비움)
	local half = P.size.X / 2
	for _, side in ipairs({ -1, 1 }) do
		part(m, "Fence", Vector3.new(0.4, 1.6, P.size.Z), cf * CFrame.new(side * (half - 0.2), P.size.Y + 0.8, 0), DARK_WOOD, Enum.Material.Wood)
	end
	-- 뒤 울타리: 가운데 공장 뒷문 앞은 비움 (D11 2026-11-22: 공장은 가게 뒤에 붙고 뒷문으로 걸어 들어감)
	local gap = P.factoryDoor.gap
	local backW = (P.size.X - gap) / 2
	for _, side in ipairs({ -1, 1 }) do
		part(m, "Fence", Vector3.new(backW, 1.6, 0.4), cf * CFrame.new(side * (gap / 2 + backW / 2), P.size.Y + 0.8, half - 0.2), DARK_WOOD, Enum.Material.Wood)
	end

	-- 손 작업대 자리 (D10)
	local hs = spot(m, "HandStationSpot", cf * CFrame.new(P.handStation.pos), P.handStation.size, Color3.fromRGB(255, 214, 150), "손 작업대 자리")
	hs:SetAttribute("Spot", "HandStation")
	-- 작업대가 놓이는 가게 안 자리 (1263부터 가게는 늘 열림). 게임에서는 안 보임
	local hi = spot(m, "HandStationInside", cf * CFrame.new(P.handStation.pos), P.handStation.size, Color3.fromRGB(255, 190, 120), "손 작업대 자리 (가게 안)")
	hi:SetAttribute("Spot", "HandStationInside")
	-- 기계 1자리 (D10)
	local ms = spot(m, "MachineSlot", cf * CFrame.new(P.machineSlot.pos), P.machineSlot.size, Color3.fromRGB(170, 210, 255), "기계 자리")
	ms:SetAttribute("Spot", "Machine")
	ms:SetAttribute("Stage", 1)
	-- 단계마다 고정 기계 자리 (D32, 2026-11-23): 사면 그 자리에 나타나고 앞 단계도 남음. 바닥 판은 안 보임, 자리는 PlotLayout 틀이 정함
	for n = 2, 4 do
		local s = spot(m, "MachineSlot" .. n, cf * CFrame.new(P.machineSlot.pos), P.machineSlot.size, Color3.fromRGB(170, 210, 255), "기계 " .. n .. "단계")
		s:SetAttribute("Spot", "Machine")
		s:SetAttribute("SlotStage", n)
		s:SetAttribute("Stage", 1)
		s:SetAttribute("Owned", false)
		s.Transparency = 1
		for _, c in ipairs(s:GetChildren()) do
			if c:IsA("SurfaceGui") then
				c.Enabled = false
			end
		end
	end

	-- 가게 뒤 공장 문 (D11, 자리만): 문틀 + 닫힌 문 + "준비 중" 안내
	local dcf = cf * CFrame.new(P.factoryDoor.pos)
	local door = Instance.new("Model")
	door.Name = "FactoryDoor"
	door.Parent = m
	part(door, "Frame", Vector3.new(0.6, 9, 0.8), dcf * CFrame.new(-3.3, P.size.Y + 4.5, 0), DARK_WOOD, Enum.Material.Wood)
	part(door, "Frame", Vector3.new(0.6, 9, 0.8), dcf * CFrame.new(3.3, P.size.Y + 4.5, 0), DARK_WOOD, Enum.Material.Wood)
	part(door, "Frame", Vector3.new(7.2, 0.6, 0.8), dcf * CFrame.new(0, P.size.Y + 9.3, 0), DARK_WOOD, Enum.Material.Wood)
	local panel = part(door, "Door", Vector3.new(6, 8.6, 0.3), dcf * CFrame.new(0, P.size.Y + 4.3, 0), Color3.fromRGB(150, 160, 170), Enum.Material.DiamondPlate)
	panel:SetAttribute("Spot", "FactoryDoor")
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "FactoryPrompt"
	prompt.ActionText = "공장 들어가기"
	prompt.ObjectText = "달고나 공장"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = panel
	prompt.Triggered:Connect(function(player)
		-- 내 가게 문만 (D11: 남의 공장에는 못 들어감). 들어가기는 FactoryService가 PlotService.onFactoryDoor로 연결
		if m:GetAttribute("OwnerUserId") ~= player.UserId then
			if notify then
				notify(player, "다른 사람의 공장이에요")
			end
			return
		end
		if PlotService.onFactoryDoor then
			PlotService.onFactoryDoor(player)
		elseif notify then
			notify(player, "공장은 나중에 열려요")
		end
	end)

	-- 이름 간판 (앞, 골목 쪽을 봄)
	local scf = cf * CFrame.new(P.sign.pos)
	for _, sx in ipairs({ -7, 7 }) do
		part(m, "SignPost", Vector3.new(0.5, P.sign.height, 0.5), scf * CFrame.new(sx, P.size.Y + P.sign.height / 2, 0), DARK_WOOD, Enum.Material.Wood)
	end
	local board = part(m, "Sign", Vector3.new(15, 3, 0.4), scf * CFrame.new(0, P.size.Y + P.sign.height - 1.2, 0), WOOD, Enum.Material.Wood)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front -- 로컬 -Z 면 = 골목 쪽
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 246, 225)
	label.TextStrokeTransparency = 0.4
	label.Text = EMPTY_TEXT
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.04, 0)
	pad.PaddingRight = UDim.new(0.04, 0)
	pad.PaddingTop = UDim.new(0.12, 0)
	pad.PaddingBottom = UDim.new(0.12, 0)
	pad.Parent = label
	label.Parent = gui
	gui.Parent = board

	-- 가게 건물 (D21): 작업대 뒤, 앞면 셔터. 빈 부지면 셔터를 내림 (종이 RentPaper는 예전 틀과 맞추려고 남기되 늘 숨김)
	local B = P.building
	local bm = Instance.new("Model")
	bm.Name = "ShopBuilding"
	bm.Parent = m
	local wallColor = Color3.fromRGB(214, 178, 150)
	local depth = B.back - B.front
	local midZ = (B.front + B.back) / 2
	local base = P.size.Y
	part(bm, "WallL", Vector3.new(0.6, B.height, depth), cf * CFrame.new(-B.halfWidth, base + B.height / 2, midZ), wallColor, Enum.Material.Brick)
	part(bm, "WallR", Vector3.new(0.6, B.height, depth), cf * CFrame.new(B.halfWidth, base + B.height / 2, midZ), wallColor, Enum.Material.Brick)
	-- 뒷벽은 공장 문 자리를 비워 둠
	local doorHalf = 3.7
	local sideW = B.halfWidth - doorHalf
	part(bm, "WallBack", Vector3.new(sideW, B.height, 0.6), cf * CFrame.new(-(doorHalf + sideW / 2), base + B.height / 2, B.back), wallColor, Enum.Material.Brick)
	part(bm, "WallBack", Vector3.new(sideW, B.height, 0.6), cf * CFrame.new(doorHalf + sideW / 2, base + B.height / 2, B.back), wallColor, Enum.Material.Brick)
	part(bm, "WallBack", Vector3.new(doorHalf * 2, B.height - 9.6, 0.6), cf * CFrame.new(0, base + 9.6 + (B.height - 9.6) / 2, B.back), wallColor, Enum.Material.Brick)
	part(bm, "Roof", Vector3.new(B.halfWidth * 2 + 1.6, 0.6, depth + 2.4), cf * CFrame.new(0, base + B.height + 0.3, midZ - 0.6), Color3.fromRGB(150, 90, 80), Enum.Material.SmoothPlastic)
	local header = part(bm, "Header", Vector3.new(B.halfWidth * 2, 1.4, 0.6), cf * CFrame.new(0, base + B.height - 0.7, B.front), Color3.fromRGB(120, 76, 50), Enum.Material.Wood)
	local hgui = Instance.new("SurfaceGui")
	hgui.Face = Enum.NormalId.Front
	hgui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	hgui.PixelsPerStud = 30
	local htext = Instance.new("TextLabel")
	htext.Name = "Text"
	htext.Size = UDim2.fromScale(1, 1)
	htext.BackgroundTransparency = 1
	htext.Font = Enum.Font.GothamBlack
	htext.TextScaled = true
	htext.TextColor3 = Color3.fromRGB(255, 240, 210)
	htext.Text = "달고나"
	htext.Parent = hgui
	hgui.Parent = header
	-- 셔터 (내림: 입구를 덮음 / 올림: 윗부분에 말려 있음)
	local openH = B.height - 1.4
	local shutter = part(bm, "Shutter", Vector3.new(B.halfWidth * 2 - 0.8, openH, 0.25), cf * CFrame.new(0, base + openH / 2, B.front - 0.1), Color3.fromRGB(190, 196, 204), Enum.Material.DiamondPlate)
	shutter:SetAttribute("DownCF", shutter.CFrame)
	shutter:SetAttribute("UpCF", cf * CFrame.new(0, base + openH - 0.6, B.front - 0.1))
	-- 종이 (예전 틀 자리, 글씨 없음·늘 숨김)
	local paper = part(bm, "RentPaper", Vector3.new(3.2, 2.2, 0.05), cf * CFrame.new(2.5, base + 4.2, B.front - 0.3), Color3.fromRGB(252, 250, 240), Enum.Material.SmoothPlastic)
	local pgui = Instance.new("SurfaceGui")
	pgui.Face = Enum.NormalId.Front
	pgui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	pgui.PixelsPerStud = 60
	local ptext = Instance.new("TextLabel")
	ptext.Name = "Text"
	ptext.Size = UDim2.fromScale(1, 1)
	ptext.BackgroundTransparency = 1
	ptext.Font = Enum.Font.GothamBlack
	ptext.TextScaled = true
	ptext.TextColor3 = Color3.fromRGB(200, 40, 40)
	ptext.Text = ""
	ptext.Parent = pgui
	pgui.Parent = paper

	-- 노점 파라솔 (작업대 위)
	local PS = P.parasol
	local pcf = cf * CFrame.new(PS.pos)
	part(m, "ParasolPole", Vector3.new(0.3, PS.height, 0.3), pcf * CFrame.new(0, base + PS.height / 2, 0), Color3.fromRGB(240, 240, 240), Enum.Material.Metal)
	local canopy = part(m, "ParasolCanopy", Vector3.new(0.5, PS.radius * 2, PS.radius * 2), pcf * CFrame.new(0, base + PS.height, -PS.radius * 0.55) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(255, 120, 120), Enum.Material.Fabric)
	canopy.Shape = Enum.PartType.Cylinder

	-- 들어오는 자리 (스폰을 부지로 옮길 때 씀)
	part(m, "Entry", Vector3.new(4, 0.2, 4), cf * CFrame.new(P.entry or Vector3.new(0, 0, -12)) * CFrame.new(0, P.size.Y + 0.1, 0), FLOOR, Enum.Material.SmoothPlastic, {
		Transparency = 1,
		CanCollide = false,
	})

	Layout.tag(m)
	applyLayout(m, cf)
	m:SetAttribute("PlotCFrame", cf)
	-- 셔터: 편집 화면에서 옮긴 자리(내린 모습)를 기준으로 올림·내림 자리를 다시 계산 (2026-11-22 사용자 "철문 위치 옮겼으니 함께 이동")
	local sh = m:FindFirstChild("ShopBuilding") and m.ShopBuilding:FindFirstChild("Shutter")
	if sh then
		sh:SetAttribute("DownCF", sh.CFrame)
		sh:SetAttribute("ClosedH", sh.Size.Y)
		sh:SetAttribute("UpCF", sh.CFrame * CFrame.new(0, sh.Size.Y / 2 - 0.6, 0))
	end
	hi.Transparency = 1
	for _, c in ipairs(hi:GetChildren()) do
		if c:IsA("SurfaceGui") then
			c.Enabled = false
		end
	end
	m.Parent = parent
	-- 가게 3D 간판 글씨(OwnerName)가 있으면 그걸 가게 이름 간판으로 씀 (2026-11-23 사용자: 간판에 주인 닉네임)
	local ownerLabel = m:FindFirstChild("OwnerName", true)
	if site then
		ownerLabel = fitVillage(m, index, cf, site) -- 1258 마을: 간판 = Spots.Sign<i>
		if ownerLabel then
			ownerLabel.Text = EMPTY_TEXT
			label = ownerLabel
		end
	elseif ownerLabel and ownerLabel:IsA("TextLabel") then
		ownerLabel.Text = EMPTY_TEXT
		label = ownerLabel
	end
	return { model = m, owner = nil, cframe = cf, signLabel = label, index = index }
end

---------------------------------------------------------------- 손 작업대

-- 바닥 높이(Y)로 저장된 속성: 작업대를 올리면 같이 올려야 함 (WorkstationBuilder·StallDecor가 씀)
local Y_ATTRS = { "GrillTopY", "BottomY", "TopY" }
-- 틀: 꾸며진 작업대(ServerStorage.Assets.WorkstationTemplate, 없으면 공용 DalgonaWorkstation)를 서버 시작 때 복제해 둠.
-- WorkstationBuilder.build는 실행 중에 국자 광택 텍스처(SurfaceAppearance)를 못 써서 실패하므로 복제해 씀.
local template = nil

-- 작업대를 자리 표시로 옮김 (가게 안 HandStationInside, 없으면 HandStationSpot).
-- 높이 속성(Y_ATTRS)·알바생 국자 자리(Center)·알바생 미니미(Helper<n>)도 같이 옮김
local placeWorkstation
-- 1231 사용자 사진 47·48 ("뽑기 질문에서 엉뚱한 카메라, 회색 바닥·손님"): 주인이 만드는 중에 가게 상태가 바뀌면(성장)
-- 작업대가 노점↔가게 안으로 옮겨져, 제작 화면 카메라·달고나는 옛 자리에 남아 빈 바닥을 봄.
-- → 주인이 만드는 중(속성 Making)이면 옮기기를 미뤘다가 만들기가 끝나면 옮김
local function deferIfMaking(i)
	local plot = plots[i]
	local owner = plot and plot.owner
	if not (owner and owner.Parent and owner:GetAttribute("Making") == true) then
		return false
	end
	if not plot.placeWait then
		plot.placeWait = owner:GetAttributeChangedSignal("Making"):Connect(function()
			if owner:GetAttribute("Making") ~= true then
				plot.placeWait:Disconnect()
				plot.placeWait = nil
				placeWorkstation(i)
			end
		end)
	end
	return true
end

-- 가게 성장 시험(StoreGrowthService) 자리 (묶음 1235, 사용자 "1단계 손 제작대 크기 줄이기 / 2단계: 손제작대 위에 있는 도구들
-- 파라솔 있는 테이블 위로 옮기기. / 3단계,4단계,5단계에도 도구 배치"):
--   plot.growth = { cf = 자리 CFrame(앞 = -Z), floor = true(바닥에 작업대째) | nil(나무판 윗면에 도구만) }
--   나무판: 작업대 테이블 부품(TABLE_PARTS)은 숨기고(속성 HideTable → 클라 ViewScale이 줄인 동안만 안 보이게, 서버는 충돌만 끔),
--   테이블 윗면 = 나무판 윗면, 도구 가운데 = 나무판 가운데. ViewOrigin = 나무판 윗면 가운데라 1/2로 줄여도 판 위에 그대로.
--   제작 중(원래 크기)에는 테이블이 다시 보여서 제작 화면은 예전과 같음.
local TABLE_PARTS = { TableTop = true, TableTopLeft = true, TableTopRight = true, TableTopMid = true, TableLeg = true, HandTable = true, HandTableB = true }
PlotService.TABLE_PARTS = TABLE_PARTS

-- 작업대 기준 상자 (부품 하나, 작업대 기준점 공간)
local function boxIn(pv, d)
	local l = pv:ToObjectSpace(d.CFrame)
	local h = d.Size / 2
	local e = Vector3.new(
		math.abs(l.RightVector.X) * h.X + math.abs(l.UpVector.X) * h.Y + math.abs(l.LookVector.X) * h.Z,
		math.abs(l.RightVector.Y) * h.X + math.abs(l.UpVector.Y) * h.Y + math.abs(l.LookVector.Y) * h.Z,
		math.abs(l.RightVector.Z) * h.X + math.abs(l.UpVector.Z) * h.Y + math.abs(l.LookVector.Z) * h.Z
	)
	return l.Position - e, l.Position + e
end

-- 젓가락 통: 나무판 위에서는 판의 만드는 사람 쪽(+Z) 모서리에 걸어 둔 모양 (1236 사용자 "2단계 나무젓가락 테이블 위로 올린 거
-- 테이블에 걸어 놓은 것처럼"). 원래 자리(작업대 기준)는 속성 CupHome에 두고 되돌릴 때 씀. scale = 내 화면 비율(판 기준 크기 계산용)
local function placeCup(ws, g, scale)
	local cup = ws:FindFirstChild("ChopstickCup")
	if not (cup and cup:IsA("Model")) then
		return
	end
	local pv = ws:GetPivot()
	local home = cup:GetAttribute("CupHome")
	if not g then
		if typeof(home) == "CFrame" then
			cup:PivotTo(pv * home)
			cup:SetAttribute("CupHome", nil)
		end
		return
	end
	if typeof(home) ~= "CFrame" then
		home = pv:ToObjectSpace(cup:GetPivot())
		cup:SetAttribute("CupHome", home)
	end
	cup:PivotTo(pv * home)
	local top, zmin
	for _, d in ipairs(cup:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "CupStick" then
			local lo, hi = boxIn(pv, d)
			top = math.max(top or -math.huge, hi.Y)
			zmin = math.min(zmin or math.huge, lo.Z)
		end
	end
	if not top then
		return
	end
	local b = pv:ToObjectSpace(g.cf).Position -- 나무판 윗면 가운데 (작업대 기준)
	local depth = (typeof(g.size) == "Vector3" and g.size.Z > 0) and g.size.Z or 5
	local edge = b.Z + depth / 2 / scale
	local dz = edge + 0.06 / scale - zmin -- 통 안쪽 면이 판 모서리 바로 밖
	local dy = b.Y + 0.12 / scale - top -- 테두리가 판 윗면보다 조금 위 (걸린 모양)
	cup:PivotTo(pv * CFrame.new(0, dy, dz) * home)
end

-- 화로: 나무판에는 구멍이 없어 연탄 윗부분이 판 아래에 묻힘 → 올려서 연탄 윗부분이 판 위로 보이게 (1236 사용자 "연탄 화로 조금 더
-- 위로 올려서 연탄 윗부분까지 테이블 위로 보이도록"). WorkstationBuilder.lowerBrazier(국자·알바 국자·GrillTopY·연탄 BottomY 같이,
-- 클라 CameraRig 녹이기 화면도 BrazierDrop을 따름). 원래 내린 양은 속성 GrowDropHome
-- 1264 사용자 "연탄 화로 조금 더 올려서 연탄 보이도록": 0.9면 연탄이 타서 낮아지면(남은 양 0.5 아래) 윗면이 판 아래로 묻힘
--   → 2.1: 새 연탄 윗면 약 1.6 위, 다 탄 연탄(연탄2)도 약 0.3 위 (1264 시험 화면으로 확인)
local BRAZIER_RAISE = 2.1 -- 원래 크기 기준 (예전 0.9: 새 연탄 윗면이 테이블 윗면보다 약 0.4 위)
local function raiseBrazier(ws, on)
	local home = ws:GetAttribute("GrowDropHome")
	if on then
		if type(home) ~= "number" then
			home = ws:GetAttribute("BrazierDropBase") or ws:GetAttribute("BrazierDrop") or 0 -- 버너(1243)면 BrazierDrop은 버너 높이
			ws:SetAttribute("GrowDropHome", home)
		end
		WorkstationBuilder.lowerBrazier(ws, home - BRAZIER_RAISE)
	elseif type(home) == "number" then
		WorkstationBuilder.lowerBrazier(ws, home)
		ws:SetAttribute("GrowDropHome", nil)
	end
end

local function setCollide(c, hide)
	if hide then
		if c:GetAttribute("CollideWas") == nil then
			c:SetAttribute("CollideWas", c.CanCollide)
		end
		c.CanCollide = false
	elseif c:GetAttribute("CollideWas") ~= nil then
		c.CanCollide = c:GetAttribute("CollideWas")
		c:SetAttribute("CollideWas", nil)
	end
end

local function setTableHidden(ws, hide)
	for _, c in ipairs(ws:GetChildren()) do
		if c:IsA("BasePart") and TABLE_PARTS[c.Name] then
			setCollide(c, hide)
		end
	end
	-- 작업대 앞 진열 벤치·그 위 진열 81~86: 나무판 위에서는 화면에서 숨기므로(클라 ViewScale) 충돌도 끔 (1235 2차 시험: 보이지 않는 벽)
	local plotM = ws.Parent
	local list = {}
	local wb = plotM and plotM:FindFirstChild("WorkbenchDisplay")
	if wb then
		table.insert(list, wb)
	end
	local shelf = plotM and plotM:FindFirstChild("DisplayShelf")
	if shelf then
		for _, c in ipairs(shelf:GetChildren()) do
			local n = tonumber(c.Name:match("^%a+(%d+)$"))
			if n and n >= 81 and n <= 86 then
				table.insert(list, c)
			end
		end
	end
	for _, root in ipairs(list) do
		if root:IsA("BasePart") then
			setCollide(root, hide)
		end
		for _, d in ipairs(root:GetDescendants()) do
			if d:IsA("BasePart") then
				setCollide(d, hide)
			end
		end
	end
	ws:SetAttribute("HideTable", hide or nil)
end

-- 성장 자리에 놓을 작업대 기준점 (지금 작업대 모양 기준, 원래 크기)
local function growthPivot(ws, g)
	local pv = ws:GetPivot()
	local mn, mx
	local topY
	local handTop
	for _, d in ipairs(ws:GetDescendants()) do
		-- 젓가락 통은 나무판에서는 판 모서리에 걸어서(placeCup) 도구 크기·가운데 계산에서 뺌
		if d:IsA("BasePart") and d.Name ~= "GrowStand" and not d:FindFirstAncestor("Rug") and (g.floor or not d:FindFirstAncestor("ChopstickCup")) then
			local isTable = d.Parent == ws and TABLE_PARTS[d.Name]
			local c = pv:ToObjectSpace(d.CFrame)
			local h = d.Size / 2
			local e = Vector3.new(
				math.abs(c.RightVector.X) * h.X + math.abs(c.UpVector.X) * h.Y + math.abs(c.LookVector.X) * h.Z,
				math.abs(c.RightVector.Y) * h.X + math.abs(c.UpVector.Y) * h.Y + math.abs(c.LookVector.Y) * h.Z,
				math.abs(c.RightVector.Z) * h.X + math.abs(c.UpVector.Z) * h.Y + math.abs(c.LookVector.Z) * h.Z
			)
			-- 테이블 윗면: TableTop(서버에서는 투명할 수 있음) 없으면 보이는 몸통 HandTable 윗면 (1235 시험: 투명 TableTop을 빼서 2.25 떴음)
			if d.Name == "TableTop" and d.Parent == ws then
				topY = math.max(topY or -math.huge, c.Y + e.Y)
			elseif d.Name == "HandTable" and d.Parent == ws then
				handTop = c.Y + e.Y
			end
			if d.Transparency < 1 and (g.floor or not isTable) then
				local lo, hi = c.Position - e, c.Position + e
				mn = mn and mn:Min(lo) or lo
				mx = mx and mx:Max(hi) or hi
			end
		end
	end
	if not mn then
		return nil
	end
	local cx, cz = (mn.X + mx.X) / 2, (mn.Z + mx.Z) / 2
	local y = g.floor and mn.Y or (topY or handTop or mn.Y)
	return g.cf * CFrame.new(-cx, -y, -cz), mx - mn
end

-- 나무판 밑이 비어 있는 자리(2단계 파라솔 탁자)에서 판 아래로 나오는 화로 몸통을 가리는 나무 받침 (1235 2차 시험).
-- 작업대 안 부품이라 내 화면 1/2(ViewScale)로 같이 줄고, 원래 크기(제작 중)에는 테이블 몸통 안에 들어감
local function setStand(ws, g, scale)
	local old = ws:FindFirstChild("GrowStand")
	local brazier = ws:FindFirstChild("Brazier")
	if not (g and g.stand and g.ground and brazier) then
		if old then
			old:Destroy()
		end
		return
	end
	local pv = ws:GetPivot()
	local mn, mx
	for _, d in ipairs(brazier:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 1 then
			local l = pv:ToObjectSpace(d.CFrame)
			local h = d.Size / 2
			local e = Vector3.new(
				math.abs(l.RightVector.X) * h.X + math.abs(l.UpVector.X) * h.Y + math.abs(l.LookVector.X) * h.Z,
				math.abs(l.RightVector.Y) * h.X + math.abs(l.UpVector.Y) * h.Y + math.abs(l.LookVector.Y) * h.Z,
				math.abs(l.RightVector.Z) * h.X + math.abs(l.UpVector.Z) * h.Y + math.abs(l.LookVector.Z) * h.Z
			)
			mn = mn and mn:Min(l.Position - e) or l.Position - e
			mx = mx and mx:Max(l.Position + e) or l.Position + e
		end
	end
	if not mn then
		return
	end
	-- 원래 크기 기준 높이: 판 윗면 = ViewOrigin, 땅 = ViewOrigin - (판 높이) / 비율
	local topL = pv:PointToObjectSpace(g.cf.Position).Y
	local groundL = topL - (g.cf.Position.Y - g.ground) / scale
	local thick = (g.thick or 0.5) / scale
	local y0, y1 = groundL, topL - thick
	if y1 - y0 < 0.1 or mn.Y >= y1 then
		if old then
			old:Destroy()
		end
		return
	end
	local stand = old or Instance.new("Part")
	stand.Name = "GrowStand"
	stand.Anchored = true
	stand.CanCollide = false
	stand.CanTouch = false
	stand.CanQuery = false
	stand.Material = Enum.Material.Wood
	stand.Color = Color3.fromRGB(196, 128, 72)
	local pad = 0.3 / scale
	stand.Size = Vector3.new(mx.X - mn.X + pad, y1 - y0, mx.Z - mn.Z + pad)
	stand.CFrame = pv * CFrame.new((mn.X + mx.X) / 2, (y0 + y1) / 2, (mn.Z + mx.Z) / 2)
	stand.Parent = ws
end

-- 나무판 자리 맞춤 (젓가락 통·화로·2단계 받침). g = 나무판 자리(바닥·원래 자리면 nil → 되돌림)
local function fitBoard(ws, g, scale)
	placeCup(ws, g, scale or 0.5)
	raiseBrazier(ws, g ~= nil)
	setStand(ws, g, scale or 0.5)
end

function placeWorkstation(i, first)
	if not first and deferIfMaking(i) then
		return
	end
	local plot = plots[i]
	local ws = plot and plot.model:FindFirstChild("Workstation")
	local rel = ws and ws:GetAttribute("SpotRel")
	if typeof(rel) ~= "CFrame" then
		return
	end
	local new, toolSize
	-- 리어카 출장(1244, CartService) 중이면 출장 장소 리어카 옆이 먼저 (= 휴대 화로). 성장 시험 자리는 그대로 두고 돌아오면 다시 씀
	local g = plot.trip or plot.growth
	if g then
		new, toolSize = growthPivot(ws, g)
	end
	local scale = nil
	local boardG = nil -- 나무판 자리 (2~5단계)
	if new then
		boardG = not g.floor and g or nil
		setTableHidden(ws, not g.floor)
		-- 도구 전체가 나무판 폭·깊이에 들어가게 0.5보다 조금 줄임 (1235 2차 시험: 양쪽 0.2씩 넘침). 제작 중에는 원래 크기
		if not g.floor and typeof(g.size) == "Vector3" and toolSize then
			local fx = (g.size.X - 0.3) / math.max(toolSize.X, 0.1)
			local fz = (g.size.Z - 0.3) / math.max(toolSize.Z, 0.1)
			local s = math.min(0.5, fx, fz)
			if s < 0.5 - 1e-3 then
				scale = math.max(s, 0.38)
			end
		end
		ws:SetAttribute("ViewScaleWant", scale)
		ws:SetAttribute("AtInside", false)
		ws:SetAttribute("ViewOrigin", g.cf.Position)
	else
		setTableHidden(ws, false)
		ws:SetAttribute("ViewScaleWant", nil)
		local spotPart = plot.model:FindFirstChild("HandStationInside") or plot.model:FindFirstChild("HandStationSpot")
		if not spotPart then
			return
		end
		local target = CFrame.new(spotPart.Position - spotPart.CFrame.UpVector * (spotPart.Size.Y / 2)) * spotPart.CFrame.Rotation
		-- 내 화면 크기 줄이기(클라이언트 Making/ViewScale)가 쓰는 값: 가게 안 자리인지, 작업대 바닥 가운데(원래 크기 기준)
		ws:SetAttribute("AtInside", spotPart.Name == "HandStationInside")
		ws:SetAttribute("ViewOrigin", target.Position)
		new = target * rel
	end
	local old = ws:GetPivot()
	if (new.Position - old.Position).Magnitude < 1e-3 and new.LookVector:Dot(old.LookVector) > 0.99999 then
		fitBoard(ws, boardG, scale)
		return
	end
	local delta = new * old:Inverse()
	local dy = new.Y - old.Y
	ws:PivotTo(new)
	for _, d in ipairs(ws:GetDescendants()) do
		for _, name in ipairs(Y_ATTRS) do
			local v = d:GetAttribute(name)
			if type(v) == "number" then
				d:SetAttribute(name, v + dy)
			end
		end
		local ctr = d:GetAttribute("Center")
		if typeof(ctr) == "Vector3" then
			d:SetAttribute("Center", delta * ctr)
		end
	end
	-- 출장 장소로 가고 올 때는 알바생 미니미를 안 옮김 (가게에 남아 일함)
	local tripMove = plot.trip ~= nil or plot.tripMoved == true
	plot.tripMoved = plot.trip ~= nil
	for _, h in ipairs((first or tripMove) and {} or plot.model:GetChildren()) do
		if h:IsA("Model") and (h.Name:match("^Helper%d+$") or h.Name:match("^Helper_idle")) then -- 화로 알바·대기 알바 (D34)
			h:PivotTo(delta * h:GetPivot())
		end
	end
	fitBoard(ws, boardG, scale)
end

local function buildWorkstation(i, player)
	local plot = plots[i]
	local old = plot.model:FindFirstChild("Workstation")
	if old then
		old:Destroy()
	end
	local ok, ws = pcall(function()
		-- 원래 자리(공용 작업대와 같은 좌표)의 복제를 옮김. 틀이 없으면(공용 작업대가 없을 때) 새로 만듦
		local w
		if template then
			w = template:Clone()
			w.Name = "Workstation"
			-- 저장된 틀의 버튼 거리(예전 14)를 설정 값으로 (G.PromptDistance, 2026-11-24 사용자 "가구 더 가까이 가야 뜨게")
			for _, pr in ipairs(w:GetDescendants()) do
				if pr:IsA("ProximityPrompt") then
					pr.MaxActivationDistance = G.PromptDistance or 6
				end
			end
			w:SetAttribute("OwnerUserId", player.UserId)
			w:SetAttribute("PlotIndex", i)
			w.Parent = plot.model
			StallDecor.watchOwners(w) -- 식탁보: 이 가게 주인 것만
		else
			w = WorkstationBuilder.build(plot.model)
			w.Name = "Workstation"
			w:SetAttribute("OwnerUserId", player.UserId)
			w:SetAttribute("PlotIndex", i)
			StallDecor.dress(w)
		end
		return w
	end)
	if not ok then
		warn("[Plot] workstation build failed", ws)
		return nil
	end
	-- 장식용 계단 진열대는 뺌 (진짜 진열대가 옆에 있음, 2026-11-21)
	if P.removeDecorDisplay then
		local decor = ws:FindFirstChild("Stage1Decor")
		if decor then
			for _, d in ipairs(decor:GetDescendants()) do
				if d:IsA("BasePart") and d.Name:sub(1, 4) == "Show" then
					d:Destroy()
				end
			end
		end
	end
	-- 180° 돌림: 주인이 작업대 뒤(건물 쪽)에서 간판을 보고 만듦, 간판에서 보면 화로가 오른쪽 (2026-11-21)
	if (P.workstationTurn or 0) ~= 0 then
		ws:PivotTo(ws:GetPivot() * CFrame.Angles(0, math.rad(P.workstationTurn), 0))
	end
	-- 꾸미기까지 포함한 크기(러그 빼고)의 가운데를 자리 표시 가운데에 맞춤 (2026-11-22 사용자가 편집 화면에서 자리를 옮김).
	-- 자리 = HandStationInside(가게 안, 없으면 HandStationSpot): placeWorkstation
	local mn, mx = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, d in ipairs(ws:GetDescendants()) do
		if d:IsA("BasePart") and not d:FindFirstAncestor("Rug") then
			mn = mn:Min(d.Position - d.Size / 2)
			mx = mx:Max(d.Position + d.Size / 2)
		end
	end
	local c = (mn + mx) / 2
	-- 틀 바닥 = y 0, 방향 = 자리 표시 기본 방향(부지 방향에서 90° 돈 것).
	-- 2026-11-30 (묶음 1212): 틀(WorkstationLayout)은 1번 가게 자리에 그 가게 방향으로 그려 둔 것이라 기준 방향은 1번 가게 것.
	-- 예전엔 이 가게(plot.cframe) 방향을 써서 모든 가게 작업대가 세계 기준 같은 방향이 됨 → 북쪽 줄(앞이 -Z)은 앞뒤가 뒤집혔음
	-- 높이 기준 = 틀의 가장 낮은 부품 바닥(러그 빼고): 1211 편집 화면 1/2 틀은 피벗(y 0.4)보다 다리가 0.45 높게 놓여 있어
	-- 원래 크기로 되돌리면 0.9 떠서 노점 작업대가 공중에 떠 보였음 (묶음 1212 시험). 이제 다리 끝이 자리 표시 바닥에 닿음
	local f0 = CFrame.new(c.X, mn.Y, c.Z) * templatePlotRotation() * CFrame.Angles(0, math.pi * 0.5, 0)
	ws:SetAttribute("SpotRel", f0:ToObjectSpace(ws:GetPivot()))
	placeWorkstation(i, true) -- 처음 놓기 (알바생 미니미는 아직 없음)
	WorkstationBuilder.setCoal(ws, 1) -- 연탄은 작업대마다 (CoalLeft)
	WorkstationBuilder.watchLadles(ws) -- 국자 자리(Center 속성)를 옮긴 뒤 계산
	-- 바닥 표시는 숨김 (진짜 작업대가 있음)
	local spot = plot.model:FindFirstChild("HandStationSpot")
	if spot then
		spot.Transparency = 1
		for _, c in ipairs(spot:GetChildren()) do
			if c:IsA("SurfaceGui") then
				c.Enabled = false
			end
		end
	end
	return ws
end

local function clearWorkstation(i)
	local plot = plots[i]
	local ws = plot.model:FindFirstChild("Workstation")
	if ws then
		ws:Destroy()
	end
	hideSpotPlate(plot.model) -- 빈 가게에도 안 보임 (2026-11-24)
end

-- 가게 모습: 1263부터 월세·임대가 없어 주인이 있으면 늘 열림 (셔터 올림), 빈 부지면 셔터 내림
function PlotService.setShopState(i, ownerName)
	local plot = plots[i]
	if not plot then
		return
	end
	local bm = plot.model:FindFirstChild("ShopBuilding")
	if not bm then
		return
	end
	if plot.model:GetAttribute("Village") then
		bm = Instance.new("Folder") -- 1258 마을: 골목 가게 몸체(셔터·종이·간판판)는 숨겨 둠
	end
	local open = ownerName ~= nil
	local shutter = bm:FindFirstChild("Shutter")
	if shutter then
		local target = shutter:GetAttribute(open and "UpCF" or "DownCF")
		if target then
			shutter.CFrame = target
		end
		shutter.Size = Vector3.new(shutter.Size.X, open and 1.2 or (shutter:GetAttribute("ClosedH") or (P.building.height - 1.4)), shutter.Size.Z)
	end
	local paper = bm:FindFirstChild("RentPaper") -- 예전 "임대 문의" 종이: 늘 숨김
	if paper then
		paper.Transparency = 1
		local sg = paper:FindFirstChildOfClass("SurfaceGui")
		if sg then
			sg.Enabled = false
		end
	end
	local header = bm:FindFirstChild("Header")
	if header then
		header.SurfaceGui.Text.Text = "달고나 가게"
	end
	placeWorkstation(i)
	if ownerName then
		plot.signLabel.Text = ownerName .. "의 달고나 가게"
	end
end

local function setOwner(i, player)
	local plot = plots[i]
	plot.owner = player
	plot.model:SetAttribute("OwnerUserId", player and player.UserId or 0)
	plot.model:SetAttribute("OwnerName", player and player.DisplayName or "")
	plot.signLabel.Text = player and (player.DisplayName .. "의 달고나 가게") or EMPTY_TEXT
end

-- i번 부지 입구에 서는 CFrame (발밑 + 3, 가게를 봄). 입구가 없으면 nil
local function entryCF(i)
	local entry = plots[i] and plots[i].model:FindFirstChild("Entry")
	if not entry then
		return nil
	end
	local pos = entry.Position + Vector3.new(0, 3, 0)
	if entry:GetAttribute("Facing") then
		-- 1258 마을: 입구 부품이 보는 쪽(LookVector, 가게 쪽)을 봄
		local look = Vector3.new(entry.CFrame.LookVector.X, 0, entry.CFrame.LookVector.Z)
		return CFrame.lookAt(pos, pos + (look.Magnitude > 1e-3 and look.Unit or Vector3.zAxis))
	end
	return CFrame.lookAt(pos, pos + (entry.Position - plots[i].model.Floor.Position).Unit * -1)
end

-- 1300 사용자 "사람들 스폰 위치 각자 자기 부지 앞에서 스폰되게": 부지마다 안 보이는 SpawnLocation을 입구에 두고
-- 주인의 RespawnLocation으로 정함 → 처음 들어올 때·쓰러져 다시 날 때 공용 스폰을 거치지 않고 바로 부지 앞에서 나타남.
-- RespawnLocation은 팀이 없으면 Neutral 스폰만 받아 줌(Neutral = false면 무시하고 공용 스폰에서 남, 1300 Play로 확인).
-- 그래서 Neutral = true이고, 남의 부지 스폰에 무작위로 나지 않게 부지 없는 사람은 RespawnLocation = 공용 스폰 (onAdded)
local function ownSpawn(i)
	local plot = plots[i]
	local cf = entryCF(i)
	if not (plot and cf) then
		return nil
	end
	local sp = plot.spawn
	if not (sp and sp.Parent) then
		sp = Instance.new("SpawnLocation")
		sp.Name = "OwnerSpawn"
		sp.Size = Vector3.new(4, 0.2, 4)
		sp.Anchored = true
		sp.CanCollide = false
		sp.CanTouch = false
		sp.CanQuery = false
		sp.CastShadow = false
		sp.Transparency = 1
		sp.Neutral = true
		sp.AllowTeamChangeOnTouch = false
		sp.Duration = 0 -- 나타날 때 보호막(ForceField) 없음
		sp.Parent = plot.model
		plot.spawn = sp
	end
	-- 입구 바닥 높이에 놓음 (cf는 발밑 + 3)
	sp.CFrame = cf * CFrame.new(0, -3 + sp.Size.Y / 2, 0)
	return sp
end

local function teleport(player, i)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local cf = entryCF(i)
	if not (root and cf) then
		return
	end
	-- 스트리밍(반경 256): 마을은 골목·스폰에서 멀어 도착 자리 둘레를 먼저 받게 함 (1258)
	pcall(function()
		player:RequestStreamAroundAsync(cf.Position, 5)
	end)
	if char.Parent and root.Parent then
		char:PivotTo(cf)
	end
end

-- 빈 부지 배정 (이미 있으면 그 번호). 꽉 차면 nil
function PlotService.assign(player)
	if byPlayer[player] then
		return byPlayer[player]
	end
	for i, plot in ipairs(plots) do
		if not plot.owner then
			byPlayer[player] = i
			setOwner(i, player)
			if typeof(player) == "Instance" then
				player:SetAttribute("PlotIndex", i)
				if P.buildWorkstation then
					buildWorkstation(i, player)
				end
			end
			print(string.format("[Plot] %s -> Plot%d", player.Name, i))
			return i
		end
	end
	warn("[Plot] no free plot for", player.Name)
	return nil
end

function PlotService.release(player)
	local i = byPlayer[player]
	if not i then
		return
	end
	byPlayer[player] = nil
	plots[i].growth = nil
	plots[i].trip = nil
	plots[i].tripMoved = nil
	setOwner(i, nil)
	clearWorkstation(i)
	PlotService.setShopState(i, nil)
	print(string.format("[Plot] %s released Plot%d", player.Name, i))
end

-- 가게 성장 시험 자리로 손 작업대를 옮김 (1235, StoreGrowthService). place = { cf, floor } 또는 nil(원래 가게 자리로).
-- 가게 부지를 아직 안 받았으면 false (StoreGrowth가 다시 부름). 만드는 중이면 끝난 뒤 옮김 (deferIfMaking)
function PlotService.setGrowthPlace(player, place)
	local i = byPlayer[player]
	if not i then
		return false
	end
	plots[i].growth = place
	placeWorkstation(i)
	return true
end

-- 리어카 출장 장소로 손 작업대를 옮김 (1244, CartService). place = { cf = 바닥 가운데 CFrame(앞 = -Z), floor = true } 또는 nil(가게로).
-- 만드는 중이면 끝난 뒤 옮김 (deferIfMaking). 부지가 없으면 false
function PlotService.setTripPlace(player, place)
	local i = byPlayer[player]
	if not i then
		return false
	end
	plots[i].trip = place
	placeWorkstation(i)
	return true
end

-- 가게 입구로 순간이동 (출장에서 돌아올 때, 1244)
function PlotService.teleportHome(player)
	local i = byPlayer[player]
	if i then
		teleport(player, i)
	end
end

-- 그 플레이어 가게의 손 작업대 (없으면 nil)
function PlotService.workstation(player)
	local i = byPlayer[player]
	return i and plots[i].model:FindFirstChild("Workstation") or nil
end

function PlotService.get(player)
	local i = byPlayer[player]
	return i and plots[i] or nil, i
end

-- 편집 화면 도구(tools/studio/edit_preview.lua)용: 플레이어 없이 i번 가게에 작업대를 게임과 같은 자리로 세워 봄
-- (편집 화면의 작업대 틀 WorkstationLayout을 그 자리에 겹쳐 놓으려고). 게임 중에는 안 씀
function PlotService.previewWorkstation(i)
	if not plots[i] then
		return nil
	end
	local ws = buildWorkstation(i, { UserId = 0, Name = "미리보기" })
	return ws
end

-- 번호로 부지 { model, owner, cframe, signLabel }
function PlotService.plotAt(i)
	return plots[i]
end

function PlotService.init(opts)
	notify = opts and opts.notify
	-- 틀: ServerStorage.Assets.WorkstationTemplate(공용 작업대를 없앤 뒤, U8) → 없으면 스폰 앞 공용 작업대
	local assets = game:GetService("ServerStorage"):FindFirstChild("Assets")
	local shared = (assets and assets:FindFirstChild("WorkstationTemplate")) or workspace:FindFirstChild("DalgonaWorkstation")
	if shared and P.buildWorkstation then
		template = shared:Clone()
		for _, c in ipairs(template:GetChildren()) do
			if c.Name:sub(1, 11) == "HelperLadle" then
				c:Destroy() -- 알바생 국자는 옮긴 뒤 LadleCount로 다시 만듦
			end
		end
		template:SetAttribute("LadleCount", 1)
	end
	local folder = workspace:FindFirstChild("ShopPlots")
	if folder then
		folder:Destroy() -- 서버가 새로 만든다 (Studio에 남은 것 정리)
	end
	folder = Instance.new("Folder")
	folder.Name = "ShopPlots"
	folder.Parent = workspace
	layoutTemplate = findLayoutTemplate()
	if layoutTemplate then
		print("[Plot] 편집 화면에서 고친 부지 틀(PlotLayout)을 씀")
	end
	for i = 1, P.count do
		plots[i] = buildPlot(i, folder)
		hideSpotPlate(plots[i].model)
	end
	-- 편집 화면에서 가게 틀(PlotLayout) 옆에 놓은 보기용 모델 (2026-11-23 사용자 "1번 가게 옆으로"):
	-- Workspace 바로 아래 Model에 속성 FollowPlot = 가게 번호가 있으면, 틀과의 자리 관계 그대로 그 가게 옆으로 옮김
	if layoutTemplate then
		for _, c in ipairs(workspace:GetChildren()) do
			local n = c:IsA("Model") and c:GetAttribute("FollowPlot")
			if type(n) == "number" and plots[n] then
				c:PivotTo(plots[n].cframe * layoutTemplate.cf:ToObjectSpace(c:GetPivot()))
			end
		end
	end

	local function onAdded(player)
		local i = PlotService.assign(player)
		if not i then
			-- 6칸이 다 참: 공용 스폰(마을 입구)에서 남. 부지 스폰이 Neutral이라 무작위로 남의 부지에 나지 않게 고정 (1300)
			local common = workspace:FindFirstChild("SpawnLocation")
			if common and common:IsA("SpawnLocation") then
				player.RespawnLocation = common
			end
		elseif P.teleportOnSpawn then
			player.RespawnLocation = ownSpawn(i)
			-- 예비: 스폰 자리가 없었거나 캐릭터가 배정 전에 이미 생겼으면 순간이동.
			-- 출장 중(OnTrip)에 다시 나면 CartService가 출장 자리로 옮기므로 건드리지 않음 (1300)
			local function settle(char)
				task.wait(0.2)
				if player.Parent == nil or player.Character ~= char or player:GetAttribute("OnTrip") ~= nil then
					return
				end
				local root = char:FindFirstChild("HumanoidRootPart")
				local cf = entryCF(i)
				if root and cf and (root.Position - cf.Position).Magnitude > 12 then
					teleport(player, i)
				end
			end
			player.CharacterAdded:Connect(settle)
			if player.Character then
				task.spawn(settle, player.Character)
			end
		end
	end
	Players.PlayerAdded:Connect(onAdded)
	for _, p in ipairs(Players:GetPlayers()) do
		onAdded(p)
	end
	Players.PlayerRemoving:Connect(PlotService.release)
end

return PlotService
