-- 가게 기계 (20번 기계 2~4단계, 2026-11-21): 움직임 · 멈춤 표시 · 배출 · 진열 연출 · 도안 고르기/다음 기계 사기 화면
-- 서버 연결 규칙 (저장·부지 세션과 정함):
--   부지 모델 Plot<n>.MachineSlot 속성: Stage, MachineId, Running, Status("work" 또는 멈춘 이유), Shape,
--     CycleStart·CycleSeconds(서버 시각 workspace:GetServerTimeNow), MadeAt·MadeCount·MadeSlots("3,4,7")
--   모델 Plot<n>.Machine (서버 MachineDisplay): 부품 속성 Anim = spin·press·lampRun·lampStop·outlet·window, 앞 안내 MachinePrompt
--   화면 상태: GetPlayerState / PlayerState 의 growth.machine = { stage, id, name, shape, status, running, t, seconds, batch, next, shapes }
--   조작: Remotes.GrowthAction:InvokeServer("buy", "machine") · ("machineShape", shapeId, stage) → { ok, reason, msg }
--   D32 (2026-11-23): 기계가 단계마다 따로 (Plot.Machine2·3·4, 슬롯 MachineSlot2·3·4). 상태 growth.machine.machines =
--   가진 기계마다 { stage, ... }. 기계 앞 안내의 속성 MachineStage로 그 기계 창을 열고, 도안은 그 단계로 보냄

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local ShapeCatalog = require(Shared:WaitForChild("ShapeCatalog"))
local DalgonaLook = require(Shared:WaitForChild("DalgonaLook"))
local HelperCarry = require(script.Parent:WaitForChild("HelperCarry")) -- 알바가 달고나를 들고 진열대로 걸어감 (서버 Carry* 신호)
HelperCarry.start()
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local UI = require(Shared:WaitForChild("UiStyle")) -- 2026-11-22 새 스타일 (나무 판 창 + 크림 카드 + 사탕 버튼)

local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
local S = touch and 0.8 or 1
local CREAM = UI.C.cream
local BROWN = UI.C.ink
local SOFT = UI.C.soft
local GREEN = UI.C.good
local RED = UI.C.bad

local function new(class, props)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		if k ~= "Parent" then
			o[k] = v
		end
	end
	o.Parent = props.Parent
	return o
end
local function corner(parent, r)
	new("UICorner", { CornerRadius = UDim.new(0, r), Parent = parent })
end

local function shapeName(id)
	local e = id and ShapeCatalog.get(id)
	return e and e.name or (id or "")
end

-- ── 기계마다 기록 ──
local machines = {} -- [Machine 모델] = rec
local DIST = 140 -- 이 거리 밖 기계는 움직이지 않음 (아낌)

