-- 가게 냉장고·서랍장 (2026-11-24 사용자 "냉장고랑 냉장고 옆 서랍장 기능 구현", 판매 세션)
--  - 내 가게의 냉장고(Role "냉장고")를 누르면 식재료(설탕·소다), 서랍장(Role "서랍장")을 누르면 그 밖의 재료 창
--  - 칸마다 보유 수 / 최대, 묶음 1·5·10개 사기 버튼 3개 (Remotes.BuyIngredient, 재료 상점과 같은 값, G.BuyPacks). 묶음 목록은 GrowthConfig.StorageGroups
--  - 제작 화면이 열려 있으면 안 열림. 너무 멀리서(40칸 밖)는 안 됨
--  - 가까이 가면 "냉장고 열기"·"서랍장 열기" 버튼(ProximityPrompt, 내 화면에만)도 뜸 (2026-11-24 사용자 요청)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local G = require(Shared:WaitForChild("GrowthConfig"))
local UI = require(Shared:WaitForChild("UiStyle"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local C = UI.C
local new = UI.new

local MAX_DISTANCE = 40

local ING = {}
for _, ing in ipairs(G.Ingredients) do
	ING[ing.id] = ing
end
local GROUP_BY_ROLE = {}
for _, g in ipairs(G.StorageGroups) do
	GROUP_BY_ROLE[g.role] = g
end

local gui = UI.screen("StorageUi", 7, playerGui)
local root = UI.root(gui)
local fit = UI.fitter(root)
local BUY_PACKS = G.BuyPacks or { 1, 5, 10 }
local win = UI.window({ Name = "Window", Title = "냉장고", Position = UDim2.new(0.5, 0, 0.5, 8), Size = UDim2.fromOffset(640, 340), ZIndex = 10, Parent = root })
fit(win, 640, 365, true) -- 화면 비율 창 (2026-11-24)
win.Visible = false
local body = win.Body
body.Size = UDim2.new(1, -28, 1, -34 - 14 - 26)
local msg = UI.text({ Text = "", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 20, 1, -8), Size = UDim2.new(1, -40, 0, 22), TextSize = 16, TextColor3 = C.white, Outline = C.woodDark, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 12, Parent = win })
local function setMsg(text, good)
	msg.Text = text
	local s = msg:FindFirstChildOfClass("UIStroke")
	if s then
		s.Color = good and C.good or C.bad
	end
end
-- 묶음 1209: 재료가 늘어(서랍장 7개) 한 화면에 5칸까지, 넘치면 옆으로 밀어 봄
local GRID_VIEW = 5
local grid = new("ScrollingFrame", {
	Name = "Grid",
	Position = UDim2.fromOffset(10, 10),
	Size = UDim2.new(1, -20, 1, -82),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollingDirection = Enum.ScrollingDirection.X,
	ScrollBarThickness = 8,
	ScrollBarImageColor3 = C.cream,
	AutomaticCanvasSize = Enum.AutomaticSize.X,
	CanvasSize = UDim2.new(),
	ZIndex = 12,
	Parent = body,
}, {
	new("UIGridLayout", { CellSize = UDim2.new(0.25, -8, 1, -4), CellPadding = UDim2.fromOffset(10, 10), FillDirection = Enum.FillDirection.Vertical, HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }),
})

-- 냉장고·서랍장 업그레이드 (D57, 2026-11-26): 아래 줄 = 다음 단계 이름·한도 + [업그레이드 · 값]
-- 서버 GrowthAction("storageUp", "fridge" | "drawer"), 상태 storageTier = { fridge, drawer } · ingredientMax[id]
local TIERS = G.StorageTiers or {
	fridge = {
		{ name = "냉장고", level = 1, cost = 0, max = 100 },
		{ name = "큰 냉장고", level = 5, cost = 1500, max = 300 },
		{ name = "업소용 냉장고", level = 12, cost = 8000, max = 1000 },
		{ name = "대형 저온 창고", level = 20, cost = 30000, max = 3000 },
	},
	drawer = {
		{ name = "서랍장", level = 1, cost = 0, max = 100, coal = 20 },
		{ name = "큰 서랍장", level = 5, cost = 800, max = 300, coal = 60 },
		{ name = "업소용 서랍장", level = 12, cost = 4000, max = 1000, coal = 200 },
		{ name = "대형 서랍장", level = 20, cost = 15000, max = 3000, coal = 600 },
	},
}
local upBar = UI.card({ Name = "Upgrade", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -8), Size = UDim2.new(1, -20, 0, 62), ZIndex = 12, Parent = body })
local upText = UI.text({ Text = "", Position = UDim2.fromOffset(12, 4), Size = UDim2.new(1, -210, 1, -8), TextSize = 16, FontFace = UI.F.bold, TextWrapped = true, ZIndex = 13, Parent = upBar })
local upBtn = UI.button({ Name = "UpgradeButton", Text = "업그레이드", Color = C.yellow, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(186, 50), TextSize = 17, ZIndex = 13, Parent = upBar })

