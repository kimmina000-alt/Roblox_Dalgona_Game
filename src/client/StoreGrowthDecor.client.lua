-- 가게 성장 시험(1230) [꾸미기] 창: 서버 StoreGrowthService와 짝 (Remotes.StoreGrowthAction, 저장 안 함)
--   가게 앞 [꾸미기] 버튼(DecorPrompt, F) → 넓고 낮은 창 (휴대폰 가로 약 750x310에 들어가게)
--     [색] 탭: 재질 종류(나무·색 1~4·벽·조명·파라솔) 고르고 → 팔레트 칸 하나 누르면 바로 칠함. "기본" = 원래 모습
--     [지붕] 탭 (1293): 기본 + 4가지 카드, 누르면 바로 바뀜. 지붕이 없는 단계(서버 상태 hasRoof)에서는 탭을 숨김
--     [가구] 탭: 가구 카드 누르면 가게 안 빈자리에 놓고 바로 옮기기. [놓은 가구 옮기기] = 땅에 놓인 가구를 눌러 고름
--   옮기기: 창을 닫고 아래 띠 [돌리기] [치우기] [다 됐어요]. 화면을 누르거나 끌면 고른 가구가 그 자리로 (내 화면에서 먼저 움직이고
--           초록/빨강 테두리로 놓을 수 있는지 보여 줌, 판정은 shared/StoreGrowthRules와 서버가 같이 함). [다 됐어요]를 누르면 서버에 놓음.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UI = require(Shared:WaitForChild("UiStyle"))
local R = require(Shared:WaitForChild("StoreGrowthRules"))

local player = Players.LocalPlayer
local new = UI.new
local C = UI.C

local fn -- Remotes.StoreGrowthAction (서버가 시험을 켰을 때만 있음)
local folder -- workspace.StoreGrowth
local st -- 서버가 마지막으로 보낸 상태 { stage, info, colors, furn, catalog }

local function call(...)
	fn = fn or (ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("StoreGrowthAction"))
	if not fn then
		return nil
	end
	local ok, res = pcall(fn.InvokeServer, fn, ...)
	if ok and type(res) == "table" then
		if res.info then
			st = res
		end
		return res
	end
	return nil
end

---------------------------------------------------------------- 화면
local gui = UI.screen("StoreGrowthDecor", 30, player:WaitForChild("PlayerGui"))
local root = UI.root(gui)
local fit = UI.fitter(root)

local W, H = 720, 270
-- 1230 3차 사용자 "색 선택 창을 화면 아래쪽으로": 아래 가운데에 붙임 (가게가 위쪽에 보이게). UIScale은 기준점(아래 가운데)에서 줄어듦
local win, body = UI.window({
	Name = "DecorWindow",
	Title = "가게 꾸미기",
	Size = UDim2.fromOffset(W, H),
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -10),
	Parent = root,
	ZIndex = 10,
})
fit(win, W, H)
local Z = 12

local toast = UI.text({
	Name = "Toast",
	Text = "",
	TextSize = 20,
	TextColor3 = C.white,
	Outline = C.woodDark,
	TextXAlignment = Enum.TextXAlignment.Center,
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 70),
	Size = UDim2.fromOffset(520, 30),
	Visible = false,
	ZIndex = 40,
	Parent = root,
})
fit(toast)
local toastN = 0
local function say(text)
	toastN += 1
	local n = toastN
	toast.Text = text
	toast.Visible = true
	task.delay(1.8, function()
		if toastN == n then
			toast.Visible = false
		end
	end)
end

-- 왼쪽 탭
local tabs = {}
local pages = {}
local curTab = "color"
local function showTab(name)
	curTab = name
	for k, b in pairs(tabs) do
		UI.setButton(b, { Color = k == name and C.teal or C.grey })
		pages[k].Visible = k == name
	end
