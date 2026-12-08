-- 달고나 제작 미니게임 설정값 (DEVELOPMENT_PLAN.md 4장 v2)
-- 서버와 클라이언트가 같이 쓴다. 숫자를 바꾸면 양쪽 판정이 같이 바뀐다.

local C = {}

C.Weights = { T = 0.25, M = 0.20, P = 0.25, S = 0.30 }

-- 높은 점수부터. SYSTEMS_SPECIFICATION 2장 등급표
C.Grades = {
	{ min = 95, name = "Perfect", mult = 1.7, color = Color3.fromRGB(255, 196, 0) },
	{ min = 85, name = "Excellent", mult = 1.3, color = Color3.fromRGB(120, 200, 90) },
	{ min = 70, name = "Good", mult = 1.0, color = Color3.fromRGB(80, 160, 230) },
	{ min = 50, name = "Normal", mult = 0.8, color = Color3.fromRGB(150, 150, 150) },
	{ min = 30, name = "Poor", mult = 0.5, color = Color3.fromRGB(190, 120, 70) },
	{ min = 0, name = "Burnt", mult = 0.2, color = Color3.fromRGB(60, 40, 30) },
}

-- 별 개수 (결과 화면, QUALITY 링 아래)
C.StarCut = { 50, 70, 85 }

C.Shape = { id = "Star", name = "별", price = 550 } -- 기본 도안 (도안 목록은 ShapeCatalog)

C.Steps = {
	{ key = "sugar", label = "설탕", icon = "🥄", title = "설탕 넣기", desc = "백설탕 2스푼 + 황설탕 1/4" },
	{ key = "melt", label = "녹이기", icon = "🔥", title = "녹이기", desc = "불에서 살짝 띄워 저어요" },
	{ key = "soda", label = "소다", icon = "🧂", title = "소다", desc = "투명해지면 바로 톡!" },
	{ key = "pour", label = "붓기", icon = "🍯", title = "붓기", desc = "설탕 원 가운데에 부어요" },
	{ key = "press", label = "누르기", icon = "⚪", title = "누르기", desc = "3번 나눠서 꾹" },
	{ key = "stamp", label = "모양", icon = "⭐", title = "모양 찍기", desc = "틀을 올리고 살살" },
}

-- 단계 가중치 (QUALITY 링 실시간 표시용). T = 설탕 20% + 녹이기 80%, P = 붓기 30% + 누르기 70%
C.LiveWeights = {
	sugar = 0.25 * 0.2,
	melt = 0.25 * 0.8,
	soda = 0.20,
	pour = 0.25 * 0.3,
	press = 0.25 * 0.7,
	stamp = 0.30,
}

C.Sugar = {
	white = 2.0, -- 백설탕 2스푼
	brown = 0.25, -- 황설탕 1/4스푼
	scoopWhite = 1.0,
	scoopBrown = 0.25,
	pourRate = 1.8, -- 스푼/초 (완전히 기울였을 때)
	tiltPour = 40, -- 이 각도를 넘으면 쏟아짐
}

C.Melt = {
	slow = 4.0, -- rad/s 미만 = SLOW
	fast = 11.0, -- rad/s 초과 = FAST
	tempLow = 150,
	tempHigh = 185,
	burnTemp = 192,
	rate = 0.071, -- 적정 온도 + 적정 젓기일 때 초당 녹는 양 (약 14초. 2026-11-19 16초로 늘렸다가 2026-11-20 "아주 조금만 줄이자")
	hMin = 0.15, -- 국자 높이 (철망 위 stud)
	hMax = 1.6,
	-- 가스화로(화로 Lv5, 1262-2): 온도 자동 유지 + 빨리 녹음. 연탄화로(Lv1~4)는 안 씀
	-- 불 온도가 적정 가운데에서 gasHold도 안쪽으로 벗어나면 벗어난 만큼의 gasKeep만 남김 (조금 틀려도 적정 온도로 돌아옴),
	-- 그보다 많이 벗어나면 gasOver 비율로 다시 멀어짐 (국자를 철망 가까이 두면 여전히 탐)
	gasHold = 40,
	gasKeep = 0.25,
	gasOver = 1.36,
	gasMeltMul = 1.5, -- 녹는 속도 배율 (같은 온도에서)
	-- 불 켜면 빨리 데워짐 (연탄 0.6/초). 1262-2 합친 시험: 데우는 시간 때문에 단계 전체가 7%만 짧았음 → 데우기 + 배율로 약 30%
	gasHeatRate = 2.5,
}

