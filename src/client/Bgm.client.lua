-- 배경 음악 (2026-11-24 사용자 고름 "Sunshine Strum"): 골목·가게에서 계속 반복 (SoundService, Looped).
-- 제작 화면(PlayerGui.MakingScreen 켜짐, 또는 내 속성 Making = true) 동안은 조금 줄이고, 나오면 원래대로.
-- 값(소리 id·볼륨)은 UiStyle의 UI.Bgm 한 곳.
-- 켜기/끄기 (2026-11-25 사용자 "배경음 끄기 버튼 추가"): HUD 오른쪽 위 메뉴에 🎵 버튼 (Hud의 Root.Menu, 성장·도감 다음).
--   누르면 내 속성 BgmOff를 바로 바꾸고 서버에 Remotes.GrowthAction("bgmOff", 끄기 true/false)로 저장
--   (서버 feat/helpers-cloth-bgm-1125: 데이터 bgmOff, 속성 BgmOff = true 끔 / nil 켬 → 다시 들어와도 기억).
--   서버가 거절하면("천천히!" 등) 원래대로 되돌림.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local UI = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiStyle"))
local B = UI.Bgm

local me = Players.LocalPlayer
local playerGui = me:WaitForChild("PlayerGui")

local music = Instance.new("Sound")
music.Name = "Bgm"
music.SoundId = B.id
music.Looped = true
music.Volume = 0
music.Parent = SoundService

local screenOn = false
local tween = nil
-- 1222 사용자 "배경음 버튼에서 볼륨 조절": 내 볼륨 배율 0~1 (속성 BgmVolume, 없으면 1). 서버에 GrowthAction("bgmVolume", 값)으로 저장 시도
local function volumeK()
	local v = tonumber(me:GetAttribute("BgmVolume"))
	return v and math.clamp(v, 0, 1) or 1
end
local function target()
	if me:GetAttribute("BgmOff") == true then
		return 0
	end
	local making = screenOn or me:GetAttribute("Making") == true
	return (making and B.makingVolume or B.volume) * volumeK()
end
local function apply()
	if tween then
		tween:Cancel()
	end
	tween = TweenService:Create(music, TweenInfo.new(B.fade, Enum.EasingStyle.Sine), { Volume = target() })
	tween:Play()
end

me:GetAttributeChangedSignal("Making"):Connect(apply)
me:GetAttributeChangedSignal("BgmOff"):Connect(apply)
me:GetAttributeChangedSignal("BgmVolume"):Connect(apply)

local function watchMaking(screen)
	local function sync()
		screenOn = screen.Enabled
		apply()
	end
	screen:GetPropertyChangedSignal("Enabled"):Connect(sync)
	sync()
end
local making = playerGui:FindFirstChild("MakingScreen")
if making then
	watchMaking(making)
else
	playerGui.ChildAdded:Connect(function(c)
		if c.Name == "MakingScreen" and c:IsA("ScreenGui") then
			watchMaking(c)
		end
	end)
end

music:Play()
apply() -- 처음엔 0에서 천천히 커짐

---------------------------------------------------------------- 배경음 버튼 → 볼륨 창 (1222)
-- 메뉴 🎵 버튼을 누르면 버튼 왼쪽에 작은 크림 창: 볼륨 막대(끌어서 0~100%) + [켜기/끄기]. 다시 누르면 닫힘.
local C = UI.C
local UserInputService = game:GetService("UserInputService")
local function action(name, value)
	local remote = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("GrowthAction")
	if not remote then
		return nil
	end
	local ok, res = pcall(function()
		return remote:InvokeServer(name, value)
	end)
	return ok and res or nil