-- force: 부품이 스트리밍으로 나중에 들어오면 다시 훑음 (멀리 있던 가게 기계)
local function setupMachine(plot, m, force)
	local slot = plot:FindFirstChild(m:GetAttribute("SlotName") or "MachineSlot")
	local old = machines[m]
	if not slot or (old and not force) then
		return
	end
	-- 새로 산 기계가 커지는 중(서버 MachineDisplay popIn): 다 커진 뒤에 처음 자리를 잼
	if m:GetAttribute("Popping") then
		if not m:GetAttribute("PopWatch") then
			m:SetAttribute("PopWatch", true)
			m:GetAttributeChangedSignal("Popping"):Connect(function()
				if not m:GetAttribute("Popping") and m.Parent then
					setupMachine(plot, m, true)
				end
			end)
		end
		return
	end
	if old and old.board then
		old.board:Destroy()
	end
	for _, e in ipairs(old and old.parts or {}) do
		if e.look then
			e.look:Destroy()
		end
	end
	local rec = { plot = plot, slot = slot, model = m, parts = {}, lastMade = old and old.lastMade or slot:GetAttribute("MadeAt") }
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			local a = d:GetAttribute("Anim")
			if a then
				-- 도는 축 = 가장 얇은 축 (톱니·바람개비·팬)
				local s = d.Size
				local axis = (s.X <= s.Y and s.X <= s.Z) and Vector3.xAxis or ((s.Y <= s.Z) and Vector3.yAxis or Vector3.zAxis)
				-- 처음 자리·색은 부품에 기억 (다시 훑을 때 움직이는 중인 자리를 기준으로 잡지 않게)
				if d:GetAttribute("AnimBase") == nil then
					d:SetAttribute("AnimBase", d.CFrame)
					d:SetAttribute("AnimColor", d.Color)
				end
				table.insert(rec.parts, { p = d, a = a, cf = d:GetAttribute("AnimBase"), color = d:GetAttribute("AnimColor"), mat = d.Material, axis = axis, thin = axis })
			end
		end
	end
	-- 머리 위 상태판: 기계 이름 · 진행 막대 · 멈춘 이유
	local anchor = m.PrimaryPart or m:FindFirstChild("PromptAnchor")
	if anchor then
		local bb = new("BillboardGui", { Name = "MachineStatus", Size = UDim2.fromOffset(190, 52), StudsOffsetWorldSpace = Vector3.new(0, (m:GetAttribute("Height") or 5) - 0.6, 0), MaxDistance = 70, AlwaysOnTop = false, LightInfluence = 0, Parent = anchor })
		rec.board = bb
		local box = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = CREAM, BackgroundTransparency = 0.05, Parent = bb })
		new("UIStroke", { Color = UI.C.woodDark, Thickness = 2.5, Enabled = not UI.NO_BORDER, Parent = box }) -- 1225: 테두리 없음
		corner(box, 10)
		rec.title = new("TextLabel", { Size = UDim2.new(1, -12, 0, 22), Position = UDim2.fromOffset(6, 3), BackgroundTransparency = 1, FontFace = UI.F.heavy, TextScaled = true, TextColor3 = BROWN, Text = m:GetAttribute("MachineName") or "기계", Parent = box })
		local barBg = new("Frame", { Size = UDim2.new(1, -16, 0, 8), Position = UDim2.fromOffset(8, 27), BackgroundColor3 = Color3.fromRGB(235, 220, 200), Parent = box })
		corner(barBg, 4)
		rec.bar = new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = GREEN, Parent = barBg })
		corner(rec.bar, 4)
		rec.status = new("TextLabel", { Size = UDim2.new(1, -12, 0, 14), Position = UDim2.fromOffset(6, 36), BackgroundTransparency = 1, FontFace = UI.F.bold, TextScaled = true, TextColor3 = SOFT, Text = "", Parent = box })
	end
	-- 안내(F)는 이 가게 주인에게만
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("ProximityPrompt") then
			rec.prompt = d
		end
	end
	machines[m] = rec
	if not old then
		m.AncestryChanged:Connect(function()
			if not m:IsDescendantOf(workspace) then
				machines[m] = nil
			end
		end)
	end
end

local function isOwner(plot)
	return plot:GetAttribute("OwnerUserId") == player.UserId
end

-- ── 배출 + 진열 연출 (D26: 만든 달고나가 진열대 칸으로 날아가 놓임) ──
local function arcFly(model, from, to, dur, spin)
	local t = 0
	while t < dur do
		t += RunService.Heartbeat:Wait()
		local k = math.min(t / dur, 1)
		local e = k * k * (3 - 2 * k)
		local pos = from:Lerp(to, e) + Vector3.new(0, math.sin(math.pi * k) * 2.2, 0)
		model:PivotTo(CFrame.new(pos) * CFrame.Angles(0, spin * k, 0) * CFrame.Angles(math.rad(90), 0, 0))
	end
end

local function playMade(rec)
	local slot = rec.slot
	local plot = rec.plot
	local shape = slot:GetAttribute("Shape")
	local count = slot:GetAttribute("MadeCount") or 1
	local slotsText = slot:GetAttribute("MadeSlots") or ""
	local outlet
	for _, e in ipairs(rec.parts) do
		if e.a == "outlet" then
			outlet = e.p
		end
	end
	local pivot = rec.model:GetPivot() -- 피벗 = 앞 안내 자리, LookVector = 기계 앞(골목 쪽)
	local start = outlet and outlet.Position or (pivot.Position + Vector3.new(0, 1, 0))
	local out = start + pivot.LookVector * 1.2
	local targets = {}
	local shelf = plot:FindFirstChild("DisplayShelf")
	for n in string.gmatch(slotsText, "%d+") do
		local sp = shelf and shelf:FindFirstChild("Slot" .. n)
		if sp then
			local pos = sp:IsA("BasePart") and sp.Position or (sp:IsA("Model") and sp:GetPivot().Position)
			if pos then
				table.insert(targets, pos + Vector3.new(0, 0.6, 0))
			end
		end
	end
	local shown = math.min(count, 10)
	for i = 1, shown do
		task.spawn(function()
			task.wait((i - 1) * 0.18)
			local look = DalgonaLook.build({ s = shape, g = "Good" }, 0.8)
			look.Parent = workspace
			-- 배출구에서 톡 튀어나옴
			arcFly(look, start, out, 0.35, math.pi)
			local to = targets[i]
			if to then
				task.wait(0.15)
				arcFly(look, out, to, 0.9, math.pi * 2)
			else
				-- 진열대에 빈 칸이 없으면 보관함으로: 살짝 떠올랐다 사라짐
				arcFly(look, out, out + Vector3.new(0, 1.5, 0), 0.5, math.pi)
			end
			for _, p in ipairs(look:GetDescendants()) do
				if p:IsA("BasePart") then
					TweenService:Create(p, TweenInfo.new(0.25), { Transparency = 1 }):Play()
				end
			end
			task.wait(0.3)
			look:Destroy()
		end)
	end
