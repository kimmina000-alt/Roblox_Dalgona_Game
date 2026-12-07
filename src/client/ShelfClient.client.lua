-- 진열하기: 가구를 눌러서 (2026-11-24 사용자 "진열대 3종에서 버튼 없애기", 판매 세션)
--  - 유리 진열장을 누르면 누른 곳에 가까운 빈 칸, 벽 걸이판을 누르면 누른 자리에 걸고, 작은 탁자를 누르면 그 탁자 위
--  - 내 가게이고, 들고 있는 달고나(속성 Carrying)나 보관함에 안 놓은 것(속성 Unshelved)이 있을 때만
--  - 놓을 수 있는 동안 그 가구들에 은은한 테두리(Highlight)를 내 화면에만 보여 줌
--  - 서버: Remotes.ShelfPlace:InvokeServer(area, 세계 좌표) → SalesService가 칸을 고르고 Economy.place
--  - 가구는 가게 3D 부품 속성 Role로 찾음 (SalesService.AREA_ROLES와 같은 이름)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local ROLE_AREA = {
	["유리 진열장"] = "case",
	["진열장 받침 (금속)"] = "case",
	["진열 이름표 띠"] = "case",
	["달고나 걸이판"] = "peg",
	["작은 탁자"] = "table1",
	["작은 탁자 2"] = "table2",
	["작은 탁자 3"] = "table3",
}
local MAX_DISTANCE = 40 -- 너무 멀리서는 안 됨 (가게 안이나 앞에서)

local function canPlace()
	return (player:GetAttribute("Carrying") or 0) ~= 0 or (player:GetAttribute("Unshelved") or 0) > 0
end

local function myPlot()
	local idx = player:GetAttribute("PlotIndex")
	local plots = workspace:FindFirstChild("ShopPlots")
	local plot = idx and plots and plots:FindFirstChild("Plot" .. idx)
	if plot and plot:GetAttribute("OwnerUserId") == player.UserId then
		return plot
	end
	return nil
end

-- 내 가게의 진열 가구 부품 목록. 노점(가게 열기 전, 서버가 부지 속성 ShopOpen = false)이면 작업대 앞 진열장만 (D70, 예전 쟁반 5칸 대신)
-- 가구 상점에서 산 진열 가구(미니 카운터, 부지 안 Furn_<번호>)의 부품 → 서버 area "f<번호>"
local G = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GrowthConfig"))
local SGR = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("StoreGrowthRules")) -- 1253 마을: 내 성장 자리 찾기
local function furnArea(p)
	local m = p:FindFirstAncestorWhichIsA("Model")
	while m and not m:GetAttribute("FurnitureId") do
		m = m.Parent and m.Parent:FindFirstAncestorWhichIsA("Model") or nil
	end
	local it = m and G.furnitureItem and G.furnitureItem(m:GetAttribute("FurnitureKey") or "")
	if it and it.display then
		return "f" .. tostring(m:GetAttribute("FurnitureId"))
	end
	return nil
end
-- 작업대 앞 고정 진열 (D70, 부지 안 WorkbenchDisplay, 속성 WorkbenchDisplay) → 서버 area "wb"
local function workbenchArea(p)
	local m = p:FindFirstAncestorWhichIsA("Model")
	while m do
		if m:GetAttribute("WorkbenchDisplay") then
			return "wb"
		end
		m = m.Parent and m.Parent:FindFirstAncestorWhichIsA("Model") or nil
	end
	return nil
end
-- 가게 성장 단계의 유리 진열장 (1243, 부품 속성 DisplayCase, 서버 GrowthCaseService) = 작업대 앞 진열 칸 → area "wb"
local function caseArea(p)
	return p:GetAttribute("DisplayCase") == true and "wb" or nil
end
local function areaOf(p)
	return ROLE_AREA[p:GetAttribute("Role") or ""] or furnArea(p) or workbenchArea(p) or caseArea(p)
end
-- 내가 주인인 성장 자리(Workspace.StoreGrowth, 속성 OwnerUserId)의 진열장 부품
local function growthCases()
	local list = {}
	local f = SGR.folderFor(player.UserId)
	if not (f and f:GetAttribute("OwnerUserId") == player.UserId) then
		return list
	end
	for _, c in ipairs(f:GetChildren()) do
		if c:IsA("Model") and c.Name:match("^Stage%d+$") and not c:GetAttribute("Leaving") then
			for _, d in ipairs(c:GetDescendants()) do
				if d:IsA("BasePart") and d:GetAttribute("DisplayCase") == true then
					table.insert(list, d)
				end
			end
		end
	end
	return list
end

local function furniture(plot)
	local stall = plot:GetAttribute("ShopOpen") == false
	local list = {}
	for _, d in ipairs(plot:GetDescendants()) do
		local area = d:IsA("BasePart") and areaOf(d)
		if area and (not stall or area == "wb") then -- 노점이면 작업대 앞 진열장만 (D70)
			table.insert(list, d)
		end
	end
	for _, d in ipairs(growthCases()) do
		table.insert(list, d)
	end
	return list
end

local function making()
	local ms = playerGui:FindFirstChild("MakingScreen")
	-- 꾸미기 중(BuildClient 속성 Building)에도 진열 안 함: 진열장을 누르면 꾸미기(위치 옮기기)로 (2026-11-27)
	return (ms and ms.Enabled) or player:GetAttribute("Building") == true
