-- 첫 접속 인트로 컷신 (D77, 묶음 1214, GDD 25장): 빈손 → 낡은 화로·국자·젓가락 → 지폐 1,000원 → 설탕·소다 사러.
--   글 = StoryText.Intro (스토리 세션, 한 줄 = 한 장면, shot = 장면 이름). 20~30초, 아무 데나 누르면 다음, [건너뛰기].
--   언제: 서버가 새 저장이면 플레이어 속성 Intro = true. 끝나거나 건너뛰면 Remotes.Tutorial:FireServer("introDone")
--   → 서버가 Intro를 지우고 첫 안내 buy 단계를 시작 (저장·부지 세션). 이전 계정은 Intro를 안 켬.
--   장면: 그림 장면(home·hands·idea·bill)은 따뜻한 갈색 판 + 큰 그림 글자, 세상 장면(junk·stall)은 내 노점 작업대를 카메라로 비춤 + 위아래 검은 띠.
--   Studio 시험: 클라이언트에서 _G.IntroTest() (서버에 아무것도 안 보냄)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local UI = require(Shared:WaitForChild("UiStyle"))
local C = UI.C
local new = UI.new
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local StoryOk, Story = pcall(function()
	return require(Shared:WaitForChild("StoryText", 5))
end)
local SCENES = (StoryOk and type(Story) == "table" and type(Story.Intro) == "table" and #Story.Intro > 0) and Story.Intro
	or {
		{ shot = "home", text = "좋아, 오늘부터 내 힘으로 돈을 벌어 보자!" },
		{ shot = "hands", text = "그런데… 집에서 들고 나온 건 국자 하나, 젓가락 한 짝뿐." },
		{ shot = "junk", text = "골목 구석에 낡은 화로랑 철판, 작은 탁상이 버려져 있네?" },
		{ shot = "idea", text = "아! 이걸로 달고나를 만들면 되겠다!" },
		{ shot = "bill", text = "주머니 속 1000원짜리 한 장. 설탕이랑 소다를 사자." },
		{ shot = "stall", text = "달고나 골목, 나의 첫 노점 시작!" },
	}
local SCENE_SECONDS = 4.2
local TYPE_CPS = 22 -- 글자 나오는 속도 (초당 글자)

-- 그림 장면: 큰 그림 글자 (Roblox 글꼴에 있는 이모지만)
local ART = {
	home = { "🏠", "✊" },
	hands = { "🥄", "🥢" },
	idea = { "💡" },
	stall = { "🍯" },
}
local WORLD = { junk = true, stall = true }

local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

---------------------------------------------------------------- 화면
local gui = UI.screen("IntroCutscene", 100, playerGui)
gui.IgnoreGuiInset = true
gui.ScreenInsets = Enum.ScreenInsets.None -- 위쪽 Roblox 메뉴 줄까지 덮음
gui.Enabled = false

local bg = new("Frame", { Name = "Bg", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(58, 38, 26), BorderSizePixel = 0, ZIndex = 1, Parent = gui }, {
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(120, 78, 46), Color3.fromRGB(46, 30, 20)) }),
})
local barTop = new("Frame", { Name = "BarTop", Size = UDim2.new(1, 0, 0.12, 0), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 2, Parent = gui })
local barBottom = new("Frame", { Name = "BarBottom", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0.12, 0), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 2, Parent = gui })

-- 가운데 그림 (동그란 크림 액자 안 큰 그림 글자들)
local art = new("Frame", { Name = "Art", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.fromScale(0.5, 0.42), BackgroundTransparency = 1, ZIndex = 3, Parent = gui }, {
	new("UIAspectRatioConstraint", { AspectRatio = 1.6 }),
})
local artRing = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.cream, ZIndex = 3, Parent = art }, {
	UI.corner(36),
	UI.stroke(C.woodDark, 5),
	UI.gloss(0.15),
})
local artRow = new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 4, Parent = artRing }, {
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0.04, 0), SortOrder = Enum.SortOrder.LayoutOrder }),
})
local artScale = new("UIScale", { Scale = 1, Parent = art })