end

-- 창 속 달고나 (2·3단계 WindowDalgona, 서버 MachineDisplay가 무늬 없는 원판으로 만듦): 내 화면에서 원판을 숨기고
-- 그 기계에서 고른 도안 모양(Shared.DalgonaLook)으로 바꿔 보임 (2026-11-25 "결과물에 달고나 그림 도안 선택한 걸로")
local function windowLook(rec, e)
	local p = e.p
	if p.Name ~= "WindowDalgona" then
		return
	end
	local shape = rec.slot:GetAttribute("Shape")
	if type(shape) ~= "string" or shape == "" then
		shape = "Circle"
	end
	if not e.look or e.lookShape ~= shape or not e.look.Parent then
		if e.look then
			e.look:Destroy()
		end
		local s = p.Size
		local d = math.max(math.min(s.X, s.Y), math.min(s.Y, s.Z), math.min(s.X, s.Z))
		e.look = DalgonaLook.build({ s = shape, g = "Good" }, d)
		e.lookShape = shape
		e.look.Name = "WindowLook"
		e.look.Parent = rec.model
		p.Transparency = 1
		local mark = p.Parent and p.Parent:FindFirstChild(p.Name .. "Mark")
		if mark and mark:IsA("BasePart") then
			mark.Transparency = 1
		end
	end
	-- 원판의 얇은 축 = 그림 면 방향 (DalgonaLook은 면이 로컬 +Y)
	local n = p.CFrame:VectorToWorldSpace(e.thin)
	local r = n:Cross(Vector3.yAxis)
	if r.Magnitude < 1e-3 then
		r = p.CFrame.RightVector
	end
	e.look:PivotTo(CFrame.fromMatrix(p.Position, r.Unit, n))
end

