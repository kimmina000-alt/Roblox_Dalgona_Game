-- D47 대량 납품 — 출고장 상자 더미 · [출고!] 버튼 · 출고 연출 (클라이언트, 2026-12-01 묶음 1201)
-- 기획: docs/GAME_DESIGN_DOCUMENT.md D47 "출고 연출" (약 10초, 건너뛰기 가능).
--   ① 25개마다 출고장에 상자 하나 쌓임 (테이프 소리, 상자 앞에 도안 스티커 DalgonaLook)
--   ② 주문이 다 차면 상자 더미 위 [출고!] (주인 화면에만)
--   ③ 출고: 공장 뒷벽 셔터가 덜컹이며 말려 올라감 → 파스텔 트럭이 뒷길에서 삑삑 후진해 셔터 앞에 섬 → 짐칸 문 열림
--      → 상자가 롤러 타고 짐칸으로 (최대 8개만 그림) + ⑤ 포장 알바 미니미(없으면 내 캐릭터 모습)가 2~3개 들어 싣기
--      → 문 닫히고 빵빵 → 트럭 떠남 → 셔터 내림 → (주인) 코인이 HUD로 날아감
--   다른 플레이어도 근처면 그 공장 트럭이 보임. 트럭·롤러는 출고 때만 만들고 끝나면 지움.
--
-- 서버와 약속 (저장·부지 세션이 보냄, 이름이 다르면 여기 위쪽 값만 바꾸면 됨):
--   workspace.Factories.Factory<i> 속성
--     DeliveryBoxes (number) = 지금 찬 납품 상자 수 (25개 = 1상자) → 출고장 더미
--     DeliveryShape (string) = 지금 주문 도안 id → 상자 스티커
--     DeliveryReady (bool)   = 주문이 다 참 → 주인 화면에 [출고!]
--   Remotes.DeliveryAction (RemoteFunction) :InvokeServer("ship") → { ok, reason }   (버튼)
--   Remotes.DeliveryShipped (RemoteEvent)  서버 → 모든 클라이언트: (plotIndex, { boxes, shape, coins, owner = UserId })
--
-- 3D (3D 세션, 오기 전에는 Part 임시 모양): ReplicatedStorage.Assets.Delivery
--   Truck (Model, 피벗 = 바닥 가운데, 앞 = -Z, 짐칸 문 = 뒤 +Z 쪽 부품 이름 "CargoDoor"(위쪽 경첩)),
--   Box (Model 또는 BasePart, 피벗 = 가운데, 한 변 약 1.6), Shutter는 공장 건물 안 부품 이름에 "Shutter"가 들어간 것(있으면 그걸 올림)
-- 공장 부지 기준: FactoryLot 속성 LotCFrame (-Z = 가게 뒷문 쪽, +Z = 먼 끝 = 뒷벽). 뒷벽 위치는 공장 건물 크기로 잼.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DalgonaLook = require(Shared:WaitForChild("DalgonaLook"))
local UI = require(Shared:WaitForChild("UiStyle"))
local Config = require(Shared:WaitForChild("DalgonaConfig"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local A = { -- 서버 약속 이름
	boxes = "DeliveryBoxes",
	shape = "DeliveryShape",
	ready = "DeliveryReady",
	action = "DeliveryAction",
	shipped = "DeliveryShipped",
}
local VIEW_DIST = 260 -- 이보다 먼 공장의 출고는 안 그림 (폰 성능)
local PILE_MAX = 12 -- 출고장 더미에 그리는 상자 수 최대
local FX_BOXES = 8 -- 연출에서 롤러에 태우는 상자 수 최대
local BOX = 1.6 -- 상자 한 변
local SHUTTER_W, SHUTTER_H = 8, 6.5
local LOT_HALF_D = 22 -- FactoryDisplay LOT_D / 2

local C = {
	card = Color3.fromRGB(196, 150, 98),
	tape = Color3.fromRGB(226, 200, 150),
	shutter = Color3.fromRGB(176, 182, 190),
	mint = Color3.fromRGB(152, 226, 204),
	pink = Color3.fromRGB(255, 182, 206),
	cream = Color3.fromRGB(255, 247, 232),
	tire = Color3.fromRGB(52, 50, 56),
	glass = Color3.fromRGB(186, 222, 240),
	roller = Color3.fromRGB(150, 156, 164),
	frame = Color3.fromRGB(110, 116, 126),
}

-- 소리: 납품 전용 소리가 정해지면 DalgonaConfig.Sounds에 deliveryShutter·deliveryBeep·deliveryHorn·deliveryEngine·deliveryTape를 넣으면 그걸 씀.
-- 없으면 지금 있는 소리로 대신 (셔터 = 금속 땡을 낮게 여러 번, 테이프 = 종이 찢기, 삑 = 뽁을 높게, 빵 = 땡을 낮게 두 번)
local SND = {
	shutter = { "deliveryShutter", "metalClink", 0.55 },
	beep = { "deliveryBeep", "pop", 2.2 },
	horn = { "deliveryHorn", "metalClink", 0.45 },
	engine = { "deliveryEngine", nil, 1 },
	tape = { "deliveryTape", "paperTear", 1.25 },
	thump = { "deliveryThump", "factoryBox", 1 },
}
local function sound(key, at, volume, speed)
	local def = SND[key]
	local id = def and (Config.Sounds[def[1]] or (def[2] and Config.Sounds[def[2]]))
	if not id or id == "" then
		return
	end
	local holder = Instance.new("Part")
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = Vector3.new(0.2, 0.2, 0.2)
	holder.CFrame = CFrame.new(at)
	holder.Parent = workspace
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.6
	s.PlaybackSpeed = (Config.Sounds[def[1]] and 1 or def[3]) * (speed or 1) * (0.95 + math.random() * 0.1)
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 10
	s.RollOffMaxDistance = 120
	s.Parent = holder
	s:Play()
	task.delay(4, function()
		holder:Destroy()
	end)
end

local function part(parent, name, size, cf, color, mat, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props or {}) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

-- 내 화면에만 있는 납품 물건들 (공장마다 폴더)
local localRoot = Instance.new("Folder")
localRoot.Name = "DeliveryLocal"
localRoot.Parent = workspace

local function assets()
	local a = ReplicatedStorage:FindFirstChild("Assets")
	return a and a:FindFirstChild("Delivery")
end

---------------------------------------------------------------- 공장 자리 재기

-- 공장 번호 → 부지·건물·기준 CFrame·뒷벽 z (부지 기준)
local function siteOf(i)
	local plots = workspace:FindFirstChild("ShopPlots")
	local plot = plots and plots:FindFirstChild("Plot" .. i)
	local lot = plot and plot:FindFirstChild("FactoryLot")
	local b = lot and lot:FindFirstChild("Building")
	local L = lot and lot:GetAttribute("LotCFrame")
	if not (b and typeof(L) == "CFrame") then
		return nil
	end
	-- 뒷벽 = 건물 상자의 부지 +Z 쪽 끝 (모서리 8개를 부지 기준으로)
	local cf, size = b:GetBoundingBox()
	local back = -math.huge
	for _, sx in ipairs({ -1, 1 }) do
		for _, sy in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				local p = L:PointToObjectSpace((cf * CFrame.new(size.X / 2 * sx, size.Y / 2 * sy, size.Z / 2 * sz)).Position)
				back = math.max(back, p.Z)
			end
		end
	end
	back = math.clamp(back, 4, LOT_HALF_D + 2)
	return { plot = plot, lot = lot, building = b, L = L, back = back }
end

local function factoryIndex(fac)
	return tonumber(fac.Name:match("%d+"))
end

---------------------------------------------------------------- 상자

local function makeBox(parent, shape, cf)
	local src = assets() and assets():FindFirstChild("Box")
	local box
	if src then
		local c = src:Clone()
		if c:IsA("BasePart") then
			-- 부품 하나짜리 에셋도 스티커와 같이 움직이게 모델로 감쌈
			box = Instance.new("Model")
			c.Parent = box
			box.PrimaryPart = c
		else
			box = c
		end
		for _, d in ipairs(box:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
			end
		end
		box:PivotTo(CFrame.new()) -- 스티커를 상자 기준(원점)으로 붙이려고
	else
		box = Instance.new("Model")
		local body = part(box, "Body", Vector3.new(BOX, BOX * 0.8, BOX), CFrame.new(), C.card, Enum.Material.Cardboard)
		part(box, "Tape", Vector3.new(BOX * 0.22, 0.03, BOX * 1.01), CFrame.new(0, BOX * 0.4 + 0.01, 0), C.tape, Enum.Material.SmoothPlastic)
		box.PrimaryPart = body
	end
	box.Name = "DeliveryBox"
	-- 앞(-Z)에 도안 스티커 (세운 달고나 그림, 막대 없음)
	if shape and shape ~= "" then
		local ok, look = pcall(DalgonaLook.build, { s = shape, g = "Good" }, { diameter = BOX * 0.5, upright = true, stick = false })
		if ok and look then
			look.Name = "Sticker"
			for _, d in ipairs(look:GetDescendants()) do
				if d:IsA("BasePart") then
					d.CastShadow = false
				end
			end
			look:PivotTo(CFrame.new(0, 0, -BOX / 2 - 0.02) * CFrame.Angles(0, math.pi, 0))
			look.Parent = box
		end
	end
	box.Parent = parent
	box:PivotTo(cf)
	return box
end

---------------------------------------------------------------- 출고장 더미 + [출고!]

local sites = {} -- [fac] = { folder, pile = {boxes}, shown, button, site }

local function pileSpot(site, k)
	-- 뒷벽 안쪽, 셔터 오른쪽(부지 +X)에 3칸 × 2줄 × 2층
	local col = (k - 1) % 3
	local row = math.floor((k - 1) / 3) % 2
	local layer = math.floor((k - 1) / 6)
	local x = 6 + col * (BOX + 0.15)
	local z = site.back - 2.2 - row * (BOX + 0.15)
	local y = BOX * 0.4 + layer * BOX * 0.8
	return site.L * CFrame.new(x, y, z)
end

local function shipButton(rec, fac, show)
	if not show then
		if rec.button then
			rec.button:Destroy()
			rec.button = nil
		end
		return
	end
	if rec.button or not rec.site then
		return
	end
	local anchor = part(rec.folder, "ShipAnchor", Vector3.new(0.2, 0.2, 0.2), pileSpot(rec.site, 2) * CFrame.new(0, BOX * 2.4, 0), Color3.new(1, 1, 1), nil, { Transparency = 1 })
	-- AlwaysOnTop = true 판은 이 게임 화면에 안 그려짐 (PromptStyle 2026-11-26) → false + 위로 띄움
	local bb = UI.new("BillboardGui", { Name = "ShipButton", Adornee = anchor, AlwaysOnTop = false, LightInfluence = 0, Active = true, MaxDistance = 60, Size = UDim2.fromOffset(150, 58), Parent = playerGui })
	local btn = UI.button({ Name = "Ship", Text = "출고!", Color = UI.C.green, Size = UDim2.fromScale(1, 1), TextSize = 26, Parent = bb })
	local label = btn:FindFirstChild("Label", true)
	btn.Activated:Connect(function()
		local rf = Remotes:FindFirstChild(A.action)
		if not rf then
			return
		end
		label.Text = "…"
		local ok, r = pcall(function()
			return rf:InvokeServer("ship")
		end)
		if not (ok and type(r) == "table" and r.ok) then
			label.Text = "출고!"
		end
	end)
	rec.button = bb
	bb.Destroying:Once(function()
		anchor:Destroy()
	end)
end

local shutterOf -- 아래 "출고 연출 부품"에서 정의

local function syncPile(fac)
	local rec = sites[fac]
	if not rec then
		rec = { pile = {}, shown = nil } -- shown nil = 처음 그림 (들어왔을 때 이미 있던 상자는 소리 없이)
		rec.folder = Instance.new("Folder")
		rec.folder.Name = fac.Name
		rec.folder.Parent = localRoot
		sites[fac] = rec
	end
	local i = factoryIndex(fac)
	rec.site = i and siteOf(i)
	local want = math.clamp(math.floor(tonumber(fac:GetAttribute(A.boxes)) or 0), 0, 999)
	local draw = rec.site and math.min(want, PILE_MAX) or 0
	local shape = fac:GetAttribute(A.shape)
	-- 늘어남: 하나씩 위에서 톡 떨어지며 테이프 소리 (한꺼번에 많이 늘면 마지막 것만 소리)
	while #rec.pile < draw do
		local k = #rec.pile + 1
		local cf = pileSpot(rec.site, k)
		local box = makeBox(rec.folder, shape, cf * CFrame.new(0, 1.2, 0))
		table.insert(rec.pile, box)
		if rec.shown and want > rec.shown and k == draw then
			sound("tape", cf.Position, 0.5)
			task.delay(0.35, function()
				sound("thump", cf.Position, 0.45)
			end)
		end
		task.spawn(function()
			for t = 1, 8 do
				if not box.Parent then
					return
				end
				box:PivotTo(cf * CFrame.new(0, 1.2 * (1 - t / 8) ^ 2, 0))
				task.wait(0.025)
			end
		end)
	end
	while #rec.pile > draw do
		table.remove(rec.pile):Destroy()
	end
	rec.shown = want
	-- 닫힌 셔터는 늘 보이게 (임시 셔터면 공장 건물이 있을 때 만들어 둠)
	if rec.site and fac:GetAttribute("Unlocked") ~= false then
		pcall(shutterOf, rec)
	end
	local mine = fac:GetAttribute("OwnerUserId") == player.UserId
	shipButton(rec, fac, mine and fac:GetAttribute(A.ready) == true and rec.site ~= nil and not rec.playing)
end

---------------------------------------------------------------- 출고 연출 부품

-- 셔터: 공장 건물에 "Shutter"가 들어간 부품이 있으면 그걸 올리고, 없으면 임시 셔터(가로 판 여러 장)를 내 화면에 만듦
function shutterOf(rec)
	if rec.shutter and rec.shutter.root.Parent then
		return rec.shutter
	end
	local site = rec.site
	local found = {}
	for _, d in ipairs(site.building:GetDescendants()) do
		if d:IsA("BasePart") and d.Name:find("Shutter") then
			table.insert(found, { p = d, cf = d.CFrame })
		end
	end
	local sh = { parts = found, root = site.building }
	if #found == 0 then
		local m = Instance.new("Model")
		m.Name = "ShutterTemp"
		m.Parent = rec.folder
		local base = site.L * CFrame.new(0, 0, site.back - 0.35)
		local n = 13
		for k = 1, n do
			local h = SHUTTER_H / n
			local p = part(m, "Slat", Vector3.new(SHUTTER_W, h * 0.92, 0.18), base * CFrame.new(0, h * (k - 0.5), 0), C.shutter, Enum.Material.Metal)
			table.insert(found, { p = p, cf = p.CFrame })
		end
		part(m, "Drum", Vector3.new(SHUTTER_W + 0.6, 0.9, 0.9), base * CFrame.new(0, SHUTTER_H + 0.45, 0), C.frame, Enum.Material.Metal)
		for _, sx in ipairs({ -1, 1 }) do
			part(m, "Rail", Vector3.new(0.3, SHUTTER_H, 0.4), base * CFrame.new(sx * (SHUTTER_W / 2 + 0.15), SHUTTER_H / 2, 0), C.frame, Enum.Material.Metal)
		end
		sh.root = m
	end
	sh.top = site.L * CFrame.new(0, SHUTTER_H + 0.45, site.back - 0.35)
	if sh.root ~= rec.folder and sh.root == site.building then
		-- 진짜 셔터: 판들이 올라가 사라지는 높이 = 가장 높은 판 위
		local topY = -math.huge
		for _, e in ipairs(found) do
			topY = math.max(topY, e.cf.Position.Y + e.p.Size.Y / 2)
		end
		sh.top = CFrame.new(sh.top.Position.X, topY + 0.2, sh.top.Position.Z)
	end
	rec.shutter = sh
	return sh
end

-- k 0 = 닫힘, 1 = 다 열림. 판은 위로 올라가며 맨 위 통 속으로 사라짐 + 살짝 덜컹
local function setShutter(sh, k, rattle)
	local topY = sh.top.Position.Y
	for idx, e in ipairs(sh.parts) do
		local lift = k * (SHUTTER_H + 0.6)
		local cf = e.cf + Vector3.new(0, lift, 0)
		local shake = rattle and math.sin(os.clock() * 40 + idx) * 0.04 or 0
		e.p.CFrame = cf * CFrame.new(0, 0, shake)
		e.p.LocalTransparencyModifier = (cf.Position.Y > topY - 0.2) and 1 or 0
	end
end

-- 트럭: 에셋이 있으면 복제, 없으면 민트 차체 + 분홍 짐칸 임시 모양. 피벗 = 바닥 가운데, 앞 = -Z, 짐칸 문 = 뒤(+Z)
local function makeTruck(parent)
	local src = assets() and assets():FindFirstChild("Truck")
	local m, door
	if src then
		m = src:Clone()
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
			end
		end
		door = m:FindFirstChild("CargoDoor", true)
	else
		m = Instance.new("Model")
		local root = part(m, "Root", Vector3.new(0.2, 0.2, 0.2), CFrame.new(), C.mint, nil, { Transparency = 1 })
		m.PrimaryPart = root
		part(m, "Chassis", Vector3.new(5.6, 0.6, 13), CFrame.new(0, 1.3, 0), C.frame, Enum.Material.Metal)
		part(m, "Cab", Vector3.new(5.6, 3.6, 3.6), CFrame.new(0, 3.4, -4.4), C.mint, Enum.Material.SmoothPlastic)
		part(m, "Windshield", Vector3.new(4.8, 1.4, 0.1), CFrame.new(0, 4.3, -6.22), C.glass, Enum.Material.Glass, { Transparency = 0.3 })
		part(m, "Bumper", Vector3.new(5.8, 0.6, 0.5), CFrame.new(0, 1.7, -6.45), C.cream, Enum.Material.SmoothPlastic)
		for _, sx in ipairs({ -1, 1 }) do
			part(m, "Light", Vector3.new(0.7, 0.5, 0.1), CFrame.new(sx * 2.1, 2.5, -6.23), Color3.fromRGB(255, 244, 200), Enum.Material.Neon)
			for _, z in ipairs({ -4.2, 3.6 }) do
				local w = part(m, "Wheel", Vector3.new(0.7, 2, 2), CFrame.new(sx * 2.75, 1, z), C.tire, Enum.Material.SmoothPlastic)
				w.Shape = Enum.PartType.Cylinder
			end
		end
		local cargo = part(m, "Cargo", Vector3.new(5.8, 4.2, 8.4), CFrame.new(0, 3.75, 2.1), C.pink, Enum.Material.SmoothPlastic)
		-- 옆에 "달고나 골목" + 달고나 그림 자리
		for _, face in ipairs({ Enum.NormalId.Left, Enum.NormalId.Right }) do
			local g = Instance.new("SurfaceGui")
			g.Face = face
			g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			g.PixelsPerStud = 30
			g.LightInfluence = 0.3
			g.Parent = cargo
			local t = Instance.new("TextLabel")
			t.BackgroundTransparency = 1
			t.Size = UDim2.fromScale(1, 0.5)
			t.Position = UDim2.fromScale(0, 0.45)
			t.Text = "달고나 골목"
			t.TextScaled = true
			t.FontFace = UI.F and UI.F.round or Font.new("rbxasset://fonts/families/FredokaOne.json")
			t.TextColor3 = Color3.fromRGB(150, 70, 100)
			t.Parent = g
			local dot = Instance.new("Frame")
			dot.AnchorPoint = Vector2.new(0.5, 0)
			dot.Position = UDim2.fromScale(0.5, 0.08)
			dot.Size = UDim2.fromScale(0.16, 0.36)
			dot.BackgroundColor3 = Color3.fromRGB(214, 150, 74)
			dot.Parent = g
			local cr = Instance.new("UICorner")
			cr.CornerRadius = UDim.new(1, 0)
			cr.Parent = dot
			local ar = Instance.new("UIAspectRatioConstraint")
			ar.Parent = dot
		end
		door = part(m, "CargoDoor", Vector3.new(5.6, 4, 0.15), CFrame.new(0, 3.75, 6.33), C.cream, Enum.Material.SmoothPlastic)
	end
	m.Name = "DeliveryTruck"
	m.Parent = parent
	local rec = { model = m, door = door }
	if door then
		rec.doorCF = m:GetPivot():ToObjectSpace(door.CFrame)
		rec.doorHinge = rec.doorCF * CFrame.new(0, door.Size.Y / 2, 0) -- 위쪽 경첩
	end
	return rec
end

-- 짐칸 문 k 0 = 닫힘, 1 = 열림 (위로 들림)
local function setDoor(tr, k)
	if not (tr.door and tr.doorHinge) then
		return
	end
	local pv = tr.model:GetPivot()
	tr.door.CFrame = pv * tr.doorHinge * CFrame.Angles(math.rad(-100 * k), 0, 0) * CFrame.new(0, -tr.door.Size.Y / 2, 0)
end

local function ease(t)
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

---------------------------------------------------------------- 코인 → HUD

local function coinTarget()
	local hud = playerGui:FindFirstChild("ShopHud")
	local pill = hud and hud:FindFirstChild("Coins", true)
	if pill and pill:IsA("GuiObject") and pill.AbsoluteSize.X > 0 then
		return pill.AbsolutePosition + Vector2.new(20, pill.AbsoluteSize.Y / 2)
	end
	return Vector2.new(90, 60)
end

local function flyCoins(from3d, coins)
	local cam = workspace.CurrentCamera
	local v, onScreen = cam:WorldToViewportPoint(from3d)
	local inset = game:GetService("GuiService"):GetGuiInset()
	local start = onScreen and Vector2.new(v.X, v.Y - inset.Y) or Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)
	local gui = Instance.new("ScreenGui")
	gui.Name = "DeliveryCoins"
	gui.DisplayOrder = 60
	gui.ResetOnSpawn = false
	gui.Parent = playerGui
	local target = coinTarget()
	if coins and coins > 0 then
		local lbl = UI.text({ Text = string.format("+%d", coins), TextSize = 34, FontFace = UI.F.round, TextColor3 = UI.C.gold or Color3.fromRGB(255, 210, 80), TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(start.X, start.Y - 40), Size = UDim2.fromOffset(200, 44), Parent = gui })
		TweenService:Create(lbl, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(start.X, start.Y - 110), TextTransparency = 1 }):Play()
	end
	for k = 1, 8 do
		local holder = Instance.new("Frame")
		holder.BackgroundTransparency = 1
		holder.AnchorPoint = Vector2.new(0.5, 0.5)
		holder.Size = UDim2.fromOffset(30, 30)
		holder.Position = UDim2.fromOffset(start.X, start.Y)
		holder.Parent = gui
		UI.coin(holder, 28, 2)
		local burst = start + Vector2.new(math.random(-70, 70), math.random(-90, -30))
		task.delay(k * 0.05, function()
			local t1 = TweenService:Create(holder, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.fromOffset(burst.X, burst.Y) })
			t1:Play()
			t1.Completed:Wait()
			local t2 = TweenService:Create(holder, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromOffset(target.X, target.Y), Size = UDim2.fromOffset(18, 18) })
			t2:Play()
			t2.Completed:Wait()
			holder:Destroy()
			UI.coinSound()
		end)
	end
	task.delay(2.5, function()
		gui:Destroy()
	end)
