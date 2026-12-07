-- 아이스크림 냉장고 문 여는 소리 (2026-12-16 사용자 "효과음이 더 빨리 나게", 묶음 1216)
--   속성 OpenSound가 있는 부품(골목 슈퍼 아이스크림 냉장고, 서버 ShelfShopService가 ClickDetector를 붙임)을 누르는 순간
--   내 화면에서 바로 소리를 냄. 예전에는 서버가 누를 때 Sound를 새로 만들어서, 받아 오고 불러오는 동안 늦게 났음.
--   소리는 처음에 미리 불러 둠(ContentProvider). 뚜껑 움직임·사기는 그대로 서버.

local ContentProvider = game:GetService("ContentProvider")

local sounds = {} -- [부품] = Sound
local hooked = {} -- [ClickDetector] = true

local function soundFor(part)
	local s = sounds[part]
	if s and s.Parent then
		return s
	end
	s = Instance.new("Sound")
	s.Name = "FridgeOpen"
	-- 1259: 속성이 true(3D 모델 표시)면 기본 냉장고 문 소리 (글자가 아니면 SoundId 오류가 났음)
	local id = part:GetAttribute("OpenSound")
	s.SoundId = type(id) == "string" and id or "rbxassetid://9118124760"
	s.Volume = 0.8
	s.RollOffMaxDistance = 60
	s.Parent = part
	sounds[part] = s
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync({ s })
		end)
	end)
	return s
end

local function hookDetector(part, cd)
	if hooked[cd] then
		return
	end
	hooked[cd] = true
	soundFor(part)
	-- 클라이언트의 MouseClick은 내가 누를 때만 옴 (서버 사기 처리와 따로 바로 소리)
	cd.MouseClick:Connect(function()
		if part:GetAttribute("InStock") == false then
			return
		end
		local s = soundFor(part)
		s.TimePosition = 0
		s:Play()
	end)
end

local function watch(part)
	if not (part:IsA("BasePart") and part:GetAttribute("OpenSound")) then
		return
	end
	local cd = part:FindFirstChildOfClass("ClickDetector")
	if cd then
		hookDetector(part, cd)
	end
	part.ChildAdded:Connect(function(c)
		if c:IsA("ClickDetector") then
			hookDetector(part, c)
		end
	end)
end

for _, d in ipairs(workspace:GetDescendants()) do
	watch(d)
end
workspace.DescendantAdded:Connect(watch)