-- ── 매 프레임: 움직임 · 표시등 · 상태판 ──
local OFF_DIM = 0.45
RunService.Heartbeat:Connect(function()
	local now = workspace:GetServerTimeNow()
	local cam = workspace.CurrentCamera
	local camPos = cam and cam.CFrame.Position or Vector3.zero
	for m, rec in pairs(machines) do
		local slot = rec.slot
		local running = slot:GetAttribute("Running") == true
		local status = slot:GetAttribute("Status") or ""
		local stopped = not running and status ~= "" and status ~= "work"
		if rec.prompt then
			rec.prompt.Enabled = isOwner(rec.plot)
		end
		-- 상태판
		if rec.bar then
			local t0 = slot:GetAttribute("CycleStart")
			local dur = slot:GetAttribute("CycleSeconds")
			local k = (running and t0 and dur and dur > 0) and math.clamp((now - t0) / dur, 0, 1) or 0
			rec.bar.Size = UDim2.fromScale(k, 1)
			rec.bar.BackgroundColor3 = stopped and RED or GREEN
			if running then
				local left = (t0 and dur) and math.max(0, math.ceil(dur - (now - t0))) or 0
				rec.status.Text = string.format("%s 만드는 중 · %d초", shapeName(slot:GetAttribute("Shape")), left)
				rec.status.TextColor3 = SOFT
			elseif stopped then
				rec.status.Text = "멈춤 · " .. status
				rec.status.TextColor3 = RED
			else
				rec.status.Text = "쉬는 중"
				rec.status.TextColor3 = SOFT
			end
		end
		-- 다 만든 순간 (MadeAt 바뀜) → 배출·진열 연출
		local made = slot:GetAttribute("MadeAt")
		if made and made ~= rec.lastMade then
			rec.lastMade = made
			if (m:GetPivot().Position - camPos).Magnitude < DIST then
				playMade(rec)
			end
		end
		-- 움직임 (가까울 때만)
		if (m:GetPivot().Position - camPos).Magnitude < DIST then
			local blink = (math.floor(now * 2) % 2) == 0
			for _, e in ipairs(rec.parts) do
				local p = e.p
				if p.Parent then
					if e.a == "spin" then
						if running then
							e.ang = (e.ang or 0) + 0.12
						end
						p.CFrame = e.cf * CFrame.fromAxisAngle(e.axis, e.ang or 0)
					elseif e.a == "press" then
						local y = running and (1 - math.abs(math.sin(now * 2.4))) * 0.35 or 0
						p.CFrame = e.cf - Vector3.new(0, y, 0)
					elseif e.a == "lampRun" then
						p.Material = running and Enum.Material.Neon or Enum.Material.SmoothPlastic
						p.Color = running and e.color or e.color:Lerp(Color3.new(0.2, 0.2, 0.2), OFF_DIM)
					elseif e.a == "lampStop" then
						local on = stopped and blink
						p.Material = on and Enum.Material.Neon or Enum.Material.SmoothPlastic
						p.Color = on and e.color or e.color:Lerp(Color3.new(0.2, 0.2, 0.2), OFF_DIM)
					elseif e.a == "window" then
						-- 창 속 달고나: 돌아가는 동안 살짝 흔들림
						local w = running and math.sin(now * 3 + e.cf.Position.X * 2) * 0.06 or 0
						p.CFrame = e.cf * CFrame.Angles(0, 0, w)
						windowLook(rec, e)
					end
				end
			end
		end
	end
end)

-- ── 도안 고르기 · 다음 기계 사기 화면 ──
local state = nil
local gui = UI.screen("MachineUi", 7, player:WaitForChild("PlayerGui"))
gui.Enabled = false
-- 폰 가로 화면에 맞춘 넓고 낮은 나무 판 창 (UiStyle.fitter가 화면 안에 들어오게 줄임)
local fitRoot = UI.root(gui)
local fitWin = UI.fitter(fitRoot)
local win, body = UI.window({ Name = "Window", Title = "기계", Position = UDim2.new(0.5, 0, 0.5, 8), Size = UDim2.fromOffset(760, 340), ZIndex = 10, Visible = true, Parent = fitRoot })
fitWin(win, 760, 365, true) -- 화면 비율 창 (2026-11-24)
body.Size = UDim2.new(1, -28, 1, -34 - 14 - 26)
local titleL = win.Title.Text
local closeBtn = win.Close
local function onWood(props)
	props.TextColor3 = props.TextColor3 or UI.C.cream
	props.Outline = UI.C.woodDark
	props.ZIndex = 12
	return UI.text(props)
end
local statusL = onWood({ Position = UDim2.fromOffset(14, 6), Size = UDim2.new(1, -28, 0, 26), TextSize = 21, Text = "", Parent = body })
local gridTitle = onWood({ Position = UDim2.fromOffset(14, 34), Size = UDim2.new(1, -28, 0, 22), TextSize = 18, FontFace = UI.F.bold, Text = "기계가 만들 도안", Parent = body })
local grid = new("ScrollingFrame", { Position = UDim2.fromOffset(10, 60), Size = UDim2.new(1, -20, 1, -60 - 84), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 6, ScrollBarImageColor3 = UI.C.cream, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ZIndex = 12, Parent = body })
UI.fillGrid(new("UIGridLayout", { CellSize = UDim2.fromOffset(100, 118), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid }), 100, 1.18) -- 줄 너비에 꽉 차게
local nextRow = UI.card({ AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -10), Size = UDim2.new(1, -20, 0, 70), ZIndex = 12, Parent = body })
local nextL = UI.text({ Position = UDim2.fromOffset(14, 6), Size = UDim2.new(1, -190, 1, -12), TextSize = 19, FontFace = UI.F.bold, TextWrapped = true, Text = "", ZIndex = 13, Parent = nextRow })
-- 직접 만들기 (D35·D41, 2026-11-26): 2·3단계 기계, 알바가 없을 때. 손 제작처럼 단계별로 (MachineMake)
local makeBtn = UI.button({ Name = "MakeSelf", Text = "직접 만들기", Color = UI.C.green, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 2), Size = UDim2.fromOffset(150, 40), TextSize = 19, ZIndex = 13, Visible = false, Parent = body })
local buyBtn = UI.button({ Name = "Buy", Text = "사기", Color = UI.C.yellow, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(160, 52), TextSize = 22, ZIndex = 13, Parent = nextRow })
local msgL = UI.text({ AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.new(1, -40, 0, 22), TextSize = 16, TextColor3 = Color3.new(1, 1, 1), Outline = RED, TextXAlignment = Enum.TextXAlignment.Center, Text = "", ZIndex = 12, Parent = win })
-- msgL 색(초록/빨강)은 글자 테두리로 보여 줌 (나무 판 위 흰 글씨)
msgL:GetPropertyChangedSignal("TextColor3"):Connect(function()
	local c = msgL.TextColor3
	if c ~= Color3.new(1, 1, 1) then
		msgL:FindFirstChildOfClass("UIStroke").Color = c
		msgL.TextColor3 = Color3.new(1, 1, 1)
	end
end)