end

---------------------------------------------------------------- 싣는 사람 (⑤ 포장 알바 미니미, 없으면 내 캐릭터 모습)

local function porter(rec, info)
	local staff = rec.site.lot:FindFirstChild("Staff")
	local m = staff and staff:FindFirstChild("Staff_pack")
	if m and m:IsA("Model") then
		return { model = m, home = m:GetPivot(), borrowed = true }
	end
	-- 알바가 없으면 주인 캐릭터 모습을 잠깐 복제 (내 화면에만, 진짜 캐릭터는 그대로)
	local owner = Players:GetPlayerByUserId(info.owner or 0)
	local ch = owner and owner.Character
	if not ch then
		return nil
	end
	local was = ch.Archivable
	ch.Archivable = true
	local ok, copy = pcall(function()
		return ch:Clone()
	end)
	ch.Archivable = was
	if not (ok and copy) then
		return nil
	end
	for _, d in ipairs(copy:GetDescendants()) do
		if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
		end
	end
	local hum = copy:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	copy.Name = "DeliveryPorter"
	copy.Parent = rec.folder
	return { model = copy, borrowed = false }
end

-- 사람이 서는 높이: 모델 바닥이 y에 닿게
local function standAt(m, pos, look)
	local cf, size = m:GetBoundingBox()
	local pv = m:GetPivot()
	local footOff = pv.Position.Y - (cf.Position.Y - size.Y / 2)
	local p = Vector3.new(pos.X, pos.Y + footOff, pos.Z)
	m:PivotTo(CFrame.lookAt(p, p + Vector3.new(look.X, 0, look.Z)))