end

-- 놓을 수 있을 때 가구 테두리
local glows = {}
local hovered = nil -- 마우스가 올라간 진열 자리 (아래 setHover)
local function setGlow(on)
	local plot = on and myPlot() or nil
	local want = {}
	if plot then
		for _, p in ipairs(furniture(plot)) do
			local role = p:GetAttribute("Role")
			if role ~= "진열장 받침 (금속)" and role ~= "진열 이름표 띠" then
				want[p] = true
			end
		end
	end
	for p, h in pairs(glows) do
		if not want[p] then
			h:Destroy()
			glows[p] = nil
			if hovered == p then
				hovered = nil
			end
		end
	end
	for p in pairs(want) do
		if not glows[p] and (p.Transparency > 0.95 or p:GetAttribute("DisplayCase") == true) then
			-- 성장 단계 진열 자리(DisplayCase): 투명한 2·3단계 DisplaySpot에는 Highlight가 안 그려짐(1248 시험) → 4·5단계까지 모두 상자 테두리(SelectionBox)
			local h = Instance.new("SelectionBox")
			h.Name = "ShelfGlow"
			h.Adornee = p
			h.LineThickness = 0.06
			h.Color3 = Color3.fromRGB(255, 206, 60)
			h.SurfaceColor3 = Color3.fromRGB(255, 226, 120)
			h.SurfaceTransparency = 0.88
			h.Transparency = 0.15
			-- 1250 사용자 "진열대 노란 박스 안 보이게": 평소엔 숨기고, 마우스를 그 자리에 올렸을 때만 보임 (누르기는 그대로)
			h.Visible = false
			h.Parent = workspace.CurrentCamera -- 내 화면에만
			glows[p] = h
		elseif not glows[p] then
			local h = Instance.new("Highlight")
			h.Name = "ShelfGlow"
			h.Adornee = p
			h.FillTransparency = 0.85
			h.FillColor = Color3.fromRGB(255, 226, 120)
			h.OutlineColor = Color3.fromRGB(255, 206, 60)
			h.OutlineTransparency = 0.2
			h.DepthMode = Enum.HighlightDepthMode.Occluded
			h.Parent = workspace.CurrentCamera -- 내 화면에만
			glows[p] = h
		end
	end
end

local function refresh()
	setGlow(canPlace() and not making())
end

-- 마우스가 올라간 진열 자리의 상자 테두리만 보이기 (터치 화면은 늘 숨김)
local function setHover(p)
	if hovered == p then
		return
	end
	local old = hovered and glows[hovered]
	if old and old:IsA("SelectionBox") then
		old.Visible = false
	end
	hovered = p
	local h = p and glows[p]
	if h and h:IsA("SelectionBox") then
		h.Visible = true
	end
end
UserInputService.InputChanged:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.MouseMovement then
		return
	end
	if not next(glows) then
		setHover(nil)
		return
	end
	local cam = workspace.CurrentCamera
	local ray = cam:ScreenPointToRay(input.Position.X, input.Position.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local list = {}
	for p in pairs(glows) do
		table.insert(list, p)
	end
	params.FilterDescendantsInstances = list
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	setHover(hit and hit.Instance or nil)
end)

local busy = false
local function tryPlace(screenPos)
	if busy or not canPlace() or making() then
		return
	end
	local plot = myPlot()
	if not plot then
		return
	end
	local cam = workspace.CurrentCamera
	-- 입력 좌표(마우스 InputEnded·TouchTapInWorld)는 위 메뉴 줄을 뺀 GUI 좌표 → ScreenPointToRay (1248 시험: Viewport면 58px 위로 빗나감)
	local ray = cam:ScreenPointToRay(screenPos.X, screenPos.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = furniture(plot)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	if not hit then
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and (root.Position - hit.Position).Magnitude > MAX_DISTANCE then
		return
	end
	local area = areaOf(hit.Instance)
	if not area then
		return
	end
	busy = true
	task.spawn(function()
		pcall(function()
			Remotes:WaitForChild("ShelfPlace"):InvokeServer(area, hit.Position)
		end)
		busy = false
	end)
end

-- 마우스: 누른 자리에서 거의 안 움직이고 뗐을 때 (카메라 돌리기와 구분)
local downAt = nil
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		downAt = Vector2.new(input.Position.X, input.Position.Y)
	end
end)
UserInputService.InputEnded:Connect(function(input, processed)
	if input.UserInputType == Enum.UserInputType.MouseButton1 and downAt then
		local p = Vector2.new(input.Position.X, input.Position.Y)
		local moved = (p - downAt).Magnitude
		downAt = nil
		if not processed and moved < 8 then
			tryPlace(p)
		end
	end
end)
-- 터치: 화면을 톡 친 자리
UserInputService.TouchTapInWorld:Connect(function(pos, processedByUI)
	if not processedByUI then
		tryPlace(pos)
	end
end)

player:GetAttributeChangedSignal("Carrying"):Connect(refresh)
player:GetAttributeChangedSignal("Unshelved"):Connect(refresh)
player:GetAttributeChangedSignal("PlotIndex"):Connect(refresh)
player:GetAttributeChangedSignal("Building"):Connect(refresh)
task.spawn(function()
	while true do
		task.wait(1)
		pcall(refresh) -- 제작 화면 열고 닫기·가게 주인 바뀜 등
	end
end)
refresh()
