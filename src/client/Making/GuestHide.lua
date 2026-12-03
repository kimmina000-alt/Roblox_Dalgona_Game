-- 만드는 동안 손님 NPC를 내 화면에서만 숨김 (묶음 1237, 사용자 "숨겨 줘": 1236 시험에서 붓기 화면 위 가장자리 판 밖에 손님 머리가 보였음).
--   손님 = Workspace.ShopPlots 아래 이름 Customer·OrderGuest인 Model (SalesService·OrderService가 만듦, 부지·작업대는 뺌).
--   몸 부품(LocalTransparencyModifier, Glass는 재질도), Decal, 말풍선·이름표(BillboardGui·SurfaceGui), 효과·빛을 끔.
--   만드는 동안 새로 들어오는 손님·새로 붙는 말풍선도 숨김. 말풍선(BillboardGui)은 서버가 Enabled를 켜고 끄므로 PlayerToHideFrom = 나.
--   손님 움직임·주문·계산은 서버 그대로 (보이는 것만). MakingClient setFullSize(true/false)에서 부름.

local GuestHide = {}

local active = nil -- { parts = {[inst] = rec}, conns = {} }

-- 손님 모델만: 이름 Customer(SalesService)·OrderGuest(OrderService). 속성만으로는 보지 않음 —
-- 1237 시험: 주문 중에는 부지 Model(ShopPlots.Plot<n>)에도 속성 OrderGuest가 붙어 가게·작업대 전체가 숨겨졌음.
-- 부지·작업대와 그 안 모델(작업대 부품, 알바생 Helper 등)은 절대 손님으로 보지 않음
local function isGuest(m)
	if not m:IsA("Model") then
		return false
	end
	if m.Name:match("^Plot%d+$") or m.Name == "Workstation" or m:FindFirstAncestor("Workstation") or m:FindFirstChild("Workstation") then
		return false
	end
	if m.Name == "Customer" or m.Name == "OrderGuest" then
		return true
	end
	-- 이름이 다른 손님(속성 CustomerType)은 손님 폴더(Customers) 안에 있을 때만
	return m:GetAttribute("CustomerType") ~= nil and m.Parent ~= nil and m.Parent.Name == "Customers"
end

local Players = game:GetService("Players")
local me = Players.LocalPlayer

local FX = { "SurfaceGui", "ParticleEmitter", "Light", "Beam", "Trail", "Fire", "Smoke", "Sparkles" }
local function isFx(d)
	for _, c in ipairs(FX) do
		if d:IsA(c) then
			return true
		end
	end
	return false
end

local function hideOne(st, d)
	if st.parts[d] then
		return
	end
	if d:IsA("BasePart") then
		st.parts[d] = { ltm = d.LocalTransparencyModifier, glass = d.Material == Enum.Material.Glass }
		d.LocalTransparencyModifier = 1
		if d.Material == Enum.Material.Glass then
			d.Material = Enum.Material.SmoothPlastic -- Glass는 LocalTransparencyModifier를 무시함
		end
	elseif d:IsA("Decal") then
		st.parts[d] = { ltm = d.LocalTransparencyModifier }
		d.LocalTransparencyModifier = 1
	elseif d:IsA("BillboardGui") then
		-- 말풍선·이름표: 서버가 Enabled를 켜고 끄므로 그건 두고, 나에게만 안 보이게 (PlayerToHideFrom)
		st.parts[d] = { hideFrom = d.PlayerToHideFrom or false }
		d.PlayerToHideFrom = me
	elseif isFx(d) then
		st.parts[d] = { enabled = d.Enabled }
		d.Enabled = false
	end
end

local function hideGuest(st, m)
	if st.models[m] then
		return
	end
	st.models[m] = true
	for _, d in ipairs(m:GetDescendants()) do
		hideOne(st, d)
	end
	table.insert(st.conns, m.DescendantAdded:Connect(function(d)
		if active == st then
			hideOne(st, d)
		end
	end))
end

local function check(st, d)
	if active == st and isGuest(d) then
		hideGuest(st, d)
	end
end

function GuestHide.enter()
	if active then
		return
	end
	local root = workspace:FindFirstChild("ShopPlots")
	if not root then
		return
	end
	local st = { parts = {}, models = {}, conns = {} }
	active = st
	for _, d in ipairs(root:GetDescendants()) do
		if isGuest(d) then
			hideGuest(st, d)
		end
	end
	-- 새로 걸어 들어오는 손님 (속성·이름이 들어온 뒤 한 번 더 봄)
	table.insert(st.conns, root.DescendantAdded:Connect(function(d)
		if d:IsA("Model") then
			check(st, d)
			task.defer(check, st, d)
		end
	end))
end

function GuestHide.exit()
	local st = active
	active = nil
	if not st then
		return
	end
	for _, c in ipairs(st.conns) do
		c:Disconnect()
	end
	for d, rec in pairs(st.parts) do
		if d.Parent then
			if rec.hideFrom ~= nil then
				d.PlayerToHideFrom = rec.hideFrom or nil
			elseif rec.enabled ~= nil then
				d.Enabled = rec.enabled
			else
				d.LocalTransparencyModifier = rec.ltm
				if rec.glass then
					d.Material = Enum.Material.Glass
				end
			end
		end
	end
end

function GuestHide.set(on)
	if on then
		GuestHide.enter()
	else
		GuestHide.exit()
	end
end

return GuestHide