-- 지폐 (bill 장면): 초록 지폐 "1,000원"
local bill = new("Frame", { Name = "Bill", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.86, 0.62), BackgroundColor3 = Color3.fromRGB(150, 196, 140), Visible = false, ZIndex = 5, Parent = artRing }, {
	UI.corner(10),
	UI.stroke(Color3.fromRGB(66, 110, 70), 4),
	new("UIGradient", { Rotation = 20, Color = ColorSequence.new(Color3.fromRGB(196, 226, 180), Color3.fromRGB(130, 180, 126)) }),
})
new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -16, 1, -16), BackgroundTransparency = 1, ZIndex = 6, Parent = bill }, {
	UI.corner(6),
	UI.stroke(Color3.fromRGB(90, 140, 92), 2),
})
UI.text({ Text = "1,000원", FontFace = UI.F.round, TextScaled = true, TextColor3 = Color3.fromRGB(40, 84, 48), TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.7, 0.42), ZIndex = 7, Parent = bill })
UI.text({ Text = "천원", TextScaled = true, TextColor3 = Color3.fromRGB(66, 110, 70), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromScale(0.07, 0.08), Size = UDim2.fromScale(0.25, 0.2), ZIndex = 7, Parent = bill })

-- 아래 글 (검은 띠 위 크림 말풍선)
local caption = new("Frame", { Name = "Caption", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -18), Size = UDim2.new(0.8, 0, 0, touch and 74 or 86), BackgroundColor3 = C.cream, ZIndex = 8, Parent = gui }, {
	UI.corner(18),
	UI.stroke(C.woodDark, 4),
	new("UISizeConstraint", { MaxSize = Vector2.new(820, 120) }),
})
local capText = UI.text({ Text = "", FontFace = UI.F.heavy, TextSize = touch and 20 or 24, TextWrapped = true, TextColor3 = C.ink, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(18, 6), Size = UDim2.new(1, -36, 1, -12), ZIndex = 9, Parent = caption })
local dots = UI.text({ Text = "", FontFace = UI.F.round, TextSize = 14, TextColor3 = C.soft, TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, -4), Size = UDim2.fromOffset(80, 16), ZIndex = 9, Parent = caption })

-- 화면 아무 데나 누르면 다음 (글이 다 안 나왔으면 먼저 다 보여 줌)
local tapper = new("TextButton", { Name = "Tap", Text = "", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 10, Parent = gui })
local skipBtn = UI.button({ Name = "Skip", Text = "건너뛰기 ▶▶", Color = C.grey, TextSize = 17, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -16, 0, 16), Size = UDim2.fromOffset(150, 46), ZIndex = 12, Parent = gui })

---------------------------------------------------------------- 카메라 (세상 장면)
local cam = workspace.CurrentCamera
local function myWorkstation()
	local idx = player:GetAttribute("PlotIndex")
	local plots = workspace:FindFirstChild("ShopPlots")
	local plot = idx and plots and plots:FindFirstChild("Plot" .. idx)
	return plot and plot:FindFirstChild("Workstation") or nil