local function preview(parent, entry)
	local vpf = new("ViewportFrame", { BackgroundColor3 = Color3.fromRGB(226, 172, 96), Ambient = Color3.fromRGB(190, 190, 195), LightColor = Color3.new(1, 1, 1), LightDirection = Vector3.new(-0.4, -1, -0.6), Size = UDim2.new(1, -10, 1, -36), Position = UDim2.fromOffset(5, 5), ZIndex = 14, Parent = parent })
	corner(vpf, 8)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Cutters")
	local tpl = folder and folder:FindFirstChild("Cutter_" .. entry.id)
	if tpl then
		local mesh = tpl:Clone()
		for _, c in ipairs(mesh:GetChildren()) do
			c:Destroy()
		end
		mesh.Material = Enum.Material.SmoothPlastic
		mesh.Color = Color3.fromRGB(70, 60, 52)
		local c = entry.data.center
		mesh.CFrame = CFrame.new(c.X, 0, -c.Y) * CFrame.Angles(0, math.pi, 0)
		mesh.Parent = vpf
	end
	local cam = new("Camera", { FieldOfView = 22, Parent = vpf })
	cam.CFrame = CFrame.lookAt(Vector3.new(0, 5.75, 0), Vector3.zero, Vector3.new(0, 0, -1)) -- 1207: 모양 약 80% (4.6 → 5.75), 칸 여백
	vpf.CurrentCamera = cam
end

local render -- 아래에서 정의
local busy = false
local function act(what, a, b)
	if busy then
		return
	end
	busy = true
	msgL.Text = ""
	local ok, res = pcall(function()
		return Remotes.GrowthAction:InvokeServer(what, a, b)
	end)
	busy = false
	-- 바뀐 상태를 바로 다시 받아 그림 (갱신 신호를 기다리지 않음)
	task.spawn(function()
		local ok2, st = pcall(function()
			return Remotes.GetPlayerState:InvokeServer()
		end)
		if ok2 and st then
			state = st
			if gui.Enabled then
				render()
			end
		end
	end)
	if not ok then
		msgL.Text = "서버 응답이 없어요"
	elseif type(res) == "table" and not res.ok then
		msgL.Text = tostring(res.msg or res.reason or "할 수 없어요")
	elseif type(res) == "table" and res.msg then
		if what == "buy" and res.ok then
			UI.coinSound() -- 기계 사기
		end
		msgL.TextColor3 = GREEN
		msgL.Text = tostring(res.msg)
		task.delay(2, function()
			msgL.TextColor3 = RED
		end)
	end
end

local cards = {}
local openStage = nil -- 지금 연 기계 단계 (빈 자리 안내로 열었으면 nil)
-- 상태에서 그 단계 기계 칸을 찾음 (없으면 옛 칸 = 가장 높은 단계). 다음 기계·도안 목록은 바깥 칸에서 가져옴
local function machineEntry(root, stage)
	if not root then
		return nil
	end
	if stage and type(root.machines) == "table" then
		for _, e in ipairs(root.machines) do
			if e.stage == stage then
				local t = table.clone(e)
				t.next = root.next
				t.shapes = e.shapes or root.shapes
				return t
			end
		end
	end
	return root