C.Soda = {
	idealMin = 0.35,
	idealMax = 0.65,
	fastMin = 9.0, -- 소다 젓기는 이 속도 이상이 정답
	bestDelay = 6.0, -- 다 녹고 이 시간 안에 넣으면 만점 (2026-11-19 "소다 넣어야 하는 시간 너무 짧아": 2초 → 6초)
	-- 1263 "100점 가능하게": 젓기 시작해 처음 빠르게까지 올리는 가속 구간은 이 시간(초)까지만 "느리게 저은 시간"에서 뺌
	-- (0에서 손이 빨라지는 동안 표본 1~2개가 늘 느림으로 찍혀 만점이 없었음. 느리게 오래 젓다 빨라지면 넘는 만큼은 그대로 감점)
	rampForgive = 0.6,
	sampleEvery = 0.15, -- 젓기 표본 간격(초). 클라이언트 Soda가 찍고 서버 recomputeSoda가 rampForgive를 표본 수로 바꿀 때 씀
}

-- 붓기: 붓는 자리를 끌고 다니면 반죽이 길쭉해짐 (길이 / 폭). 이 값을 넘으면 틀이 안 맞아 실패
C.Pour = {
	failSpread = 1.8,
	-- 1263 사용자 "100점 가능하게, 난이도는 너무 낮추지 말고": 정말 가운데·둥글면 만점 (점수 계산만, 붓기 동작·화면은 그대로)
	centerTol = 0.05, -- 가운데에서 이만큼(스터드)까지는 가운데 만점 (잘 부은 판 0.02~0.05)
	roundFull = 1, -- 동그란 정도(roundFromDev)가 이 값 이상이면 만점 (1 = 예전 그대로: 잘 부으면 이미 1)
	remainFull = 0.02, -- 국자에 남은 양이 이만큼까지면 만점 (다 부으면 Pour가 늘 0.02로 남겨서 예전엔 만점이 없었음)
}

C.Press = {
	h0 = 0.45, -- 붓고 난 덩어리 두께
	targets = { 0.25, 0.14, 0.08 }, -- 3번 나눠 누르기
	crack = 0.055, -- 이보다 얇으면 가장자리 갈라짐
	k = 1.25, -- 누르는 동안 두께 감소율 (dh/dt = -k*h)
}

C.Stamp = {
	holdMin = 0.12,
	holdMax = 0.5,
	crackHold = 0.85,
}

-- 도안 등급별 난이도 (14번, 2026-11-22, DEVELOPMENT_PLAN §9-7: 도장 판정 폭 + 뽑기 선 허용 오차·속도)
-- 등급이 오를수록 좁아짐. Uncommon = 예전(모든 도안 같던) 값, Common은 조금 쉽게.
-- 서버 Scoring·PpopgiRules와 클라이언트가 모두 이 표를 씀 (도안 등급은 ShapeCatalog)
--   stampDist  : 틀이 가운데에서 이만큼 벗어나면 "가운데" 0점 (stud)
--   stampAngle : 이만큼 비뚤어지면 "반듯하게" 0점 (도)
--   holdMax    : 이보다 오래 누르면 세기 점수가 떨어지기 시작 (초). holdMin은 C.Stamp 그대로
--   crackHold  : 이보다 오래 누르면 금 (초)
--   ppTol      : 뽑기 바늘이 선에서 이만큼 안이면 "선 위" (stud)
--   ppSafe     : 뽑기 안전 속도 (stud/초). 넘으면 금 갈 힘이 쌓임
C.Difficulty = {
	Common = { stampDist = 0.70, stampAngle = 34, holdMax = 0.55, crackHold = 0.90, ppTol = 0.13, ppSafe = 0.50 },
	Uncommon = { stampDist = 0.60, stampAngle = 30, holdMax = 0.50, crackHold = 0.85, ppTol = 0.11, ppSafe = 0.45 },
	Rare = { stampDist = 0.52, stampAngle = 26, holdMax = 0.46, crackHold = 0.80, ppTol = 0.10, ppSafe = 0.42 },
	Epic = { stampDist = 0.45, stampAngle = 22, holdMax = 0.42, crackHold = 0.75, ppTol = 0.09, ppSafe = 0.39 },
	Legendary = { stampDist = 0.38, stampAngle = 18, holdMax = 0.38, crackHold = 0.70, ppTol = 0.08, ppSafe = 0.36 },
	Mythic = { stampDist = 0.32, stampAngle = 15, holdMax = 0.34, crackHold = 0.65, ppTol = 0.07, ppSafe = 0.33 },
	Master = { stampDist = 0.27, stampAngle = 12, holdMax = 0.30, crackHold = 0.60, ppTol = 0.065, ppSafe = 0.30 },
}
function C.difficulty(grade)
	return C.Difficulty[grade or ""] or C.Difficulty.Uncommon
