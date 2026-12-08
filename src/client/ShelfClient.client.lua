-- 진열하기: 가구를 눌러서 (2026-11-24 사용자 "진열대 3종에서 버튼 없애기", 판매 세션)
--  - 유리 진열장을 누르면 누른 곳에 가까운 빈 칸, 벽 걸이판을 누르면 누른 자리에 걸고, 작은 탁자를 누르면 그 탁자 위
--  - 내 가게이고, 들고 있는 달고나(속성 Carrying)나 보관함에 안 놓은 것(속성 Unshelved)이 있을 때만
--  - 놓을 수 있는 동안 그 가구들에 제작대 도구와 같은 갈색 외곽선(Highlight)을 내 화면에만 보여 줌 (1265)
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
	-- 1269 사용자 "진열하기 버튼 뜨는 위치 오류" (폰 사진: 판이 진열장이 아니라 작업대 가운데 위):
	-- 마을 성장 가게에 진열장(DisplayCase)이 있으면 그게 작업대 앞 진열("wb")이고, 부지의 예전 작업대 앞 진열(WorkbenchDisplay)은
	-- 작업대 앞 카운터 속에 남아 안 보이는데 작업대 앞에 서면 더 가까워서 버튼이 거기 붙었음 → 성장 진열장이 있으면 WorkbenchDisplay는 뺌
	local cases = growthCases()
	local hasCase = #cases > 0
	for _, d in ipairs(plot:GetDescendants()) do
		local area = d:IsA("BasePart") and areaOf(d)
		if area and (not stall or area == "wb") and not (hasCase and workbenchArea(d)) then -- 노점이면 작업대 앞 진열장만 (D70)
			table.insert(list, d)
		end
	end
	for _, d in ipairs(cases) do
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
-- 1265 사용자 "진열장 테두리 사진 참고 … 테두리 색은 달고나 제작대에 쓴 테두리 선이랑 같은 컬러":
-- 진열 가구 전체(유리 진열장·받침·이름표 띠·걸이판·탁자·진열 가구·성장 단계 진열장)에 Highlight 외곽선만 (채움 없음), 색 = Making/Toon OUTLINE.
-- 투명한 진열 자리(2·3·5단계 DisplaySpot, Highlight가 안 그려짐)는 그 자리에 겹친 보이는 진열장 부품에 테두리.
-- (예전 노란 채움·마우스 올리면 보이는 노란 상자는 없앰)
local OUTLINE = Color3.fromRGB(92, 52, 34) -- Making/Toon.lua OUTLINE과 같은 색
local MAX_GLOWS = 28 -- Highlight는 한 화면에 31개까지 (제작 화면 Toon은 만드는 중에만, 그땐 테두리 끔)
local glows = {}
-- 투명 진열 자리에 겹친 보이는 부품 (같은 성장 단계 모델 안, 진열 자리 상자 근처이고 진열 자리보다 크게 넘치지 않는 것: 기둥·바닥판 빼기)
local visualCache = setmetatable({}, { __mode = "k" })
local function visualsFor(spot)
	if visualCache[spot] then
		return visualCache[spot]
	end
	local top = spot:FindFirstAncestorWhichIsA("Model")
	while top and top.Parent and top.Parent:IsA("Model") do
		top = top.Parent
	end
	local list = {}
	if not top then
		return list
	end
	local half = spot.Size / 2 + Vector3.new(1, 2.5, 1)
	local maxDim = math.max(spot.Size.X, spot.Size.Y, spot.Size.Z) + 1.5
	for _, p in ipairs(top:GetDescendants()) do
		if p:IsA("BasePart") and p ~= spot and p.Transparency < 0.95 and math.max(p.Size.X, p.Size.Y, p.Size.Z) <= maxDim then
			local l = spot.CFrame:PointToObjectSpace(p.Position)
			if math.abs(l.X) < half.X and math.abs(l.Y) < half.Y and math.abs(l.Z) < half.Z then
				table.insert(list, p)
			end
		end
	end
	visualCache[spot] = list
	return list
end
local function setGlow(on)
	local plot = on and myPlot() or nil
	local want = {}
	if plot then
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local order = {}
		local function add(p)
			if not want[p] then
				want[p] = true
				table.insert(order, p)
			end
		end
		for _, p in ipairs(furniture(plot)) do
			if p.Transparency > 0.95 then
				for _, v in ipairs(visualsFor(p)) do
					add(v)
				end
			else
				add(p)
			end
		end
		if #order > MAX_GLOWS then -- 너무 많으면 나와 가까운 것부터
			if root then
				table.sort(order, function(a, b)
					return (a.Position - root.Position).Magnitude < (b.Position - root.Position).Magnitude
				end)
			end
			for k = MAX_GLOWS + 1, #order do
				want[order[k]] = nil
			end
		end
	end
	for p, h in pairs(glows) do
		if not want[p] or not p.Parent then
			h:Destroy()
			glows[p] = nil
		end
	end
	for p in pairs(want) do
		if not glows[p] then
			local h = Instance.new("Highlight")
			h.Name = "ShelfGlow"
			h.Adornee = p
			h.FillTransparency = 1
			h.OutlineColor = OUTLINE
			h.OutlineTransparency = 0
			h.DepthMode = Enum.HighlightDepthMode.Occluded
			h.Parent = workspace.CurrentCamera -- 내 화면에만
			glows[p] = h
		end
	end