end
function render()
	local mc = machineEntry(state and state.growth and state.growth.machine, openStage)
	for _, c in ipairs(cards) do
		c:Destroy()
	end
	table.clear(cards)
	if not mc then
		makeBtn.Visible = false
		titleL.Text = "기계"
		statusL.Text = "기계 정보를 아직 못 받았어요"
		nextRow.Visible = false
		gridTitle.Visible = false
		return
	end
	local stage = mc.stage or 1
	-- 직접 만들기는 그 기계 앞에서 연 창에서만 (빈 자리 "기계 보기"로 열면 mc = 가장 높은 단계라 엉뚱한 기계가 됨, 4단계면 버튼이 사라짐)
	local direct = (openStage == 2 or openStage == 3) and stage == openStage
	makeBtn.Visible = direct
	makeBtn:SetAttribute("Stage", direct and stage or nil)
	titleL.Text = stage >= 2 and string.format("%s (%d단계)", mc.name or "기계", stage) or "기계 자리"
	if stage < 2 then
		statusL.Text = "아직 기계가 없어요. 기계를 사면 혼자서 달고나를 만들어 진열해 줘요"
	elseif mc.running then
		statusL.Text = string.format("%s %d개씩 만드는 중 · 한 판 %d초", shapeName(mc.shape), mc.batch or 1, mc.seconds or 0)
	else
		statusL.Text = "멈춤 · " .. tostring(mc.status or "")
	end
	-- 도안 카드 (기계로 만들 수 있는 것만, Legendary까지)
	gridTitle.Visible = stage >= 2
	if stage >= 2 then
		for i, id in ipairs(mc.shapes or {}) do
			local e = ShapeCatalog.get(id)
			if e then
				local g = ShapeCatalog.grade(e.grade)
				local chosen = id == mc.shape
				local card = new("TextButton", { LayoutOrder = i, BackgroundColor3 = CREAM, AutoButtonColor = true, Text = "", ZIndex = 13, Parent = grid })
				corner(card, 10)
				new("UIStroke", { Color = chosen and GREEN or (g and g.color or SOFT), Thickness = chosen and 4 or 2, Parent = card })
				preview(card, e)
				new("TextLabel", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.new(1, -6, 0, 16), BackgroundTransparency = 1, FontFace = UI.F.heavy, TextSize = 17, TextColor3 = BROWN, Text = e.name, ZIndex = 14, Parent = card })
				new("TextLabel", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -1), Size = UDim2.new(1, -6, 0, 13), BackgroundTransparency = 1, FontFace = UI.F.heavy, TextSize = 13, TextColor3 = g and g.color or SOFT, Text = chosen and "만드는 중" or (g and g.label or ""), ZIndex = 14, Parent = card })
				card.Activated:Connect(function()
					if not chosen then
						act("machineShape", id, mc.stage)
					end
				end)
				table.insert(cards, card)
			end
		end
	end
	-- 다음 기계
	local nx = mc.next
	nextRow.Visible = true
	if nx then
		nextL.Text = string.format("다음 기계: %s\nLv%d부터 · %s", nx.name or "", nx.level or 0, UI.won(nx.price or 0))
		buyBtn.Visible = true
	else
		nextL.Text = "가게 기계는 마지막 단계예요 (다음은 공장)"
		buyBtn.Visible = false
	end
end

buyBtn.Activated:Connect(function()
	act("buy", "machine")
end)
makeBtn.Activated:Connect(function()
	local stage = makeBtn:GetAttribute("Stage")
	if stage ~= 2 and stage ~= 3 then
		return
	end
	local MachineMake = require(script.Parent:WaitForChild("MachineMake"))
	gui.Enabled = false
	local ok, why = MachineMake.start(stage)
	if not ok then
		gui.Enabled = true
		msgL.TextColor3 = RED
		msgL.Text = tostring(why or "")
	end
end)
closeBtn.Activated:Connect(function()
	gui.Enabled = false
end)

local function open(stage)
	openStage = stage
	gui.Enabled = true
	msgL.Text = ""
	render()
	task.spawn(function()
		local ok, s = pcall(function()
			return Remotes:WaitForChild("GetPlayerState"):InvokeServer()
		end)
		if ok and s then
			state = s
			if gui.Enabled then
				render()
			end
		end
	end)
end

Remotes:WaitForChild("PlayerState").OnClientEvent:Connect(function(s)
	state = s
	if gui.Enabled then
		render()
	end
end)