end
for i, t in ipairs({ { "color", "색" }, { "furn", "가구" }, { "roof", "지붕" } }) do
	tabs[t[1]] = UI.button({
		Text = t[2],
		Color = C.grey,
		TextSize = 22,
		Size = UDim2.fromOffset(90, 56),
		Position = UDim2.fromOffset(0, 8 + (i - 1) * 66),
		ZIndex = Z,
		Parent = body,
	})
	tabs[t[1]].MouseButton1Click:Connect(function()
		showTab(t[1])
	end)
	pages[t[1]] = new("Frame", {
		Name = t[1],
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(102, 0),
		Size = UDim2.new(1, -102, 1, 0),
		ZIndex = Z,
		Parent = body,
	})
end

---------------------------------------------------------------- [색] 탭
local colorPage = pages.color
local groupRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), Position = UDim2.fromOffset(0, 6), ZIndex = Z, Parent = colorPage }, {
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }),
})
local swatchRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 120), Position = UDim2.fromOffset(0, 62), ZIndex = Z, Parent = colorPage }, {
	new("UIGridLayout", { CellSize = UDim2.fromOffset(52, 52), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
})
local groupHint = UI.text({ Text = "", TextSize = 16, TextColor3 = C.soft, Position = UDim2.new(0, 0, 1, -26), Size = UDim2.new(1, 0, 0, 22), ZIndex = Z, Parent = colorPage })

local groupBtns = {}
local curGroup = R.GROUPS[1].id
local refreshColors

for i, g in ipairs(R.GROUPS) do
	-- 한 줄에 다 들어가게: 쪽 너비 590 ≥ 9 × 60 + 8 × 5 (1260: 5단계는 외벽·내벽이 따로 보여 최대 9개)
	local b = UI.button({ Text = g.name, Color = C.grey, TextSize = 16, Size = UDim2.fromOffset(60, 42), LayoutOrder = i, ZIndex = Z, Parent = groupRow })
	groupBtns[g.id] = b
	b.MouseButton1Click:Connect(function()
		curGroup = g.id
		refreshColors()
	end)
end

local function groupPresent(gid)
	-- 지금 건물에 그 재질 부품이 있는지 (없어도 고를 수 있음: 다음 단계에서 칠해짐)
	local m = folder and folder:FindFirstChild("Stage" .. tostring(st and st.stage))
	if not m then
		return true
	end
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") and d:GetAttribute("MatGroup") == gid then
			return true
		end
	end
	return false
end

-- 1260: 지금 건물에 안쪽 벽(wallInner) 부품이 있으면 "벽" 버튼은 "외벽", 옆에 "내벽" 버튼. 없으면 "벽" 하나
local function hasSplit()
	if not (folder and folder:FindFirstChild("Stage" .. tostring(st and st.stage))) then
		return false
	end
	for sid in pairs(R.SPLIT_OF) do
		if groupPresent(sid) then
			return true
		end
	end
	return false
end
local function groupShown(gid)
	if R.SPLIT_OF[gid] then
		return hasSplit()
	end
	-- 1277: 파라솔 1·2·진열장 테두리는 지금 건물에 그 부품이 있을 때만 (한 줄 9칸 안)
	local need = R.ONLY_IF_PRESENT and R.ONLY_IF_PRESENT[gid]
	if need and folder and folder:FindFirstChild("Stage" .. tostring(st and st.stage)) then
		return groupPresent(need)
	end
	return true
end

refreshColors = function()
	if not groupShown(curGroup) then
		curGroup = R.SPLIT_OF[curGroup] or curGroup -- 내벽 버튼이 없어지면 벽으로
		if not groupShown(curGroup) then
			curGroup = R.GROUPS[1].id -- 1277: 파라솔·진열장 버튼이 없는 단계면 첫 버튼(나무)으로
		end
	end
	local split = hasSplit()
	for gid, b in pairs(groupBtns) do
		b.Visible = groupShown(gid)
		UI.setButton(b, { Color = gid == curGroup and C.teal or C.grey, Text = gid == "wall" and (split and "외벽" or "벽") or nil })
	end
	for _, c in ipairs(swatchRow:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local picked = R.pick(st and st.colors, curGroup) or 0 -- 1260: 내벽·외벽을 안 골랐으면 벽 색이 골라진 것으로 보임
	local list = R.PALETTE[curGroup] or {}
	for idx = 0, #list do
		local col = list[idx] or C.cream
		local sw = new("TextButton", {
			Name = "Swatch" .. idx,
			Text = idx == 0 and "기본" or "",
			FontFace = UI.F.heavy,
			TextSize = 16,
			TextColor3 = C.ink,
			AutoButtonColor = true,
			BackgroundColor3 = col,
			LayoutOrder = idx,
			ZIndex = Z + 1,
			Parent = swatchRow,
		}, { UI.corner(14) })
		if idx == picked then
			-- 고른 칸 표시: 테두리 대신 가운데 흰 동그라미
			new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, idx == 0 and 0.85 or 0.5),
				Size = UDim2.fromOffset(16, 16),
				BackgroundColor3 = idx == 0 and C.teal or C.white,
				ZIndex = Z + 2,
				Parent = sw,
			}, { UI.corner("round") })
		end
		sw.MouseButton1Click:Connect(function()
			local res = call("color", curGroup, idx)
			if res and not res.ok then
				say(res.reason or "못 바꿨어요")
			end
			refreshColors()
		end)
	end
	local name = curGroup
	for _, g in ipairs(R.GROUPS) do
		if g.id == curGroup then
			name = g.name
		end
	end
	groupHint.Text = groupPresent((R.ONLY_IF_PRESENT and R.ONLY_IF_PRESENT[curGroup]) or curGroup) and (name .. " 색을 골라요. 가게가 커져도 그대로예요")
		or (name .. " 부품은 이 단계에 없어요. 골라 두면 다음 단계에서 칠해져요")
