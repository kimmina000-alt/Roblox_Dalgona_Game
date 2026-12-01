-- 자동문 문종 소리 (2026-12-01 사용자 "슈퍼 문 열릴 때 효과음 추가")
--   문 움직임은 서버 AutoDoorService (claude/new-market-1201): 속성 AutoDoor = true인 문 모델이 열리면 모델 속성 DoorOpen = true.
--   이 화면은 DoorOpen이 true가 될 때 그 문 자리에서 가게 문종 소리를 냄 (Pro Sound Effects "Shop Door Bell", 무료).

local BELL_ID = "rbxassetid://9125935023"
local BELL_VOLUME = 0.6

local hooked = setmetatable({}, { __mode = "k" })

local function anchorPart(m)
	if m:IsA("BasePart") then
		return m
	end
	return m:FindFirstChildWhichIsA("BasePart", true)
end

local function hook(m)
	if hooked[m] or not (m:IsA("Model") or m:IsA("Folder")) or not m:GetAttribute("AutoDoor") then
		return
	end
	local part = anchorPart(m)
	if not part then
		return
	end
	hooked[m] = true
	local s = Instance.new("Sound")
	s.Name = "DoorBell"
	s.SoundId = BELL_ID
	s.Volume = BELL_VOLUME
	s.RollOffMaxDistance = 60
	s.Parent = part
	m:GetAttributeChangedSignal("DoorOpen"):Connect(function()
		if m:GetAttribute("DoorOpen") == true then
			s.TimePosition = 0
			s:Play()
		end
	end)
end

local function scan(root)
	for _, d in ipairs(root:GetDescendants()) do
		hook(d)
	end
	root.DescendantAdded:Connect(function(d)
		-- 스트리밍: 문 모델이 먼저 오고 부품이 나중에 올 수 있어서 부품이 오면 위쪽 AutoDoor 모델을 다시 봄
		local a = d
		while a and a ~= root do
			if a:GetAttribute("AutoDoor") then
				task.defer(hook, a)
				return
			end
			a = a.Parent
		end
	end)
end

scan(workspace)
