-- 저장·가게 부지·재료·레벨 수치 (Phase 2, 2026-11-20)
-- 서버와 클라이언트가 같이 쓴다. 숫자는 여기서만 고친다.
-- 기준: GAME_DESIGN_DOCUMENT.md 6·7장 (D4 원가), ECONOMY_BALANCE.md 2장, SHOP_GROWTH_PLAN.md 1~2장

local G = {}

-- 돈 단위 = 원 (D78, GDD 25-7, 2026-12-14 사용자 "옛날 골목 물가로 해"): 이 파일의 돈 값은 모두 예전 코인 값 × 25로 바꿔 적었음.
-- MoneyScale은 이전(PlayerDataService v21)에서 예전 저장의 돈을 바꿀 때만 씀. 표시는 숫자 뒤 "원"만 (G.won)
G.MoneyScale = 25

-- 1250 → "1,250원" (아이콘 없이 숫자 뒤 "원", 천 단위 쉼표. 화면 UiStyle.won과 같은 모양)
function G.won(n)
	n = math.floor((tonumber(n) or 0) + 0.5)
	local neg = n < 0
	local s = tostring(math.abs(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return (neg and "-" or "") .. out .. "원"
end

-- 받침에 맞는 조사: G.josa("누름판", "을", "를") → "누름판을", G.josa("모양틀 기본 묶음", "을", "를") → "모양틀 기본 묶음을"
function G.josa(word, withFinal, withoutFinal)
	local last = nil
	for _, c in utf8.codes(word) do
		last = c
	end
	local hasFinal = last ~= nil and last >= 0xAC00 and last <= 0xD7A3 and (last - 0xAC00) % 28 ~= 0
	return word .. (hasFinal and withFinal or withoutFinal)
end

-- 판매가 반올림: 10원 단위 (D78). 예: 빵 Excellent 150 × 1.3 × 1.5 = 292.5 → 290원
function G.roundWon(v)
	return math.floor((tonumber(v) or 0) / 10 + 0.5) * 10
end

---------------------------------------------------------------- 저장
G.Save = {
	storeName = "DalgonaPlayer_v1", -- DataStore 이름 (바꾸면 모든 저장이 새로 시작됨)
	autosaveSeconds = 60,
	changeSaveSeconds = 15, -- 코인·재료·재고가 바뀌면 이만큼 뒤 한 번 더 저장 (서버가 갑자기 꺼져도 잃는 양을 줄임)
	retries = 4, -- 저장/불러오기 실패 시 다시 시도 횟수
	retryDelay = 2, -- 첫 재시도 대기(초), 매번 2배
	lockStaleSeconds = 180, -- 다른 서버의 잠금이 이 시간보다 오래되면 죽은 서버로 보고 가져옴
	loadWaitSeconds = 8, -- 다른 서버가 잠금을 쥐고 있을 때 기다리는 최대 시간
	closeTimeout = 25, -- BindToClose에서 기다리는 최대 시간
}

-- 스키마 버전. 데이터 모양을 바꾸면 올리고 PlayerDataService.MIGRATIONS[새 버전]에 옮기는 함수를 넣는다.
G.SchemaVersion = 24 -- v24 (2026-12-08 묶음 1258): 마을 성장 가게 정식 storeStage(1~5)·storeDecor = { colors = { [MatGroup] = 팔레트 번호 }, furn = { { key, x, z, r, hx, hz } } }, 처음 단계 = 지금까지 진행(노점 1~2, 월세 가게 3, 기계 3단계+ 4, 공장 5), 골목 꾸미기에 놓았던 가구 자리(layout f<id>)는 비움 = 보관함 / v23 (2026-12-05 묶음 1244 D80): 리어카 출장 cart = { owned, tier, stars = { [장소] = { 난이도별 0~3 } }, load = 실은 달고나 } / v22 (2026-12-02 묶음 1222): builtinDisplay — 예전 가게(빌렸거나 진열장 단계·35~73칸 진열이 있던 저장)는 true, 새 가게는 작은 탁자·벽면 진열장 없이 G.DisplayCompact / v21 (2026-12-14 D77·D78, 묶음 1214): 돈 단위 = 원 (가진 돈·저장 안 돈 값 × G.MoneyScale), 도구 d.tools (이전 저장 = 둘 다 가짐), 인트로·새 안내 안 봄 / v20 (2026-12-02 D70): 노점 쟁반 1~5칸 → 작업대 앞 진열 81~85, 가구 진열 칸 번호 간격 8 → 10 (테이블보 진열 테이블 9칸) / v19 (2026-12-01 D47): 대량 납품 delivery = { orders, nextAt, active, nextId, shipped } / v18 (2026-11-26): 진열 칸 여는 순서 바꿈(유리 진열장 → 작은 탁자 3개 → 걸이판 → 벽면 진열장), 새 순서로 닫힌 칸의 달고나는 보관함으로 / v17 (2026-11-26 D57): 진열장 단계(displayTier, 가게가 있던 저장은 4) · 냉장고·서랍장 단계, 넘치는 진열은 보관함으로 / v16 (2026-11-24 D51): 문어 Mythic → 알바·기계·공장 도안 문어는 범선, Lv25 전이면 해금 뺌 / v15 (2026-11-24 D38): 도감 보상 표시·손님 도감·칭호 / v14 (2026-11-24 D46 재수정): 화로 알바 → 2단계 기계 자리, coalLeft2 없앰, 숙련 교육 환불·전문 교육 → 기계 알바 교육 / v13 (2026-11-24): 두 번째 화구 → 연탄 덮개 / v12 (2026-11-24 D44): 연탄 재료·화로 연탄 남은 양 / v11 (2026-11-24 D43·D42): 공장 공정 알바 → 알바생 목록, 보관함 보장분 / v10 (D34·D39·D40): 알바생 배치(post), 국자 → 화로 알바 교육(stoveUps) / v2 (2026-11-20 성장): 해금·도감·일일 목표·알바생 / v3 (2026-11-21 D21): 노점 → 월세 가게 / v4: 진열대에 직접 놓기 / v5: 기계 2~4단계 / v6: 공장 / v7: 오프라인 생산 (lastSeen) / v8: 공장 공정 알바생 / v9: 첫 60초 안내

-- 새 플레이어 기본 데이터 (빠진 칸은 불러올 때 여기서 채움)
G.DefaultData = {
	coins = 1000, -- 시작 자금 1,000원 (D77·D78 GDD 25-1·25-7: 슈퍼에서 설탕 750 + 소다 250을 사면 0원. 예전 100코인)
	exp = 0,
	level = 1,
	-- D77 (GDD 25-1): 설탕·소다 0 → 첫 할 일 = 슈퍼에서 사 오기. 연탄 1·젓가락 5·포장지·빵끈 5는 그대로
	ingredients = { sugar = 0, soda = 0, wrapper = 5, chopsticks = 5, twistTie = 5, coal = 1, milk = 0, coffee = 0, iceCream = 0, cone = 0, toastBread = 0, butter = 0 },
	-- 도구 (D77, GDD 25-3): 누름판(presser) → 누르기 단계 / 모양틀 기본 묶음(cutters) → 모양 고르기·찍기. 새 저장은 둘 다 없음 (G.Tools에서 삼).
	-- 이전 저장(v20까지)은 v21 이전에서 둘 다 true
	tools = { presser = false, cutters = false },
	introDone = false, -- 인트로 컷신(6장면)을 봤거나 건너뜀 (D77). 이전 저장은 true. false면 서버가 플레이어 속성 Intro = true
	stock = {}, -- 만든 달고나 { id, s = 도안 id, g = 등급, q = 완성도, p = 판매가, b = 도안 가격, m = 품질 배율, pk = 포장 여부, sl = 진열대 칸(없으면 보관함) }
	-- 1250 주문 손님 몫 (사용자 "주문 후 결제 버튼 눌러야 완료"): 주문에 맞는 달고나를 보관함·진열에서 빼서 여기 둠 → [계산하기]로 건넴.
	-- 주문은 저장 안 되므로 주문이 끝나거나(떠남) 다시 접속하면 OrderService가 보관함(stock, sl 없음)으로 되돌림. 모양은 stock과 같음
	orderHold = {},
	nextItemId = 1, -- 달고나 번호 (들고 다니기·진열 칸을 찾는 데 씀)
	unlockedShapes = { "Circle", "Square", "Triangle", "Bone" }, -- Common (레벨이 오르면 GrowthService가 더함)
	upgrades = { stove = 0, presser = 0, table = 0 }, -- 화로·누르개·작업대 장비 Lv (Phase 4)
	-- 알바생 (D34·D43): { shape = 화로에서 만들 도안 id, skill = 모자(자리만), post = 역할 key (G.HelperPosts) | nil(대기) }
	partTimers = {},
	stoveUps = {}, -- 화로 알바 교육 (D40): [key] = true (G.StoveTraining)
	-- 화로 연탄 남은 양 (D44, 0~1). coalLeft = 화구 ① 내 손 작업대, coalLeft2 = 화구 ② 화로 알바 자리 (2026-11-24: 화구 2개 기본)
	coalLeft = 1,
	displayHand = true, -- 진열 알바가 손으로 만든 것도 옮김 (D33, 켜고 끌 수 있음)
	furniture = {}, -- 가구 상점에서 산 가구 (2026-11-30): { { id = 번호, k = G.FurnitureShop.items key } }. 배치는 layout["f" .. id]
	nextFurnId = 1,
	clothOwned = { pink = true }, -- 산 테이블보 깅엄 색 (2026-12-03, G.ShopCloth.kinds). 가구마다 고른 색은 furniture[i].cloth
	stallColor = {}, -- 파라솔·천막 색 (1216): [key "parasol" | "tent"] = G.FurnitureShop.stallColors id
	stallDecor = 1, -- 노점 꾸미기 단계 (2026-11-30): 1 없음 · 2 파라솔 · 3 천막 (G.FurnitureShop.stall)
	layout = {}, -- 건설 배치 (D53): [물건 key] = { x, z, r } (부지 로컬 격자, BuildService). 비면 처음 자리
	bgmOff = false, -- 배경 음악 끔 (설정, GrowthAction("bgmOff", true/false)) → 플레이어 속성 BgmOff
	-- bgmVolume: 배경 음악 크기 0~1 (1222, GrowthAction("bgmVolume", 숫자)). 없으면 1 → 플레이어 속성 BgmVolume (1이면 nil)
	displayTier = 0, -- 진열장 단계 0~5 (D57, G.Display). GrowthAction("displayUp")
	builtinDisplay = false, -- 1222: 가게에 붙은 작은 탁자 3개·벽면 진열장을 쓰는지 (새 저장 false = 숨김, G.DisplayCompact). v22에서 예전 가게는 true
	storageTier = { fridge = 0, drawer = 0 }, -- 냉장고·서랍장 단계 0~3 (D57, G.StorageTiers). GrowthAction("storageUp", "fridge" | "drawer")
	custDex = {}, -- 손님 도감 (D38): [손님 id] = { sold = 판 수, h = 받은 하트 보상 0~3 }
	titles = { owned = {} }, -- 칭호 (D38): owned = 얻은 이름들, equipped = 단 칭호
	signGold = false, -- 간판 금테 (D38: 도안 23종 모두 Perfect)
	custFav = {}, -- 단골 손님이 좋아하는 도안 (D37): [손님 id] = 도안 id (처음 올 때 열린 도안 중 무작위로 정함)
	storeStage = 1, -- 마을 성장 가게 단계 1~5 (1258 v24, StoreGrowthService). 조건은 G.StoreGrowth
	storeDecor = { colors = {}, furn = {} }, -- 성장 가게 꾸미기 (1258 v24): 칠한 색 · 놓은 가구
	machineStage = 1, -- 설비 단계 1 연탄 화로 ~ 5 공장 (SHOP_GROWTH_PLAN 1장)
	machine = { shapes = {}, t = 0, ts = {} }, -- 기계 (20번): shapes[기계 id] = 만들 도안 id, ts[기계 id] = 이번 판 진행 초 (D32 기계 여러 대, t는 예전 값 → 처음 읽을 때 ts로 옮김)
	-- 가게 뒤 공장 (D11, 5단계): on = 생산 켬, shape·qty·mode = 제어대 설정, lines = 라인별 진행 중인 판 { s, n, m, t, sec } 또는 false,
	-- ups = 제어대 업그레이드 단계 [key] = 0..
	-- 공정 알바생(D30)은 D43부터 partTimers의 역할 f_<공정 key>
	factory = { unlocked = false, on = false, shape = "", qty = 20, mode = "normal", lines = {}, ups = {} },
	factorySkill = { sugar = 0, boil = 0, press = 0, inspect = 0, pack = 0 }, -- 공장 손재주 (D49): 공정마다 0~3
	-- 대량 납품 (D47, G.Delivery): orders[k] = 주문 { id, c = 주문처 id, s = { 도안 id… }, q = 최소 품질, n = 수량, pk = 포장 필수,
	--   got = 담은 수, coins = 담은 것 도매가 합, t = 만든 때(os.time) } 또는 false(빈 칸). nextAt[k] = 빈 칸에 새 주문이 오는 때(os.time).
	--   active = 지금 공장이 채우는 칸 (0 = 없음). boxes = 칸마다 상자 수(= floor(got / 25)), 화면·연출용
	delivery = { orders = {}, nextAt = {}, active = 0, nextId = 1, shipped = 0 },
	-- 가게 (D21): state = "stall"(야외 노점) | "rented"(월세) | "owned"(매입). rentTimer = 지난 월세 뒤 접속한 초, closed = 월세 못 내 문 닫힘
	shop = { state = "stall", rentTimer = 0, closed = false },
	stats = { made = 0, sold = 0, coinsEarned = 0, helperMade = 0, wagesPaid = 0 },
	collection = {}, -- 도감 [도안 id] = { best = 손으로 만든 최고 등급, n = 손으로 만든 수 } (자동 생산은 안 셈)
	daily = { day = "", goals = {} }, -- 일일 목표 3개 (UTC 날짜가 바뀌면 새로)
	tutorialDone = false, -- 첫 60초 안내를 끝냈거나 건너뜀 (21번). 새 플레이어만 false
	lastSeen = 0, -- 마지막으로 접속해 있던 시각 (os.time, 저장할 때마다 갱신). 0 = 아직 없음 → 정산 안 함 (D29)
	offline = { settledAt = 0, from = 0, seconds = 0 }, -- 마지막 오프라인 정산 기록
	-- 리어카 출장 (D80, 묶음 1244, G.Cart·G.Trips): owned = 리어카 가짐, tier = 리어카 단계(0 없음, 1 리어카),
	-- stars[장소 id][난이도] = 받은 최고 별 0~3, load = 실은 달고나 (보관함 d.stock과 같은 모양, sl 없음)
	cart = { owned = false, tier = 0, stars = { school = { 0, 0, 0 } }, load = {} },
}

---------------------------------------------------------------- 재료 (ECONOMY_BALANCE 2장)
G.Ingredients = {
	{ id = "sugar", name = "설탕", icon = "🍚", pack = 10, price = 750 },
	{ id = "soda", name = "소다", icon = "🧂", pack = 10, price = 250 },
	{ id = "wrapper", name = "포장지", icon = "🛍️", pack = 10, price = 250 },
	{ id = "chopsticks", name = "나무젓가락", icon = "🥢", pack = 10, price = 125 }, -- 10쌍 125원 (GDD 7장, 2026-11-20 · D78 ×25)
	{ id = "twistTie", name = "빵끈", icon = "🎀", pack = 10, price = 125 }, -- 10개 125원 (사용자 요청 2026-11-20, 임시값 · D78 ×25)
	{ id = "coal", name = "연탄", icon = "⚫", pack = 5, price = 625 }, -- D44 (2026-11-24): 5장 625원 (D78 ×25), 1장 = 화로에서 10판 (G.CoalPerMake)
	-- 디저트 바 재료 (D73 안 A 첫 묶음, 2026-12-04 사용자 확정, GDD 24장): 1개 값 약 2~3
	{ id = "milk", name = "우유", icon = "🥛", pack = 10, price = 625 },
	{ id = "coffee", name = "커피", icon = "☕", pack = 10, price = 750 },
	-- 아이스크림·토스트 재료 (D73 둘째 묶음 1209, 값 D75 확정): 아이스크림·버터 = 냉장고, 콘·식빵 = 서랍장
	{ id = "iceCream", name = "아이스크림", icon = "🍨", pack = 10, price = 875 },
	{ id = "cone", name = "콘", icon = "🍦", pack = 10, price = 500 },
	{ id = "toastBread", name = "식빵", icon = "🍞", pack = 10, price = 500 },
	{ id = "butter", name = "버터", icon = "🧈", pack = 10, price = 625 },
}
G.IngredientMax = 3000 -- 재료마다 최대 보관량 (D57부터 맨 위 단계 값. 실제 한도는 G.ingredientMax(d, id) = 냉장고·서랍장 단계)
-- 한 번에 살 수 있는 묶음 수 (2026-11-24 사용자 "10, 50, 100 단위로"): 1·5·10팩 = 재료마다 pack × 1/5/10 (설탕 10/50/100회분, 연탄 5/25/50장). 할인 없음
G.BuyPacks = { 1, 5, 10 }
-- 가게 냉장고·서랍장 (2026-11-24 사용자 "냉장고랑 냉장고 옆 서랍장 기능 구현", WORK_PRIORITIES 가게 기능 ②③):
-- 가게 3D 부품 Role을 누르면 그 칸 재료를 보여 주고 바로 삼. role = 가게 모델 부품 속성 Role
G.StorageGroups = {
	{ key = "fridge", role = "냉장고", title = "냉장고 · 식재료", ids = { "sugar", "soda", "milk", "iceCream", "butter" } },
	{ key = "drawer", role = "서랍장", title = "서랍장 · 그 밖의 재료", ids = { "wrapper", "chopsticks", "twistTie", "coal", "coffee", "cone", "toastBread" } },
}

-- 1개당 재료 (D4): 설탕은 도안 등급에 따라 1/2/3회분, 소다 1. 포장지·빵끈은 포장할 때만 (사용자 확정 2026-11-20)
G.SugarByGrade = {
	Common = 1, Uncommon = 1,
	Rare = 2, Epic = 2,
	Legendary = 3, Mythic = 3, Master = 3,
}
G.FactoryExtraCost = 25 -- 공장 운영비 +25원 (D4, Phase 5에서 씀, D78 ×25)

-- 다 만든 뒤(서버 판정) 쓰는 재료
function G.recipe(shapeGrade)
	return { sugar = G.SugarByGrade[shapeGrade] or 1, soda = 1 }
end

-- 포장할 때 쓰는 재료 (손 제작만. 기계·공장은 안 씀 — 포장 원가 1에 포함)
G.PackCost = { wrapper = 1, twistTie = 1 }

-- 민짜 달고나 (D20, 2026-11-21): 틀을 안 찍고 끝낸 달고나. 고른 도안과 상관없이 기본값 8 × 품질 (포장하면 ×1.1),
-- 설탕은 Common 1회분, 뽑기·도감 안 됨
G.PlainBasePrice = 200 -- D78 ×25 (예전 8)
G.PlainSugarGrade = "Common"
-- 달고나빵 (2026-11-27 사용자 "누르지 않은 반죽 위에 설탕가루 뿌린 게 달고나빵, 메뉴에 추가하고 가격 책정"):
-- 붓고 누르지 않은 봉긋한 반죽 + 설탕 가루. 고른 도안과 상관없이 기본값 6 × 품질 (손 제작 ×1.5, 포장 ×1.1).
-- 메뉴판 값은 기본 달고나 2,000원(민짜 8) 비율로 1,500원 = 6. 설탕은 Common 1회분, 뽑기·도감 안 됨
G.BreadBasePrice = 150 -- D78 ×25 (예전 6)
G.BreadMenuWon = 150 -- 메뉴판 값 = 게임 값 (D78: 2,000원·1,500원 → 민짜 200원·달고나빵 150원)
G.PackWindowSeconds = 180 -- 다 만든 뒤 이 시간 안에 포장해야 함

-- 판매가 (GDD 13장, 기획 확정 2026-11-20): round(도안 가격 × 품질 배율 × 뽑기 보너스 × 포장 1.1)
G.PackedPriceMult = 1.1
G.GachaBonusDefault = 1 -- 뽑기(15번)는 아직 없음: 자리만
-- 손 제작품 "수제" (D58, 2026-11-26 확정): 손으로 만든 것(진열 아이템 hand = true)만 판매가 ×1.5. 기계·알바·공장 것은 ×1
G.HandMadeMult = 1.5
function G.salePrice(basePrice, qualityMult, gachaBonus, packed, hand)
	local v = (basePrice or 0) * (qualityMult or 1) * (gachaBonus or G.GachaBonusDefault) * (packed and G.PackedPriceMult or 1) * (hand and G.HandMadeMult or 1)
	return G.roundWon(v)
end

-- 나무젓가락: 한 판 시작(젓가락을 꺼낼 때)에 1쌍. "다시 하기"도 새 판이라 1쌍. 0쌍이면 시작 못 함
G.ChopsticksPerRound = 1
G.ChopsticksPerHelperRound = 0 -- 알바생은 젓가락을 안 씀 (사용자 결정 2026-11-21: 젓가락은 손 제작 1판에 1쌍만)
G.CoalPerMake = 0.1 -- 화로 한 판에 타는 연탄 (D44, 1장 = 10판). 손 제작·화로 알바만, 기계·공장은 안 씀
-- 화구 ②를 연탄 화로 복제로 만들지 (2026-11-24 보류: 사용자 "2단계 기계가 화구 두 개니까 그걸 활용" → PM 확인 전까지 끔)
G.Burner2Brazier = false
G.CoalPerMakeCovered = 1 / 15 -- 연탄 덮개(Lv5, 2026-11-24)를 사면 1장 = 15판

function G.coalPerMake(d)
	return (d and d.stoveUps and d.stoveUps.coalCover) and G.CoalPerMakeCovered or G.CoalPerMake
end
G.ChopsticksPerMachineRound = 0 -- 2~5단계 기계·공장은 안 씀 (공장은 운영비 +1)

G.StockMax = 50 -- 보관함 기본 칸 (D42, 2026-11-24: 30 → 50). 진열대 칸은 따로 (G.stockMax·G.storedCount)
G.EnforceUnlocks = true -- 해금 안 된 도안은 서버가 거절 (Phase 4, 2026-11-20 켬)

---------------------------------------------------------------- 레벨 (GDD 6장)
G.MaxLevel = 25
-- Lv n → n+1 요구 EXP. Lv1~10은 GDD 값, 그 뒤는 임시로 +110씩 (테스트 뒤 정함)
G.ExpToNext = {
	50, 80, 120, 170, 230, 300, 380, 470, 570, -- Lv1→10 (GDD 6장)
	-- Lv10→25: 기획안 (2026-11-20 기획 세션). 목표 Lv15 ≈ 6~8시간, Lv25 ≈ 20~30시간, Phase 5 시뮬레이터로 다시 봄
	700, 1000, 1300, 1650, 2100,
	2150, 2200, 2300, 2350, 2400, 2450, 2500, 2600, 2700, 2850,
}
-- 레벨업 보상 코인 (도달 레벨 → 코인)
G.LevelCoins = {
	[2] = 2500, [3] = 1250, [4] = 3750, [5] = 5000, [6] = 6250, [7] = 7500,
	[8] = 5000, [9] = 6875, [10] = 8750,
	[11] = 12500, [12] = 12500, [13] = 12500, [14] = 12500, [15] = 17500,
	[16] = 25000, [17] = 25000, [18] = 25000, [19] = 25000, [20] = 25000,
	[21] = 30000, [22] = 30000, [23] = 30000, [24] = 30000, [25] = 30000, -- 기획안
}
G.ExpHand = { base = 15, Excellent = 10, Perfect = 20 } -- D58: base 10 → 15 -- 손 제작 성공 EXP + 등급 보너스
G.ExpBurnt = 2 -- 태우거나 모양이 망가져도(Fail) 조금은 배움
G.ExpHelper = 5 -- 알바생이 만든 1개 (손의 절반, 기획 확정 2026-11-20)
G.ExpMachine = 1 -- 2~5단계 기계·공장 1개 (Phase 5에서 씀. 5씩 주면 Lv10 뒤 레벨이 설비값보다 너무 빨리 오름)
G.ExpDailyGoal = 30 -- 일일 목표 1개 (GDD 6장, D58: 15 → 30)

function G.expToNext(level)
	if level >= G.MaxLevel then
		return math.huge
	end
	return G.ExpToNext[level] or (570 + (level - 9) * 110)
end

-- 달고나빵 EXP (D77, GDD 25-2): 10 + 등급 보너스 절반 → 민짜·모양 달고나(15 + 10/20)보다 낮아 누름판·틀을 사고 싶게
G.ExpBread = { base = 10, Excellent = 5, Perfect = 10 }

function G.expFor(grade, bread)
	if grade == "Burnt" or grade == "Fail" then -- 태움 / 모양 망가짐
		return G.ExpBurnt
	end
	local t = bread and G.ExpBread or G.ExpHand
	return t.base + (t[grade] or 0)
end

-- 도구 (D77, GDD 25-3, 값은 D78 원): 골목 슈퍼 계산대 "도구" 칸 · 선반(ShelfPresser / ShelfCutterSet, 재고 없이 늘 있음)에서 한 번 사면 계속 씀.
-- presser = 누르기 단계(민짜), cutters = 모양 고르기·찍기 (needs = 먼저 사야 하는 도구). 저장 d.tools[id] = true
-- 사기: GrowthAction("buyTool", id) → { ok, reason }. 선반의 Uncommon 이상 모양틀은 cutters를 산 뒤에만 팜
G.Tools = {
	presser = { name = "누름판", price = 1000, level = 1 },
	cutters = { name = "모양틀 기본 묶음", price = 3750, level = 1, needs = "presser", shapes = { "Circle", "Square", "Triangle", "Bone", "Moon", "Drop" } },
}
G.ToolOrder = { "presser", "cutters" }
-- 틀이 없을 때 만들 수 있는 도안 (달고나빵·민짜는 고른 도안과 상관없이 이 id로 시작, 제작 화면 세션과 맞춤)
G.NoCutterShape = "Circle"

function G.hasTool(d, id)
	local t = d and type(d.tools) == "table" and d.tools
	return t ~= nil and t[id] == true
end

---------------------------------------------------------------- 도안 해금 (GDD 3-1장, 2026-11-20)
G.UnlockLevel = { Common = 1, Uncommon = 3, Rare = 6, Epic = 10, Legendary = 15, Mythic = 25 }
-- Master는 레벨이 아니라 도감 조건 (D6, 기획 확정 2026-11-20): 손으로 Excellent 이상 만든 Mythic 종류 수 1/2/3, 연꽃은 Mythic 3종 모두 손으로 Perfect
G.MasterUnlock = {
	{ id = "Spider", mythicExcellent = 1 },
	{ id = "Sierpinski", mythicExcellent = 2 },
	{ id = "Snowflake", mythicExcellent = 3 },
	{ id = "Lotus", mythicPerfect = 3 },
}
G.GradeRank = { Burnt = 0, Fail = 0, Poor = 1, Normal = 2, Good = 3, Excellent = 4, Perfect = 5 }

-- 도감 보상 (D38, 2026-11-24 확정. 꾸미기 보상은 뺌). 서버 CollectionService
G.Collection = {
	firstMadeExp = 20, -- 처음 만듦
	excellentMult = 5, -- 처음 Excellent: 코인 = 도안 가격 × 5
	perfectMult = 10, -- 처음 Perfect: 코인 = 가격 × 10 + 금별
	ppopgiExp = 30, -- 완벽 뽑기: EXP 30 + 도장
	masterTitle = "달고나 장인", -- ShapeCatalog 전체 모두 Perfect (+ 간판 금테). D72 (2026-12-04): 도안이 늘면 조건도 늚, 이미 받은 금테·칭호는 안 뺏음
	-- 새 도안 칭호 (D72): 금테와 따로. 목록의 도안이 모두 카탈로그에 있고 모두 Perfect일 때
	setTitles = {
		{ title = "골목 도안가", ids = { "Moon", "Drop", "Cloud", "Mushroom", "Cat", "Key", "Tree", "Snowman", "Kite", "Pouch", "Hanok", "Mugunghwa" } },
		{ title = "사계절 달고나", ids = { "Tree", "Snowman", "Kite", "Pouch" } },
	},
	meetCoins = 750, -- 손님 처음 만남
	hearts = { 10, 50, 150 }, -- 하트 1·2·3 (판 수)
	heart1Exp = 50,
	heart2Coins = 7500, -- + 단골(regular) 둘: 좋아하는 도안 공개 / 나머지 5종: 아래 팁
	heart2Tip = 0.05, -- 단골이 아닌 손님 5종: 하트 2부터 그 손님에게 팔 때 팁 +5% (계속, 11-24 기획)
	streetTitle = "골목 인기 가게", -- 손님 7종 모두 하트 3
}

---------------------------------------------------------------- 장비 업그레이드 (SYSTEMS_SPECIFICATION 7장, Lv2에 열림)
-- 하트 2 팁 (단골이 아닌 손님만). d = 저장 데이터, ctype = G.Customers.types 항목
function G.heartTip(d, ctype)
	if not ctype or ctype.kind == "regular" then
		return 0
	end
	local c = type(d.custDex) == "table" and d.custDex[ctype.id]
	return (type(c) == "table" and (c.h or 0) >= 2) and G.Collection.heart2Tip or 0
end

G.UpgradeUnlockLevel = 2
G.Upgrades = {
	-- descMax (1262-2): 마지막 단계(Lv5 가스화로)를 살 차례이거나 이미 Lv5일 때 보이는 설명
	stove = { name = "화로", costs = { 3750, 12500, 37500, 125000 }, desc = "적정 온도 구간 +8%/Lv", descMax = "가스화로: 연탄 필요 없음 · 온도 자동 유지 · 빨리 녹음" }, -- Lv2~5 값
	presser = { name = "누르개", costs = { 5000, 17500, 50000 }, desc = "누르기 두께 판정 +8%/Lv" }, -- Lv2~4
	table = { name = "작업대", costs = { 12500, 50000, 175000 }, desc = "달고나 보관함 +10/Lv" }, -- Lv2~4
}
G.UpgradeOrder = { "stove", "presser", "table" }
-- 묶음 1243: 화로를 끝(Lv5)까지 올리면 연탄화로 대신 가스 버너 (손잡이 돌려 불 켜기, 연탄 안 씀)
function G.hasBurner(d)
	local ups = d and type(d.upgrades) == "table" and d.upgrades or nil
	return ups ~= nil and ((ups.stove or 0) + 1) >= #G.Upgrades.stove.costs + 1
end
G.StoveBandPerLevel = 0.08 -- 적정 온도 구간 폭 ×(1 + 0.08×(Lv-1)), DEVELOPMENT_PLAN 3장 14번
G.PresserBandPerLevel = 0.08
G.TableStockPerLevel = 25 -- 작업대 Lv2~4마다 +25 (D42: +10 → +25, 최대 125)
G.MachineStock = { [2] = 50, [3] = 75, [4] = 125 } -- 기계를 사면 딸린 보관 선반 (D42, 단계마다 더함 → 4단계까지 +250)
G.FactoryBinStock = 250 -- 공장 받는 상자 (D42, 공장을 사면)

-- data.upgrades는 0부터 (0 = Lv1). 장비 Lv = 값 + 1
-- 보관함 용량 (D42): 기본 50 + 작업대 +25/Lv + 기계 보관 선반 + 공장 받는 상자, 창고면 ×2. stockBonus = 옛 데이터 보장분 (v10)
function G.stockMax(data)
	local t = data and data.upgrades and data.upgrades.table or 0
	local n = G.StockMax + t * G.TableStockPerLevel
	local stage = data and data.machineStage or 1
	for s, k in pairs(G.MachineStock) do
		if stage >= s then
			n += k
		end
	end
	local f = data and data.factory
	if f and f.unlocked then
		n += G.FactoryBinStock
	end
	-- 공장 대형 완제품 창고: 보관량 2배
	if f and f.ups and (f.ups.warehouse or 0) > 0 then
		n *= G.Factory.warehouseMult
	end
	return n + (data and tonumber(data.stockBonus) or 0)
end

-- 보관함에 있는 수 (진열대에 놓인 것은 안 셈, D42)
function G.storedCount(d)
	local n = 0
	for _, it in ipairs(d.stock) do
		if not it.sl then
			n += 1
		end
	end
	return n
end

-- 보관함 남은 칸 (손으로 만든 것·뽑기 덤처럼 보관함으로만 가는 것)
function G.storageRoom(d)
	return G.stockMax(d) - G.storedCount(d)
end

-- 자동 생산이 넣을 수 있는 수 = 보관함 남은 칸 + 진열대 빈 칸 (자동 생산은 빈 칸부터 채움, D26)
function G.stockRoom(d)
	local used = 0
	local slots = G.shelfSlots(d)
	for _, it in ipairs(d.stock) do
		if it.sl and G.slotOpen(d, it.sl) then
			used += 1
		end
	end
	return math.max(0, G.storageRoom(d)) + math.max(0, slots - used)
end

---------------------------------------------------------------- 국자·알바생 (SHOP_GROWTH_PLAN 2장, D10)
-- 국자 확장은 없앰 (D39, 2026-11-24). 같은 레벨에 화로 알바 키우기 (D40): 화로에 배치한 알바생에게만 효과
-- D46 재수정 (2026-11-24 사용자 "2단계 기계가 화구 두 개니까 그걸 활용하자 연탄 화로를 늘리지 말고"):
-- 화로 알바는 없고 2단계 기계(국자 2개)가 Lv5에 열림. 보상 = Lv3 연탄 덮개, Lv8 기계 알바 교육 (이름은 옛 G.StoveTraining 그대로)
G.StoveTraining = {
	{ key = "coalCover", name = "연탄 덮개", level = 3, cost = 20000, text = "연탄 1장으로 10판 → 15판" },
	{ key = "machineTrain", name = "기계 알바 교육", level = 8, cost = 45000, text = "기계로 만든 달고나 품질 Good~Excellent" },
}
G.MachineTrainQ = { 70, 94 } -- 기계 알바 교육 뒤 기계 품질 범위 (Good~Excellent)
-- 알바생 역할 (D34 → D43, 2026-11-24): 고용한 뒤 역할을 고름. 역할마다 한 명, 최대 11명 (제작대 4 + 진열 + 계산 + 공장 공정 5).
-- 고용비는 몇 번째로 뽑느냐에 따라 (역할과 상관없음), 역할은 언제든 공짜로 바꿈
G.HireCost = { 12500, 37500, 75000, 125000, 187500, 250000, 250000, 250000, 250000, 250000 }
G.HelperMax = 10 -- D46: 화로 알바가 2단계 기계 알바로 합쳐져 제작대 3 + 진열 + 계산 + 공장 5
-- 역할 (순서 = 화면 순서). kind: station(제작대) | display(진열) | cashier(계산) | factory(공장 공정, factoryKey = G.Factory.staff.stations key)
-- 열리는 때: level(가게를 임대한 뒤), stage(그 기계를 산 뒤), factory(공장을 산 뒤). wage = 30초당 급여 (일할 때만)
G.HelperPosts = {
	{ key = "steel", name = "철제 판매기", kind = "station", stage = 2, wage = 75 },
	{ key = "pink", name = "분홍 자판기", kind = "station", stage = 3, wage = 75 },
	{ key = "line", name = "연속 생산 설비", kind = "station", stage = 4, wage = 75 },
	{ key = "display", name = "진열", kind = "display", level = 5, wage = 50 },
	{ key = "cashier", name = "계산", kind = "cashier", level = 5, wage = 50 }, -- D58: Lv6 → 5 (2단계 기계와 같은 때)
	{ key = "f_sugar", name = "공장 ① 설탕 넣기", kind = "factory", factoryKey = "sugar", wage = 150 },
	{ key = "f_boil", name = "공장 ② 끓이기", kind = "factory", factoryKey = "boil", wage = 150 },
	{ key = "f_press", name = "공장 ③ 붓기·찍기", kind = "factory", factoryKey = "press", wage = 150 },
	{ key = "f_inspect", name = "공장 ④ 식히기·검사", kind = "factory", factoryKey = "inspect", wage = 150 },
	{ key = "f_pack", name = "공장 ⑤ 포장", kind = "factory", factoryKey = "pack", wage = 150 },
}
-- 진열 알바 (D33): 보관함 → 진열대 빈 칸, 4초에 1개. 옮길 게 없으면 쉼(급여 없음). 손 제작품도 옮길지 = 데이터 displayHand (기본 켬)
-- 2026-11-26 사용자: "진열 알바가 너무 빨라서 걷는 모션이 안 보임" → walkSpeed 6.5 (걸어간 길 길이로 시간을 셈),
--   한 번 갔다 올 때까지 다음 것을 안 놓음. 걷는 길 (사진: 카운터 왼쪽 끝 → 카운터와 손 작업대 사이 안쪽 바닥 → 오른쪽 벽 걸이판,
--   가게 앞쪽 탁자·의자 쪽은 안 다님): 부지 로컬 경유점 route (틀 PlotLayout에 부품 DisplayRoute1, 2, …를 넣으면 그 자리가 우선).
--   목표 칸이 부지 로컬 x < routeMinX(걸이판·작은 탁자 쪽)일 때만 경유점을 지나고, 마지막 경유점 → 칸 앞은 길 찾기(HelperPath)
G.DisplayHelper = {
	seconds = 4, -- 다음 것을 놓기까지 가장 짧은 간격
	walkSpeed = 6.5, -- 스터드/초
	routeMinX = 0,
	route = { Vector3.new(9, 0, -13.5), Vector3.new(0, 0, -12), Vector3.new(-9, 0, -12.5) },
}
-- 계산 알바 (D43, D56에서 바뀜): 자동 계산(맨 앞 손님 0.8초, G.Checkout) · 모든 판매 팁 +5% · 손님 수요 +10%. 자리 비운 동안은 안 함
-- 들고 가서 진열하는 알바 (2026-11-24 사용자): 4단계 기계 알바·공장 포장 알바는 만든 달고나를 보관함에 두고, 하나씩 들고 빈 진열 칸으로
-- 걸어가 놓음 (가는 동안 그 칸을 예약). posts = 역할 key → 옮기는 달고나 src (item.src). 연출은 제작 세션 (미니미 속성 Carry*)
G.CarryHelpers = {
	posts = { line = "line", f_pack = "factory" },
	speed = 7, -- 걷는 빠르기 (스터드/초)
	pickSeconds = 0.6, -- 집기·놓기
	minWalk = 1.5, -- 가까워도 이만큼은 걸음 (초)
}
-- 기계·가구 버튼(ProximityPrompt)이 뜨는 거리 (2026-11-24 사용자 "가구 더 가까이 가야 뜨게"): 작업대·2~4단계 기계·공장 제어대·공정 내가 하기·냉장고·서랍장
G.PromptDistance = 6
-- 골목·가게 둘레 (2026-11-24 사용자, 판매 세션)
G.ShopWorld = {
	-- 카메라: 멀리서 마을 전체를 내려다보지 못하게 (클라 ShopWorld). 제작 화면(Scriptable)에는 안 씀
	cameraMaxZoom = 34, -- 캐릭터에서 카메라까지 최대 거리
	cameraMaxHeight = 20, -- 캐릭터 머리 위로 카메라가 올라갈 수 있는 최대 높이 (가게 지붕 약 16~29보다 낮게 → 지붕 너머로 마을이 안 보임)
	-- 가게와 가게 사이 틈 담벼락 (서버 AlleyBuilder): 길 앞선에서 recess만큼 틈 안쪽에 세움 (틈 앞 화분·연탄은 길 쪽에 남음)
	-- stair = 2층 바깥 계단이 벽 밖으로 나온 폭 (가게 3D 3판 2026-11-27, 가게 로컬 -X 쪽. 벽 반폭은 20.85)
	gapWall = { recess = 10, height = 12, buildingHalf = 21.1, stair = 10.6 }, -- buildingHalf = 가게 3D 벽 반폭 (PlotLayout.ShopModel 벽 x ±21.1)
	-- 가게 안 출입: 내 가게, 그리고 남의 가게 중 열린 곳(월세 내고 연 가게·산 가게)만. 가게 앞선(부지 로컬 z) 안쪽을 막음
	gate = { z = -17.6, halfWidth = 21.2, depth = 60, height = 14 },
}
-- 가게 안 약한 조명 (2026-11-24 사용자: 예전 천장 등은 너무 밝아 화면이 안 보였음 → 아주 약하게, 전구 모양 없이 빛만)
-- strength 하나로 세기를 바꿈 (0 = 끔, 0.3 = 아주 약함, 1 = 예전 밝기쯤). 자리는 가게 기준 로컬 { x, z } (-Z = 골목 쪽)
G.ShopLight = {
	strength = 0.3,
	color = Color3.fromRGB(255, 200, 140), -- 따뜻한 주황빛
	range = 16,
	y = 9, -- 가게 바닥 위 높이
	spots = { { -10, -8 }, { 10, -8 }, { -10, 4 }, { 10, 4 } },
}
-- 주문 제작 손님 (D55, 2026-11-25 확정, 서버 OrderService): 손님 7종이 가끔 주문서를 들고 옴. 동시에 1명, 접속 중에만 (저장 안 함)
G.OrderCustomer = {
	level = 3, -- 가게 임대 뒤 (G.shopOpen도 봄)
	every = 180, -- 주문이 끝나고(채움·떠남) 다음 주문 손님까지 초 (±spread)
	spread = 0.3,
	firstDelay = 60, -- 들어와서 첫 주문 손님까지 (±spread)
	-- 기다리는 초 (D58: 180 → 240). 2026-12-04 사용자 요청(묶음 1204): 시간 제한 없앰 → 0 = 떠나지 않고 끝까지 기다림
	-- (가게가 닫히거나 주인이 나가면 떠남). 끝없이 쌓이지 않게 가게마다 동시 주문은 maxActive명 (지금 1명, 끝나면 every초 뒤 다음 손님)
	-- 2026-12-17 사용자 요청(묶음 1217): 시간 제한 되살림 → 240초 (Epic 이상·포장 주문은 + waitBonus 60). 0이면 끝까지 기다림
	wait = 240,
	maxActive = 1,
	waitBonus = 60, -- Epic 이상 도안이거나 포장 주문이면 더
	newMult = 1.5, -- 주문 뒤 새로 만든 것: 판매가 ×
	preMult = 1.3, -- 주문 전에 만들어 둔 것 (진열대·보관함)
	perfectNew = 2.0, -- Perfect면 ×2 / ×1.7
	perfectPre = 1.7,
	tip = { kid = 0, regular = 0.10, tourist = 0.15, vip = 0.30 }, -- 손님 종류 팁
	exp = 20, -- 주문 한 번
	hearts = 3, -- 그 손님 하트 판매 수 + (D38)
	-- D59 (2026-11-26 사용자 확정): 계산 알바가 없으면 주문은 내가 [팔기]를 눌러야 팔림 (알바가 있으면 지금처럼 자동)
	readyGrace = 60, -- (1250부터 알바 있어도) 맞는 달고나가 생기는 순간 남은 시간이 이보다 적으면 이만큼으로 늘림 (한 번)
	sellRange = 12, -- [계산하기](예전 [팔기])는 주문 손님 이 거리(스터드) 안에서만
	leaveWarn = 30, -- 남은 시간이 이만큼이면 "주문 손님이 곧 떠나요" 알림 (한 번)
	makingSlow = 0.5, -- 내가 만드는 중이면 기다림이 이 빠르기로 줄어듦 (D56 계산과 같음)
	vipLevel = 15, -- 부엉이 주문은 Lv15부터
	-- 손님 종류별 주문 (GDD 15장 표): 도안 등급 범위, 최소 품질, 포장(true/false/"sometimes"), 개수
	orders = {
		kid = { grades = { "Common", "Uncommon" }, minQ = "Normal", pack = false, n = { 1, 1 } },
		regular = { fav = true, minQ = "Good", pack = "sometimes", packChance = 0.35, n = { 1, 2 } },
		tourist = { minGrade = "Rare", minQ = "Good", pack = true, n = { 1, 2 } },
		vip = { minGrade = "Legendary", minQ = "Excellent", pack = true, n = { 1, 1 } },
	},
}
-- 골목 슈퍼마켓 (D54, 2026-11-25 확정, 서버 MarketService): 슈퍼 계산대에서 사서 봉지에 들고 가게로, Lv10 전화 배달
G.Market = {
	radius = 14, -- 계산대(부품 속성 MarketCounter)에서 이 거리 안에서만 장보기
	bagMid = 60, -- 봉지 크기: 개수 합이 이보다 적으면 소, bagBig 미만이면 중, 그 이상 대
	bagBig = 200,
	phoneLevel = 10, -- 전화 배달 Lv
	phoneMult = 1.1, -- 배달비 10%
	phoneDelay = 60, -- 배달 도착 초
	-- 봉지를 냉장고로 넣는 "내 가게 안" 판정 (부지 기준 로컬): 앞선 z -18 안쪽, 폭 ±21, 뒤 끝 60
	shopFrontZ = -18,
	shopBackZ = 60,
	shopHalfWidth = 21.5,
}
-- 골목 슈퍼·문방구 선반 (2026-11-28 사용자 "몇 분마다 재고가 들어와 선반을 채우고, 선반 물건을 누르면 산다", 서버 ShelfShopService)
--   재고는 서버 하나에 공용 (선반에 보이는 봉지·모양틀 하나 = 재고 하나). 누가 사면 그 자리가 비고, restockSeconds마다 빈 자리를 모두 채움.
--   슈퍼 봉지 1개 = 그 재료 1팩 (설탕 10회분 30코인 / 소다 10회분 10코인, 값은 G.Ingredients 그대로). 계산대 장보기는 재고 없이 그대로.
--   restockSeconds 근거 (GDD 4장 수요: Lv8~9 판매 분당 약 3.5개, 설탕 1개당 평균 약 1.5회분·소다 1회분):
--     한 사람이 쓰는 양 = 설탕 약 0.5팩/분, 소다 약 0.35팩/분.
--     2026-12-17 (묶음 1217) PM 결정: 5분 → 10분 (600). 선반 재고 = 설탕 22팩, 소다 7팩 (alley_shops_fix_1128.lua, 새 슈퍼 벽선반은 3D 세션 배치에 따라 다름):
--     혼자면 10분 동안 설탕 약 5팩·소다 약 3.5팩만 써서 거의 안 떨어짐. 3명이 몰려 선반으로만 사면(소다 약 1팩/분) 약 7분에 바닥날 수 있지만,
--     그때도 3~10분 기다리면 다시 삼 (계산대 장보기는 언제나 됨). Roblox 20분 무입력 끊김보다 충분히 짧음.
--     모양틀은 23종 한 개씩이라 같은 주기.
--   모양틀: 아직 안 열린 도안을 레벨 해금(G.UnlockLevel)보다 levelAhead 레벨 먼저 미리 삼. 값 = cutterPrice[등급] (임시값:
--     그 등급 해금 레벨쯤 순이익 약 30~40분어치). Master(도감 조건)·이미 가진 도안은 안 팜. 국자는 구경용 (국자 아이템 없음, D39)
G.ShelfShop = {
	restockSeconds = 600, -- 10분 (1217, 예전 5분)
	-- 재입고 알림 (1217): 실제로 채운 게 있을 때, 선반 물건에서 이 거리(스터드) 안에 있는 사람에게만. 같은 사람에게 이 초 안엔 다시 안 보냄
	restockNotifyRange = 90,
	restockNotifyCooldown = 240,
	-- 1218 사용자 "이장님 마을 방송": 재입고 때 서버의 모든 사람에게 이 줄들을 gap초 간격으로 (있으면 위 거리·쿨다운 알림 대신).
	-- 만들기 화면 중인 사람은 끝난 뒤 (최대 waitMax초 기다림)
	restockBroadcast = {
		gap = 2.5,
		waitMax = 300,
		lines = {
			"아, 아! 마이크 테스트, 하나 둘, 하나 둘.",
			"우리 동네 슈퍼에 물건이 방금 막 트럭으로 가득 실려 들어왔다고 합니다!",
			"이상, 이장이었습니다!",
		},
	},
	clickDistance = 12, -- 선반 물건을 누를 수 있는 거리 (가게 안에서)
	levelAhead = 2,
	cutterPrice = { Uncommon = 7500, Rare = 20000, Epic = 50000, Legendary = 125000, Mythic = 300000 },
}
-- 건설(꾸미기) 모드 (D53 안 A, 2026-11-25 확정, 서버 BuildService): 가게 안 물건을 2스터드 격자·90° 회전으로 옮김. 좌표는 부지 기준 로컬
G.Build = {
	cell = 2, -- 격자 한 칸 (스터드)
	pad = 0.05, -- 겹침 검사 때 사각형을 이만큼 줄임 (딱 붙여 놓기 허용)
	-- 놓을 수 있는 범위: 가게 앞 카운터 줄(z -24)부터 앞 방 뒷벽(z 15)까지, 벽 안 (x ±21)
	area = { x0 = -21, x1 = 21, z0 = -24, z1 = 15 },
	-- 길 검사 범위·입구: 가게 앞 골목 한 줄(z -30)까지 포함. 입구 = 틀 Entry 자리
	walk = { x0 = -22, x1 = 22, z0 = -30, z1 = 16 },
	entry = Vector3.new(-10, 0, -27),
	frontZ = -18, -- 이 안쪽은 건물 벽 안(|x| ≤ wallHalf)만 걸음
	wallHalf = 21,
	-- 고정물 (바닥을 차지하는 것): 손 작업대(가게 안, 화면 1/2 크기), 공장 문 (앞 3스터드 비움)
	fixedNames = { "Workstation", "FactoryDoor", "WorkbenchDisplay" }, -- WorkbenchDisplay = 작업대 앞 고정 진열 (D70, 작업대와 한 몸)
	fixedPad = { FactoryDoor = 3 },
	fixedScale = { Workstation = 0.5 },
	fixedRoles = {},
	-- 옮길 수 있는 물건: key, 이름, 가게 3D Role(그 부품의 노드째 옮김) 또는 부지 안 부품 이름, needPath = 손님·알바가 옆까지 가야 함
	-- 유리 진열장은 카운터 위에 얹혀 있어 카운터와 한 덩어리. 걸이판·벽 선반은 벽에 붙어 고정
	items = {
		{ key = "counter", name = "계산대·유리 진열장", roles = { "앞 카운터 (나무)", "유리 진열장", "진열장 받침 (금속)", "진열 이름표 띠" }, needPath = true },
		{ key = "table1", name = "작은 탁자", roles = { "작은 탁자" }, needPath = true },
		{ key = "table2", name = "작은 탁자 2", roles = { "작은 탁자 2" }, needPath = true },
		{ key = "table3", name = "작은 탁자 3", roles = { "작은 탁자 3" }, needPath = true },
		{ key = "fridge", name = "냉장고", roles = { "냉장고" } },
		{ key = "drawer", name = "서랍장", roles = { "서랍장" } },
		-- 벽에 거는 물건 (2026-11-28 사용자 "가격표·포스터·냉장고 위 선반도 가구로"): wall = 바닥 가구와는 안 겹침 검사 (높이가 달라서)
		{ key = "menu", name = "메뉴판", roles = { "뒷벽 메뉴판 (나무 테)" }, wall = true },
		{ key = "poster", name = "포스터", roles = { "포스터" }, wall = true },
		{ key = "shelf", name = "벽 선반", roles = { "위 선반", "아래 선반", "재료 병 (흑설탕)", "재료 병 (땅콩 가루)", "재료 병 (설탕)", "재료 병 (캐러멜)", "재료 병 (콩가루)", "재료 병 (소다)", "재료 병 (계피)", "병 뚜껑" }, wall = true },
		{ key = "m2", name = "철제 판매기 자리", names = { "MachineSlot2" }, machine = true },
		{ key = "m3", name = "분홍 자판기 자리", names = { "MachineSlot3" }, machine = true },
		{ key = "m4", name = "연속 생산 설비 자리", names = { "MachineSlot4" }, machine = true },
	},
}
-- 가구 상점 (2026-11-30 사용자 "기존 가구 바꾸지 말고 유지하고 가구 상점에서 구매할 수 있는 가구 종류를 추가해"):
-- 사용자 3D(레퍼런스/store 1128.glb) → Studio ServerStorage.Assets.Furniture.<asset>. 꾸미기 화면 [🛒 가구 상점]에서 사고,
-- 산 가구는 꾸미기로 옮기고 돌리고 [팔기](반값)로 치움. 서버 BuildService
--   wall = 벽에 거는 것 (뒷벽을 따라 옆으로만), small = 작은 장식 (다른 가구 위에 올려 놓을 수 있음, 겹침 검사 안 함)
--   display = 진열 칸 (열 × 줄, SalesService: 칸 번호 G.FurnitureShop.slotBase부터 가구마다 slotsEach칸씩)
--   max = 한 가게에 살 수 있는 수
G.FurnitureShop = {
	refund = 0.5, -- [팔기] 돌려받는 몫
	slotBase = 101, -- 진열 가구 칸 번호 시작 (73칸·작업대 앞 81~86 뒤, 기존 칸 번호와 안 겹치게)
	slotsEach = 10, -- 진열 가구 하나에 칸 번호 몫 (미니 카운터 4 × 2 = 8칸, 테이블보 진열 테이블 3 × 3 = 9칸, 진열 테이블 3 × 2 = 6칸). v20에서 8 → 10 (저장 칸 번호를 옮김)
	-- 값 (D71 권장표, 2026-12-02 사용자 결정, GDD 23장): 장식은 가게 초반 수입 10~30분, 진열 칸이 있는 것은 몇 번째냐에 따라 비싸지고 레벨로 열림 (tiers)
	-- display = { cols, rows, lift = 줄마다 칸을 윗면에서 띄우는 높이(앞줄부터), stand = "acrylic"이면 칸마다 투명 아크릴 받침(폭을 똑같이 나눔), lookSize = 달고나 지름 }
	items = {
		-- 진열 테이블 1·2·4 (2026-12-02 사용자 사진): 탁자 윗면에 투명 아크릴 받침, 달고나를 세워 꽂음. 윗면(약 3.1 × 2.1~3.1)에 3개 × 앞뒤 2줄 = 6칸, 뒷줄은 높게
		{ key = "table1", name = "진열 테이블 1", asset = "table1", price = 12500, max = 4, display = { cols = 3, rows = 2, lift = { 0.12, 0.5 }, stand = "acrylic", lookSize = 0.9 } },
		{ key = "table2", name = "진열 테이블 2", asset = "table2", price = 17500, max = 4, display = { cols = 3, rows = 2, lift = { 0.12, 0.5 }, stand = "acrylic", lookSize = 0.9 } },
		-- 테이블보 진열 테이블 (D70, GDD 23장, 2026-11-29 확정): 진열 9칸(3 × 3), 최대 4개, 몇 번째냐에 따라 해금 레벨·값이 오름.
		-- 놓을 때 입구 → 이 테이블·계산대 앞까지 손님 길(폭 4)을 검사 (pathCheck). 테이블보 메시(table3_Cloth)는 3D 세션
		{ key = "table3", name = "테이블보 진열 테이블", asset = "table3", price = 50000, max = 4, display = { cols = 3, rows = 3 }, pathCheck = true,
			tiers = { { level = 6, price = 50000 }, { level = 10, price = 125000 }, { level = 15, price = 300000 }, { level = 20, price = 625000 } } },
		{ key = "table4", name = "진열 테이블 4", asset = "table4", price = 22500, max = 4, display = { cols = 3, rows = 2, lift = { 0.12, 0.5 }, stand = "acrylic", lookSize = 0.9 } },
		{ key = "miniCounter", name = "미니 카운터", asset = "miniCounter", price = 25000, max = 3, display = { cols = 4, rows = 2 },
			tiers = { { level = 4, price = 25000 }, { level = 8, price = 75000 }, { level = 12, price = 200000 } } },
		{ key = "counter", name = "카운터", asset = "counter", price = 50000, max = 1 },
		{ key = "drawer", name = "장식 서랍장", asset = "drawer", price = 20000, max = 3 }, -- D57 재료 서랍장과 헷갈리지 않게 "장식"
		{ key = "stool", name = "손님 의자", asset = "stool", price = 5000, max = 8 }, -- 주문 손님이 앉음 (D70)
		{ key = "aSign", name = "입간판", asset = "aSign", price = 10000, max = 2 },
		{ key = "wallShelf", name = "벽 선반", asset = "wallShelf", price = 12500, max = 4, wall = true, wallY = 7 },
		{ key = "frame", name = "액자", asset = "frame", price = 15000, max = 4, wall = true, wallY = 9 },
		{ key = "wallCase", name = "벽 장식장", asset = "wallCase", price = 30000, max = 2, wall = true, wallY = 6 }, -- D57 5단계 "벽면 진열장"과 헷갈리지 않게
		{ key = "bottle", name = "장식용 유리병", asset = "bottle", price = 2500, max = 20, small = true },
		-- 디저트 바 (D73 안 A, 2026-12-04): Lv8, 3,000, 1개. 3D(Assets.Furniture.dessertBar)가 없으면 카운터 모양(fallbackAsset)으로
		{ key = "dessertBar", name = "디저트 바", asset = "dessertBar", fallbackAsset = "counter", price = 75000, max = 1, tiers = { { level = 8, price = 75000 } } },
	},
	-- 노점 꾸미기 (사용자: "노점일 때 1단계 아무것도 없음, 2단계 파라솔, 3단계 천막"): 차례로 삼. 노점일 때만 보임
	stall = {
		-- offset = 노점 자리(HandStationSpot) 바닥 가운데 기준 부지 로컬 자리 (-X = 길에서 보면 오른쪽, +Z = 가게 쪽).
		-- 2026-12-01 묶음 1216 사용자: 파라솔 기둥이 화로에 박혀 있었음 → 작업대 오른쪽 끝 진열 테이블(SalesService 노점 자리, 작업대 1/2 반폭 4
		-- + 0.4 + 진열 반폭 1.5) 뒤 빈 곳. 천막은 가게 쪽으로 밀지 않고 가운데 (길 넓힘과 같이: 천이 가게 앞 기둥·차양과 안 겹치게)
		-- 2026-12-01 묶음 1219 사용자 "작업대와 진열 테이블이 천막 한가운데": 둘을 합친 가운데 = x (4 + (-4 - 0.4 - 3.1)) / 2 ≈ -1.75, z 0.
		-- 천막은 그 가운데. 파라솔은 기둥이 작업대·진열 테이블에 박히지 않게 둘 사이 틈(x -4 ~ -4.4) 뒤쪽(진열 테이블 뒤 끝 -0.67보다 가게 쪽)에 세워
		-- 천이 가운데에 가깝게 (예전 -5.9 → -4.2)
		{ stage = 2, key = "parasol", name = "파라솔", asset = "parasol", price = 7500, offset = Vector3.new(-4.2, 0, 0.6),
			zone = Vector3.new(15, 10.8, 15) }, -- StallZone: 천 아래 (천 가장자리 높이 10.8, 천 15.1 × 15.9)
		{ stage = 3, key = "tent", name = "천막", asset = "tent", price = 20000, offset = Vector3.new(-1.75, 0, 0),
			zone = Vector3.new(14.5, 11.4, 14.5) }, -- StallZone: 벽 안쪽 (천막 15.5, 기둥·지붕 시작 높이 11.4)
	},
	-- 파라솔·천막 색 (1216 사용자 "꾸미기에서 파라솔을 누르면 색을 바꿔, 천막도"): 무료. 저장 d.stallColor[key] = 색 id ("orig" = 3D 원래 색).
	-- 색이 들어가는 부품 = 에셋 안 속성 Tintable = true인 부품 (3D 세션이 표시). 표시가 없으면 아무 부품도 안 바뀜
	stallColors = {
		{ id = "orig", name = "원래 색" },
		{ id = "red", name = "빨강", color = Color3.fromRGB(214, 70, 64) },
		{ id = "orange", name = "주황", color = Color3.fromRGB(236, 140, 60) },
		{ id = "yellow", name = "노랑", color = Color3.fromRGB(246, 206, 80) },
		{ id = "green", name = "초록", color = Color3.fromRGB(86, 168, 98) },
		{ id = "mint", name = "민트", color = Color3.fromRGB(150, 214, 190) },
		{ id = "sky", name = "하늘", color = Color3.fromRGB(120, 184, 232) },
		{ id = "navy", name = "남색", color = Color3.fromRGB(50, 74, 130) },
		{ id = "pink", name = "분홍", color = Color3.fromRGB(244, 160, 186) },
		{ id = "lilac", name = "라일락", color = Color3.fromRGB(184, 150, 220) },
		{ id = "white", name = "하양", color = Color3.fromRGB(242, 240, 232) },
	},
}
-- 다음에 살 가구 값·해금 레벨 (tiers가 있으면 몇 번째로 사느냐에 따라, D70). 반환 price, level, 다 샀으면 nil
function G.furnitureNext(d, cat)
	local n = 0
	for _, f in ipairs(d and d.furniture or {}) do
		if f.k == cat.key then
			n += 1
		end
	end
	if n >= (cat.max or 99) then
		return nil
	end
	local t = cat.tiers and cat.tiers[n + 1]
	if t then
		return t.price, t.level
	end
	return cat.price, 1
end
-- 이 가구 하나를 팔 때 돌려받는 코인 (tiers가 있으면 가장 비싸게 산 것 기준)
function G.furnitureRefund(d, cat)
	local n = 0
	for _, f in ipairs(d and d.furniture or {}) do
		if f.k == cat.key then
			n += 1
		end
	end
	local t = cat.tiers and cat.tiers[math.max(1, n)]
	return math.floor((t and t.price or cat.price or 0) * G.FurnitureShop.refund)
end

function G.furnitureItem(key)
	for _, it in ipairs(G.FurnitureShop.items) do
		if it.key == key then
			return it
		end
	end
	return nil
end

-- 작은 탁자 테이블보 (2026-11-24 사용자, SalesService tableCloth): 흰 천 위에 파스텔 꽃무늬 천을 마름모로.
-- texture = 꽃무늬 그림 id (3D 세션이 주면 넣음, nil이면 단색), tile = 무늬 한 장 크기(스터드)
G.ShopCloth = {
	enabled = false, -- 2026-11-30 사용자 "테이블보 올라간 것만 삭제" (작은 탁자 위 천을 안 깜)
	white = Color3.fromRGB(252, 250, 244),
	floral = Color3.fromRGB(226, 238, 222), -- 참고 사진처럼 연한 민트·크림 바탕 (무늬는 texture)
	texture = "rbxassetid://131309504197388", -- 3D 세션 tools/floral_tile.py (512×512 반복 꽃무늬, 크림·민트 + 파란 꽃)
	tile = 2,
	-- 테이블보 진열 테이블(table3) 깅엄 색 (2026-12-03 사용자 결정, 묶음 1203): 테이블마다 따로 고름 (최대 4개가 각각 다른 색).
	-- 분홍이 기본(무료), 나머지는 색마다 한 번 사면 계속 씀 (저장 clothOwned). 텍스처 = 3D 세션 tools/gingham.py
	-- 천 부품: 3D 세션의 따로 된 MeshPart table3_Cloth(claude/furniture-paint-1129), 아직 안 가져왔으면 지금 메시의 천 Cube.075 → TextureID만 바꿈
	clothParts = { "table3_Cloth", "Cube.075" },
	defaultKind = "pink",
	kinds = {
		{ id = "pink", name = "분홍", tex = "rbxassetid://106713575629473", color = Color3.fromRGB(255, 182, 206), price = 0 },
		{ id = "mint", name = "민트", tex = "rbxassetid://81209160361693", color = Color3.fromRGB(160, 226, 200), price = 5000 },
		{ id = "butter", name = "버터", tex = "rbxassetid://79970301453183", color = Color3.fromRGB(255, 226, 140), price = 5000 },
		{ id = "sky", name = "하늘", tex = "rbxassetid://106479948084353", color = Color3.fromRGB(150, 200, 245), price = 5000 },
		{ id = "lilac", name = "라일락", tex = "rbxassetid://90903283931334", color = Color3.fromRGB(200, 170, 235), price = 5000 },
		{ id = "red", name = "빨강", tex = "rbxassetid://131483796669442", color = Color3.fromRGB(230, 90, 90), price = 5000 },
	},
}
function G.clothKind(id)
	for _, k in ipairs(G.ShopCloth.kinds) do
		if k.id == id then
			return k
		end
	end
	return nil
end
G.Cashier = { demandMult = 1.1, browseMult = 0.5, tip = 0.05 }

-- 달고나 음식 = 디저트 바 (D73 안 A, GDD 24장, 2026-12-04 사용자 확정, 첫 묶음 = 라테만). 서버 DessertService
--   Lv8부터 가게에 디저트 바가 있으면 일반 손님의 chance가 진열대 대신 디저트 주문 말풍선을 들고 계산 줄에 섬 (손님 속성 Dessert = 메뉴 id).
--   디저트 바에서 만들어 건네면 그게 계산 (D56). 기다리는 인내는 계산 줄과 같음. 계산 알바는 디저트를 못 만듦 (그 손님은 건너뜀)
--   재료: 달고나 1개(아무 품질·아무 도안, Poor·금 간 것도 — 보관함에서 값이 낮은 것부터) + use. 판매가 price, 미니게임을 잘하면 × goodMult. 수제 ×1.5 없음
G.Desserts = {
	level = 8,
	chance = 0.2,
	bar = "dessertBar", -- 가구 상점 key
	barRange = 12, -- 만들기는 디저트 바 이 거리 안에서
	goodScore = 0.7, -- 미니게임 점수(0~1)가 이 이상이면 잘함 (또는 good = true)
	-- 라테 "우유 붓기 멈추기" (제작 화면 세션 Making/Latte): 시작 때 목표선 target(컵 높이 비율)을 서버가 정하고, 끝 level이 target ± goodTol이면 잘함
	target = { 0.70, 0.88 },
	goodTol = 0.05,
	minSeconds = 1.5, -- 이보다 빨리 끝내면 거절 (꾹 눌렀다 떼는 데 걸리는 최소 시간)
	makeTimeout = 60, -- 만들기 시작하고 이 초 안에 안 끝내면 취소
	-- 메뉴마다 미니게임 (제작 화면 세션 feat/dessert2-1209 형식, 라테와 같은 틀): start 때 서버가 target을 메뉴 target 범위에서 정하고,
	-- finish { level, t, round? }에서 |level − target| ≤ goodTol(메뉴 값, 없으면 공용)이면 잘함. minSeconds도 메뉴 값이 있으면 그것.
	--   latte    = 우유 붓기 멈추기: level = 컵 높이 비율
	--   icecream = 국자로 원 그려 퍼 올리기: level = 그린 원 크기(통 반지름 대비), round(0~1) ≥ roundMin도 있어야 잘함
	--   toast    = 구워진 순간 탭: level = 토스터에 넣은 뒤 탭한 시각(초). 서버 시계로 걸린 시간보다 크게 앞서면 못함
	-- weight = 디저트 손님이 고르는 비율 (D75: 열린 메뉴끼리 같은 확률 → 모두 1. Lv8~11 라테만, Lv12~14 라테·아이스크림, Lv15~ 셋)
	menu = {
		latte = { name = "달고나 라테", icon = "☕", level = 8, price = 875, goodMult = 1.2, use = { milk = 1, coffee = 1 }, weight = 1 },
		-- D73 둘째 묶음 (1209, 사용자 결정): 아이스크림 Lv12 · 토스트 Lv15, 잘하면 ×1.2, 달고나 1개(아무 품질)는 라테와 같음
		icecream = { name = "달고나 아이스크림", icon = "🍦", level = 12, price = 1125, goodMult = 1.2, use = { iceCream = 1, cone = 1 }, weight = 1, target = { 0.55, 0.75 }, goodTol = 0.08, roundMin = 0.75, minSeconds = 1.0 },
		toast = { name = "달고나 토스트", icon = "🍞", level = 15, price = 1000, goodMult = 1.2, use = { toastBread = 1, butter = 1 }, weight = 1, target = { 2.6, 4.4 }, goodTol = 0.35, minSeconds = 1.0, timed = true },
	},
	order = { "latte", "icecream", "toast" }, -- 손님이 고르는 메뉴 (해금된 것 중, weight 비율)
}

-- 계산 (D56, GDD 16장, 2026-11-25 확정 안 A): 손님은 진열대에서 고른 것을 찜하고 카운터 앞(CustomerSpot)에 줄,
-- 플레이어가 [계산](Remotes.Checkout)해야 팔림. 계산 알바(D43)가 있으면 자동 계산 → 효과 "자동 계산 · 팁 +5% · 수요 +10%"
G.Checkout = {
	queueMax = 4, -- 가게 줄 (카운터 앞부터 뒤로)
	stallQueueMax = 2, -- 노점: 작업대 옆 쟁반 앞
	gap = 2.6, -- 줄 사이 (스터드)
	-- 줄에서 기다리는 초 (D58: 45 → 60). 1216 사용자 "손님 계산 시간 제한 없애": 0 = 떠나지 않고 계산될 때까지 기다림
	-- (줄은 queueMax명까지라 끝없이 길어지지 않음). 0보다 크면 예전처럼 다 되면 달고나를 돌려놓고 떠남
	patience = 0,
	makingSlow = 0.5, -- 주인이 손으로 만드는 중(플레이어 속성 Making)이면 인내가 이 배로 줄어듦
	fastTip = { within = 5, mult = 0.05 }, -- 맨 앞이 된 지 5초 안에 플레이어가 계산하면 팁 +5% (계산 알바 팁과 겹치지 않음)
	cashierSeconds = 0.8, -- 계산 알바 자동 계산 (맨 앞 손님마다)
	-- [계산] 버튼 거리 (2026-11-26): 맨 앞 손님은 카운터 앞(CustomerSpot, 카운터 앞면에서 약 1.6), 주인은 카운터 뒤에서 약 9 →
	-- PromptDistance 6 + 카운터 깊이 ≈ 10. 서버는 reach + 3(지연 여유)보다 멀면 거절
	-- 1218 사용자 사진(카운터 뒤 가까이·줄 옆 골목·카운터 앞 바깥·노점): 10 → 14. 버튼은 다른 버튼(만들기 등)이 가까워도 같이 보임
	-- (CheckoutClient Exclusivity AlwaysShow). 손님도 카운터 쪽으로 counterGap까지 당겨 서서 카운터 뒤에서 약 8
	reach = 14,
	-- 1218 사용자 "손님들이 카운터에 좀 더 가깝게": 카운터 앞 자리(CustomerSpot)를 그 앞쪽 카운터(Role에 "카운터") 앞면에서
	-- 이 거리(스터드)까지 당김. 앞면까지가 이보다 가깝거나 15보다 멀면 그대로
	counterGap = 1.6,
	-- 1218 사용자 "세 번째 손님부터 옆으로": 줄 k번째가 sideFrom 이상이면 뒤가 아니라 옆(주문 손님 의자 반대쪽)으로 gap씩
	-- 1220 사용자 사진 24 "맨 앞 손님부터 카운터를 따라 왼쪽, 가게 입구 쪽으로 한 줄": 3 → 2 (두 번째부터 바로 옆으로).
	-- 고르는 손님(줄 서기 전)은 줄과 겹치지 않게 줄 뒤쪽(카운터 반대쪽)에서 고름
	sideFrom = 2,
	-- 1220 사용자 사진 25·26 "주문 손님 의자를 카운터에 더 붙여": 카운터 앞면 ~ 기본 스툴 가운데 거리 (스툴 반지름 약 1 + 틈 0.3)
	stoolToCounter = 1.3,
	-- 1225 사용자 사진 req-1225-1 "주문 손님 의자를 손 제작대 바로 앞으로": 기본 스툴을 손 작업대 상판 앞면(만드는 사람 반대쪽)에서
	-- 이 거리(스툴 가운데까지)에 두고 제작대를 보게 함. nil이면 예전처럼 카운터 앞(OrderSeat 자리)
	stoolFromWorkbench = 1.2,
	-- 1218 사용자 "주문 손님은 둥근 의자에 앉아서 기다려": 산 스툴이 없으면 이 가구(Assets.Furniture)를 주문 자리(OrderSeat)에 두고 앉힘.
	-- 가게가 열렸을 때만 보임. nil이면 예전처럼 서서 기다림
	defaultStool = "stool",
	browsingMax = 3, -- 줄 말고 진열대 쪽에서 고르거나 기다리는 손님 (예전 G.Sales.maxCustomers 자리)
}

-- 손님 7종 (D37·GDD 14장, 2026-11-24): 레벨 구간마다 오는 비율, 종류마다 고르는 것·개수·팁. 손님 모델 id = CustomerRig.order
--  kid = 진열대에서 가장 싼 것 1개 / regular = 좋아하는 도안(custFav)부터 1~2개, 좋아하는 걸 사면 그 달고나 팁 +10%
--  tourist = Rare 이상 먼저 2~3개 / vip = Legendary 이상·Perfect·포장한 것만 2~3개, 팁 +20%, 없으면 그냥 감
-- 손님 수·사는 개수 합계(5-1 수요)는 그대로: 방문 간격을 (이 레벨 손님 평균 개수 ÷ 수요 표 평균 개수)만큼 늘려 맞춤.
-- 팁은 계산 알바(+5%)와 더함 (곱하지 않음)
G.Customers = {
	bands = { 4, 9, 14, 19, math.huge }, -- Lv1~4 / 5~9 / 10~14 / 15~19 / 20~
	types = {
		{ id = "Pongpong", name = "퐁퐁이", kind = "kid", weights = { 30, 22, 16, 12, 10 } },
		{ id = "Mochi", name = "설기", kind = "kid", weights = { 25, 20, 16, 13, 11 } },
		{ id = "Dotori", name = "도토리", kind = "kid", weights = { 20, 18, 16, 14, 12 } },
		{ id = "Godeungeo", name = "고등어 아저씨", kind = "regular", weights = { 15, 16, 16, 16, 15 } },
		{ id = "Kkuldanji", name = "꿀단지", kind = "regular", weights = { 10, 14, 16, 17, 17 } },
		{ id = "Ppogeuli", name = "뽀글이", kind = "tourist", weights = { 0, 8, 14, 18, 20 } },
		{ id = "Owl", name = "부엉이", kind = "vip", weights = { 0, 2, 6, 10, 15 } },
	},
	kinds = {
		kid = { min = 1, max = 1 },
		regular = { min = 1, max = 2, favTip = 0.10 },
		tourist = { min = 2, max = 3, minGrade = "Rare" },
		vip = { min = 2, max = 3, tip = 0.20, minGrade = "Legendary" },
	},
}

local GRADE_ORDER = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5, Mythic = 6, Master = 7 }

local function bandOf(level)
	for i, top in ipairs(G.Customers.bands) do
		if (level or 1) <= top then
			return i
		end
	end
	return #G.Customers.bands
end

-- 이 레벨에서 올 손님 하나 고르기 (rand = 0~1, 없으면 math.random)
function G.rollCustomer(level, rand)
	local b = bandOf(level)
	local total = 0
	for _, t in ipairs(G.Customers.types) do
		total += t.weights[b]
	end
	local r = (rand or math.random()) * total
	for _, t in ipairs(G.Customers.types) do
		r -= t.weights[b]
		if r < 0 then
			return t
		end
	end
	return G.Customers.types[1]
end

-- 이 레벨 손님 1명이 평균 몇 개 사려는가 (방문 간격 맞추기)
function G.customerMeanBuy(level)
	local b = bandOf(level)
	local total, sum = 0, 0
	for _, t in ipairs(G.Customers.types) do
		local k = G.Customers.kinds[t.kind]
		total += t.weights[b]
		sum += t.weights[b] * (k.min + k.max) / 2
	end
	return total > 0 and sum / total or 1
end

function G.customerType(id)
	for _, t in ipairs(G.Customers.types) do
		if t.id == id then
			return t
		end
	end
	return nil
end

-- 진열대 달고나 list에서 손님 t가 살 순서 (vip는 원하는 것만). 반환: 순서대로 고른 목록, 달고나마다 손님 팁 비율 함수
-- item: s = 도안 id, g = 품질 등급, p = 판매가, pk = 포장, gr = 도안 등급(없으면 shapeGrade(s)로 찾음)
function G.customerPick(list, t, favShape, shapeGrade)
	local kind = G.Customers.kinds[t.kind]
	local function grade(it)
		return GRADE_ORDER[shapeGrade and shapeGrade(it.s) or "Common"] or 1
	end
	local function price(it)
		return tonumber(it.p) or 0
	end
	local out = {}
	if t.kind == "kid" then
		for _, it in ipairs(list) do
			table.insert(out, it)
		end
		table.sort(out, function(a, b)
			return price(a) < price(b)
		end)
	elseif t.kind == "regular" then
		for _, it in ipairs(list) do
			if favShape and it.s == favShape then
				table.insert(out, it)
			end
		end
		for _, it in ipairs(list) do
			if not (favShape and it.s == favShape) then
				table.insert(out, it)
			end
		end
	elseif t.kind == "tourist" then
		local need = GRADE_ORDER[kind.minGrade]
		for _, it in ipairs(list) do
			if grade(it) >= need then
				table.insert(out, it)
			end
		end
		for _, it in ipairs(list) do
			if grade(it) < need then
				table.insert(out, it)
			end
		end
	else -- vip: 원하는 것만
		local need = GRADE_ORDER[kind.minGrade]
		for _, it in ipairs(list) do
			if grade(it) >= need or it.g == "Perfect" or it.pk then
				table.insert(out, it)
			end
		end
	end
	local function tipFor(it)
		if t.kind == "vip" then
			return kind.tip
		elseif t.kind == "regular" and favShape and it.s == favShape then
			return kind.favTip
		end
		return 0
	end
	return out, tipFor
end
G.Helper = {
	seconds = 40, -- 1판 (기본 알바생)
	wagePer30s = 75, -- 일하는 동안만
	qMin = 50, -- 품질 Normal~Good
	qMax = 84,
	maxGrade = "Legendary", -- 자동 생산은 Legendary까지 (D13)
	chopsticks = 0, -- 젓가락 안 씀 (G.ChopsticksPerHelperRound, 2026-11-21)
	skillSeconds = { [0] = 40 }, -- (옛 값) 화로 속도는 아래 stoveSeconds
	-- 화로 알바 교육 (D40): 숙련 35초, 전문 30초 + 품질 Good~Excellent
	skilledSeconds = 35,
	expertSeconds = 30,
	expertQMin = 70,
	expertQMax = 94,
	machineWagePer30s = 75, -- 기계에 배치한 알바생 급여 (기계가 도는 동안만, 한 판 끝날 때 냄) = G.HelperPosts 기계 wage
	-- 외형 = 주인 아바타 미니미 (D19, 2026-11-20)
	minime = {
		scale = 0.6, -- 키
		headScale = 1.25, -- 머리 살짝 크게
		maxAccessories = 3, -- 폰 부담 (미니미 3 + 손님 3)
		ladleLength = 1.5, -- 손에 든 작은 국자 길이 (스터드)
		ladleTilt = 0.1, -- 국자 그릇이 앞쪽 아래로 기운 정도 (손이 낮아서 거의 수평)
		apron = { Color3.fromRGB(230, 70, 70), Color3.fromRGB(70, 130, 230), Color3.fromRGB(245, 200, 60) }, -- 1 빨강 / 2 파랑 / 3 노랑
	},
}

---------------------------------------------------------------- 일일 목표 (GDD 6장: 3개, 보상 15 EXP)
G.Daily = {
	count = 3,
	rewardCoins = 750, -- 임시 (D78 ×25)
	pool = {
		{ kind = "make", n = 3, text = "달고나 %d개 만들기" },
		{ kind = "make", n = 5, text = "달고나 %d개 만들기" },
		{ kind = "good", n = 2, text = "Good 이상 %d개 만들기" },
		{ kind = "sell", n = 5, text = "손님에게 %d개 팔기" },
		{ kind = "sell", n = 8, text = "손님에게 %d개 팔기" },
		{ kind = "pack", n = 2, text = "%d개 포장하기" },
		{ kind = "earn", n = 1500, text = "판매로 %s 벌기", won = true },
	},
}

---------------------------------------------------------------- 가게 부지 (D10·D11)
G.Plots = {
	count = 6,
	size = Vector3.new(36, 0.4, 36),
	-- 부지 중심: 스폰 뒤쪽(-Z) 골목 한 줄. 앞(간판)이 +Z(스폰 쪽)를 봄
	rowZ = -72, -- 남쪽 줄 가운데 (앞 = 월드 +Z)
	-- 2026-11-23 사용자 "부지 3곳이 마주 보는 걸로" (GDD §9): 길(가운데 z -38, 폭 32 → 2026-11-29 z -34, 폭 40) 양쪽에 3칸씩 마주 봄
	-- 2026-11-29 사용자 "길 너비 더 넓게": 북쪽 줄만 +8 뒤로 (-4 → 4, 길 앞면 사이 약 28.6 → 36.6). 남쪽 줄·틀(PlotLayout 등 1번 가게 자리)은 그대로
	-- 2026-12-01 묶음 1216 사용자 "골목 더 넓게" (파라솔·천막이 건물과 겹침): 북쪽 줄 다시 +8 (4 → 12, 앞면 사이 약 44.6). Studio 골목(굳힘)도 같이 옮김
	-- 2026-12-01 묶음 1219 사용자 "천막이 길 한가운데를 많이 막음": 북쪽 줄 +12 더 (12 → 24, 앞면 사이 약 56.6, 천막 두 개 사이 약 17.7)
	rowZNorth = 24, -- 북쪽 줄 가운데 (앞 = 월드 -Z, 뒤 공장 방은 +Z 쪽)
	-- 번호 → { 칸(x = 칸 × spacing), 줄 }. 먼저 온 두 사람이 가운데에서 마주 보게 남·북을 번갈아 채움
	slots = { { 0, "S" }, { 0, "N" }, { -1, "S" }, { -1, "N" }, { 1, "S" }, { 1, "N" } },
	-- 2026-11-27 가게 3D 3판(store-1, 폭 41.7 + 로컬 -X 쪽 2층 바깥 계단 10.5 + 로컬 +X 쪽 뒤 전봇대 7): 사용자 "간격을 넓혀서
	-- 계단과 전봇대·옆 가게가 겹치지 않게" → 55 → 66 (계단 끝 ~ 옆 가게 전봇대 약 6.7, 계단 끝 ~ 옆 가게 벽 약 13.8)
	spacing = 66, -- 같은 줄 안 간격. 2026-11-23 사용자 가게 3D(폭 46.7, 뒤에 자체 공장 방)로 바꾸며 100 → 55 (사이 약 8)
	-- 부지 안 자리 (부지 기준 로컬 좌표, -Z = 앞/골목 쪽)
	handStation = { pos = Vector3.new(0, 0, 2), size = Vector3.new(22, 0.2, 7) }, -- 손 작업대: 꾸미기 포함 가운데 (가게마다 작업대, 17b)
	machineSlot = { pos = Vector3.new(11, 0, 13), size = Vector3.new(9, 0.2, 9) }, -- 기계 1자리 (D10), 작업대·알바생 뒤
	buildWorkstation = true, -- 부지를 배정하면 손 작업대를 만듦 (2026-11-21)
	minimeBehind = 1.8, -- 미니미 알바생: 작업대 뒤쪽(테이블 끝에서) 거리
	minimeGap = 2.2, -- 미니미끼리 간격 (화로 가운데 기준)
	factoryDoor = { pos = Vector3.new(0, 0, 17.5), gap = 7.4 }, -- 가게 뒤 공장 문 (D11). gap = 뒤 울타리에서 비우는 폭 (뒷벽 문 폭과 같음)
	sign = { pos = Vector3.new(0, 0, -17.5), height = 9 },
	-- 가게 건물 (D21): 작업대 뒤. 앞면(셔터)이 골목 쪽. 부지 로컬 z = front ~ back
	building = { front = 8.5, back = 17.6, halfWidth = 16.8, height = 10.5 }, -- 높이는 공장 문(9.7)보다 높게
	parasol = { pos = Vector3.new(3, 0, -2), height = 11.5, radius = 7 }, -- 작업대 위 파라솔 (노점). 기둥은 주인이 서는 쪽, 천은 작업대 위
	-- 노점 배치 (사용자 2026-11-21): 작업대 앞선을 진열대 앞선에 맞춰 한 줄로. 장식용 계단 진열대(Show*)는 뺌
	-- 겉모습만 180° 돌림 (사용자 2026-11-21). 만드는 동안 제작 화면은 MakingClient가 내 화면에서만 돌리기 전 방향으로 되돌림
	-- 2026-11-30 (묶음 1212, 사용자 "손제작대도 화로가 바깥으로 향해 있어 안으로 향해야"): 180 → 0. 편집 화면 틀(WorkstationLayout)을
	-- 보이는 그대로 씀 (화로·만드는 사람 = 가게 안쪽/건물 쪽, 철판 = 손님 쪽). 180이면 틀을 한 번 더 돌려서 화로가 길 쪽이 됐고,
	-- edit_preview가 돌린 모습을 틀에 다시 적어서 돌릴 때마다 편집 화면과 게임이 번갈아 어긋났음
	workstationTurn = 0, -- 도
	removeDecorDisplay = true,
	rowGap = 0.3, -- 진열대와 작업대 사이
	-- 접속하면 서는 곳: 내 가게 앞 골목 (틀 Entry도 같은 자리). 2026-11-30 노점 작업대를 가게 밖 길 위로 빼면서 그 오른쪽 옆으로 (예전 (-10, 0, -28))
	entry = Vector3.new(-16, 0, -30),
	teleportOnSpawn = true, -- 스폰을 내 가게 앞으로 (사용자 2026-11-21)
	-- 1258 사용자 "새로 지은 마을로 모든 기능 옮기기": 부지 i = 마을 Workspace.DalgonaVillage.Sites.Site<i> 자리·방향 (매번 읽음, 없으면 골목).
	-- 마을에서는 골목 가게 몸체(ShopModel·ShopBuilding·바닥·울타리·간판)는 안 쓰고 성장 가게 단계 모델이 가게. 리어카·간판 = 마을 Spots.Cart<i>·Sign<i>
	villageSites = true,
	-- 마을 Spots.Entry<i>가 없을 때 서는 자리: 부지 앞 가장자리에서 광장 쪽으로 이만큼 (부지 로컬 -Z)
	villageEntryOut = 6,
}

---------------------------------------------------------------- 마을 성장 가게 (1258 사용자 "성장 정식으로: 저장 + 레벨·돈 조건")
-- stages[n] = n단계로 클 때 조건 (지금 단계 n-1에서). 1258 사용자: 기획 제안값 (노트 1258-growth-costs.md). 단계는 진열 칸·겉모습만 바꿈 (기계·공장은 따로 레벨·구매)
G.StoreGrowth = {
	-- 1258 마을 부지 진열 칸 수 = 그 단계 모델 안 Spot_Display 수 (3D 세션 tools/studio/store_spots_1258.lua). 칸 1~n이 Spot_Display1~n 자리
	displaySlots = { 6, 6, 10, 14, 18 }, -- 1258 사용자: 5단계 18칸 (3D 세션 Stage5 Spot_Display1~18)
	stages = {
		[2] = { level = 2, price = 5000 },
		[3] = { level = 4, price = 20000 },
		[4] = { level = 10, price = 125000 },
		[5] = { level = 20, price = 1000000 },
	},
}

-- 지금까지 진행으로 성장 가게 처음 단계 (v24 MIGRATION, 1258 사용자 결정): 공장 5, 기계 3단계+ 4, 월세·매입 가게 3, 노점 파라솔 2, 그 밖 1
function G.storeStageFromProgress(d)
	if type(d) ~= "table" then
		return 1
	end
	if type(d.factory) == "table" and d.factory.unlocked == true then
		return 5
	end
	if (tonumber(d.machineStage) or 1) >= 3 then
		return 4
	end
	local shop = type(d.shop) == "table" and d.shop or nil
	if shop and (shop.state == "rented" or shop.state == "owned") then
		return 3
	end
	if (tonumber(d.stallDecor) or 0) >= 2 then
		return 2
	end
	return 1
end

---------------------------------------------------------------- 야외 노점 → 월세 가게 → 기계 (D21, 2026-11-21, GDD 4-0장, 금액은 기획안)
G.Shop = {
	rentLevel = 3, -- 가게 임대 레벨
	deposit = 25000, -- 보증금 (매입 때 값에서 빼 줌)
	rentEvery = 600, -- 접속 10분마다
	rentAmount = 1500, -- 월세 (분당 150). 오프라인일 때는 안 냄
	buyLevel = 15, -- 가게 매입
	buyPrice = 1250000, -- 보증금은 빼 줌 → 실제 1,225,000
	autoShelveHelpers = true, -- 알바생이 만든 것은 빈 칸에 저절로 진열 (가게 직원이라). 손으로 만든 것은 들고 가서 놓음
	-- 노점·문 닫힘에서 막히는 것: 국자 확장, 알바생 고용, 작업대 업그레이드 (화로·누르개는 됨)
	lockedWhenStall = { train = true, hire = true, table = true, machine = true },
}

---------------------------------------------------------------- 기계 2~4단계 (20번, SHOP_GROWTH_PLAN 1·3~5장, D9·D10)
-- 가게 뒤 기계 1자리에서 단계대로 교체. 한 판 = batch개 / seconds초 (시간당 4 → 6 → 10개/분)
G.Machines = {
	[2] = { id = "steel", name = "철제 판매기", level = 5, price = 125000, batch = 2, seconds = 30 }, -- D46: Lv10·15,000 → Lv5·5,000
	[3] = { id = "pink", name = "분홍 자판기", level = 15, price = 1125000, batch = 5, seconds = 50 },
	[4] = { id = "line", name = "연속 생산 설비", level = 20, price = 3000000, batch = 10, seconds = 60 },
}
-- 5단계 공장 (SHOP_GROWTH_PLAN 6~8장, D8·D11·D13·D26, 2026-11-21). 가게 뒤 문 → 플레이어별 공장 공간
G.Factory = {
	level = 25,
	price = 7500000,
	needStage = 4, -- 연속 생산 설비가 있어야 함
	machineKeepsRunning = true, -- 공장을 사도 가게 기계는 계속 돎 (사용자 확정 2026-11-21, 판매량은 손님 수요가 막음)
	baseQty = 20, -- 한 판 기본 수량 (대량 생산 모듈로 30 → 40)
	baseSeconds = 100, -- 20개 한 판
	secondsPerExtra = 3, -- 20개 넘는 1개마다 +3초 (40개 = 160초, 6장 예시)
	modes = {
		normal = { name = "일반", time = 1.0, qMin = 50, qMax = 84 }, -- Normal~Good
		precise = { name = "정밀", time = 1.5, qMin = 70, qMax = 94 }, -- Good~Excellent
		fast = { name = "고속", time = 0.7, qMin = 30, qMax = 84 }, -- Poor~Good
	},
	modeOrder = { "normal", "precise", "fast" },
	maxGrade = "Legendary", -- D13
	-- 1개 원가: 설탕(도안 등급만큼, 1회분 3) + 소다 1 + 운영비 1코인. 판을 시작할 때 한 번에 뺌
	-- 포장지는 자동 포장(⑤ 포장 공정 알바생, D30)이 있을 때만 1개씩 쓰고 판매가 ×1.1 (D28, 손 포장 D18과 같은 규칙)
	perItem = { soda = 1 }, -- 설탕은 G.recipe(등급)
	packPerItem = { wrapper = 1 }, -- 자동 포장일 때만
	operatingCoins = 25, -- 제한 4: 공장 유지비 (1개당, D78 ×25)
	powerPerUpgrade = 50, -- 제한 5: 제어대 업그레이드 1단계마다 판당 전력비 +50원
	warehouseMult = 2, -- 대형 완제품 창고: 보관량 2배
	conveyorTime = 0.85, -- 고속 컨베이어: 시간 -15%
	precisionQ = 6, -- 정밀 품질 제어기: 품질 범위 +6 (Excellent 확률↑, 최대 94)
	-- 제어대 업그레이드 (6장 표). costs = 단계별 값
	upgrades = {
		{ key = "bulk", name = "대량 생산 모듈", desc = "생산량 20 → 30 → 40개", costs = { 1250000, 2000000 } },
		{ key = "parallel", name = "병렬 생산 라인", desc = "동시 작업 2개", costs = { 2500000 } },
		{ key = "conveyor", name = "고속 컨베이어 시스템", desc = "생산 시간 15% 감소", costs = { 3000000 } },
		{ key = "precision", name = "정밀 품질 제어기", desc = "Excellent 확률 증가", costs = { 3750000 } },
		{ key = "warehouse", name = "대형 완제품 창고", desc = "보관함 2배", costs = { 2000000 } },
	},
	-- 공정 알바생 (D30, 사용자 2026-11-22, 수치 기획안). 공정마다 따로 고용, 생김새는 내 캐릭터 미니미 + 공정별 옷 (제작 세션)
	-- 효과와 급여는 판을 시작할 때 정함: 그 판 시간만큼 급여를 먼저 내고, 코인이 모자라면 그 공정만 그 판에서 효과 꺼짐.
	-- 제어대 업그레이드와 겹치면 곱해서 적용. 예전 "자동 포장 시스템" 업그레이드는 ⑤ 포장 알바생이 대신함
	staff = {
		hireCost = 250000,
		wagePer30s = 150, -- 1명당 30초당 150 (공장이 돌아가는 동안만, 오프라인도 일한 만큼)
		sugarSave = 0.10, -- ① 설탕 10% 덜 씀 (내림: 10개마다 1회분)
		boilUpChance = 0.15, -- ② 품질 한 칸 위로 (최고 Excellent)
		pressTime = 0.9, -- ③ 생산 시간 -10%
		inspectPoorKeep = 0.5, -- ④ Poor가 나올 확률 절반 (나머지 절반은 Normal로)
		stations = {
			{ key = "sugar", name = "설탕 넣기", desc = "설탕 10% 덜 씀", outfit = "흰 두건 + 마스크" },
			{ key = "boil", name = "끓이기", desc = "15% 확률로 품질 한 칸 위로 (최고 Excellent)", outfit = "빨간 앞치마 + 오븐 장갑" },
			{ key = "press", name = "붓기·찍기", desc = "생산 시간 -10%", outfit = "노란 안전모" },
			{ key = "inspect", name = "식히기·검사", desc = "Poor 확률 절반", outfit = "하늘색 위생모 + 돋보기" },
			{ key = "pack", name = "포장", desc = "자동 포장: 포장지 1개씩, 판매가 ×1.1", outfit = "파란 앞치마 + 빵끈" },
		},
	},
	-- 알바 없는 공정은 내가 직접 (D45, 2026-11-24 확정): 서 있으면 알바와 같은 효과(급여 없음), 판마다 짧은 미니게임을 잘하면 그 판만 더 좋게.
	-- 한 번에 한 공정, 공장 방(부지)을 나가거나 그 자리에 알바를 고용하면 끝, 오프라인 효과 없음, 그동안 손 제작 못 함
	selfWork = {
		exp = 2, -- 미니게임 잘한 판마다
		minigameSeconds = 5, -- 클라이언트 미니게임 길이 (3~5초)
		answerWindow = 30, -- 판이 시작되고 이 안에 결과를 보내야 셈
		sugarSave = 0.20, -- ① 잘한 판: 설탕 -20% (알바 -10%)
		boilUpChance = 0.25, -- ② 품질 한 칸 위 25% (알바 15%)
		pressTime = 0.85, -- ③ 시간 -15% (알바 -10%)
		inspectNoPoor = true, -- ④ Poor 없음 (알바 절반)
		packTip = 0.05, -- ⑤ 자동 포장 ×1.1 + 그 판 판매가 +5%
	},
	-- 공장 손재주 (D49, 2026-11-24 확정): 공정마다 따로 0~3단계 (저장 factorySkill[공정 key]), 공장을 산 뒤에만, 1 → 2 → 3 차례로.
	-- 미니게임 판정만 쉬워짐 (D45 효과 최대치는 그대로). 1 = 판정 폭 ×1.3, 2 = ×1.6, 3 = (×1.6 그대로) 성공 기준 80 → 60 + 40~59점은 효과 절반.
	-- 도와주기 (무료): 같은 공정 3판 연속 실패 → 다음 판 판정 폭 +30% (성공하면 꺼짐), 손재주와 더해 최대 +90%
	skill = {
		costs = { 75000, 175000, 375000 }, -- 공정마다 같은 값 (15칸 다 사면 3,125,000원)
		width = { 1.3, 1.6, 1.6 }, -- 단계별 판정 폭 배율 (0단계 = 1)
		pass = 80, -- 성공 점수 (0~3단계 공통, 클라 score 0~100)
		passTop = 60, -- 3단계 성공 점수
		halfMin = 40, -- 3단계: 이 점수 ~ passTop 아래는 효과 절반
		assistAfter = 3, -- 연속 실패 판 수
		assistWidth = 0.3, -- 도와주기 판정 폭 +
		maxBonus = 0.9, -- 손재주 + 도와주기 최대 + (폭 1.9배)
	},
	-- 공장 부지 (D11, 2026-11-22 바뀜): 가게 건물 뒤에 바로 붙은 울타리 부지 (폭 28 × 깊이 44), 뒷문으로 걸어 들어감.
	-- 부지·공장 3D는 제작 세션이 만듦 (Plot<i>.FactoryLot.Ground = 영역). 없을 때는 아래 값(부지 기준 로컬)으로 판정
	lot = { pos = Vector3.new(0, 0, 40), size = Vector3.new(28, 0, 44), guardHeight = 40 },
}

-- 공장 한 판: 시간(초)
function G.factorySeconds(qty, mode, ups)
	local F = G.Factory
	local s = F.baseSeconds + math.max(0, qty - F.baseQty) * F.secondsPerExtra
	s *= (F.modes[mode] or F.modes.normal).time
	if ups and (ups.conveyor or 0) > 0 then
		s *= F.conveyorTime
	end
	return math.floor(s + 0.5)
end

-- 공장 최대 수량 (대량 생산 모듈 단계)
function G.factoryMaxQty(ups)
	return G.Factory.baseQty + 10 * math.min((ups and ups.bulk) or 0, 2)
end

G.Machine = {
	qMin = 50, -- 품질 Normal~Excellent (Perfect는 손으로만)
	qMax = 94,
	maxGrade = "Legendary", -- 자동 생산은 Legendary까지 (D13)
	-- 재료는 원가대로 (G.recipe), 젓가락·빵끈 안 씀 (G.ChopsticksPerMachineRound, D16), EXP는 G.ExpMachine
}

-- 가게 문이 열려 있나 (임대 중이고 월세 밀리지 않음, 또는 매입)
function G.shopOpen(d)
	-- 1258 마을 (사용자 결정): 마을 가게는 월세·임대와 상관없이 항상 열림
	if G.Plots.villageSites then
		return d ~= nil
	end
	local s = d and d.shop
	if not s then
		return false
	end
	if s.state == "owned" then
		return true
	end
	return s.state == "rented" and not s.closed
end

-- 진열장 업그레이드 6단계 (D57, GDD 17장, 2026-11-26 사용자 승인). d.displayTier = 0~5 (산 단계, 기본 0).
-- slots = 그 단계까지 진열 칸 합계. 칸이 열리는 순서는 아래 G.SlotOpenOrder (2026-11-26 사용자: 작은 탁자 3개가 다 진열되게 —
-- 예전엔 칸 번호 순서(유리 진열장 → 걸이판 → 작은 탁자)라 50칸 단계에서 세 번째 탁자(53~61)가 비어 있었음).
-- 가구에 실제로 있는 칸(G.Sales.shelfSlots 73 = 61 + 벽면 진열장 12)보다 많으면 그만큼만
G.Display = {
	{ name = "기본 진열장", level = 3, cost = 0, slots = 8 },
	{ name = "유리 진열장 1", level = 4, cost = 15000, slots = 16 },
	{ name = "유리 진열장 2", level = 6, cost = 37500, slots = 24 },
	{ name = "선반 진열대 1", level = 10, cost = 100000, slots = 36 },
	{ name = "선반 진열대 2", level = 15, cost = 300000, slots = 50 },
	{ name = "벽면 진열장", level = 20, cost = 750000, slots = 70 },
}
G.DisplayMigrateTier = 4 -- 예전 61칸을 쓰던 저장은 선반 진열대 2(50칸)를 준 것으로 (v17)
G.DisplayWallTier = 5 -- 이 단계부터 벽면 진열장 칸(62~) — 가게 3D에 WallDisplayCase가 없으면 그 단계는 아직 못 삼 (GrowthService)

-- 1222 사용자 "처음 월세 내고 들어가면 놓인 작은 탁자 3개·벽면 진열장을 없애고 가구 상점에서 사서 쓰게":
-- 새로 가게를 여는 저장(d.builtinDisplay == false)은 그 가구가 숨겨져서 진열장 단계가 남은 유리 진열장(1~4)·걸이판(5~34) 34칸만 엶.
-- 칸 수·값을 남은 칸에 맞게 줄임 (값 ≈ 예전 값 × 새 칸 / 예전 칸, 벽면 진열장 단계 없음). 나머지 진열은 가구 상점 진열 가구(101~)
G.DisplayCompact = {
	{ name = "기본 진열장", level = 3, cost = 0, slots = 4 },
	{ name = "유리 진열장 1", level = 4, cost = 10000, slots = 10 },
	{ name = "유리 진열장 2", level = 6, cost = 25000, slots = 16 },
	{ name = "선반 진열대 1", level = 10, cost = 60000, slots = 22 },
	{ name = "선반 진열대 2", level = 15, cost = 200000, slots = 34 },
}
-- 붙은 진열 가구를 숨길 Role (새 가게) / 꾸미기에서 빼는 물건 key
G.CompactHiddenRoles = { "작은 탁자", "작은 탁자 2", "작은 탁자 3", "벽면 진열장" }
G.CompactHiddenBuild = { table1 = true, table2 = true, table3 = true }

-- 이 저장이 쓰는 진열장 단계표: 예전부터 가게가 있던 저장(builtinDisplay true, 또는 값이 없으면)은 G.Display 그대로
function G.displayCompact(d)
	return d ~= nil and d.builtinDisplay == false
end
function G.displayList(d)
	return G.displayCompact(d) and G.DisplayCompact or G.Display
end

function G.displayTier(d)
	return math.clamp(math.floor(tonumber(d and d.displayTier) or 0), 0, #G.displayList(d) - 1)
end

-- 작업대 앞 고정 진열 (D70, GDD 23장, 2026-11-29 확정): Lv1부터 무료 6칸, 노점 쟁반 5칸을 대신함. D57 단계와 따로 셈.
-- 칸 번호 first ~ first + slots - 1 (81~86: 73칸 뒤·가구 칸 101 앞). 모양 = Assets.Furniture.<asset>를 손 작업대 앞(골목 쪽)에 놓음 (SalesService).
-- 다 만든 손 제작품이 먼저 여기로 (빈 칸이 없으면 지금처럼 들고 가서 놓음), 진열 알바도 여기부터 채움. 꾸미기 모드에서는 안 옮김 (작업대와 한 몸)
G.WorkbenchDisplay = {
	slots = 6,
	first = 81,
	-- 2026-11-29 사용자 "손 작업대만 있을 때 쓰는 거 진열 테이블 1로 교체": 미니 카운터 → 진열 테이블 1 (아크릴 받침 3 × 2, 가구 table1과 같은 칸 배치)
	asset = "table1",
	display = { cols = 3, rows = 2, lift = { 0.12, 0.5 }, stand = "acrylic" }, -- 없으면 예전처럼 한 줄 slots칸
	gap = 0.4, -- 작업대(화면에 보이는 크기) 앞 가장자리와 사이
	lookSize = 0.9, -- 세워 꽂는 달고나 지름 (진열 테이블 1과 같음. 예전 미니 카운터 한 줄 6칸은 0.72)
	standOut = 1.6, -- 노점 손님이 서는 곳: 진열장 앞에서 이만큼
}
function G.workbenchSlots()
	local W = G.WorkbenchDisplay
	local out = {}
	for k = 0, W.slots - 1 do
		out[k + 1] = W.first + k
	end
	return out
end
function G.isWorkbenchSlot(i)
	local W = G.WorkbenchDisplay
	return type(i) == "number" and i >= W.first and i < W.first + W.slots
end

-- 1258 마을: 지금 성장 단계의 진열 칸 수
function G.villageDisplaySlots(d)
	local st = math.clamp(tonumber(d and d.storeStage) or 1, 1, 5)
	return math.min(G.StoreGrowth.displaySlots[st] or 0, G.Sales.shelfSlots)
end

-- 진열 칸 수: 작업대 앞 6칸 + (가게가 열려 있으면) 산 진열장 단계만큼 + 진열 가구
function G.shelfSlots(d)
	local n = G.WorkbenchDisplay.slots
	if G.Plots.villageSites then -- 1258 마을: 작업대 앞 + 성장 단계 진열 자리 (월세·진열장 단계·골목 진열 가구와 상관없음)
		return n + G.villageDisplaySlots(d)
	end
	if not G.shopOpen(d) then
		return n
	end
	return n + math.min(G.displayList(d)[G.displayTier(d) + 1].slots, G.Sales.shelfSlots) + #G.furnSlots(d)
end

-- 가구 상점에서 산 진열 가구(미니 카운터) 칸 번호: slotBase + (가구 번호 - 1) × slotsEach + k. 가구 번호로 정해서 다른 가구를 팔아도 안 바뀜
function G.furnSlotRange(id)
	local FS = G.FurnitureShop
	local first = FS.slotBase + (id - 1) * FS.slotsEach
	return first, first + FS.slotsEach - 1
end
function G.furnSlots(d, onlyId)
	local out = {}
	for _, f in ipairs(d and d.furniture or {}) do
		local it = G.furnitureItem(f.k)
		if it and it.display and (not onlyId or f.id == onlyId) then
			local first = G.furnSlotRange(f.id)
			for k = 0, math.min(it.display.cols * it.display.rows, G.FurnitureShop.slotsEach) - 1 do
				table.insert(out, first + k)
			end
		end
	end
	return out
end

-- 진열 칸이 열리는 순서 (칸 번호 구간, SalesService GRID와 같음): 유리 진열장 1~4 → 작은 탁자 35~43 · 44~52 · 53~61 → 걸이판 5~34 → 벽면 진열장 62~73.
-- 칸 번호는 그대로라 저장(item.sl)은 안 바뀜. 단계마다 앞에서부터 G.shelfSlots개가 열림
G.SlotOpenOrder = { { 1, 4 }, { 35, 61 }, { 5, 34 }, { 62, 73 } }

-- 새 가게(d.builtinDisplay == false)는 작은 탁자·벽면 진열장이 없어서 유리 진열장 → 걸이판 순서만
G.SlotOpenOrderCompact = { { 1, 4 }, { 5, 34 } }

-- 진열장 단계 tier에서 열린 칸 번호 목록 (가게가 열렸을 때). d를 주면 그 저장의 단계표(G.displayList)를 씀
function G.openSlotsForTier(tier, d)
	local list = G.displayList(d)
	local n = math.min(list[math.clamp(tier, 0, #list - 1) + 1].slots, G.Sales.shelfSlots)
	local out = {}
	for _, r in ipairs(list == G.DisplayCompact and G.SlotOpenOrderCompact or G.SlotOpenOrder) do
		for i = r[1], math.min(r[2], G.Sales.shelfSlots) do
			if #out >= n then
				return out
			end
			table.insert(out, i)
		end
	end
	return out
end

-- 지금 열린 칸 번호 목록 (채우는 순서): 작업대 앞 81~86 먼저, 가게가 열려 있으면 진열장 단계 칸 → 진열 가구 칸
function G.openSlots(d)
	local out = G.workbenchSlots()
	if G.Plots.villageSites then
		for k = 1, G.villageDisplaySlots(d) do
			table.insert(out, k)
		end
		return out
	end
	if not G.shopOpen(d) then
		return out
	end
	for _, k in ipairs(G.openSlotsForTier(G.displayTier(d), d)) do
		table.insert(out, k)
	end
	for _, k in ipairs(G.furnSlots(d)) do -- 진열 가구 칸은 산 만큼 열림 (진열장 단계와 따로)
		table.insert(out, k)
	end
	return out
end

-- 칸 i가 지금 열려 있는지
function G.slotOpen(d, i)
	if type(i) ~= "number" then
		return false
	end
	for _, k in ipairs(G.openSlots(d)) do
		if k == i then
			return true
		end
	end
	return false
end

-- 냉장고·서랍장 (D57, 구매형): 한도는 재료마다. d.storageTier = { fridge = 0~3, drawer = 0~3 }
G.StorageTiers = {
	fridge = {
		{ name = "냉장고", level = 1, cost = 0, max = 100 },
		{ name = "큰 냉장고", level = 5, cost = 37500, max = 300 },
		{ name = "업소용 냉장고", level = 12, cost = 200000, max = 1000 },
		{ name = "대형 저온 창고", level = 20, cost = 750000, max = 3000 },
	},
	drawer = {
		{ name = "서랍장", level = 1, cost = 0, max = 100, coal = 20 },
		{ name = "큰 서랍장", level = 5, cost = 20000, max = 300, coal = 60 },
		{ name = "업소용 서랍장", level = 12, cost = 100000, max = 1000, coal = 200 },
		{ name = "대형 서랍장", level = 20, cost = 375000, max = 3000, coal = 600 },
	},
}

-- 재료가 들어가는 곳 ("fridge" | "drawer", G.StorageGroups)
function G.storageGroupOf(id)
	for _, g in ipairs(G.StorageGroups) do
		if table.find(g.ids, id) then
			return g.key
		end
	end
	return "drawer"
end

function G.storageTier(d, key)
	local t = d and type(d.storageTier) == "table" and d.storageTier[key]
	return math.clamp(math.floor(tonumber(t) or 0), 0, #G.StorageTiers[key] - 1)
end

-- 재료 하나의 보관 한도 (산 단계 기준, 연탄은 따로). 이미 더 가진 건 없애지 않고 더 사지만 못 함
function G.ingredientMax(d, id)
	local key = G.storageGroupOf(id)
	local tier = G.StorageTiers[key][G.storageTier(d, key) + 1]
	if id == "coal" then
		return tier.coal or tier.max
	end
	return tier.max
end

-- 보관 한도 때문에 못 살 때 알림 (1252 사용자 "설탕 100개까지 (지금 180개)"가 이상해 보임).
-- 한도는 지금 냉장고·서랍장 단계 값이고, 예전에 더 모아 둔 건 안 없앰(D57) → 이미 넘었으면 "다 써야 더 사요"로 말함
function G.storageFullText(ing, cap, have)
	local key = G.storageGroupOf(ing.id)
	local where = key == "fridge" and "냉장고" or "서랍장"
	local name = G.josa and G.josa(ing.name, "은", "는") or (ing.name .. "은(는)")
	if have >= cap then
		return string.format("%s 지금 %d개예요. %s에는 %d개까지라 더 못 사요 · %s 키우면 더 넣어요", name, have, where, cap, G.josa and G.josa(where, "을", "를") or where .. "를")
	end
	return string.format("%s 지금 %d개예요. %s에는 %d개까지라 %d개만 더 넣을 수 있어요 (%d개 묶음)", name, have, where, cap, cap - have, ing.pack)
end

---------------------------------------------------------------- 판매: 진열대 + 손님 NPC (Phase 3, D12)
G.Sales = {
	shelfSlots = 73, -- 진열 칸 (2026-11-24 격자: 유리 진열장 4 + 걸이판 6×5 + 작은 탁자 3×3 ×3 = 61, 2026-11-26 D57 벽면 진열장 4×3 = 62~73)
	maxCustomers = 3, -- 가게당 동시 손님
	-- 손님 수요 (GDD 5-1장 D12, 기획 세션 2026-11-20: 수요 ≈ 생산의 80%, 시뮬레이션 전 기획안)
	-- { 방문 간격(초), 1명당 최소, 최대 }
	-- 1단계(연탄 화로)는 레벨 구간으로 (D39, 2026-11-24: 국자 수 대신). { 이 레벨까지, 방문 간격, 최소, 최대 }
	demandByLevel = {
		{ 2, 60, 1, 1 }, -- Lv1~2 노점: 분당 1 (D58: 30 → 60초, 손 한 판 75초 기준)
		{ 4, 50, 1, 1 }, -- Lv3~4 가게: 분당 1.2 (D58: 24 → 50초)
		{ math.huge, 20, 1, 2 }, -- Lv5~ (D46: 2단계 기계를 살 수 있는 때, 아직 안 샀으면): 분당 약 4.5
	},
	-- 2~5단계: 기계·공장
	-- 2026-11-23 D32 (기계 2·3·4단계 모두 같이 돎): 수요 ≈ 생산의 80%로 올림 (기획 GDD 5-1, 사용자 승인). 분당 9 / 13.3 / 20 / 30
	demandByStage = {
		[2] = { 20, 1, 2 }, -- 2026-11-24 D46 뒤 (화로 알바 없음): 분당 9 → 약 4.5 (생산 5.5의 약 80%)
		[3] = { 10, 1, 2 }, -- 분당 13.3 → 9 (생산 11.5의 약 80%)
		[4] = { 6, 1, 3 },
		[5] = { 6, 2, 4 },
	},
	jitter = 0.3, -- 간격 ±30%
	testSpeed = 1, -- 테스트용 배율: 2면 손님이 2배 자주 옴 (출시 때는 1)
	walkSpeed = 6.5, -- 스터드/초 (2026-12-07 1252: 9 → 6.5, 작은 손님이 종종걸음으로 미끄러지지 않게)
	walkSwing = 0.6, -- 걸을 때 다리·팔 흔드는 각도(라디안, 손님 NPC 모델). 걸음 박자는 이 값과 다리 길이·walkSpeed로 정해짐
	walk = { bob = 0.09, sway = 4, lean = 4, arm = 0.8, turnRate = 10, easeIn = 0.2 }, -- 몸 들썩임(stud, 키 3.7 기준)·좌우 기울기(도)·앞 숙임(도)·팔 흔들기 비율·도는 빠르기·걷기 시작 시간(초)
	browseSeconds = 1.6, -- 진열대 앞에서 고르는 시간
	-- 부지 기준 로컬 좌표 (-Z = 골목 쪽)
	shelf = { pos = Vector3.new(14.1, 0, -10), size = Vector3.new(7, 3, 2.4) }, -- 작업대와 한 줄, 간판에서 볼 때 왼쪽 끝 (2026-11-21)
	standZ = -13.2, -- 손님이 서는 곳 (진열대 앞)
	-- 골목 길 (손님이 걸어 지나가는 줄). 2026-11-30 노점 작업대(가게 밖, 부지 로컬 z -33 ~ -22)와 그 앞 진열 테이블을 피해 -26 → -40
	-- (길을 넓힌 뒤 남쪽 줄 세계 z -32, 북쪽 줄 -36 = 길 가운데 근처)
	streetZ = -44, -- 2026-11-30: 노점 작업대를 가게 앞면에서 4칸 띄우면서 (만드는 사람이 설 자리) -40 → -44
	streetHalf = 22, -- 골목에서 나타나고 사라지는 곳 (부지 중심에서 좌우)
	-- 진열대에 완성품 모양 그대로 (사용자 2026-11-21)
	lookSize = 1.15, -- 진열 칸 달고나 지름
	lookStick = { 0.25, 0.85 }, -- 세워 꽂을 때 윗면 위로 보이는 막대 길이 (앞줄, 뒷줄)
	-- 손님이 산 달고나를 먹으며 가기 (사용자 2026-11-21). 손님 몸 기준 로컬 좌표 (-Z = 앞)
	eat = {
		size = 0.95, -- 손에 든 달고나 지름
		hold = Vector3.new(0.55, 2.25, -0.75), -- 들고 걸을 때 원판 가운데
		mouth = Vector3.new(0.05, 3.05, -0.95), -- 입 앞
		-- 손님 NPC 모델 (CustomerRig): 원판 가운데 = 손(hand) + modelHold (+ 막대 길이만큼 위), 입 앞 = mouth + modelMouth
		modelHold = Vector3.new(-0.1, 0, -0.45),
		modelMouth = Vector3.new(0, -0.05, -0.35),
		chestGap = 0.2, -- 1258: 모델 손님은 가슴 높이에 듦 (원판 윗끝 = 입 높이 - chestGap)
		biteLift = 0.12, -- 한 입 먹을 때 들어 올리는 높이
		cycle = 2.4, -- 한 입 주기(초)
		bites = 4, -- 몇 입에 다 먹나
		biteScale = 0.85, -- 한 입마다 크기
		lines = { "냠", "바삭!", "달다~" },
		lastLine = "잘 먹었습니다!",
	},
}

-- 설비 단계·레벨 → 방문 간격(초, testSpeed 반영), 1명당 최소·최대 개수
function G.salesDemand(stage, level)
	local row
	if (stage or 1) <= 1 then
		local lv = level or 1
		for _, r in ipairs(G.Sales.demandByLevel) do
			if lv <= r[1] then
				row = { r[2], r[3], r[4] }
				break
			end
		end
	else
		row = G.Sales.demandByStage[math.min(stage, 5)]
	end
	return row[1] / math.max(G.Sales.testSpeed, 0.01), row[2], row[3]
end

-- 플레이어 데이터로 손님 수요: 가게 문이 닫혀 있으면(노점) 노점 수요, 기계도 가게 안에서만 (D21)
function G.salesDemandFor(d)
	if not G.shopOpen(d) then
		return G.salesDemand(1, 1)
	end
	local gap, lo, hi = G.salesDemand(d.machineStage or 1, d.level or 1)
	if G.helperAt(d, "cashier") then
		gap /= G.Cashier.demandMult -- 계산 알바 (D43): 손님 수요 +10%
	end
	return gap, lo, hi
end

-- 알바생 배치 (D34)
function G.helperPost(key)
	for _, p in ipairs(G.HelperPosts) do
		if p.key == key then
			return p
		end
	end
	return nil
end

-- 그 역할이 열렸나 (D43): 기계는 산 뒤, 공장 공정은 공장을 산 뒤, 화로·진열·계산은 가게를 임대하고 그 레벨부터
function G.hasPost(d, key)
	local p = G.helperPost(key)
	if not p then
		return false
	end
	if p.kind == "factory" then
		return d.factory ~= nil and d.factory.unlocked == true
	end
	if p.stage and p.stage >= 2 then
		return (d.machineStage or 1) >= p.stage
	end
	return d.shop ~= nil and d.shop.state ~= "stall" and (d.level or 1) >= (p.level or 1)
end

-- 공장 공정 key에 알바생이 있나 (D30 → D43)
function G.factoryStaffed(d, factoryKey)
	return G.helperAt(d, "f_" .. factoryKey) ~= nil
end

-- 그 제작대에 배치된 알바생 번호 (없으면 nil)
function G.helperAt(d, key)
	for i, h in ipairs(d.partTimers or {}) do
		if h.post == key then
			return i
		end
	end
	return nil
end

-- 화로 알바 한 판 초·품질 (D40)
function G.stoveHelperSpec(d)
	local ups = d.stoveUps or {}
	local H = G.Helper
	if ups.expert then
		return H.expertSeconds, H.expertQMin, H.expertQMax
	elseif ups.skilled then
		return H.skilledSeconds, H.qMin, H.qMax
	end
	return H.seconds, H.qMin, H.qMax
end

---------------------------------------------------------------- 오프라인 생산 (D29, 2026-11-22 사용자 결정, 수치는 임시)
-- 알바생·기계·공장은 접속하지 않은 동안에도 각자 규칙대로 만든다 (손 제작은 안 됨). 들어올 때 한 번에 정산
G.Offline = {
	maxHours = 8, -- 최대 이만큼만 셈
	minSeconds = 60, -- 이보다 짧게 나갔다 오면 정산 안 함
	step = 1, -- 시뮬레이션 간격(초)
	speed = 0.5, -- 자리 비운 동안은 절반 속도로 만듦 (D42, 2026-11-24: D29 고침)
	reportDelay = 4, -- 들어온 뒤 요약 팝업을 보내기까지 (화면 준비)
	-- 판매 없음, 월세 없음. 나갈 때 가게 문이 닫혀 있었으면 알바생·기계·공장 모두 멈춘 채
}

---------------------------------------------------------------- 첫 60초 안내 (21번, 2026-11-22, DEVELOPMENT_PLAN 6장 Phase 6)
-- 할아버지 NPC가 말풍선으로 단계마다 알려 줌. 새 플레이어(tutorialDone = false)만. 건너뛰기 가능
G.Tutorial = {
	nearDistance = 11, -- 작업대에 이만큼 가까이 가면 1단계 끝
	hurryCustomer = true, -- 첫 달고나를 진열하면 손님이 바로 옴
	-- 만드는 동안 안내 판: 화면 아래 가운데, 작게, 버튼 없이 입력을 막지 않게 (제작 화면 위쪽 0~190은 게이지·막대가 씀, 제작 세션 2026-11-22)
	makePanel = { width = 420, height = 72, bottom = 16, maxWidthScale = 0.48 },
	-- D77 (GDD 25-4, 묶음 1214): 인트로 뒤 buy → go → press → make → place → sale → presser → cutters (예전 마지막 shop은 buy로 앞당겨 뺌).
	-- 플레이어 속성 Tutorial = 이 표의 번호. 서버가 넘김: buy = 설탕·소다를 다 가짐, presser·cutters = 그 도구를 삼.
	-- presser·cutters는 돈이 모일 때까지 기다리는 단계 (클라가 안내 판을 작게 접음). 글은 StoryText.steps가 우선
	steps = {
		{ key = "buy", text = "먼저 골목 슈퍼에 걸어가서 설탕이랑 소다를 사 보세요", target = "shopButton" },
		{ key = "go", text = "어서 와! 여기가 네 노점이란다. 반짝이는 작업대로 가 보렴", target = "workstation" },
		{ key = "press", text = "작업대 앞에서 E를 누르면 달고나를 만들 수 있어", touchText = "작업대 앞에서 손 모양 버튼을 누르면 달고나를 만들 수 있어", target = "workstation" },
		{ key = "make", text = "설탕을 녹이고 소다로 부풀린 다음 부어요. 위에 설탕을 뿌리면 달고나빵 완성!", target = nil },
		{ key = "place", text = "잘했다! 다 만든 달고나는 작업대 앞 진열 칸에 바로 놓였단다", touchText = "잘했다! 다 만든 달고나는 작업대 앞 진열 칸에 바로 놓였단다", target = "shelf" }, -- D59: 작업대 앞 고정 6칸, 이 단계는 서버가 자동으로 넘김
		{ key = "sale", text = "곧 손님이 와서 골라 카운터 앞에 줄을 설 거야. 손님 위 [계산]을 눌러 팔아 보렴", touchText = "곧 손님이 와서 골라 카운터 앞에 줄을 설 거야. 손님 위 [계산]을 눌러 팔아 보렴", target = "shelf" },
		{ key = "presser", text = "돈이 모였어요! 슈퍼에서 누름판을 사면 납작하게 눌러 팔 수 있어요", target = "shopButton", tool = "presser" },
		{ key = "cutters", text = "모양틀을 사면 별·하트 같은 모양을 찍을 수 있어요", target = "shopButton", tool = "cutters" },
	},
	doneText = "이제 혼자서도 잘하겠구나. 맛있는 달고나 많이 팔아라!",
}

---------------------------------------------------------------- 폰 성능 (2026-11-22, docs/PERFORMANCE_BUDGET.md)
G.Perf = {
	factoryLodDistance = 120, -- 남의 공장이 카메라에서 이만큼 넘게 멀면 상자로 (FactoryLod)
	factoryLodMargin = 10, -- 다시 원래 모습은 (거리 - 여유) 안으로 들어왔을 때 (경계에서 깜빡이지 않게)
	factoryProxyHeight = 0.55, -- 상자 높이 = 공장 높이 × 이 값
	lodCheckSeconds = 0.5,
	-- 남의 가게 작업대 소품 숨기기 (WorkstationLod, 2026-11-22): 화면 삼각형의 70%가 작업대 소품
	workstationLodDistance = 70, -- 남의 작업대가 이만큼 넘게 멀면 소품을 숨김 (옆 가게 40칸은 보이고, 두 칸 건너 80칸부터 숨김)
	workstationLodMargin = 8, -- 다시 보이는 건 (거리 - 여유) 안
	-- 숨길 소품 = 작업대 바로 아래 자식 이름 (화로·테이블·국자·철판·누름판·틀·러그는 남김)
	workstationHide = { "Stage1Decor", "SugarBowlWhite", "SugarBowlBrown", "WoodSpoon", "SodaTub", "SodaSpoon", "ChopstickCup" },
	workstationPackKeep = { "Mat" }, -- 포장 공간(PackArea)에서 남길 것 (비닐 통·빵끈 통은 숨김)
	-- 스트리밍 반경은 Studio Workspace 속성 (StreamingTargetRadius 256, 2026-11-22 1024에서 줄임)
}

---------------------------------------------------------------- 상점·요청 제한
G.ShopCooldown = 0.25 -- 초당 4번까지 구매

---------------------------------------------------------------- 공장 대량 납품 (D47, GDD 14장, 2026-11-24 확정, 구현 2026-12-01)
-- 공장(Lv25)을 산 뒤 열림. 주문 3칸, 출고하면 그 칸은 30분 뒤 새 주문, 손 안 댄 주문은 24시간 지나면 바뀜 (기한 없음).
-- [이 주문 만들기] → 공장 도안이 주문 도안으로, 조건 맞는 공장 생산물은 보관함 대신 납품 상자로 (상자 1개 = 25개).
-- [보관함에서 넣기] → 보관함(진열 안 된 것)의 맞는 달고나 (손 제작도 됨, Perfect는 Excellent로 셈).
-- 값 = 도안 기본가 × 품질 배율 × 0.7 (포장했으면 ×1.1) + 다 채우면 합계 +20%. EXP = 생산 때 1개당 1(기계와 같음, 이미 받음) + 출고 100.
-- 자리 비운 동안 공장 오프라인 생산(절반 속도)도 상자를 채움. 출고는 접속해서 [출고!] (트럭 연출).
G.Delivery = {
	level = 25, -- 공장 레벨과 같음 (공장을 산 뒤)
	slots = 3,
	refillSeconds = 30 * 60, -- 출고한 칸에 새 주문까지
	expireSeconds = 24 * 3600, -- 손 안 댄(0개) 주문은 이만큼 지나면 바뀜
	boxSize = 25,
	priceMult = 0.7, -- 손님가 대비
	packMult = 1.1, -- 포장한 것 (D28)
	completeBonus = 0.2, -- 다 채우면 합계 +20%
	completeExp = 100,
	maxGrade = "Legendary", -- 자동 생산 한계 (D13), 문어는 Mythic이라 자연히 빠짐
	-- 주문처: grades = 도안 등급 후보, minQ = 최소 품질, n = 수량, pack = 포장 필수, shapes = 도안 몇 종(섞어서 아무거나), weight = 뽑힐 비율
	clients = {
		{ id = "school", name = "학교 앞 문방구", icon = "✏️", grades = { "Common", "Uncommon" }, minQ = "Normal", n = 100, shapes = 1, weight = 4 },
		{ id = "festival", name = "동네 축제", icon = "🎪", grades = { "Rare", "Epic" }, minQ = "Good", n = 250, shapes = 1, weight = 3 },
		{ id = "dept", name = "백화점 과자 코너", icon = "🏬", grades = { "Epic", "Legendary" }, minQ = "Excellent", n = 250, pack = true, shapes = 1, weight = 2 },
		{ id = "park", name = "놀이공원", icon = "🎡", grades = { "Common", "Uncommon", "Rare", "Epic", "Legendary" }, minQ = "Good", n = 500, shapes = 2, weight = 1 },
	},
	-- 출고장·뒷길 배치 (부지 로컬, -Z = 골목 쪽). 가게 3D Shell1127의 "공장 뒤 셔터"(Role) = 공장동 뒷벽 (z 90.4, 폭 36),
	-- 지붕 끝 z 91.7. 뒷길은 두 줄(D31) 바깥, 그 뒤 폭 16. 3D 세션 셔터·트럭·상자·롤러는 아래 표시 부품 자리에 맞춤
	dock = {
		shutterRole = "공장 뒤 셔터", -- 있으면 그 부품 자리가 셔터
		-- 트럭이 대는 문 = 뒷벽 철판 전체 (2026-11-29 사용자 "철판 벽 크기에 맞춰서 키우고 철 재질": 10 × 10 → 36.2 × 27.4, 에셋 Delivery.Shutter도 같은 크기)
		shutter = { pos = Vector3.new(0, 13.72, 90.2), size = Vector3.new(36.2, 27.45, 0.4) },
		-- 2026-11-29 사용자 "롤러도 기계 공정 마지막 부분에 위치하게": 공장 라인(FactoryLayout.S5_Line, 왼쪽 벽 x 10~20.5, 끝 z ≈ 80.9) 끝에서
		-- 셔터까지 이어짐. 롤러 에셋(길이 12)은 DeliveryClient가 이 길이(8.7)로 줄여 세움. 예전: x 0, z 78 → 90, 더미 (-6, 80)
		roller = { from = Vector3.new(16.9, 0.5, 81.2), to = Vector3.new(16.9, 0.5, 89.9), width = 4 }, -- 공장 라인 끝 → 셔터
		boxPile = Vector3.new(10, 0.5, 85.5), -- 출고장 상자 더미 (25개마다 하나, 화면에는 최대 8개), 롤러 옆
		-- 출고장 칠판: 2026-11-29 사용자 → 공장 안 앞벽(가게 쪽 벽, 안쪽 면 z 18.4) 가운데 위, 공장 안을 봄 (예전: 뒷벽 바깥 셔터 왼쪽 (-12, 6, 90.8))
		board = { pos = Vector3.new(0, 11, 18.55), size = Vector3.new(7, 4.5, 0.2) },
		truckStop = Vector3.new(16.9, 0.3, 100.5), -- 롤러 줄과 같은 x (2026-11-29, 예전 0) -- 트럭 짐칸 뒤가 셔터를 보고 섬 (짐칸 끝 ≈ z 93)
		truckLength = 15,
	},
	road = { z = 100, width = 16, halfLength = 140, y = 0.25 }, -- 줄마다 하나 (x = ±halfLength, 부지 x 기준 -66~66 + 여유)
	shipSeconds = 10, -- 출고 연출 길이 (화면, 건너뛰기 가능)
}

---------------------------------------------------------------- 리어카 출장 (GDD 26장 D80, 묶음 1244)
-- 숫자 = 기획 표 GDD 26-5 (docs/cart-trip-1204 f17f0ba, 노트 cart-trip-1244-numbers.md, 2026-12-05). 시험 뒤 인내·간격·별 목표만 손봄.
-- UI는 CartState로 받아 씀 (숫자를 박지 않음)
G.Cart = {
	-- 리어카 단계: 1단계만 (큰 짐칸·휴대 화로 2개·파라솔 리어카는 다음 묶음). 출장비·쉬는 시간 없음
	tiers = {
		{ name = "리어카", level = 6, price = 50000, cap = 20 },
	},
	-- 가게 옆 리어카(접은 Assets.Carts.Cart1Stand) 자리: PlotLayout 틀 부품 CartStandSpot. 없으면 입구(Entry)에서 이만큼 (부지 로컬, 앞 = -Z)
	homeOffset = Vector3.new(9, 0, -2),
	promptDistance = 10,
}

G.Trips = {
	order = { "school" }, -- 지도에 그리는 순서
	-- 출장 공간 자리 (같은 서버 안 플레이어마다 따로): 부지 번호 i → origin + spacing × i
	origin = Vector3.new(4000, 0, 0),
	spacing = Vector3.new(0, 0, 400),
	maxQueue = 8, -- 리어카 앞 줄 (School QueueSpot1~8, 넘으면 손님이 안 옴)
	walkSpeed = 10, -- 손님 걷는 빠르기 (스터드/초)
	places = {
		school = {
			name = "학교 앞",
			icon = "✏️",
			level = 6, -- 해금 Lv (리어카와 같음)
			seconds = 180, -- 한 판 3분
			priceMult = 1.2, -- 출장 웃돈: 진열값 × 1.2 (10원 반올림). 출장 판매는 EXP 없음
			rush = { at = 90, seconds = 20 }, -- 하교 종: 시작 90초 뒤(남은 1:30) 20초 동안 손님 간격 = 난이도 rushInterval
			-- 난이도: patience = 손님 인내(초), interval = 손님 오는 간격(초), rushInterval = 하교 종 동안 간격,
			--   accept = "any"(아무 달고나: 달고나빵·민짜 포함) | "shape"(모양 달고나, grades 등급만), minQ = 최소 품질(G.GradeRank),
			--   wantChance = 특정 도안을 말하는 손님 비율 (열어 둔 grades 도안 중에서), goals = 별 1·2·3개 판 수, firstReward = 처음 별 3개 보상
			diffs = {
				{ patience = 40, interval = 12, rushInterval = 6, accept = "any", minQ = "Poor", wantChance = 0, goals = { 6, 10, 14 }, firstReward = { coins = 5000, exp = 50 } },
				{ patience = 30, interval = 9, rushInterval = 4.5, accept = "shape", grades = { "Common", "Uncommon" }, minQ = "Normal", wantChance = 0.2, goals = { 10, 15, 19 }, firstReward = { coins = 10000, exp = 100 } },
				{ patience = 22, interval = 7, rushInterval = 3.5, accept = "shape", grades = { "Common", "Uncommon" }, minQ = "Good", wantChance = 0.4, goals = { 14, 19, 23 }, firstReward = { coins = 20000, exp = 150 } },
			},
		},
	},
}

-- 장소·난이도 열렸나: 레벨 + 앞 난이도 별 1개 이상
function G.tripOpen(d, placeId, diff)
	local pl = G.Trips.places[placeId]
	if not pl or not pl.diffs[diff] then
		return false
	end
	if (d.level or 1) < pl.level then
		return false
	end
	if diff == 1 then
		return true
	end
	local st = d.cart and d.cart.stars and d.cart.stars[placeId]
	return type(st) == "table" and (tonumber(st[diff - 1]) or 0) >= 1
end

-- 판 수로 별 0~3
function G.tripStars(goals, sold)
	local n = 0
	for i, g in ipairs(goals) do
		if sold >= g then
			n = i
		end
	end
	return n
end

function G.cartCap(d)
	local t = d.cart and d.cart.tier or 0
	local tier = G.Cart.tiers[t]
	return tier and tier.cap or 0
end

return G