end

---------------------------------------------------------------- 출고 연출

local skipGui = nil
local function skipButton(on, onSkip)
	if skipGui then
		skipGui:Destroy()
		skipGui = nil
	end
	if not on then
		return
	end
	skipGui = Instance.new("ScreenGui")
	skipGui.Name = "DeliverySkip"
	skipGui.DisplayOrder = 55
	skipGui.ResetOnSpawn = false
	skipGui.Parent = playerGui
	local b = UI.button({ Name = "Skip", Text = "건너뛰기 ▶▶", Color = UI.C.cream or Color3.fromRGB(255, 247, 232), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -16), Size = UDim2.fromOffset(150, 46), TextSize = 19, Parent = skipGui })
	b.Activated:Once(onSkip)
end

local function play(fac, info)
	local rec = sites[fac]
	if not rec then
		syncPile(fac)
		rec = sites[fac]
	end
	local i = factoryIndex(fac)
	rec.site = i and siteOf(i)
	local site = rec.site
	local mine = info.owner == player.UserId
	if not site or rec.playing then
		if mine then
			flyCoins(workspace.CurrentCamera.CFrame.Position + workspace.CurrentCamera.CFrame.LookVector * 10, info.coins)
		end
		return
	end
	-- 너무 먼 공장은 안 그림 (주인은 코인만)
	local cam = workspace.CurrentCamera
	if (cam.CFrame.Position - site.L.Position).Magnitude > VIEW_DIST then
		if mine then
			flyCoins(site.L.Position, info.coins)
		end
		return
	end
	rec.playing = true
	shipButton(rec, fac, false)
	local L, W = site.L, site.back
	local stage = Instance.new("Folder")
	stage.Name = "ShipFx"
	stage.Parent = rec.folder
	local skipped = false
	local conns = {}
	local sh = shutterOf(rec)
	local truck = makeTruck(stage)
	local carrier = nil
	local live = {} -- 움직이는 상자들
	local coinsDone = false
	local function coinsNow()
		if mine and not coinsDone then
			coinsDone = true
			flyCoins((L * CFrame.new(4, 2, W - 2)).Position, info.coins)
		end
	end
	-- 트럭 자리: 뒷벽 밖, 뒤(짐칸)가 벽을 봄. 부지 기준 z가 클수록 멀리
	local STOP_Z = W + 7.2
	local FAR_Z = W + 48
	local truckFacing = CFrame.Angles(0, math.pi, 0) -- 트럭 앞(-Z)이 부지 +Z(바깥)를 봄 → 짐칸(+Z)이 벽 쪽
	local function truckAt(z)
		truck.model:PivotTo(L * CFrame.new(0, 0, z) * truckFacing)
	end
	truckAt(FAR_Z)
	setDoor(truck, 0)

	local function cleanup()
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
		setShutter(sh, 0, false)
		if carrier then
			if carrier.borrowed then
				if carrier.model.Parent then
					carrier.model:PivotTo(carrier.home)
				end
			else
				carrier.model:Destroy()
			end
			if carrier.held then
				carrier.held:Destroy()
			end
		end
		stage:Destroy()
		-- 더미는 연출 동안 하나씩 숨겼으니 지우고, 서버 값(출고 뒤 0)으로 다시 그림
		for _, b in ipairs(rec.pile) do
			b:Destroy()
		end
		table.clear(rec.pile)
		rec.shown = math.huge -- 다시 그릴 때 테이프 소리 안 나게
		rec.playing = false
		skipButton(false)
		coinsNow()
		syncPile(fac)
	end
	if mine then
		skipButton(true, function()
			skipped = true
		end)
	end

	-- 시간표 (초): 셔터 0~1.6 · 트럭 후진 0.8~4.2 · 문 열림 4.2~4.8 · 상자 4.6~ · 일꾼 4.8~8 · 문 닫힘 8.6 · 빵빵 9 · 떠남 9.1~10.6 · 셔터 내림 9.6~10.8
	local nBox = math.clamp(math.floor(info.boxes or #rec.pile), 1, FX_BOXES)
	-- 더미 상자는 연출 동안 롤러로 옮겨지는 것처럼 하나씩 사라짐
	local pileLeft = {}
	for _, b in ipairs(rec.pile) do
		table.insert(pileLeft, b)
	end
	-- 롤러 (임시): 더미 앞 → 셔터 가운데 → 트럭 뒤 (부지 기준 높이 1.1)
	local RY = 1.1
	local path = {
		L * CFrame.new(5.2, RY + BOX * 0.4, W - 2.2),
		L * CFrame.new(0, RY + BOX * 0.4, W - 2.2),
		L * CFrame.new(0, RY + BOX * 0.4, W + 1.6),
		L * CFrame.new(0, 1.75 + BOX * 0.4, STOP_Z - 6.4 + 1.2), -- 짐칸 바닥 (임시 트럭 기준 높이 1.65)
		L * CFrame.new(0, 1.75 + BOX * 0.4, STOP_Z - 2),
	}
	local rollers = Instance.new("Model")
	rollers.Name = "Rollers"
	rollers.Parent = stage
	for k = 1, 3 do
		local a, b = path[k].Position, path[k + 1].Position
		a = a - Vector3.new(0, BOX * 0.4 + 0.15, 0)
		b = b - Vector3.new(0, BOX * 0.4 + 0.15, 0)
		local len = (b - a).Magnitude
		local cf = CFrame.lookAt((a + b) / 2, b)
		part(rollers, "RollerBed", Vector3.new(BOX + 0.3, 0.2, len), cf, C.frame, Enum.Material.Metal)
		for s = -len / 2 + 0.3, len / 2 - 0.3, 0.55 do
			local r = part(rollers, "Roller", Vector3.new(BOX + 0.2, 0.22, 0.22), cf * CFrame.new(0, 0.16, s), C.roller, Enum.Material.Metal)
			r.Shape = Enum.PartType.Cylinder -- 원기둥 축 = X = 롤러 가로 방향
		end
	end

	-- 경로 따라 (0~1)
	local segLen, total = {}, 0
	for k = 1, #path - 1 do
		segLen[k] = (path[k + 1].Position - path[k].Position).Magnitude
		total += segLen[k]
	end
	local function along(t)
		local d = math.clamp(t, 0, 1) * total
		for k = 1, #path - 1 do
			if d <= segLen[k] or k == #path - 1 then
				local a = math.clamp(d / math.max(segLen[k], 1e-3), 0, 1)
				return path[k]:Lerp(path[k + 1], a)
			end
			d -= segLen[k]
		end
		return path[#path]
	end

	local BOX_TRAVEL = 1.7
	local boxStart = {}
	for k = 1, nBox do
		boxStart[k] = 4.6 + (k - 1) * 0.42
	end
	local nextBox, lastBeep, lastRattle, honked, doorShut, gone = 1, -1, -1, false, false, false
	local t0 = os.clock()
	local carrierPlan = nil
	local done = false

	table.insert(conns, RunService.Heartbeat:Connect(function()
		if done then
			return
		end
		local t = os.clock() - t0
		if skipped or t > 11.2 or not fac.Parent then
			done = true
			task.defer(cleanup)
			return
		end
		-- 셔터
		if t < 1.6 then
			setShutter(sh, ease(t / 1.6), true)
			if t - lastRattle > 0.28 then
				lastRattle = t
				sound("shutter", sh.top.Position, 0.35)
			end
		elseif t < 9.6 then
			setShutter(sh, 1, false)
		else
			setShutter(sh, 1 - ease((t - 9.6) / 1.2), t < 10.8)
			if t < 10.8 and t - lastRattle > 0.3 then
				lastRattle = t
				sound("shutter", sh.top.Position, 0.3)
			end
		end
		-- 트럭: 후진해 들어옴 (삑삑) → 섬 → 떠남
		if t < 0.8 then
			truckAt(FAR_Z)
		elseif t < 4.2 then
			local k = ease((t - 0.8) / 3.4)
			truckAt(FAR_Z + (STOP_Z - FAR_Z) * k)
			if t - lastBeep > 0.5 then
				lastBeep = t
				sound("beep", truck.model:GetPivot().Position, 0.4)
			end
		elseif t < 9.1 then
			truckAt(STOP_Z)
		else
			local k = (t - 9.1) / 1.5
			truckAt(STOP_Z + (FAR_Z + 20 - STOP_Z) * k * k)
			if k > 0.6 and not gone then
				gone = true
				for _, d in ipairs(truck.model:GetDescendants()) do
					if d:IsA("BasePart") then
						d.LocalTransparencyModifier = 0.5
					end
				end
			end
		end
		-- 짐칸 문
		if t >= 4.2 and t < 4.8 then
			setDoor(truck, ease((t - 4.2) / 0.6))
		elseif t >= 4.8 and t < 8.6 then
			setDoor(truck, 1)
		elseif t >= 8.6 then
			setDoor(truck, 1 - ease((t - 8.6) / 0.4))
			if not doorShut and t > 8.9 then
				doorShut = true
				sound("thump", truck.model:GetPivot().Position, 0.5)
			end
		else
			setDoor(truck, 0)
		end
		if not honked and t > 9 then
			honked = true
			local p = truck.model:GetPivot().Position
			sound("horn", p, 0.6)
			task.delay(0.28, function()
				sound("horn", p, 0.6)
			end)
			coinsNow()
		end
		-- 상자: 차례로 더미에서 나와 롤러를 타고 짐칸으로
		while nextBox <= nBox and t >= boxStart[nextBox] do
			local b = makeBox(stage, info.shape, path[1])
			table.insert(live, { box = b, t0 = boxStart[nextBox] })
			local old = table.remove(pileLeft)
			if old then
				old.Parent = nil
			end
			nextBox += 1
		end
		for _, e in ipairs(live) do
			if e.box.Parent then
				local k = (t - e.t0) / BOX_TRAVEL
				if k >= 1 then
					e.box:Destroy()
				else
					e.box:PivotTo(along(k))
				end
			end
		end
		-- 싣는 사람: 4.8초부터 상자 2개를 들고 더미 → 트럭 뒤를 오감 (1번 2.6초)
		if t >= 4.8 and not carrierPlan then
			carrierPlan = true
			carrier = porter(rec, info)
			if carrier then
				carrier.from = (L * CFrame.new(8.5, 0, W - 4.6)).Position
				carrier.to = (L * CFrame.new(1.6, 0, W + 2.6)).Position
			end
		end
		if carrier and carrier.model.Parent and t >= 4.8 and t < 10 then
			local cyc = (t - 4.8) / 2.6
			local trip = math.floor(cyc)
			local ph = cyc - trip
			if trip < 2 then
				local goingOut = ph < 0.5
				local k = goingOut and ease(ph / 0.5) or ease((ph - 0.5) / 0.5)
				local a, b = carrier.from, carrier.to
				local pos = goingOut and a:Lerp(b, k) or b:Lerp(a, k)
				local dir = goingOut and (b - a) or (a - b)
				pos += Vector3.new(0, math.abs(math.sin(k * math.pi * 4)) * 0.12, 0) -- 걷는 들썩임
				standAt(carrier.model, pos, dir)
				-- 들고 가는 상자 (갈 때만)
				if goingOut then
					if not carrier.held then
						carrier.held = makeBox(stage, info.shape, CFrame.new(pos))
					end
					local pv = carrier.model:GetPivot()
					carrier.held:PivotTo(pv * CFrame.new(0, 0.6, -1.1))
				elseif carrier.held then
					sound("thump", carrier.to, 0.35)
					carrier.held:Destroy()
					carrier.held = nil
				end
			else
				standAt(carrier.model, carrier.from, carrier.to - carrier.from)
			end
		end
	end))
end

---------------------------------------------------------------- 연결

local function watch(fac)
	if not fac:IsA("Instance") or not fac.Name:match("^Factory%d+$") then
		return
	end
	task.defer(syncPile, fac)
	for _, a in ipairs({ A.boxes, A.shape, A.ready, "OwnerUserId", "Unlocked" }) do
		fac:GetAttributeChangedSignal(a):Connect(function()
			syncPile(fac)
		end)
	end
	fac.Destroying:Once(function()
		local rec = sites[fac]
		if rec then
			rec.folder:Destroy()
			if rec.button then
				rec.button:Destroy()
			end
			sites[fac] = nil
		end
	end)
end

task.spawn(function()
	local folder = workspace:WaitForChild("Factories")
	for _, f in ipairs(folder:GetChildren()) do
		watch(f)
	end
	folder.ChildAdded:Connect(watch)
	-- 공장 건물이 늦게 생기면(해금·스트리밍) 더미 자리를 다시 잼
	local plots = workspace:WaitForChild("ShopPlots")
	plots.DescendantAdded:Connect(function(d)
		if d.Name == "Building" and d.Parent and d.Parent.Name == "FactoryLot" then
			local i = tonumber(d.Parent.Parent and d.Parent.Parent.Name:match("%d+"))
			local fac = i and folder:FindFirstChild("Factory" .. i)
			if fac then
				task.delay(1, syncPile, fac)
			end
		end
	end)
end)

task.spawn(function()
	local ev = Remotes:WaitForChild(A.shipped, math.huge)
	if not (ev and ev:IsA("RemoteEvent")) then
		return
	end
	ev.OnClientEvent:Connect(function(plotIndex, info)
		if type(info) ~= "table" then
			info = {}
		end
		local folder = workspace:FindFirstChild("Factories")
		local fac = folder and folder:FindFirstChild("Factory" .. tostring(plotIndex))
		if fac then
			play(fac, info)
		elseif info.owner == player.UserId then
			flyCoins(workspace.CurrentCamera.CFrame.Position + workspace.CurrentCamera.CFrame.LookVector * 10, info.coins)
		end
	end)
end)

-- Studio 시험: 클라이언트에서 _G.DeliveryFxTest(plotIndex, boxes, shape) → 서버 없이 내 화면에서 한 번 (코인 +1234)
if RunService:IsStudio() then
	_G.DeliveryFxTest = function(plotIndex, boxes, shape)
		local folder = workspace:FindFirstChild("Factories")
		local fac = folder and folder:FindFirstChild("Factory" .. tostring(plotIndex or 1))
		if fac then
			play(fac, { boxes = boxes or 8, shape = shape or "Star", coins = 1234, owner = player.UserId })
		end
	end
end