end
local function aimAt(shot)
	local ws = myWorkstation()
	if not ws then
		return false
	end
	local cf, size = ws:GetBoundingBox()
	local center = cf.Position
	local front = -ws:GetPivot().LookVector
	local dist = math.max(size.X, size.Z) * (shot == "stall" and 1.6 or 0.9) + 4
	local h = size.Y * (shot == "stall" and 1.4 or 1.1) + 3
	local from = center + front * dist + Vector3.new(0, h, 0)
	local startCF = CFrame.lookAt(from + front:Cross(Vector3.yAxis) * 3, center)
	local endCF = CFrame.lookAt(from - front:Cross(Vector3.yAxis) * 3 - front * (shot == "junk" and 2 or -2), center)
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = startCF
	TweenService:Create(cam, TweenInfo.new(SCENE_SECONDS, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { CFrame = endCF }):Play()
	return true
end

---------------------------------------------------------------- 재생
local playing = false
local advance = nil -- 지금 장면을 넘기는 함수

local function setArt(shot)
	for _, c in ipairs(artRow:GetChildren()) do
		if c:IsA("TextLabel") then
			c:Destroy()
		end
	end
	bill.Visible = shot == "bill"
	for i, ch in ipairs(ART[shot] or {}) do
		UI.text({ Text = ch, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = i, Size = UDim2.fromScale(0.36, 0.7), ZIndex = 5, Parent = artRow })
	end
	artScale.Scale = 0.85
	TweenService:Create(artScale, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
end

local function play(opts)
	if playing then
		return
	end
	playing = true
	local oldType, oldCF = cam.CameraType, cam.CFrame
	gui.Enabled = true
	local skipped = false
	local conns = {}
	local function next_()
		if advance then
			advance()
		end
	end
	table.insert(conns, tapper.Activated:Connect(next_))
	table.insert(conns, skipBtn.Activated:Connect(function()
		skipped = true
		next_()
	end))

	for i, sc in ipairs(SCENES) do
		if skipped then
			break
		end
		local shot = sc.shot
		local world = WORLD[shot] and aimAt(shot)
		bg.Visible = not world
		art.Visible = not world
		barBottom.Visible = world
		barTop.Visible = world
		if not world then
			setArt(shot)
		end
		dots.Text = string.format("%d / %d", i, #SCENES)
		-- 글자를 하나씩
		local text = tostring(sc.text or "")
		local len = utf8.len(text) or #text
		local shownChars = 0
		local done = false
		advance = function()
			if shownChars < len then
				shownChars = len
			else
				done = true
			end
		end
		local t0 = os.clock()
		while not done and not skipped do
			local el = os.clock() - t0
			if shownChars < len then
				shownChars = math.max(shownChars, math.min(len, math.floor(el * TYPE_CPS)))
			end
			local cut = utf8.offset(text, shownChars + 1)
			capText.Text = cut and text:sub(1, cut - 1) or text
			if el >= SCENE_SECONDS + len / TYPE_CPS * 0.5 then
				done = true
			end
			RunService.RenderStepped:Wait()
		end
		capText.Text = text
		-- 지폐 장면 끝: 지폐가 위 왼쪽(HUD 돈 칸 쪽)으로 날아감
		if shot == "bill" and not skipped then
			local tw = TweenService:Create(art, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromScale(0.12, 0.1), Size = UDim2.fromScale(0.08, 0.06) })
			tw:Play()
			UI.coinSound()
			tw.Completed:Wait()
			art.Position = UDim2.fromScale(0.5, 0.42)
			art.Size = UDim2.fromScale(0.5, 0.42)
		end
	end

	advance = nil
	for _, c in ipairs(conns) do
		c:Disconnect()
	end
	-- 페이드 아웃하고 카메라 돌려놓기
	bg.Visible = true
	art.Visible = false
	capText.Text = ""
	caption.Visible = false
	skipBtn.Visible = false
	cam.CameraType = oldType == Enum.CameraType.Scriptable and Enum.CameraType.Custom or oldType
	if oldType == Enum.CameraType.Scriptable then
		cam.CFrame = oldCF
	end
	local fade = TweenService:Create(bg, TweenInfo.new(0.6), { BackgroundTransparency = 1 })
	fade:Play()
	fade.Completed:Wait()
	gui.Enabled = false
	bg.BackgroundTransparency = 0
	caption.Visible = true
	skipBtn.Visible = true
	playing = false
	if not (opts and opts.test) then
		local ev = Remotes:FindFirstChild("Tutorial")
		if ev then
			ev:FireServer("introDone")
		end
	end
end

---------------------------------------------------------------- 언제 보여 주나: 서버 속성 Intro = true
local function check()
	if player:GetAttribute("Intro") == true and not playing then
		task.spawn(play)
	end
end
player:GetAttributeChangedSignal("Intro"):Connect(check)
task.defer(check)

if RunService:IsStudio() then
	_G.IntroTest = function()
		task.spawn(play, { test = true })
	end
end