end

-- 효과음 (Roblox 무료 효과음, Pro Sound Effects)
C.Sounds = {
	paperTear = "rbxassetid://9125724621", -- 종이 찢는 소리 1.1초
	stickSnap = "rbxassetid://9113581974", -- 나무젓가락 쪼개는 소리 0.7초
	-- 파일 앞쪽 무음 길이 (Studio에서 AudioAnalyzer로 잼). 여기서부터 재생해 누르는 순간 바로 들리게
	paperTearStart = 0.06,
	stickSnapStart = 0.09,
	-- 제작 소리 (2026-11-18 사용자가 고름. 비어 있으면 소리 없음)
	sugarPour = "rbxassetid://9113597694", -- 숟가락에서 설탕 쏟아지는 "사르르" (반복, 쏟는 양 = 크기)
	crack = "rbxassetid://9113959343", -- 달고나 금 가는 "쩌적" (한 번)
	fire = "rbxassetid://158853971", -- 연탄불 (반복, 국자가 가깝고 뜨거울수록 큼)
	stirDry = "rbxassetid://9120083178", -- 마른 설탕 젓기 "사각사각" (반복, 젓는 속도 = 재생 속도·크기)
	stirCrystal = "rbxassetid://9113381863", -- 결정 부딪히는 "톡톡"
	stirLiquid = "rbxassetid://9116146746", -- 녹은 시럽 젓기 (부드러움)
	stirCream = "rbxassetid://9126209045", -- 소다 넣은 뒤 걸쭉한 거품 젓기 (둔함)
	pressSticky = "rbxassetid://137866583821455", -- 누름판이 반죽에 닿고 뗄 때 끈적한 "쩍" (2026-11-19 요청, 임시 후보: Creator Store "goop slime sound effect")
	-- 귀여운 효과음 (2026-11-19 "효과음 들어가면 재미있을 것 같음", Creator Store 무료, Studio에서 불러와짐 확인)
	pop = "rbxassetid://6586979979", -- "뽁" 0.2초: 도구 집기 · 버튼 · 별 채우기
	stepDone = "rbxassetid://18448089848", -- 단계 끝 "띵"
	fanfare = "rbxassetid://1839881844", -- 결과 별 2개 이상 (APM "Spinning Around")
	pourGlug = "rbxassetid://9114622480", -- 반죽 붓는 "꿀렁" (반복)
	foamBubble = "rbxassetid://73232090200005", -- 소다 넣고 부풀 때 보글보글 (반복)
	sodaDrop = "rbxassetid://109359226723492", -- 소다 털어 넣을 때 "퐁"
	metalClink = "rbxassetid://9125781406", -- 모양틀 내려놓는 "땡"
	-- 비닐 바스락 (2026-11-20 "비닐 씌우고 빵끈 묶을 때 바스락", Creator Store 무료 Pro Sound Effects)
	bagRustle = "rbxassetid://9125745458", -- 비닐 바스락바스락 (반복, 끄는·돌리는 빠르기 = 크기)
	bagYank = "rbxassetid://9117414729", -- 비닐 한 장 휙 꺼내는 소리
	-- 공장 공정별 소리 (2026-11-24 사용자 "공장 기계 공정별 효과음", Creator Store 무료·공식 라이선스). 돌 때만, 멀면 안 들림 (FactoryClient)
	factorySugar = "rbxassetid://9113597694", -- ① 설탕 통에서 사르르 (반복, 손 제작 sugarPour와 같은 소리)
	factoryBoil = "rbxassetid://133231513785313", -- ② 솥 보글보글 (반복, DistroKid "Boiling Potatoes In A Pot")
	factoryPress = "rbxassetid://9120188871", -- ③ 프레스 쿵 (내려올 때마다, Pro Sound Effects "Toolbox Impact Wood Metal Hits 12")
	factoryFan = "rbxassetid://117763407479894", -- ④ 식힘 덮개 환풍기 웅웅 (반복, DistroKid "Air Conditioner (Loopable)")
	factoryBox = "rbxassetid://9113721416", -- ⑤ 상자 뚜껑 닫힐 때 툭 (Pro Sound Effects "Cardboard Carton 1")
	-- 앞쪽 무음 (AudioAnalyzer로 잼). 반복 소리도 이 구간부터 되풀이돼서 끊김이 없음
	sugarPourStart = 0.08,
	crackStart = 0.16,
	stirDryStart = 0.4,
	stirLiquidStart = 0.15,
	stirCreamStart = 0.12,
}

C.Server = {
	minStep = 1.5, -- 단계당 최소 시간 (초)
	maxStep = 120,
	maxTotal = 600,
	maxSamples = 60,
}

return C
