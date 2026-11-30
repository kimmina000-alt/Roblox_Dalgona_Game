-- 도안 목록: 이름·외곽선은 CutterShapes(자동 생성), 가격·등급 순서는 여기서.
-- 가격: ECONOMY_BALANCE.md 3장. Master(최고 등급) 4종과 뼈다귀 15는 사용자 확정 (2026-11-19, GAME_DESIGN_DOCUMENT D6).
-- 저장이 아직 없어서 Phase 1에서는 전부 열려 있다 (해금은 Phase 4).

local CutterShapes = require(script.Parent:WaitForChild("CutterShapes"))

local Catalog = {}

Catalog.Grades = {
	{ id = "Common", label = "커먼", color = Color3.fromRGB(150, 150, 150) },
	{ id = "Uncommon", label = "언커먼", color = Color3.fromRGB(96, 178, 92) },
	{ id = "Rare", label = "레어", color = Color3.fromRGB(70, 140, 230) },
	{ id = "Epic", label = "에픽", color = Color3.fromRGB(160, 92, 220) },
	{ id = "Legendary", label = "레전더리", color = Color3.fromRGB(240, 160, 40) },
	{ id = "Mythic", label = "신화", color = Color3.fromRGB(230, 70, 80) },
	{ id = "Master", label = "마스터", color = Color3.fromRGB(30, 30, 36) },
}

-- 값은 원 (D78, GDD 25-7: 예전 코인 값 × 25)
local PRICE = {
	Circle = 250, Square = 300, Triangle = 300, Bone = 375,
	Heart = 450, Star = 550, Umbrella = 700,
	Flower = 875, Fish = 1000, Bird = 1125,
	Butterfly = 1375, Airplane = 1625, Cross = 1500,
	Sword = 2000, Sailboat = 2375,
	Palace = 4000, Tiger = 4500, Dinosaur = 5500, Octopus = 6250, -- 문어: 공룡 다음 Mythic (D51, 2026-11-24)
	Spider = 7500, Sierpinski = 8500, Snowflake = 9500, Lotus = 10500,
	-- 새 도안 첫 묶음 (GDD 24장 D72, 2026-12-04): 같은 등급 안 기존 도안 사이 값. 해금은 등급대로 (G.UnlockLevel: Common 1 · Uncommon 3 · Rare 6)
	Moon = 300, Drop = 350,
	Cloud = 500, Mushroom = 650,
	Cat = 950, Tree = 1100,
	-- 둘째 묶음 (묶음 1207, D72): 열쇠 Rare · 눈사람·방패연 Epic · 복주머니·한옥 Legendary · 무궁화 Mythic(손으로만 — 자동 생산은 Legendary까지 D13이라 저절로 빠짐)
	Key = 1050, Snowman = 1300, Kite = 1550,
	Pouch = 2125, Hanok = 2625,
	Mugunghwa = 5000,
}
-- 계절 도안 (D72): 늘 열려 있고, 그 계절에 일일 목표·주문 손님이 더 자주 고름 (서버가 Catalog.inSeason으로 봄)
local SEASON = { Tree = "winter", Snowman = "winter", Kite = "newyear", Pouch = "newyear" }
-- 설날 = 음력 1월 1일 (양력 1월 말~2월 중순) → 1·2월
local SEASON_MONTHS = { winter = { [12] = true, [1] = true, [2] = true }, newyear = { [1] = true, [2] = true } }
Catalog.SeasonNames = { winter = "겨울", newyear = "설날" }
local GRADE_OVERRIDE = { Bone = "Common", Octopus = "Mythic" } -- 뼈다귀 = 사용자 추가 도안, 문어 = Legendary → Mythic (D51)
-- 같은 등급 안 순서: CutterShapes 순서 대신 이 도안 바로 뒤 (D51: 문어는 공룡 다음)
local ORDER_AFTER = { Octopus = "Dinosaur" }

Catalog.default = "Star"

local gradeIndex = {}
for i, g in ipairs(Catalog.Grades) do
	gradeIndex[g.id] = i
end

Catalog.list = {}
Catalog.byId = {}
for order, s in ipairs(CutterShapes) do
	local grade = GRADE_OVERRIDE[s.id] or s.grade
	local entry = {
		id = s.id,
		name = s.name,
		grade = grade,
		gradeIndex = gradeIndex[grade] or 1,
		price = PRICE[s.id] or 500,
		season = SEASON[s.id],
		data = s,
		order = order,
	}
	table.insert(Catalog.list, entry)
	Catalog.byId[s.id] = entry
end
for id, after in pairs(ORDER_AFTER) do
	local e, a = Catalog.byId[id], Catalog.byId[after]
	if e and a then
		e.order = a.order + 0.5
	end
end
table.sort(Catalog.list, function(a, b)
	if a.gradeIndex ~= b.gradeIndex then
		return a.gradeIndex < b.gradeIndex
	end
	return a.order < b.order
end)

function Catalog.get(id)
	return Catalog.byId[id]
end

-- 지금이 그 도안의 계절인가 (계절 도안이 아니면 false). month 없으면 지금 달 (UTC)
function Catalog.inSeason(id, month)
	local e = Catalog.byId[id]
	local months = e and e.season and SEASON_MONTHS[e.season]
	if not months then
		return false
	end
	month = month or os.date("!*t").month
	return months[month] == true
end

-- 보관함·진열 아이템 이름 (달고나빵·민짜는 도안 이름 대신)
function Catalog.itemName(item)
	if type(item) ~= "table" then
		return ""
	end
	if item.bread then
		return "달고나빵"
	end
	local e = Catalog.byId[item.s or ""]
	local n = e and e.name or tostring(item.s or "")
	return item.plain and ("민짜 달고나") or n
end

function Catalog.grade(id)
	return Catalog.Grades[gradeIndex[id] or 1]
end

return Catalog