end
task.spawn(function()
	local menu = playerGui:WaitForChild("ShopHud"):WaitForChild("Root"):WaitForChild("Menu")
	local slot = UI.new("Frame", { Name = "BgmSlot", LayoutOrder = 9, Size = UDim2.fromOffset(72, 86), BackgroundTransparency = 1, Parent = menu })
	local btn = UI.button({ Name = "Bgm", Text = "🎵", Color = C.pink, Radius = 18, TextSize = 30, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.fromOffset(64, 66), Parent = slot })
	local text = UI.text({ Text = "배경음", TextSize = 17, TextColor3 = C.white, Outline = C.woodDark, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 64), Size = UDim2.new(1, 0, 0, 20), Parent = slot })

	-- 볼륨 창
	local pop = UI.card({ Name = "BgmPopup", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(0, -8, 0, 0), Size = UDim2.fromOffset(230, 92), Radius = 20, Visible = false, ZIndex = 20, Parent = slot })
	pop:FindFirstChildOfClass("UIStroke").Color = C.softLine
	local title = UI.text({ Text = "배경음 볼륨", TextSize = 15, Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 20), ZIndex = 21, Parent = pop })
	local pct = UI.text({ Text = "100%", FontFace = UI.F.round, TextSize = 15, TextColor3 = C.tealDark, TextXAlignment = Enum.TextXAlignment.Right, Position = UDim2.fromOffset(14, 8), Size = UDim2.new(1, -28, 0, 20), ZIndex = 21, Parent = pop })
	local _ = title
	local track = UI.new("TextButton", { Name = "Track", Text = "", AutoButtonColor = false, Position = UDim2.fromOffset(16, 40), Size = UDim2.new(1, -110, 0, 12), BackgroundColor3 = C.softLine, ZIndex = 21, Parent = pop }, { UI.corner("round") })
	local fill = UI.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.teal, ZIndex = 22, Parent = track }, { UI.corner("round") })
	local knob = UI.new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(1, 0.5), Size = UDim2.fromOffset(24, 24), BackgroundColor3 = C.white, ZIndex = 23, Parent = track }, { UI.corner("round"), UI.stroke(C.tealDark, 2.5) })
	local toggle = UI.button({ Name = "Toggle", Text = "끄기", Color = C.grey, TextSize = 15, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 32), Size = UDim2.fromOffset(76, 32), ZIndex = 21, Parent = pop })
	local hint = UI.text({ Text = "끌어서 크기를 맞춰요", TextSize = 12, FontFace = UI.F.bold, TextColor3 = C.soft, Position = UDim2.fromOffset(14, 66), Size = UDim2.new(1, -28, 0, 16), ZIndex = 21, Parent = pop })
	local _2 = hint

	local function show()
		local off = me:GetAttribute("BgmOff") == true
		local k = volumeK()
		UI.setButton(btn, { Text = off and "🔇" or "🎵", Color = off and C.grey or C.pink })
		text.Text = off and "배경음 끔" or "배경음"
		UI.setButton(toggle, { Text = off and "켜기" or "끄기", Color = off and C.teal or C.grey })
		fill.Size = UDim2.fromScale(k, 1)
		knob.Position = UDim2.fromScale(k, 0.5)
		pct.Text = string.format("%d%%", math.floor(k * 100 + 0.5))
	end
	me:GetAttributeChangedSignal("BgmOff"):Connect(show)
	me:GetAttributeChangedSignal("BgmVolume"):Connect(show)
	show()

	btn.Activated:Connect(function()
		pop.Visible = not pop.Visible
	end)

	-- 켜기/끄기 (예전 버튼 동작 그대로: 서버 bgmOff 저장, 거절하면 되돌림)
	local busy = false
	toggle.Activated:Connect(function()
		if busy then
			return
		end
		busy = true
		local wasOff = me:GetAttribute("BgmOff") == true
		local off = not wasOff
		me:SetAttribute("BgmOff", off or nil)
		local res = action("bgmOff", off)
		if res ~= nil and not (type(res) == "table" and res.ok) then
			me:SetAttribute("BgmOff", wasOff or nil)
		end
		busy = false
	end)

	-- 볼륨 막대 끌기 (손을 떼면 서버에 저장 시도: 서버가 아직 모르면 이번 접속 동안만)
	local dragging = nil
	local function setFrom(x)
		local p = track.AbsolutePosition.X
		local w = math.max(1, track.AbsoluteSize.X)
		local k = math.clamp((x - p) / w, 0, 1)
		k = math.floor(k * 20 + 0.5) / 20 -- 5% 단위
		me:SetAttribute("BgmVolume", k)
		if k > 0 and me:GetAttribute("BgmOff") == true then
			me:SetAttribute("BgmOff", nil)
			action("bgmOff", false)
		end
	end
	track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = input
			setFrom(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input == dragging or input.UserInputType == Enum.UserInputType.MouseMovement) then
			setFrom(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if dragging and (input == dragging or input.UserInputType == Enum.UserInputType.MouseButton1) then
			dragging = nil
			action("bgmVolume", volumeK())
		end
	end)
end)