local state = nil
local current = nil -- 지금 연 묶음
local haveText, buyButtons = {}, {}
local busy = false

local function refresh()
	for id, t in pairs(haveText) do
		local n = state and state.ingredients and state.ingredients[id] or 0
		local cap = state and state.ingredientMax and state.ingredientMax[id] or G.IngredientMax -- 냉장고·서랍장 한도 (D57)
		t.Text = string.format("보유 %d / %d", n, cap)
	end
	for _, info in ipairs(buyButtons) do
		UI.setButton(info.button, { Enabled = state ~= nil and state.coins >= info.price })
	end
	-- 업그레이드 줄
	local key = current and current.key
	local list = key and TIERS[key]
	if list then
		local tier = (state and state.storageTier and state.storageTier[key]) or 0
		local now, nxt = list[tier + 1], list[tier + 2]
		if nxt then
			local lv = state and state.level or 1
			upText.Text = string.format("지금 %s · 재료마다 %d개\n다음: %s · %d개%s · Lv%d", now.name, now.max, nxt.name, nxt.max, nxt.coal and string.format(" (연탄 %d)", nxt.coal) or "", nxt.level)
			UI.setButton(upBtn, { Text = lv < nxt.level and ("Lv" .. nxt.level .. "부터") or ("업그레이드 · " .. UI.won(nxt.cost)), Enabled = state ~= nil and lv >= nxt.level and state.coins >= nxt.cost })
		else
			upText.Text = string.format("%s · 재료마다 %d개 (가장 큰 단계)", now.name, now.max)
			UI.setButton(upBtn, { Text = "최고 단계", Enabled = false })
		end
	end
end

upBtn.Activated:Connect(function()
	if busy or not upBtn:GetAttribute("Enabled") or not current then
		return
	end
	busy = true
	local ok, res = pcall(function()
		return Remotes.GrowthAction:InvokeServer("storageUp", current.key)
	end)
	busy = false
	if ok and type(res) == "table" and res.ok then
		UI.coinSound()
		setMsg(res.msg or "업그레이드했어요!", true)
	else
		setMsg((ok and type(res) == "table" and (res.reason or res.msg)) or "업그레이드할 수 없어요", false)
	end
end)

