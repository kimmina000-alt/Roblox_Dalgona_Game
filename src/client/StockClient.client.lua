-- 달고나 재고 창 (묶음 1206, 사용자 "달고나 재고 누르면 무슨 모양 몇 개 있는지 뜨게 해 줘")
--   HUD 보관함 알약(ShopHud ... Stock, 🍪 1195/1250)을 누르면 보관함 달고나를 도안별로 묶어
--   도안 그림 + 이름 + 개수 + 품질별 개수 + 포장 개수를 보여 준다. 다시 누르거나 ✕로 닫는다.
--   서버 형식 (저장·부지 세션, PlayerState snapshot):
--     stockList = { { s = shapeId, plain = true|nil, bread = true|nil, n = 개수, g = { Perfect = 2, Good = 1 }, pk = 포장 개수 }, ... }
--     보관함 것만 (진열 칸에 놓인 것은 뺌). 필드가 없으면 "준비 중" 안내만.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local UI = require(Shared:WaitForChild("UiStyle"))
local G = require(Shared:WaitForChild("GrowthConfig"))
local ShapeCatalog = require(Shared:WaitForChild("ShapeCatalog"))
local DalgonaConfig = require(Shared:WaitForChild("DalgonaConfig"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local C = UI.C
local new = UI.new

local GRADE_SHORT = { Perfect = "P", Excellent = "E", Good = "G", Normal = "N", Poor = "Po", Burnt = "탄" }

local gui = UI.screen("StockUi", 8, playerGui)
local root = UI.root(gui)
local fit = UI.fitter(root)
local win = UI.window({ Name = "Window", Title = "달고나 재고", Position = UDim2.new(0.5, 0, 0.5, 8), Size = UDim2.fromOffset(640, 360), ZIndex = 10, Parent = root })
fit(win, 600, 340, true) -- 화면 비율 창
win.Visible = false
local body = win.Body

local summary = UI.text({ Text = "", Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 26), TextSize = 18, TextColor3 = C.cream, Outline = C.woodDark, ZIndex = 12, Parent = body })
local list = new("ScrollingFrame", {
	Name = "List",
	Position = UDim2.fromOffset(10, 40),
	Size = UDim2.new(1, -20, 1, -48),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 6,
	ScrollBarImageColor3 = C.cream,
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(),
	ZIndex = 12,
	Parent = body,
}, { new("UIPadding", { PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 6) }) })
local grid = new("UIGridLayout", { CellSize = UDim2.fromOffset(130, 170), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })
UI.fillGrid(grid, 130, 1, 44) -- 그림은 정사각, 아래 글 2줄
local empty = UI.text({ Text = "", Visible = false, TextWrapped = true, TextSize = 20, TextColor3 = C.cream, Outline = C.woodDark, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(20, 40), Size = UDim2.new(1, -40, 1, -60), ZIndex = 13, Parent = body })

local state = nil

-- 도안 그림 (도감·도안 고르기와 같은 방식: Cutters 메시를 위에서 봄). 달고나빵·민짜는 그림 글자
local function preview(parent, row)
	local vpf = new("ViewportFrame", {
		BackgroundColor3 = Color3.fromRGB(226, 172, 96),
		Ambient = Color3.fromRGB(190, 190, 195),
		LightColor = Color3.new(1, 1, 1),
		LightDirection = Vector3.new(-0.4, -1, -0.6),
		Size = UDim2.new(1, -10, 1, -50),
		Position = UDim2.fromOffset(5, 5),
		ZIndex = 14,
		Parent = parent,
	}, { UI.corner(10) })
	local entry = not row.bread and not row.plain and ShapeCatalog.get(row.s or "") or nil
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("Cutters")
	local tpl = entry and folder and folder:FindFirstChild("Cutter_" .. entry.id)
	if tpl and entry.data and entry.data.center then
		local mesh = tpl:Clone()
		for _, c in ipairs(mesh:GetChildren()) do
			c:Destroy()
		end
		mesh.Material = Enum.Material.SmoothPlastic
		mesh.Color = Color3.fromRGB(70, 60, 52)
		local c = entry.data.center
		mesh.CFrame = CFrame.new(c.X, 0, -c.Y) * CFrame.Angles(0, math.pi, 0)
		mesh.Parent = vpf
		local cam = new("Camera", { FieldOfView = 22, Parent = vpf })
		cam.CFrame = CFrame.lookAt(Vector3.new(0, 4.6, 0), Vector3.zero, Vector3.new(0, 0, -1))
		vpf.CurrentCamera = cam
	else
		UI.text({ Text = row.bread and "🍞" or "🍪", TextSize = 44, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 15, Parent = vpf })
	end
	return vpf