end

---------------------------------------------------------------- [지붕] 탭 (1293)
local roofPage = pages.roof
local roofRow = new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 150), Position = UDim2.fromOffset(0, 8), ZIndex = Z, Parent = roofPage }, {
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
})
UI.text({ Text = "지붕을 골라요. 가게가 커져도 그대로예요", TextSize = 16, TextColor3 = C.soft, Position = UDim2.new(0, 0, 1, -26), Size = UDim2.new(1, 0, 0, 22), ZIndex = Z, Parent = roofPage })

-- 카드 안 지붕 그림: 무늬를 네모 몇 개로
local function roofArt(card, k)
	local col = k == 0 and C.tan or R.ROOFS[k].color
	local art = new("Frame", { Position = UDim2.fromOffset(8, 10), Size = UDim2.fromOffset(94, 78), BackgroundColor3 = col, ClipsDescendants = true, ZIndex = Z + 2, Parent = card }, { UI.corner(12) })
	local function bar(x, y, w, h, c, r)
		new("Frame", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = c, BorderSizePixel = 0, ZIndex = Z + 3, Parent = art }, r and { UI.corner(r) } or {})
	end
	local dark = UI.darker(col, 0.86)
	if k == 1 then -- 슬레이트: 촘촘한 물결 골 + 겹친 줄
		for x = 6, 88, 10 do
			bar(x, 4, 4, 70, dark)
		end
		bar(4, 38, 86, 3, UI.darker(col, 0.72))
	elseif k == 2 then -- 기와: 둥근 칸을 엇갈려
		for row = 0, 3 do
			for i = 0, 5 do
				bar(i * 18 - (row % 2) * 9 + 3, row * 18 + 5, 15, 15, dark, 6)
			end
		end
	elseif k == 3 then -- 함석: 넓은 세로 골
		for x = 14, 80, 16 do
			bar(x, 4, 3, 70, dark)
		end
	elseif k == 4 then -- 초록 옥상: 흰 난간 안 초록 바닥 + 노란 물탱크
		art.BackgroundColor3 = Color3.fromRGB(226, 224, 214)
		bar(8, 8, 78, 62, col, 6)
		bar(58, 16, 20, 20, Color3.fromRGB(236, 200, 92), 10)
	end
end

