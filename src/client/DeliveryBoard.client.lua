-- 출고장 벽 칠판 (D47 대량 납품, 묶음 1201): 내 공장 출고장 벽의 칠판에 주문 3칸 요약을 분필 글씨로.
--   칠판 자리 = 내 가게 부지 안 Part "DeliveryBoard" (또는 속성 DeliveryBoard = true인 Part, 3D·저장 세션이 놓음).
--   그 Part 앞면(Front, 다르면 속성 BoardFace = "Back" 등)에 내 화면에서만 SurfaceGui를 붙임. 글은 client/DeliveryUi.summary.
--   칠판이 아직 없으면 아무것도 안 함.
--   묶음 1207: 칠판을 누르거나(화면 터치) 가까이서 [납품 주문] 프롬프트를 쓰면 공장 제어대 [납품] 탭과 같은 창(DeliveryUi.mountTab)이 뜸.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiStyle"))
local Delivery = require(script.Parent:WaitForChild("DeliveryUi"))
local new = UI.new

local me = Players.LocalPlayer
local playerGui = me:WaitForChild("PlayerGui")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local CHALK = Color3.fromRGB(245, 242, 228)
local BOARD = Color3.fromRGB(46, 74, 58)

local state = nil
Remotes:WaitForChild("PlayerState").OnClientEvent:Connect(function(s)
	state = s
end)
task.spawn(function()
	local ok, s = pcall(function()
		return Remotes:WaitForChild("GetPlayerState"):InvokeServer()
	end)
	if ok and s and not state then
		state = s
	end
end)

local function myPlot()
	local plots = workspace:FindFirstChild("ShopPlots")
	local i = me:GetAttribute("PlotIndex")
	return plots and i and plots:FindFirstChild("Plot" .. i)
end

local function findBoard(plot)
	local b = plot:FindFirstChild("DeliveryBoard", true)
	if b and b:IsA("BasePart") then
		return b
	end
	for _, d in ipairs(plot:GetDescendants()) do
		if d:IsA("BasePart") and d:GetAttribute("DeliveryBoard") == true then
			return d
		end
	end
	return nil
end

---------------------------------------------------------------- 납품 주문 창 (칠판에서 열기)
local winGui = UI.screen("DeliveryBoardUi", 8, playerGui)
local winRoot = UI.root(winGui)
local fit = UI.fitter(winRoot)
local win = UI.window({ Name = "Window", Title = "납품 주문", Position = UDim2.new(0.5, 0, 0.5, 8), Size = UDim2.fromOffset(700, 380), ZIndex = 10, Parent = winRoot })
fit(win, 700, 380, true)
win.Visible = false
win.Body.Size = UDim2.new(1, -28, 1, -34 - 14 - 26)
local winMsg = UI.text({ Text = "", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 20, 1, -8), Size = UDim2.new(1, -40, 0, 22), TextSize = 16, TextColor3 = UI.C.white, Outline = UI.C.woodDark, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 12, Parent = win })
local page = new("Frame", { Name = "Page", Position = UDim2.fromOffset(10, 30), Size = UDim2.new(1, -20, 1, -40), BackgroundTransparency = 1, Visible = false, ZIndex = 12, Parent = win.Body })
local tab
tab = Delivery.mountTab(page, {
	msg = function(text, good)
		winMsg.TextColor3 = good and UI.C.good or UI.C.bad
		winMsg.Text = text
	end,
	refresh = function()
		local ok, st = pcall(function()
			return Remotes.GetPlayerState:InvokeServer()
		end)
		if ok and st then
			state = st
		end
		tab.render(state)
	end,
})
local function openWindow(on)
	win.Visible = on
	page.Visible = on -- 닫혀 있으면 DeliveryUi가 2초마다 서버에 묻지 않게
	if on then
		winMsg.Text = ""
		tab.render(state)
	end
end
win.Close.Activated:Connect(function()
	openWindow(false)
end)
Remotes:WaitForChild("PlayerState").OnClientEvent:Connect(function(s)
	if win.Visible then
		tab.render(s)
	end
end)

local board, gui, lines, tag = nil, nil, {}, nil
local prompt = nil
local function build(part)
	if gui then
		gui:Destroy()
	end
	table.clear(lines)
	local face = Enum.NormalId[part:GetAttribute("BoardFace") or "Front"] or Enum.NormalId.Front
	gui = new("SurfaceGui", {
		Name = "DeliveryBoardGui",
		Adornee = part,
		Face = face,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 40,
		LightInfluence = 0.2,
		ResetOnSpawn = false,
		Parent = playerGui,
	})
	-- 칠판 전체가 버튼 (누르면 납품 주문 창)
	local bg = new("TextButton", { Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1), BackgroundColor3 = BOARD, Parent = gui }, {
		UI.stroke(UI.C.wood, 10),
		new("UIPadding", { PaddingLeft = UDim.new(0.04, 0), PaddingRight = UDim.new(0.04, 0), PaddingTop = UDim.new(0.05, 0), PaddingBottom = UDim.new(0.05, 0) }),
		new("UIListLayout", { Padding = UDim.new(0.02, 0), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local function chalk(order, h, size)
		local t = new("TextLabel", {
			LayoutOrder = order,
			Size = UDim2.new(1, 0, h, 0),
			BackgroundTransparency = 1,
			FontFace = UI.F.heavy,
			TextColor3 = CHALK,
			TextScaled = true,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = "",
			Parent = bg,
		})
		new("UITextSizeConstraint", { MaxTextSize = size, Parent = t })
		return t
	end
	local title = chalk(0, 0.16, 60)
	title.Text = "📦 오늘의 납품 주문"
	title.TextXAlignment = Enum.TextXAlignment.Center
	for k = 1, 3 do
		lines[k] = { title = chalk(k * 2 - 1, 0.13, 40), sub = chalk(k * 2, 0.11, 30) }
		lines[k].sub.TextColor3 = Color3.fromRGB(214, 226, 200)
	end
	tag = chalk(9, 0.08, 24)
	tag.TextXAlignment = Enum.TextXAlignment.Right
	bg.Activated:Connect(function()
		openWindow(not win.Visible)
	end)
	-- 가까이 가면 [납품 주문] 프롬프트 (내 화면에서만, PromptStyle이 꾸밈)
	if prompt then
		prompt:Destroy()
	end
	prompt = new("ProximityPrompt", { Name = "DeliveryBoardPrompt", ActionText = "납품 주문", ObjectText = "칠판", HoldDuration = 0, MaxActivationDistance = 12, RequiresLineOfSight = false, Parent = part })
	prompt.Triggered:Connect(function()
		openWindow(true)
	end)
end

local function update()
	local d = Delivery.data(state)
	for k = 1, 3 do
		local l = lines[k]
		if l then
			if d then
				local t, s = Delivery.summary(d.orders and d.orders[k] or { empty = true, nextAt = 0 }, d.box)
				l.title.Text = string.format("%d. %s", k, t)
				l.sub.Text = "   " .. s
			else
				l.title.Text = string.format("%d. …", k)
				l.sub.Text = ""
			end
		end
	end
	if tag then
		tag.Text = d and d.sample and "(예시 주문)" or "눌러서 주문 고르기"
	end
end

task.spawn(function()
	while true do
		local plot = myPlot()
		local part = plot and findBoard(plot)
		if part ~= board then
			board = part
			if part then
				build(part)
			elseif gui then
				gui:Destroy()
				gui = nil
				table.clear(lines)
				if prompt then
					prompt:Destroy()
					prompt = nil
				end
				openWindow(false)
			end
		end
		if gui then
			update()
		end
		task.wait(1)
	end
end)