-- 안내(F): 기계 앞 · 빈 기계 자리 → 내 가게일 때만 화면 열기
local function hookPrompt(plot, pr)
	if pr:GetAttribute("Hooked") then
		return
	end
	pr:SetAttribute("Hooked", true)
	pr.Triggered:Connect(function()
		if isOwner(plot) then
			open(pr:GetAttribute("MachineStage")) -- 빈 자리 안내는 nil → 다음 기계 사기 화면
		end
	end)
end

local function watchPlot(plot)
	local function isMachine(c)
		return c:IsA("Model") and (c.Name == "Machine" or c.Name:match("^Machine%d$") ~= nil)
	end
	local function scan()
		for _, c in ipairs(plot:GetChildren()) do
			if isMachine(c) then
				setupMachine(plot, c)
			end
		end
		for _, d in ipairs(plot:GetDescendants()) do
			if d:IsA("ProximityPrompt") and d.Name == "MachinePrompt" then
				d.Enabled = isOwner(plot)
				hookPrompt(plot, d)
			end
		end
	end
	scan()
	local pending = false
	plot.DescendantAdded:Connect(function(d)
		if (d.Parent == plot and isMachine(d)) or (d:IsA("ProximityPrompt") and d.Name == "MachinePrompt") then
			task.defer(scan)
		elseif d:IsA("BasePart") and not pending then
			-- 기계 부품이 나중에 들어옴 (스트리밍) → 잠깐 모았다가 다시 훑음
			local m = d.Parent -- 부지 바로 아래 조상 = 기계 모델
			while m and m.Parent ~= plot do
				m = m.Parent
			end
			if m and isMachine(m) and not m:GetAttribute("Popping") then
				pending = true
				task.delay(0.5, function()
					pending = false
					if m.Parent then
						setupMachine(plot, m, true)
					end
				end)
			end
		end
	end)
	plot:GetAttributeChangedSignal("OwnerUserId"):Connect(scan)
end

task.spawn(function()
	local folder = workspace:WaitForChild("ShopPlots")
	for _, p in ipairs(folder:GetChildren()) do
		watchPlot(p)
	end
	folder.ChildAdded:Connect(watchPlot)
end)

-- ── 가게 알바생 연출 (D34·D36·D43, 2026-11-24) ──
-- 서버 GrowthService가 미니미를 맡은 자리 옆에 세움: Helper_steel/_pink/_line (StationKey "m2"/"m3"/"m4"),
-- Helper_display ("display"), Helper_cashier ("cashier"). 속성 Working = 일하는 중.
-- 일하는 동안 그 자리 동작을 되풀이하고, 쉬거나 멀면(HELPER_DIST) 멈춘 자세 (폰 성능: 가까이 있을 때만 움직임).
-- 화로 알바는 2026-11-24에 없어지고 2단계 기계 알바(m2, 국자 2개 번갈아 젓기)로 합쳐짐. 손 작업대 화로에는 알바를 안 그림 (Making/HelperLadles)
local HELPER_DIST = 70
local H_JOINTS = { R = { "RightUpperArm", "RightShoulder" }, L = { "LeftUpperArm", "LeftShoulder" }, W = { "UpperTorso", "Waist" }, N = { "Head", "Neck" } }
local function rad(x)
	return math.rad(x)