local refreshRoof
refreshRoof = function()
	local on = st ~= nil and st.hasRoof == true
	tabs.roof.Visible = on
	if not on and curTab == "roof" then
		showTab("color")
	end
	for _, c in ipairs(roofRow:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	if not on then
		return
	end
	local picked = st.roof or 0
	for k = 0, #R.ROOFS do
		local card = new("TextButton", {
			Name = "Roof" .. k,
			Text = "",
			AutoButtonColor = true,
			BackgroundColor3 = k == picked and C.teal or C.cream, -- 고른 카드 = 청록 바탕
			Size = UDim2.fromOffset(110, 132),
			LayoutOrder = k,
			ZIndex = Z + 1,
			Parent = roofRow,
		}, { UI.corner(16) })
		roofArt(card, k)
		UI.text({
			Text = k == 0 and "기본" or R.ROOFS[k].name,
			TextSize = 18,
			TextColor3 = k == picked and C.white or nil,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(4, 94),
			Size = UDim2.new(1, -8, 0, 30),
			ZIndex = Z + 2,
			Parent = card,
		})
		card.MouseButton1Click:Connect(function()
			local res = call("roof", k)
			if res and not res.ok then
				say(res.reason or "못 바꿨어요")
			end
			refreshRoof()
		end)
	end
end

---------------------------------------------------------------- [가구] 탭
local furnPage = pages.furn
local moveBtn = UI.button({ Text = "놓은 가구 옮기기", Color = C.cyan, TextSize = 18, Size = UDim2.fromOffset(190, 42), Position = UDim2.fromOffset(0, 6), ZIndex = Z, Parent = furnPage })
local furnCount = UI.text({ Text = "", TextSize = 16, TextColor3 = C.soft, Position = UDim2.fromOffset(204, 6), Size = UDim2.new(1, -204, 0, 42), ZIndex = Z, Parent = furnPage })
local cards = new("ScrollingFrame", {
	BackgroundTransparency = 1,
	Position = UDim2.fromOffset(0, 58),
	Size = UDim2.new(1, 0, 1, -58),
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.X,
	ScrollingDirection = Enum.ScrollingDirection.X,
	ScrollBarThickness = 6,
	ScrollBarImageColor3 = C.tealDark,
	BorderSizePixel = 0,
	ZIndex = Z,
	Parent = furnPage,
}, {
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
})

local startMove -- 아래에서 정의

local function refreshFurn()
	for _, c in ipairs(cards:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	local n = st and #st.furn or 0
	furnCount.Text = string.format("놓은 가구 %d / %d", n, R.MAX_FURNITURE)
	if st and st.store and #(st.catalog or {}) == 0 then
		furnCount.Text ..= " · 보관함이 비었어요 (가구 상점에서 사요)" -- 1258
	end
	for i, key in ipairs(st and st.catalog or {}) do
		local card = new("TextButton", {
			Name = key,
			Text = "",
			AutoButtonColor = true,
			BackgroundColor3 = C.cream,
			Size = UDim2.fromOffset(104, 132),
			LayoutOrder = i,
			ZIndex = Z + 1,
			Parent = cards,
		}, { UI.corner(16) })
		new("Frame", { Position = UDim2.fromOffset(12, 10), Size = UDim2.new(1, -24, 0, 56), BackgroundColor3 = C.tan, ZIndex = Z + 2, Parent = card }, { UI.corner(12) })
		UI.text({ Text = "🪑", TextSize = 30, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(12, 10), Size = UDim2.new(1, -24, 0, 56), ZIndex = Z + 3, Parent = card })
		UI.text({
			Text = R.furnName(key),
			TextSize = 16,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Center,
			Position = UDim2.fromOffset(6, 70),
			Size = UDim2.new(1, -12, 0, 40),
			ZIndex = Z + 2,
			Parent = card,
		})
		local stock = st and st.store and st.store[key] -- 1258: 마을 자리 = 보관함 개수
		UI.text({ Text = stock and string.format("보관함 %d · 놓기", stock) or "놓기", TextSize = 15, TextColor3 = C.tealDark, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.new(0, 0, 1, -24), Size = UDim2.new(1, 0, 0, 20), ZIndex = Z + 2, Parent = card })
		card.MouseButton1Click:Connect(function()
			local res = call("add", key)
			if not res then
				return
			end
			if not res.ok then
				say(res.reason or "못 놓았어요")
				return
			end
			refreshFurn()
			startMove(res.id)
		end)
	end
end

---------------------------------------------------------------- 옮기기
local bar = new("Frame", {
	Name = "MoveBar",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -16),
	Size = UDim2.fromOffset(600, 76),
	BackgroundColor3 = C.cream2,
	Visible = false,
	ZIndex = 20,
	Parent = root,
}, { UI.corner(24) })
fit(bar, 600, 76)
local barText = UI.text({ Text = "", TextSize = 18, Position = UDim2.fromOffset(18, 0), Size = UDim2.new(1, -440, 1, 0), TextWrapped = true, ZIndex = 21, Parent = bar })
local rotBtn = UI.button({ Text = "돌리기", Color = C.yellow, TextSize = 19, Size = UDim2.fromOffset(120, 54), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -290, 0.5, 0), ZIndex = 21, Parent = bar })
local delBtn = UI.button({ Text = "치우기", Color = C.red, TextSize = 19, Size = UDim2.fromOffset(120, 54), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -150, 0.5, 0), ZIndex = 21, Parent = bar })
local okBtn = UI.button({ Text = "다 됐어요", Color = C.green, TextSize = 19, Size = UDim2.fromOffset(130, 54), AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), ZIndex = 21, Parent = bar })

