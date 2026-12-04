-- 리어카 출장 손님 머리 위 말풍선 + 인내 막대 (묶음 1244, 서버 약속 cart-trip-1244-api.md 4장: "말풍선과 인내 막대는 UI가 이 속성으로 그린다")
-- 손님 = workspace.Trips.Trip_<내 UserId>.Customers.Cust_<번호> (Model)
--   속성: CustId, Want(도안 id | "any"), MinQ, Patience(남은 초, 0.5초마다), PatienceMax, State("walk"|"wait"|"happy"|"angry")
-- 말풍선을 누르면 CartAction("serve", CustId) (손님 몸을 눌러도 서버 ClickDetector가 같은 일을 함).
-- BillboardGui는 PlayerGui 바로 아래 (1233: 폴더는 리셋 때 지워짐), 불투명·테두리 없음.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local UI = require(Shared:WaitForChild("UiStyle"))
local ShapeCatalog = require(Shared:WaitForChild("ShapeCatalog"))
local Api = require(script.Parent:WaitForChild("CartTripApi"))
local C = UI.C
local new = UI.new

local BUBBLE_W, BUBBLE_H = 150, 52
local tags = {} -- model → 정리 함수

local function wantText(want)
	if want == nil or want == "any" then
		return "달고나 아무거나!"
	end
	return ShapeCatalog.itemName({ s = want }) .. " 주세요!"
end

local function partOf(model)
	return model.PrimaryPart or model:FindFirstChild("Head", true) or model:FindFirstChildWhichIsA("BasePart", true)
end

local function attach(model)
	if tags[model] or not model:IsA("Model") then
		return
	end
	local part = partOf(model)
	if not part then
		return
	end
	local _, size = model:GetBoundingBox()
	local top = model:GetPivot().Position.Y + size.Y -- 기준 = 발 가운데 (api 5장)
	local bb = new("BillboardGui", {
		Name = "CartCustomerTag",
		Adornee = part,
		AlwaysOnTop = false,
		LightInfluence = 0,
		ResetOnSpawn = false,
		Active = true,
		MaxDistance = 80,
		Size = UDim2.fromOffset(BUBBLE_W, BUBBLE_H + 22),
		StudsOffsetWorldSpace = Vector3.new(0, top - part.Position.Y + 1.6, 0),
		Parent = playerGui,
	})
	local bubble = new("TextButton", {
		Name = "Bubble",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(BUBBLE_W, BUBBLE_H),
		BackgroundColor3 = C.cream,
		Parent = bb,
	}, { UI.corner(20) })
	local tail = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 1, 0), Size = UDim2.fromOffset(14, 14), Rotation = 45, BackgroundColor3 = C.cream, ZIndex = 0, Parent = bubble })
	local icon = UI.text({ Text = "🍪", TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(28, 28), ZIndex = 2, Parent = bubble })
	local label = UI.text({ Text = "", TextScaled = true, TextColor3 = C.ink, Position = UDim2.fromOffset(40, 6), Size = UDim2.new(1, -48, 0, 22), ZIndex = 2, Parent = bubble })
	new("UITextSizeConstraint", { MaxTextSize = 18, MinTextSize = 9, Parent = label })
	local sub = UI.text({ Text = "", TextSize = 11, TextColor3 = C.soft, Position = UDim2.fromOffset(40, 28), Size = UDim2.new(1, -48, 0, 16), ZIndex = 2, Parent = bubble })
	local back, fill = UI.bar({ Name = "Patience", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 0), Size = UDim2.fromOffset(110, 12), Color = C.green, Parent = bb })
	local scale = new("UIScale", { Scale = 0.6, Parent = bubble })
	TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

	local function sync()
		local st = model:GetAttribute("State")
		local want = model:GetAttribute("Want")
		local p = tonumber(model:GetAttribute("Patience")) or 0
		local pmax = math.max(tonumber(model:GetAttribute("PatienceMax")) or 1, 0.1)
		local ratio = math.clamp(p / pmax, 0, 1)
		bb.Enabled = st ~= "walk" and st ~= nil
		back.Visible = st == "wait"
		if st == "happy" then
			icon.Text = "😋"
			label.Text = "고마워요!"
			sub.Text = ""
			bubble.BackgroundColor3 = Color3.fromRGB(226, 246, 214)
		elseif st == "angry" then
			icon.Text = "💢"
			label.Text = "너무 늦어요…"
			sub.Text = ""
			bubble.BackgroundColor3 = Color3.fromRGB(252, 222, 214)
		else
			icon.Text = (want == nil or want == "any") and "🍪" or "⭐"
			label.Text = wantText(want)
			local q = model:GetAttribute("MinQ")
			sub.Text = (q and q ~= "" and q ~= "Poor") and (q .. " 이상 · 눌러서 팔기") or "눌러서 팔기"
			bubble.BackgroundColor3 = C.cream
		end
		tail.BackgroundColor3 = bubble.BackgroundColor3
		fill.Size = UDim2.fromScale(ratio, 1)
		fill.BackgroundColor3 = ratio > 0.5 and C.green or (ratio > 0.25 and C.yellow or C.red)
	end
	local conns = {}
	for _, a in ipairs({ "State", "Want", "MinQ", "Patience", "PatienceMax" }) do
		table.insert(conns, model:GetAttributeChangedSignal(a):Connect(sync))
	end
	table.insert(conns, bubble.Activated:Connect(function()
		if model:GetAttribute("State") ~= "wait" then
			return
		end
		scale.Scale = 0.9
		TweenService:Create(scale, TweenInfo.new(0.15, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		Api.act("serve", model:GetAttribute("CustId"))
	end))
	sync()
	local function cleanup()
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
		bb:Destroy()
		tags[model] = nil
	end
	tags[model] = cleanup
	table.insert(conns, model.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			cleanup()
		end
	end))
end

-- 내 출장 공간의 Customers 폴더 지켜보기 (출장 중에만 생김)
local function watchCustomers(folder)
	for _, m in ipairs(folder:GetChildren()) do
		task.spawn(attach, m)
	end
	folder.ChildAdded:Connect(function(m)
		task.wait() -- 속성·부품이 다 들어온 뒤
		attach(m)
	end)
end
local function watchTrip(trip)
	if trip.Name ~= "Trip_" .. player.UserId then
		return
	end
	local f = trip:FindFirstChild("Customers")
	if f then
		watchCustomers(f)
	end
	trip.ChildAdded:Connect(function(c)
		if c.Name == "Customers" then
			watchCustomers(c)
		end
	end)
end
local function watchTrips(trips)
	for _, t in ipairs(trips:GetChildren()) do
		watchTrip(t)
	end
	trips.ChildAdded:Connect(watchTrip)
end
local trips = workspace:FindFirstChild("Trips")
if trips then
	watchTrips(trips)
end
workspace.ChildAdded:Connect(function(c)
	if c.Name == "Trips" then
		watchTrips(c)
	end
end)