end
local H_MOTION = {
	-- 2 철제 판매기: 국자 두 개를 번갈아 젓고, 6초마다 레버 당기기
	m2 = function(t)
		local c = t % 6
		if c > 5 then
			local k = math.sin((c - 5) * math.pi)
			return { R = CFrame.Angles(rad(-100 + 70 * k), 0, 0), W = CFrame.Angles(rad(8 * k), 0, 0) }
		end
		local a = t * 4
		return { R = CFrame.Angles(rad(-55 + 10 * math.sin(a)), rad(15 * math.cos(a)), 0), L = CFrame.Angles(rad(-55 + 10 * math.sin(a + math.pi)), rad(15 * math.cos(a + math.pi)), 0) }
	end,
	-- 3 분홍 자판기: 버튼 누르기 → 컵 젓기 → 손잡이 누르기 (6초 한 바퀴)
	m3 = function(t)
		local c = t % 6
		if c < 1.5 then
			local k = math.max(0, math.sin(c / 1.5 * math.pi * 2))
			return { R = CFrame.Angles(rad(-85 - 10 * k), 0, rad(-8)), N = CFrame.Angles(rad(-5), 0, 0) }
		elseif c < 4 then
			local a = t * 5
			return { R = CFrame.Angles(rad(-60 + 8 * math.sin(a)), rad(14 * math.cos(a)), 0), N = CFrame.Angles(rad(-15), 0, 0) }
		end
		local k = math.sin((c - 4) / 2 * math.pi)
		return { R = CFrame.Angles(rad(-120 + 80 * k), 0, 0), L = CFrame.Angles(rad(-120 + 80 * k), 0, 0), W = CFrame.Angles(rad(10 * k), 0, 0) }
	end,
	-- 4 연속 생산 설비: 레버 당기고 쟁반 확인 (몸을 숙여 들여다봄)
	m4 = function(t)
		local c = t % 5
		if c < 1.6 then
			local k = math.sin(c / 1.6 * math.pi)
			return { R = CFrame.Angles(rad(-110 + 80 * k), 0, 0), W = CFrame.Angles(rad(6 * k), 0, 0) }
		end
		return { R = CFrame.Angles(rad(-35), 0, 0), W = CFrame.Angles(rad(15), rad(12 * math.sin(t * 0.8)), 0), N = CFrame.Angles(rad(-18), rad(18 * math.sin(t * 0.8)), 0) }
	end,
	-- 진열: 진열장 쪽으로 손을 뻗어 정리
	display = function(t)
		local k = (math.sin(t * 1.6) + 1) / 2
		return { R = CFrame.Angles(rad(-50 - 30 * k), 0, rad(-10 * k)), W = CFrame.Angles(rad(8), 0, 0), N = CFrame.Angles(rad(-10), 0, 0) }
	end,
	-- 계산: 가끔 손을 흔들어 손님 맞이
	cashier = function(t)
		local c = t % 7
		if c > 5.5 then
			local k = math.sin((c - 5.5) / 1.5 * math.pi)
			return { R = CFrame.Angles(rad(-150 * k), 0, rad(20 * math.sin(t * 10) * k)) }
		end
		return { R = CFrame.Angles(rad(-30), 0, 0), L = CFrame.Angles(rad(-30), 0, 0) }
	end,
}
local function helperPose(m, pose)
	for key, j in pairs(H_JOINTS) do
		local part = m:FindFirstChild(j[1])
		local motor = part and part:FindFirstChild(j[2])
		if motor and motor:IsA("Motor6D") then
			local base = motor:GetAttribute("BaseC0")
			if base == nil then
				base = motor.C0
				motor:SetAttribute("BaseC0", base)
			end
			motor.C0 = pose and pose[key] and base * pose[key] or base
		elseif motor and motor:IsA("AnimationConstraint") then
			-- 새 아바타 관절은 앞뒤(X) 회전 방향이 Motor6D와 반대 → X만 뒤집음 (2026-11-24: 손이 몸 뒤로 가던 것)
			local cf = pose and pose[key]
			if cf then
				local rx, ry, rz = cf:ToEulerAnglesXYZ()
				cf = CFrame.Angles(-rx, ry, rz)
			end
			motor.Transform = cf or CFrame.identity
		end
	end
end
-- PreSimulation(애니메이션 다음, 물리 전)에 넣어야 함: 미니미 Animator가 매 프레임 관절 Transform을 지우므로
-- Heartbeat에서 넣으면 화면에 안 나옴 (2026-11-24 Studio에서 확인)
RunService.PreSimulation:Connect(function()
	local folder = workspace:FindFirstChild("ShopPlots")
	local cam = workspace.CurrentCamera
	if not (folder and cam) then
		return
	end
	local camPos = cam.CFrame.Position
	local now = workspace:GetServerTimeNow()
	for _, plot in ipairs(folder:GetChildren()) do
		for _, m in ipairs(plot:GetChildren()) do
			local key = m:IsA("Model") and m:GetAttribute("StationKey")
			local motion = key and H_MOTION[key]
			if motion and not m:GetAttribute("Carrying") then -- 진열대로 걸어가는 중이면 HelperCarry가 움직임
				local root = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart
				local on = m:GetAttribute("Working") == true
				local near = root and (root.Position - camPos).Magnitude < HELPER_DIST
				if on and near then
					helperPose(m, motion(now + #key * 0.41))
					m:SetAttribute("Posed", true)
				elseif m:GetAttribute("Posed") then
					helperPose(m, nil) -- 쉬는 중이거나 멀면 멈춘 자세
					m:SetAttribute("Posed", false)
				end
			end
		end
	end
end)