end

local function nameOf(row)
	return ShapeCatalog.itemName({ s = row.s, bread = row.bread, plain = row.plain })
end

local function clear()
	for _, c in ipairs(list:GetChildren()) do
		if not (c:IsA("UIGridLayout") or c:IsA("UIPadding")) then
			c:Destroy()
		end
	end
end

local function card(row, order)
	local cardF = UI.card({ Name = "Row_" .. tostring(row.s), LayoutOrder = order, BackgroundColor3 = C.cream, ZIndex = 13, Parent = list })
	preview(cardF, row)
	-- 개수 배지 (그림 오른쪽 위)
	local badge = new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -2, 0, 2), Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = C.red, ZIndex = 16, Parent = cardF }, {
		UI.corner("round"),
		UI.stroke(C.white, 2),
		new("UIPadding", { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9) }),
	})
	UI.text({ Text = "×" .. tostring(row.n or 0), FontFace = UI.F.round, TextSize = 19, TextColor3 = C.white, Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 17, Parent = badge })
	if (row.pk or 0) > 0 then
		local pk = new("Frame", { Position = UDim2.fromOffset(2, 2), Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = C.woodDark, ZIndex = 16, Parent = cardF }, {
			UI.corner("round"),
			new("UIPadding", { PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7) }),
		})
		UI.text({ Text = "📦" .. tostring(row.pk), TextSize = 15, TextColor3 = C.cream, Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 17, Parent = pk })
	end
	UI.text({ Text = nameOf(row), TextSize = 17, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 6, 1, -22), Size = UDim2.new(1, -12, 0, 22), ZIndex = 14, Parent = cardF })
	-- 품질별 개수 (좋은 등급부터, 색 점 + 글자)
	local line = new("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 4, 1, -3), Size = UDim2.new(1, -8, 0, 18), BackgroundTransparency = 1, ZIndex = 14, Parent = cardF }, {
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	for i, gr in ipairs(DalgonaConfig.Grades) do
		local k = row.g and tonumber(row.g[gr.name]) or 0
		if k > 0 then
			local chip = new("Frame", { LayoutOrder = i, Size = UDim2.fromOffset(0, 18), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = gr.color, ZIndex = 15, Parent = line }, {
				UI.corner(6),
				new("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4) }),
			})
			UI.text({ Text = (GRADE_SHORT[gr.name] or gr.name) .. " " .. k, TextSize = 13, TextColor3 = C.white, Outline = C.woodDark, Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 16, Parent = chip })
		end
	end
end

local function refresh()
	clear()
	local s = state or {}
	summary.Text = string.format("보관함 %d / %d  ·  P 퍼펙트 E 엑설런트 G 굿 N 보통 📦 포장", s.stock or 0, s.stockMax or G.StockMax)
	local rows = s.stockList
	if type(rows) ~= "table" then
		empty.Text = "도안별 재고를 불러오는 중이에요\n(서버 준비 중)"
		empty.Visible = true
		return
	end
	local sorted = {}
	for _, r in ipairs(rows) do
		if type(r) == "table" and (tonumber(r.n) or 0) > 0 then
			table.insert(sorted, r)
		end
	end
	table.sort(sorted, function(a, b)
		if a.n ~= b.n then
			return a.n > b.n
		end
		return nameOf(a) < nameOf(b)
	end)
	empty.Visible = #sorted == 0
	empty.Text = "보관함이 비었어요\n작업대에서 달고나를 만들어 봐요!"
	for i, r in ipairs(sorted) do
		card(r, i)
	end
end

local function setOpen(on)
	win.Visible = on
	if on then
		refresh()
	end
end
win.Close.Activated:Connect(function()
	setOpen(false)
end)

Remotes:WaitForChild("PlayerState").OnClientEvent:Connect(function(s)
	state = s
	if win.Visible then
		refresh()
	end
end)
task.spawn(function()
	local ok, s = pcall(function()
		return Remotes:WaitForChild("GetPlayerState"):InvokeServer()
	end)
	if ok and type(s) == "table" and not state then
		state = s
	end
end)

-- HUD 보관함 알약 위에 투명 버튼 (Hud가 만드는 ShopHud.Root.Status...Stock)
task.spawn(function()
	local hud = playerGui:WaitForChild("ShopHud")
	local pill
	while not pill do
		pill = hud:FindFirstChild("Stock", true)
		if not pill then
			task.wait(0.5)
		end
	end
	local btn = new("TextButton", { Name = "OpenStock", Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = (pill.ZIndex or 1) + 10, Parent = pill })
	btn.Activated:Connect(function()
		setOpen(not win.Visible)
	end)
end)