local moving = false
local sel -- { id, f(상태 복사), model, x, z, r }
local hl = new("Highlight", { Name = "StoreGrowthPick", FillTransparency = 0.75, OutlineTransparency = 0, DepthMode = Enum.HighlightDepthMode.AlwaysOnTop, Enabled = false, Parent = workspace })
local dragging = false

local function site()
	return folder and folder:GetAttribute("SiteCFrame")
end

local function furnModel(id)
	local ff = folder and folder:FindFirstChild("Furniture")
	return ff and ff:FindFirstChild("F" .. tostring(id))
end

local function stateItem(id)
	for _, f in ipairs(st and st.furn or {}) do
		if f.id == id then
			return f
		end
	end
end

local function okHere()
	if not (sel and st) then
		return false
	end
	return R.check(st.info, st.furn, sel.f, sel.x, sel.z, sel.r)
end

local function showSel()
	if not sel then
		hl.Enabled = false
		barText.Text = "옮길 가구를 눌러 고르세요"
		UI.setButton(rotBtn, { Enabled = false })
		UI.setButton(delBtn, { Enabled = false })
		return
	end
	local s = site()
	if sel.model and s and st then
		sel.model:PivotTo(s * CFrame.new(sel.x, st.info.floor, sel.z) * CFrame.Angles(0, sel.r * math.pi / 2, 0))
	end
	local ok, reason = okHere()
	hl.Adornee = sel.model
	hl.Enabled = sel.model ~= nil
	hl.OutlineColor = ok and C.green or C.red
	hl.FillColor = ok and C.green or C.red
	barText.Text = R.furnName(sel.f.key) .. (ok and " · 눌러서 옮기기" or (" · " .. (reason or "여기는 안 돼요")))
	UI.setButton(rotBtn, { Enabled = true })
	UI.setButton(delBtn, { Enabled = true })
	UI.setButton(okBtn, { Text = "다 됐어요" })
end

local function pickItem(id)
	local f = stateItem(id)
	local m = furnModel(id)
	if not f then
		sel = nil
	else
		sel = { id = id, f = f, model = m, x = f.x, z = f.z, r = f.r }
	end
	showSel()
end

-- 서버 자리로 되돌리기 (안 놓고 끝낼 때)
local function revert()
	if sel and sel.model and st then
		local f = stateItem(sel.id)
		local s = site()
		if f and s then
			sel.model:PivotTo(s * CFrame.new(f.x, st.info.floor, f.z) * CFrame.Angles(0, f.r * math.pi / 2, 0))
		end
	end
end

-- 고른 가구 지금 자리 서버에 놓기. 성공하면 true
local function commit()
	if not sel then
		return true
	end
	local f = stateItem(sel.id)
	if f and f.x == sel.x and f.z == sel.z and f.r == sel.r then
		return true
	end
	local res = call("move", sel.id, sel.x, sel.z, sel.r)
	if res and res.ok then
		return true
	end
	say(res and res.reason or "못 놓았어요")
	return false
