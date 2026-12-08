-- 자동문 문종 소리 (2026-12-01 사용자 "슈퍼 문 열릴 때 효과음 추가")
--   문 움직임은 서버 AutoDoorService (claude/new-market-1201): 속성 AutoDoor = true인 문 모델이 열리면 모델 속성 DoorOpen = true.
--   이 화면은 DoorOpen이 true가 될 때 그 문 자리에서 가게 문종 소리를 냄 (Pro Sound Effects "Shop Door Bell", 무료).

local BELL_ID = "rbxassetid://9125935023"
local BELL_VOLUME = 0.6
-- 1243 사용자 "가게 창문 열고 닫기 … 열고 닫을 때 효과음 / 가게 문 … 효과음" (Roblox 무료 소리)
local SWING_OPEN_ID = "rbxassetid://9120839581" -- Wood Door Open Soft Close 1 (ProSoundEffects): 여닫이 문 열림 (앞 0.9초)
local SWING_CLOSE_ID = "rbxassetid://8981398719" -- Door Shut/Close (검증 제작자): 여닫이 문 닫힘
local WINDOW_OPEN_ID = "rbxassetid://9114748697" -- Half Glass Door 5 (ProSoundEffects): 창문 열림 (앞 1초)
local WINDOW_CLOSE_ID = "rbxassetid://9114129140" -- Door Bang Rattle 1 (ProSoundEffects, 작게): 창문 닫힘
-- 1264 사용자 "슈퍼랑 문방구 문 미닫이로 구현. 효과음 넣기": 마을 슈퍼·문방구 미닫이(속성 SlideSfx = true, VillageService)는 문종 + 미닫이 소리
--   Door Slide Open Close 1 (ProSoundEffects, 1.7초, 나무 미닫이 열고 닫고 탁): 열릴 때 앞부분, 닫힐 때 뒷부분
local SLIDE_ID = "rbxassetid://9114153584"
local SLIDE_SPLIT = 0.8 -- 이 시각 앞 = 여는 소리, 뒤 = 닫는 소리

local hooked = setmetatable({}, { __mode = "k" })

local function anchorPart(m)
	if m:IsA("BasePart") then
		return m
	end
	return m:FindFirstChildWhichIsA("BasePart", true)
end

-- 1243: 여닫이 문(DoorKind "auto")은 문종 + 나무 문 여는 소리·닫는 소리, 창문(DoorKind "click"·"window")은 창문 여닫는 소리
-- 1230 3차: 슈퍼 오른쪽 미닫이는 고정되고 왼쪽 나무 문이 여닫이(DoorKind "auto", 서버 AutoDoorService)로 열림 → 그 문도 문종
local function isDoor(m)
	return m:GetAttribute("AutoDoor") or m:GetAttribute("DoorKind") ~= nil
end

local function newSound(part, name, id, volume)
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = id
	s.Volume = volume
	s.RollOffMaxDistance = 60
	s.Parent = part
	return s
end

-- 앞부분만 울리고 멈춤 (열고 닫는 소리가 한 파일에 같이 든 것)
local function playFor(s, seconds)
	s.TimePosition = 0
	s:Play()
	if seconds then
		local token = {}
		s:SetAttribute("PlayToken", tostring(token))
		task.delay(seconds, function()
			if s:GetAttribute("PlayToken") == tostring(token) then
				s:Stop()
			end
		end)
	end
end

local function hook(m)
	if hooked[m] or not (m:IsA("Model") or m:IsA("Folder") or m:IsA("BasePart")) or not isDoor(m) then
		return
	end
	local part = anchorPart(m)
	if not part then
		return
	end
	hooked[m] = true
	local kind = m:GetAttribute("DoorKind")
	local window = kind == "click" or kind == "window"
	-- 골목 슈퍼 나무 문(Mk_Look 안)은 서버가 미닫이로 열어서 문종만 (AutoDoorService SLIDE_INSTEAD)
	local swing = kind == "auto" and not m:GetAttribute("AutoDoor") and not (m.Parent and m.Parent.Name == "Mk_Look")
	local bell = not window and newSound(part, "DoorBell", BELL_ID, BELL_VOLUME) or nil
	local openS = (window and newSound(part, "WindowOpen", WINDOW_OPEN_ID, 0.5)) or (swing and newSound(part, "DoorOpenSfx", SWING_OPEN_ID, 0.55)) or nil
	local closeS = (window and newSound(part, "WindowClose", WINDOW_CLOSE_ID, 0.3)) or (swing and newSound(part, "DoorCloseSfx", SWING_CLOSE_ID, 0.45)) or nil
	local slideS = m:GetAttribute("SlideSfx") == true and newSound(part, "DoorSlideSfx", SLIDE_ID, 0.55) or nil
	-- 양쪽 창문(같은 DoorGroup)은 짝마다 소리가 나면 겹치므로 그룹에서 처음 걸린 짝만
	if window then
		local g = m:GetAttribute("DoorGroup")
		if g then
			local key = "WinGroup_" .. tostring(g)
			if workspace:GetAttribute(key) and workspace:GetAttribute(key) ~= m:GetFullName() then
				openS, closeS = nil, nil
			else
				workspace:SetAttribute(key, m:GetFullName()) -- 내 화면에서만 (클라이언트 속성)
			end
		end
	end
	local was = m:GetAttribute("DoorOpen") == true
	m:GetAttributeChangedSignal("DoorOpen"):Connect(function()
		local open = m:GetAttribute("DoorOpen") == true
		if open == was then
			return
		end
		was = open
		if open then
			if bell then
				bell.TimePosition = 0
				bell:Play()
			end
			if openS then
				playFor(openS, window and 1.0 or 0.9)
			end
			if slideS then
				playFor(slideS, SLIDE_SPLIT)
			end
		else
			if closeS then
				playFor(closeS, nil)
			end
			if slideS then
				slideS:SetAttribute("PlayToken", nil) -- 여는 소리 멈춤 예약 취소
				slideS.TimePosition = SLIDE_SPLIT
				slideS:Play()
			end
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
			if isDoor(a) then
				task.defer(hook, a)
				return
			end
			a = a.Parent
		end
	end)
end

scan(workspace)