local function build(group)
	for _, c in ipairs(grid:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	haveText, buyButtons = {}, {}
	-- 칸 너비 = 재료 수에 맞춤 (4~5칸이면 꽉 차게, 6칸 넘으면 5칸 너비로 두고 옆으로 밀기, 묶음 1209)
	local layout = grid:FindFirstChildOfClass("UIGridLayout")
	if layout then
		local n = math.clamp(#group.ids, 4, GRID_VIEW)
		local over = #group.ids > GRID_VIEW
		layout.CellSize = UDim2.new(1 / n, -8, 1, over and -12 or -4)
		layout.HorizontalAlignment = over and Enum.HorizontalAlignment.Left or Enum.HorizontalAlignment.Center
	end
	grid.CanvasPosition = Vector2.zero
	for i, id in ipairs(group.ids) do
		local ing = ING[id]
		if ing then
			local card = UI.card({ Name = id, LayoutOrder = i, ZIndex = 13, Parent = grid })
			local iconBox = new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 8), Size = UDim2.fromOffset(56, 56), BackgroundColor3 = C.tan, ZIndex = 14, Parent = card }, { UI.corner(12), UI.stroke(C.line, 2) })
			UI.ingredientIcon(ing, iconBox, 32, 15)
			UI.text({ Text = ing.name, Position = UDim2.fromOffset(4, 66), Size = UDim2.new(1, -8, 0, 22), TextSize = 19, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 14, Parent = card })
			haveText[id] = UI.text({ Text = "", Position = UDim2.fromOffset(4, 88), Size = UDim2.new(1, -8, 0, 18), TextSize = 14, FontFace = UI.F.bold, TextColor3 = C.soft, TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 14, Parent = card })
			-- 묶음 버튼 3개 (위에서 아래로 ×1 / ×5 / ×10)
			for k, packs in ipairs(BUY_PACKS) do
				local units, price = ing.pack * packs, ing.price * packs
				local b = UI.button({
					Name = string.format("Buy_%s_%d", id, units),
					Text = string.format("+%d · %s", units, UI.won(price)),
					Color = k == 1 and C.yellow or (k == 2 and C.green or C.cyan),
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.new(0.5, 0, 0, 110 + (k - 1) * 40),
					Size = UDim2.new(1, -14, 0, 36),
					TextSize = 16,
					ZIndex = 14,
					Parent = card,
				})
				table.insert(buyButtons, { button = b, price = price })
				b.Activated:Connect(function()
					if busy or not b:GetAttribute("Enabled") then
						return
					end
					busy = true
					local ok, res = pcall(function()
						return Remotes.BuyIngredient:InvokeServer(id, packs)
					end)
					if ok and type(res) == "table" and res.ok then
						UI.coinSound()
						setMsg(string.format("%s %d개를 넣었어요", ing.name, units), true)
					else
						setMsg((ok and type(res) == "table" and res.reason) or "살 수 없어요", false)
					end
					busy = false
				end)
			end
		end
	end
	refresh()
end

-- 닫은 뒤 바로 다시 열리지 않게 (2026-11-25 묶음 시험: 냉장고 바로 옆에서 [X]를 누르면 같은 클릭이 냉장고에 닿아 다시 열림)
-- 닫으면 잠금 → 냉장고·서랍장에서 LEAVE 스터드 넘게 멀어졌다가 다시 와야 열림
local LEAVE = (G.PromptDistance or 6) + 4
local closedLock = false

local function open(group)
	if closedLock then
		return
	end
	current = group
	local plank = win:FindFirstChild("Title")
	local title = plank and plank:FindFirstChild("Text")
	if title and title:IsA("TextLabel") then
		title.Text = group.title
	end
	build(group)
	setMsg("", true)
	win.Visible = true
end

win.Close.Activated:Connect(function()
	win.Visible = false
	closedLock = true
end)

Remotes:WaitForChild("PlayerState").OnClientEvent:Connect(function(s)
	state = s
	if win.Visible then
		refresh()
	end
end)
task.spawn(function()
	local ok, s = pcall(function()
		return Remotes.GetPlayerState:InvokeServer()
	end)
	if ok and s then
		state = s
	end
end)

local function myPlot()
	local idx = player:GetAttribute("PlotIndex")
	local plots = workspace:FindFirstChild("ShopPlots")
	local plot = idx and plots and plots:FindFirstChild("Plot" .. idx)
	if plot and plot:GetAttribute("OwnerUserId") == player.UserId then
		return plot
	end
	return nil
end

local function making()
	local ms = playerGui:FindFirstChild("MakingScreen")
	return ms and ms.Enabled
end