end

local function openWindow()
	call("get")
	win.Visible = true
	refreshColors()
	refreshFurn()
	refreshRoof()
end

local function endMove(reopen)
	moving = false
	dragging = false
	revert()
	sel = nil
	hl.Enabled = false
	bar.Visible = false
	if reopen then
		openWindow()
		showTab("furn")
	end
end

startMove = function(id)
	moving = true
	win.Visible = false
	bar.Visible = true
	if id then
		pickItem(id)
	else
		sel = nil
		showSel()
	end
end

moveBtn.MouseButton1Click:Connect(function()
	if not st or #st.furn == 0 then
		say("놓은 가구가 없어요. 아래 카드를 눌러 놓아 보세요")
		return
	end
	startMove(nil)
end)

rotBtn.MouseButton1Click:Connect(function()
	if sel then
		sel.r = (sel.r + 1) % 4
		local x, z = R.clampIn(st.info, sel.f, sel.x, sel.z, sel.r)
		sel.x, sel.z = x, z
		showSel()
	end
end)

delBtn.MouseButton1Click:Connect(function()
	if sel then
		local res = call("remove", sel.id)
		sel = nil
		if res and not res.ok then
			say(res.reason or "못 치웠어요")
		end
		showSel()
	end
end)

local failOnce = false -- 놓을 수 없는 자리에서 [다 됐어요]를 한 번 더 누르면 원래 자리로 되돌리고 끝냄
okBtn.MouseButton1Click:Connect(function()
	if commit() then
		sel = nil
		failOnce = false
		endMove(true)
	elseif failOnce then
		failOnce = false
		endMove(true)
	else
		failOnce = true
		showSel()
		barText.Text = barText.Text .. " (한 번 더 누르면 원래 자리로)"
	end
end)

-- 화면 누른 자리 → 바닥(시험 자리 바닥 높이) 위 점 / 가구
local function pick(pos, floorOnly)
	local cam = workspace.CurrentCamera
	local ray = cam:ViewportPointToRay(pos.X, pos.Y)
	local ff = folder and folder:FindFirstChild("Furniture")
	if ff and not floorOnly then
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Include
		rp.FilterDescendantsInstances = { ff }
		local res = workspace:Raycast(ray.Origin, ray.Direction * 500, rp)
		if res then
			local m = res.Instance
			while m and m.Parent ~= ff do
				m = m.Parent
			end
			if m and m:GetAttribute("FurnId") then
				return "furn", m:GetAttribute("FurnId")
			end
		end
	end
	local s = site()
	if not (s and st) then
		return nil
	end
	local o = s:PointToObjectSpace(ray.Origin)
	local d = s:VectorToObjectSpace(ray.Direction)
	if math.abs(d.Y) < 1e-3 then
		return nil
	end
	local t = (st.info.floor - o.Y) / d.Y
	if t <= 0 then
		return nil
	end
	local p = o + d * t
	return "floor", p.X, p.Z
end

local function moveTo(x, z)
	if not sel then
		return
	end
	failOnce = false
	sel.x, sel.z = R.clampIn(st.info, sel.f, x, z, sel.r)
	showSel()
end

UserInputService.InputBegan:Connect(function(input, gp)
	if not moving or gp then
		return
	end
	if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
		return
	end
	local kind, a, b = pick(input.Position)
	if kind == "furn" and (not sel or sel.id ~= a) then
		-- 다른 가구를 누르면: 지금 것을 먼저 놓아 보고(안 되면 되돌림) 새로 고름
		if sel and not commit() then
			revert()
		end
		pickItem(a)
	elseif kind == "furn" or kind == "floor" then
		dragging = true
		if kind == "floor" then
			moveTo(a, b)
		end
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if not (moving and dragging and sel) then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
		local kind, a, b = pick(input.Position)
		if kind == "floor" then
			moveTo(a, b)
		elseif kind == "furn" and a == sel.id then
			-- 고른 가구 위에서 끌 때는 가구 말고 바닥 점으로
			local k2, x2, z2 = pick(input.Position, true)
			if k2 == "floor" then
				moveTo(x2, z2)
			end
		end
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = false
	end
end)