end

local function refresh()
	setGlow(canPlace() and not making())
end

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

-- 1262 사용자 "진열장 근처 가면 달고나만들기처럼 진열하기 버튼 떠서 그 버튼 누르면 빈 공간에 알아서 진열되게 하자":
-- 내 화면에만 있는 ProximityPrompt "DisplayPrompt"(1265부터 PromptStyle.buildFloat가 진열장 위 손가락 동그라미 + "진열하기" 판으로 그림)를
-- 가장 가까운 내 진열 가구(위 furniture: 유리 진열장·걸이판·탁자·진열 가구·작업대 앞 진열·성장 단계 진열 자리)에 붙임.
-- 들고 있거나 안 놓은 달고나가 있을 때만 켬. 누르면 Remotes.ShelfAuto → 서버가 빈 칸을 골라 놓음 (꽉 차면 서버 알림).
-- 가구를 눌러 놓기(위 tryPlace)는 그대로 둠: 버튼은 화면 GUI라 누르면 processed여서 둘이 겹치지 않음.
-- 키는 F (달고나 만들기 E와 같이 떠도 서로 안 가림, Exclusivity AlwaysShow)
local PROMPT_RANGE = 10
local anchor = Instance.new("Attachment")
anchor.Name = "DisplayPromptAnchor"
local prompt = Instance.new("ProximityPrompt")
prompt.Name = "DisplayPrompt"
prompt.ActionText = "진열하기"
prompt.ObjectText = ""
prompt.KeyboardKeyCode = Enum.KeyCode.F
prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
prompt.HoldDuration = 0
prompt.MaxActivationDistance = PROMPT_RANGE + 2
prompt.RequiresLineOfSight = false
prompt.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow
prompt.Enabled = false
prompt.Parent = anchor
local autoBusy = false
prompt.Triggered:Connect(function()
	if autoBusy or not canPlace() or making() then
		return
	end
	autoBusy = true
	task.spawn(function()
		pcall(function()
			Remotes:WaitForChild("ShelfAuto"):InvokeServer()
		end)
		autoBusy = false
	end)
end)
local furnPlot, furnAt, furnList = nil, -math.huge, {}
local function syncPrompt()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local plot = myPlot()
	local best, bestD = nil, PROMPT_RANGE
	if root and plot and canPlace() and not making() then
		if furnPlot ~= plot or os.clock() - furnAt > 1 then -- 가게 부품 훑기는 1초에 한 번
			furnPlot, furnAt, furnList = plot, os.clock(), furniture(plot)
		end
		for _, p in ipairs(furnList) do
			local cf, size = p.CFrame, p.Size
			-- 부품 상자 겉면까지 거리 (큰 진열장 가운데가 멀어도 옆에 서 있으면 뜸)
			local l = cf:PointToObjectSpace(root.Position)
			local c = Vector3.new(math.clamp(l.X, -size.X / 2, size.X / 2), math.clamp(l.Y, -size.Y / 2, size.Y / 2), math.clamp(l.Z, -size.Z / 2, size.Z / 2))
			local d = (Vector3.new(l.X, 0, l.Z) - Vector3.new(c.X, 0, c.Z)).Magnitude
			if d < bestD and math.abs(l.Y - c.Y) < 8 then
				best, bestD = p, d
			end
		end
	end
	if best then
		-- 1265: 버튼 자리 = 진열장 윗면 가운데 (사진처럼 진열장 위에 뜸). 투명 진열 자리면 겹친 진열장 부품까지 넣은 윗면
		local function topOf(q) -- 돌아간 부품의 세계 윗면 높이
			local r = q.CFrame
			return q.Position.Y + math.abs(r.RightVector.Y) * q.Size.X / 2 + math.abs(r.UpVector.Y) * q.Size.Y / 2 + math.abs(r.LookVector.Y) * q.Size.Z / 2
		end
		local top = topOf(best)
		if best.Transparency > 0.95 then
			for _, v in ipairs(visualsFor(best)) do
				top = math.max(top, topOf(v))
			end
		end
		local at = Vector3.new(best.Position.X, top + 0.2, best.Position.Z)
		anchor.Position = best.CFrame:PointToObjectSpace(at)
		if anchor.Parent ~= best then
			anchor.Parent = best
		end
		-- 진열장 가운데까지 거리 + 여유 (큰 진열장 옆에 서도 버튼이 뜨게)
		prompt.MaxActivationDistance = (at - root.Position).Magnitude + 6
		prompt.Enabled = true
	else
		prompt.Enabled = false
	end
end
task.spawn(function()
	while true do
		pcall(syncPrompt)
		task.wait(0.25)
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