local function targets(plot)
	local list = {}
	for _, d in ipairs(plot:GetDescendants()) do
		if d:IsA("BasePart") and GROUP_BY_ROLE[d:GetAttribute("Role") or ""] then
			table.insert(list, d)
		end
	end
	return list
end

local function tryOpen(screenPos)
	if making() or player:GetAttribute("Building") == true then -- 꾸미기 중에는 꾸미기만 (2026-11-27)
		return
	end
	local plot = myPlot()
	if not plot then
		return
	end
	local cam = workspace.CurrentCamera
	local ray = cam:ViewportPointToRay(screenPos.X, screenPos.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = targets(plot)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	if not hit then
		return
	end
	local char = player.Character
	local rootPart = char and char:FindFirstChild("HumanoidRootPart")
	if rootPart and (rootPart.Position - hit.Position).Magnitude > MAX_DISTANCE then
		return
	end
	local group = GROUP_BY_ROLE[hit.Instance:GetAttribute("Role") or ""]
	if group then
		open(group)
	end
end

-- 가까이 가면 뜨는 열기 버튼 (내 가게 냉장고·서랍장에만, 이 화면에서만 만듦)
local prompts = {}
local function syncPrompts()
	local plot = myPlot()
	local want = {}
	if plot then
		for _, part in ipairs(targets(plot)) do
			want[part] = true
		end
	end
	for part, pr in pairs(prompts) do
		if not want[part] or not part.Parent then
			pr:Destroy()
			prompts[part] = nil
		end
	end
	for part in pairs(want) do
		if not prompts[part] then
			local group = GROUP_BY_ROLE[part:GetAttribute("Role")]
			local pr = Instance.new("ProximityPrompt")
			pr.Name = "StoragePrompt"
			pr.ActionText = group.role .. " 열기"
			pr.ObjectText = group.title
			pr.KeyboardKeyCode = Enum.KeyCode.E
			pr.HoldDuration = 0
			pr.MaxActivationDistance = G.PromptDistance or 6 -- 기계·가구 버튼 거리 (GrowthConfig, 2026-11-24)
			pr.RequiresLineOfSight = false
			pr.Parent = part
			pr.Triggered:Connect(function()
				if not making() then
					open(group)
				end
			end)
			prompts[part] = pr
		end
	end
end
player:GetAttributeChangedSignal("PlotIndex"):Connect(syncPrompts)

-- 마우스: 거의 안 움직이고 뗐을 때 (카메라 돌리기와 구분). 터치: 톡 친 자리
local downAt = nil
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.UserInputType == Enum.UserInputType.MouseButton1 then
		downAt = Vector2.new(input.Position.X, input.Position.Y)
	end
end)
UserInputService.InputEnded:Connect(function(input, processed)
	if input.UserInputType == Enum.UserInputType.MouseButton1 and downAt then
		local p = Vector2.new(input.Position.X, input.Position.Y)
		local moved = (p - downAt).Magnitude
		downAt = nil
		if not processed and moved < 8 then
			tryOpen(p)
		end
	end
end)
UserInputService.TouchTapInWorld:Connect(function(pos, processedByUI)
	if not processedByUI then
		tryOpen(pos)
	end
end)

-- 제작 화면이 열리면 닫음, 열기 버튼은 제작 중에 숨김. 가게가 바뀌거나 부품이 늦게 와도(스트리밍) 버튼을 다시 맞춤
task.spawn(function()
	local n = 0
	while true do
		task.wait(0.5)
		local mk = making()
		if win.Visible and mk then
			win.Visible = false
		end
		-- 닫은 뒤 잠금: 가장 가까운 냉장고·서랍장에서 멀어지면 풂
		if closedLock then
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local near = math.huge
			for part in pairs(prompts) do
				if root and part.Parent then
					near = math.min(near, (part.Position - root.Position).Magnitude)
				end
			end
			if near > LEAVE then
				closedLock = false
			end
		end
		for _, pr in pairs(prompts) do
			pr.Enabled = not mk and not closedLock
		end
		n += 1
		if n % 6 == 1 then
			pcall(syncPrompts)
		end
	end
end)