UserInputService.InputBegan:Connect(function(input, gp)
	if moving and not gp and input.KeyCode == Enum.KeyCode.R and sel then
		sel.r = (sel.r + 1) % 4
		sel.x, sel.z = R.clampIn(st.info, sel.f, sel.x, sel.z, sel.r)
		showSel()
	end
end)

---------------------------------------------------------------- 창 열고 닫기
local close = win:FindFirstChild("Close")
if close then
	close.MouseButton1Click:Connect(function()
		win.Visible = false
	end)
end

-- 1236 사용자 "예전 꾸미기도 열 수 있게": 왼쪽 탭 아래 [가구 옮기기] = 예전 가게 꾸미기(BuildClient, 놓인 가구를 끌어 옮기기)
local oldBuildBtn = UI.button({
	Text = "가구\n옮기기",
	Color = C.woodLight,
	TextSize = 16,
	Size = UDim2.fromOffset(90, 56),
	Position = UDim2.fromOffset(0, 8 + 3 * 66), -- 1293: 세 번째 칸 = [지붕] 탭 (이 버튼은 마을이 없을 때만 보임)
	ZIndex = Z,
	Parent = body,
})
-- 1258 (Q10 꾸미기 하나로): 마을 부지에서는 가구를 이 창에서 놓으므로 예전 가게 꾸미기 버튼은 숨김
task.spawn(function()
	while true do
		oldBuildBtn.Visible = not (folder and folder:GetAttribute("PlotIndex") ~= nil)
		task.wait(1)
	end
end)
oldBuildBtn.MouseButton1Click:Connect(function()
	local bc = script.Parent:FindFirstChild("BuildClient")
	local ev = bc and bc:FindFirstChild("Enter")
	if ev then
		win.Visible = false
		ev:Fire()
	else
		say("가게 꾸미기를 불러오는 중이에요")
	end
end)

-- 1236: 오른쪽 메뉴 [꾸미기] 버튼이 이걸로 창을 엶 (BuildClient). 가게 성장 시험이 없으면(folder 없음) 아무것도 안 함
local openEv = Instance.new("BindableEvent")
openEv.Name = "Open"
openEv.Parent = script
openEv.Event:Connect(function()
	if folder and not moving then
		openWindow()
		showTab("color")
	end
end)

-- [꾸미기] 버튼: 부품(DecorPart)이 스트리밍으로 늦게 들어와도 되게 ProximityPromptService로 받음 (1236부터 서버가 세상 안 버튼을 안 띄움)
game:GetService("ProximityPromptService").PromptTriggered:Connect(function(p)
	if p.Name == "DecorPrompt" and folder and p:IsDescendantOf(folder) and not moving then
		openWindow()
		showTab("color")
	end
end)

-- 1253 마을: 성장 자리가 여러 곳 → 내 자리(주인 = 나, 없으면 예전 한 곳)만 folder
local function pickFolder()
	folder = R.folderFor(player.UserId)
end
local function hook(f)
	pickFolder()
	f:GetAttributeChangedSignal("OwnerUserId"):Connect(pickFolder)
	f.AncestryChanged:Connect(pickFolder)
	-- 다른 사람이 바꾸거나 단계가 바뀌면 창 내용 새로
	f:GetAttributeChangedSignal("Version"):Connect(function()
		if f ~= folder then
			return
		end
		if win.Visible then
			call("get")
			refreshColors()
			refreshFurn()
			refreshRoof()
		elseif moving then
			local before = st and st.stage
			call("get")
			if sel then
				local f2 = stateItem(sel.id)
				if not f2 then
					sel = nil
				else
					sel.f = f2
					if st.stage ~= before then
						-- 가게가 커지면 서버가 새 안쪽으로 옮긴 자리부터 다시
						sel.x, sel.z, sel.r = f2.x, f2.z, f2.r
					end
				end
				showSel()
			end
		end
	end)
end

R.onFolder(hook)
