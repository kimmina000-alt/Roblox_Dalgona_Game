-- 선반 물건 누르기 보조 (1252, 사용자 "식소다 클릭 잘 안 됨")
--   슈퍼 선반 물건은 서버 ShelfShopService가 붙인 ClickDetector로 삼. 그런데 새 슈퍼 천장 3D(Mk_Look.천장.001)의 충돌 모양이
--   맨 윗줄 식소다 앞을 덮어서, 누르는 광선이 식소다 전에 천장에 맞음 → 안 눌리고, 조금 아래를 누르면 설탕이 눌림.
--   그래서 누를 때(마우스 왼쪽·폰 터치) 화면 광선을 두 번 쏨:
--     1) 보통 광선이 물건에 바로 맞으면 ClickDetector가 처리하니 아무것도 안 함 (두 번 사지 않게)
--     2) 아니면 선반 물건만 맞히는 광선을 쏴서, 맞은 물건이 가까이(clickDistance) 있으면 Remotes.ShelfTap(부품) → 서버가 같은 검사 후 삼
--   물건 = 서버가 속성 ShelfHooked = true를 넣은 부품 (재고 없음 InStock = false는 뺌)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local G = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GrowthConfig"))

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local REACH = (G.ShelfShop and G.ShelfShop.clickDistance or 12) + 2

local items = {} -- [부품] = true
local function watch(d)
	if d:IsA("BasePart") and d:GetAttribute("ItemId") then
		if d:GetAttribute("ShelfHooked") then
			items[d] = true
		else
			d:GetAttributeChangedSignal("ShelfHooked"):Connect(function()
				if d:GetAttribute("ShelfHooked") then
					items[d] = true
				end
			end)
		end
	end
end
for _, d in ipairs(workspace:GetDescendants()) do
	watch(d)
end
workspace.DescendantAdded:Connect(watch)
workspace.DescendantRemoving:Connect(function(d)
	items[d] = nil
end)

local function tap(ray)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root or player:GetAttribute("Making") then
		return
	end
	-- 1) 보통 광선: 물건에 바로 맞으면 ClickDetector 몫
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { char }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	if hit and items[hit.Instance] then
		return
	end
	-- 2) 물건만 맞히는 광선 (가까운 것만 후보로)
	local list = {}
	for p in pairs(items) do
		if p.Parent and p:GetAttribute("InStock") ~= false and (p.Position - root.Position).Magnitude <= REACH then
			table.insert(list, p)
		end
	end
	if #list == 0 then
		return
	end
	local only = RaycastParams.new()
	only.FilterType = Enum.RaycastFilterType.Include
	only.FilterDescendantsInstances = list
	local h2 = workspace:Raycast(ray.Origin, ray.Direction * 300, only)
	if not h2 then
		return
	end
	-- 보통 광선이 물건보다 한참 앞(벽·다른 가구)에 맞았으면 안 삼. 천장 3D가 덮은 정도(몇 스터드)만 넘어감
	if hit and (h2.Position - ray.Origin).Magnitude - (hit.Position - ray.Origin).Magnitude > 3 then
		return
	end
	local ev = remotes:FindFirstChild("ShelfTap")
	if ev then
		ev:FireServer(h2.Instance)
	end
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
		return
	end
	local cam = workspace.CurrentCamera
	local m = UserInputService:GetMouseLocation()
	tap(cam:ViewportPointToRay(m.X, m.Y))
end)

UserInputService.TouchTapInWorld:Connect(function(pos, processed)
	if processed then
		return
	end
	local cam = workspace.CurrentCamera
	tap(cam:ScreenPointToRay(pos.X, pos.Y))
end)
