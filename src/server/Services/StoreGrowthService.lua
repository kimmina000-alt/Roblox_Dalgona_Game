-- 노점 → 작은 가게 → 큰 가게 성장 시험 (2026-12-02 묶음 1229, 사용자 "Store_1202의 1·2·3을 성장 단계로")
--   단독 시험용: 돈·레벨 조건 없음, 저장 안 함, 경제·가게 부지와 연결 안 함.
--   모델: ServerStorage.Assets.Store1202_Stage1 (파라솔 탁자 2개 + 입간판) / _Stage2 (빨강 지붕 작은 노점) / _Stage3 (파랑 지붕 큰 가게)
--     = 사용자 1202 store.glb ×5를 단계별로 나눈 것. 기준점 = 바닥 가운데, 앞 = -Z, 속성 FootSize = 크기.
--   자리: Workspace에 StoreGrowthSite(부품이나 모델)가 있으면 그 바닥 가운데, 없으면 (260, 0, -60) (골목 밖 빈 땅).
--   Workspace.StoreGrowth 폴더에 지금 단계 모델 하나 + 앞에 [성장] 버튼(ProximityPrompt, PromptStyle이 꾸밈).
--   누르면 지금 모델에 속성 Leaving → 클라이언트가 가라앉히고, 새 모델은 속성 GrowAt(서버 시각)과 함께 놓임 →
--   클라이언트 StoreGrowthFx가 먼지·반짝임 + 부품이 솟거나 내려와 맞춰지고 통통 튀는 연출.
--   시험: Play 중 서버에서 workspace.StoreGrowth:SetAttribute("SetStage", 1) 하면 그 단계로 다시 놓음.

local ServerStorage = game:GetService("ServerStorage")

local StoreGrowth = {}

local DEFAULT_SITE = CFrame.new(260, 0, -60)
local LEAVE_TIME = 0.7 -- 예전 단계가 가라앉는 시간 (클라 연출과 맞춤)
local NEW_DELAY = 0.45 -- 예전 단계가 가라앉기 시작하고 새 단계를 놓기까지
local GROW_TIME = 2.6 -- 새 단계 연출 동안 버튼 잠금
local MAX_STAGE = 3

local function siteCFrame()
	local m = workspace:FindFirstChild("StoreGrowthSite")
	if m and m:IsA("BasePart") then
		local cf = m.CFrame
		return cf - cf.UpVector * (m.Size.Y / 2)
	elseif m and m:IsA("Model") then
		local cf, size = m:GetBoundingBox()
		return cf - Vector3.new(0, size.Y / 2, 0)
	end
	return DEFAULT_SITE
end

function StoreGrowth.init()
	local assets = ServerStorage:FindFirstChild("Assets")
	local templates = {}
	for i = 1, MAX_STAGE do
		templates[i] = assets and assets:FindFirstChild("Store1202_Stage" .. i)
		if not templates[i] then
			warn("[StoreGrowth] ServerStorage.Assets.Store1202_Stage" .. i .. " 없음 → 끔")
			return
		end
	end

	local site = siteCFrame()
	local folder = Instance.new("Folder")
	folder.Name = "StoreGrowth"
	folder:SetAttribute("SiteCFrame", site)

	local promptPart = Instance.new("Part")
	promptPart.Name = "PromptPart"
	promptPart.Anchored = true
	promptPart.CanCollide = false
	promptPart.CanTouch = false
	promptPart.CanQuery = false
	promptPart.Transparency = 1
	promptPart.Size = Vector3.new(1, 1, 1)
	promptPart.Parent = folder

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "GrowPrompt"
	prompt.ActionText = "성장"
	prompt.ObjectText = ""
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = promptPart

	folder.Parent = workspace

	local current
	local stage = 0
	local busy = false

	local function place(n, animate)
		n = math.clamp(n, 1, MAX_STAGE)
		local old = current
		if old then
			current = nil
			old.Name = "Leaving"
			old:SetAttribute("Leaving", workspace:GetServerTimeNow())
			task.delay(LEAVE_TIME + 0.1, function()
				old:Destroy()
			end)
		end
		stage = n
		folder:SetAttribute("Stage", n)
		prompt.Enabled = false

		local function put()
			local m = templates[n]:Clone()
			m.Name = "Stage" .. n
			m:PivotTo(site)
			if animate then
				m:SetAttribute("GrowAt", workspace:GetServerTimeNow())
			end
			m.Parent = folder
			current = m
			local foot = m:GetAttribute("FootSize") or Vector3.new(20, 10, 20)
			promptPart.CFrame = site * CFrame.new(0, 4, -foot.Z / 2 - 2)
			prompt.ObjectText = string.format("가게 %d단계", n)
			if n < MAX_STAGE then
				task.delay(animate and GROW_TIME or 0, function()
					if stage == n and current == m then
						prompt.Enabled = true
					end
				end)
			end
		end
		if old and animate then
			task.delay(NEW_DELAY, put)
		else
			put()
		end
	end

	prompt.Triggered:Connect(function()
		if busy or stage >= MAX_STAGE then
			return
		end
		busy = true
		place(stage + 1, true)
		task.delay(NEW_DELAY + GROW_TIME, function()
			busy = false
		end)
	end)

	folder:GetAttributeChangedSignal("SetStage"):Connect(function()
		local n = tonumber(folder:GetAttribute("SetStage"))
		if n then
			folder:SetAttribute("SetStage", nil)
			busy = false
			place(n, true)
		end
	end)

	place(1, false)
	print(string.format("[StoreGrowth] 성장 시험 가게 1단계 (%.0f, %.0f, %.0f)", site.X, site.Y, site.Z))
end

return StoreGrowth
