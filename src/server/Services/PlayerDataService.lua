-- 플레이어 저장 (Phase 2, 2026-11-20)
-- DataStore 한 키에 { data = 플레이어 데이터, lock = { job, t } }를 저장한다.
--  - 세션 잠금: 불러올 때 UpdateAsync로 이 서버(JobId)가 잠금을 잡는다. 다른 서버가 잡고 있으면
--    잠깐 기다리고, 잠금이 오래됐으면(죽은 서버) 가져온다. 저장할 때 잠금이 남의 것이면 덮어쓰지 않는다.
--  - 스키마 버전 + MIGRATIONS: 데이터 모양을 바꾸면 GrowthConfig.SchemaVersion을 올리고 옮기는 함수를 넣는다.
--  - 60초 자동 저장 + 데이터가 바뀌면 15초 뒤 한 번 저장, 나갈 때 저장(잠금 풀기), BindToClose에서 모두 저장.
--  - DataStore를 못 쓰면(Studio API 꺼짐 등) 기본 데이터로 놀 수 있지만 저장은 안 함 (canSave = false).

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local G = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GrowthConfig"))
local SAVE = G.Save

local PlayerDataService = {}

-- 버전 n으로 올리는 함수: MIGRATIONS[n](data). 버전 없는 옛 데이터는 0으로 본다.
PlayerDataService.MIGRATIONS = {
	[1] = function(_data)
		-- v0 → v1: 첫 스키마. 빠진 칸은 reconcile이 기본값으로 채운다.
	end,
	[2] = function(data)
		-- v1 → v2 (Phase 4 성장): 도안 해금을 레벨 기준으로 다시 계산 (v1은 별을 기본으로 줬음).
		-- 여기서는 비우기만 하고, reconcile이 Common을 넣고 GrowthService가 접속 때 레벨만큼 더한다.
		data.unlockedShapes = nil
	end,
	[3] = function(data)
		-- v2 → v3 (D21 노점 → 월세 가게): 이미 국자·알바생·작업대 업그레이드를 산 플레이어는 임대 중으로 (보증금은 낸 것으로 봄),
		-- 나머지는 야외 노점에서 시작
		local bought = (tonumber(data.ladles) or 1) > 1
			or (type(data.partTimers) == "table" and #data.partTimers > 0)
			or (type(data.upgrades) == "table" and (tonumber(data.upgrades.table) or 0) > 0)
		data.shop = { state = bought and "rented" or "stall", rentTimer = 0, closed = false }
	end,
	[4] = function(data)
		-- v3 → v4 (진열대에 직접 놓기, 2026-11-21): 달고나마다 번호, 있던 달고나는 앞에서부터 진열대 칸에 놓인 것으로
		local n = 1
		if type(data.stock) == "table" then
			for i, item in ipairs(data.stock) do
				if type(item) == "table" then
					item.id = n
					n += 1
					if i <= 10 then
						item.sl = i
					end
				end
			end
		end
		data.nextItemId = n
	end,
	[5] = function(data)
		-- v4 → v5 (기계 2~4단계, 2026-11-21): 기계별 도안·진행 초. 설비 단계는 1~4로 (공장 5는 따로)
		data.machine = { shapes = {}, t = 0 }
		local stage = math.floor(tonumber(data.machineStage) or 1)
		data.machineStage = math.clamp(stage, 1, 4)
	end,
	[6] = function(data)
		-- v5 → v6 (5단계 공장, 2026-11-21): 제어대 설정·라인·업그레이드. 해금 여부만 남김
		local old = type(data.factory) == "table" and data.factory or {}
		data.factory = { unlocked = old.unlocked == true, on = false, shape = "", qty = 20, mode = "normal", lines = {}, ups = {} }
	end,
	[7] = function(data)
		-- v6 → v7 (오프라인 생산 D29, 2026-11-22): 업데이트 전 시간은 정산하지 않도록 지금 시각으로 시작
		data.lastSeen = os.time()
		data.offline = { settledAt = 0, from = 0, seconds = 0 }
	end,
	[8] = function(data)
		-- v7 → v8 (공장 공정 알바생 D30, 2026-11-22): "자동 포장 시스템" 업그레이드를 산 사람은 ⑤ 포장 알바생을 고용한 것으로
		local f = type(data.factory) == "table" and data.factory or nil
		if f then
			f.staff = type(f.staff) == "table" and f.staff or {}
			if type(f.ups) == "table" and (tonumber(f.ups.autopack) or 0) > 0 then
				f.staff.pack = true
			end
			if type(f.ups) == "table" then
				f.ups.autopack = nil
			end
		end
	end,
	[9] = function(data)
		-- v8 → v9 (첫 60초 안내, 2026-11-22): 이미 하던 플레이어(저장된 코인이 있음)는 안내 없이.
		-- 처음 온 플레이어는 빈 데이터가 v0부터 모든 단계를 지나므로 여기서 건드리지 않음 (기본값 false)
		if data.coins ~= nil then
			data.tutorialDone = true
		end
	end,
	[10] = function(data)
		-- v9 → v10 (2026-11-24 D34·D39·D40): 국자 확장을 없애고 화로 알바 교육으로, 알바생은 제작대에 배치.
		--  - 산 국자는 같은 단계 교육으로 (값·레벨이 같음): 국자 2 → 숙련 교육, 3 → + 두 번째 화구, 4 → + 전문 교육
		--  - 있던 알바생: 1번째 → 화로, 다음부터 가진 기계(철제 → 분홍 → 연속) 순서, 남으면 대기
		local ladles = math.floor(tonumber(data.ladles) or 1)
		data.ladles = nil
		local ups = type(data.stoveUps) == "table" and data.stoveUps or {}
		if ladles >= 2 then
			ups.skilled = true
		end
		if ladles >= 3 then
			ups.burner2 = true
		end
		if ladles >= 4 then
			ups.expert = true
		end
		data.stoveUps = ups
		if type(data.partTimers) == "table" then
			local stage = math.floor(tonumber(data.machineStage) or 1)
			local posts = { "stove" }
			for _, p in ipairs({ { "steel", 2 }, { "pink", 3 }, { "line", 4 } }) do
				if stage >= p[2] then
					table.insert(posts, p[1])
				end
			end
			for i, h in ipairs(data.partTimers) do
				if type(h) == "table" then
					h.post = posts[i]
				end
			end
		end
	end,
	[11] = function(data)
		-- v10 → v11 (2026-11-24 D43·D42): v10을 먼저 받은 시험 데이터도 거치게 따로 둠
		-- D43: 공장 공정 알바생(D30 factory.staff[key])도 알바생 목록으로, 역할 f_<key>. 최대 11명 안
		local f = type(data.factory) == "table" and data.factory or nil
		if f and type(f.staff) == "table" then
			data.partTimers = type(data.partTimers) == "table" and data.partTimers or {}
			for _, key in ipairs({ "sugar", "boil", "press", "inspect", "pack" }) do
				if f.staff[key] and #data.partTimers < 11 then
					table.insert(data.partTimers, { skill = 0, post = "f_" .. key })
				end
			end
			f.staff = nil
		end
		-- D42: 진열대 칸은 보관함과 따로, 용량이 커짐. 그래도 지금 가진 수보다 줄면 안 되니 모자란 만큼 stockBonus로 보장
		if type(data.stock) == "table" and #data.stock > 0 then
			local ok, cap = pcall(G.stockMax, data)
			local stored = 0
			for _, it in ipairs(data.stock) do
				if type(it) == "table" and not it.sl then
					stored += 1
				end
			end
			if ok and type(cap) == "number" and stored > cap then
				data.stockBonus = stored - cap
			end
		end
	end,
	[12] = function(data)
		-- v11 → v12 (2026-11-24 D44): 연탄을 사서 씀. 이미 하던 플레이어에게 연탄 2장 (화로에 든 1장은 reconcile이 coalLeft = 1로).
		-- 처음 온 플레이어는 기본값(화로 1장 + 여분 1장)
		if data.coins ~= nil then
			data.ingredients = type(data.ingredients) == "table" and data.ingredients or {}
			data.ingredients.coal = math.max(tonumber(data.ingredients.coal) or 0, 2)
		end
	end,
	[13] = function(data)
		-- v12 → v13 (2026-11-24 사용자): 화구 2개가 기본이 되고 Lv5 "두 번째 화구"는 "연탄 덮개"로. 산 사람은 연탄 덮개를 가진 것으로
		if type(data.stoveUps) == "table" and data.stoveUps.burner2 then
			data.stoveUps.burner2 = nil
			data.stoveUps.coalCover = true
		end
	end,
	[14] = function(data)
		-- v13 → v14 (2026-11-24 D46 재수정): 화로 알바 없음 → 2단계 기계(철제 판매기) 자리로, 기계가 없거나 차 있으면 대기.
		-- 교육: 숙련 교육(300)은 코인으로 돌려줌 (화로 속도 효과가 없어져서), 전문 교육(1,800)은 같은 값 기계 알바 교육으로. 연탄 덮개는 그대로
		data.coalLeft2 = nil
		if type(data.partTimers) == "table" then
			local stage = math.floor(tonumber(data.machineStage) or 1)
			local steelTaken = false
			for _, h in ipairs(data.partTimers) do
				if type(h) == "table" and h.post == "steel" then
					steelTaken = true
				end
			end
			for _, h in ipairs(data.partTimers) do
				if type(h) == "table" and h.post == "stove" then
					if stage >= 2 and not steelTaken then
						h.post = "steel"
						steelTaken = true
					else
						h.post = nil
					end
				end
			end
		end
		local ups = type(data.stoveUps) == "table" and data.stoveUps or nil
		if ups then
			if ups.skilled then
				ups.skilled = nil
				data.coins = (tonumber(data.coins) or 0) + 300
			end
			if ups.expert then
				ups.expert = nil
				ups.machineTrain = true
			end
		end
	end,
	[15] = function(data)
		-- v14 → v15 (2026-11-24 D38 도감 보상): 이미 한 기록은 "보상 받음"으로 표시만 (지난 것까지 한꺼번에 코인을 주지 않음).
		-- 칭호는 서버가 다음 Perfect 때 다시 셈. 손님 도감·칭호는 빈 것으로 시작 (reconcile)
		if type(data.collection) == "table" then
			for _, c in pairs(data.collection) do
				if type(c) == "table" then
					if c.best == "Excellent" or c.best == "Perfect" then
						c.ex = true
					end
					if c.best == "Perfect" then
						c.pf = true
					end
				end
			end
		end
	end,
	[16] = function(data)
		-- v15 → v16 (2026-11-24 D51): 문어 Legendary → Mythic (손으로만, 해금 Lv25).
		-- 알바·기계·공장이 만들던 도안이 문어면 범선(Legendary 최고)으로. Lv25 전이면 해금 목록에서 뺌 (Lv25에 다시 열림)
		local FROM, TO = "Octopus", "Sailboat"
		for _, list in ipairs({ data.partTimers, data.helpers }) do
			if type(list) == "table" then
				for _, h in pairs(list) do
					if type(h) == "table" and h.shape == FROM then
						h.shape = TO
					end
				end
			end
		end
		if type(data.machine) == "table" and type(data.machine.shapes) == "table" then
			for id, s in pairs(data.machine.shapes) do
				if s == FROM then
					data.machine.shapes[id] = TO
				end
			end
		end
		if type(data.factory) == "table" then
			if data.factory.shape == FROM then
				data.factory.shape = TO
			end
			if type(data.factory.lines) == "table" then
				for _, job in pairs(data.factory.lines) do
					if type(job) == "table" and job.s == FROM then
						job.s = TO -- 돌던 판도 범선으로 (공장은 Mythic을 못 만듦)
					end
				end
			end
		end
		if (tonumber(data.level) or 1) < 25 and type(data.unlockedShapes) == "table" then
			local i = table.find(data.unlockedShapes, FROM)
			if i then
				table.remove(data.unlockedShapes, i)
			end
		end
	end,
	[17] = function(data)
		-- v16 → v17 (2026-11-26 D57): 진열장·냉장고·서랍장이 구매형.
		-- 가게를 빌렸거나 산 저장은 예전 61칸을 쓰던 셈 → 선반 진열대 2(G.DisplayMigrateTier)를 줌. 노점이면 기본(0).
		-- 새 칸 수보다 뒤 칸에 놓인 달고나는 보관함으로 (없어지지 않음). 냉장고·서랍장은 기본(0), 이미 더 가진 재료는 그대로
		local shop = type(data.shop) == "table" and data.shop or nil
		local hadShop = shop ~= nil and (shop.state == "rented" or shop.state == "owned")
		data.displayTier = hadShop and G.DisplayMigrateTier or 0
		data.storageTier = { fridge = 0, drawer = 0 }
		if hadShop and type(data.stock) == "table" then
			local slots = math.min(G.Display[data.displayTier + 1].slots, G.Sales.shelfSlots)
			for _, it in ipairs(data.stock) do
				if type(it) == "table" and type(it.sl) == "number" and it.sl > slots then
					it.sl = nil
				end
			end
		end
	end,
	[18] = function(data)
		-- v17 → v18 (2026-11-26): 진열 칸 여는 순서가 유리 진열장 → 작은 탁자 3개 → 걸이판 → 벽면 진열장으로 바뀜 (G.SlotOpenOrder).
		-- 가게(빌림·삼)가 있는 저장에서 새 순서로 닫힌 칸에 놓인 달고나는 보관함으로 (없어지지 않음). 노점이면 그대로 (쟁반 1~5는 같음)
		local shop = type(data.shop) == "table" and data.shop or nil
		local hadShop = shop ~= nil and (shop.state == "rented" or shop.state == "owned")
		if not hadShop or type(data.stock) ~= "table" then
			return
		end
		local open = {}
		for _, i in ipairs(G.openSlotsForTier(tonumber(data.displayTier) or 0)) do
			open[i] = true
		end
		for _, it in ipairs(data.stock) do
			if type(it) == "table" and type(it.sl) == "number" and not open[it.sl] then
				it.sl = nil
			end
		end
	end,
	[19] = function(data)
		-- v18 → v19 (2026-12-01 D47): 대량 납품 칸. 빈 주문 3칸, 공장이 있으면 바로 주문이 옴 (nextAt 0 = 지금)
		local old = type(data.delivery) == "table" and data.delivery or {}
		data.delivery = {
			orders = type(old.orders) == "table" and old.orders or {},
			nextAt = type(old.nextAt) == "table" and old.nextAt or {},
			active = tonumber(old.active) or 0,
			nextId = tonumber(old.nextId) or 1,
			shipped = tonumber(old.shipped) or 0,
		}
	end,
	[20] = function(data)
		-- v19 → v20 (2026-12-02 D70): ① 노점(가게가 안 열림) 저장의 쟁반 1~5칸 달고나 → 작업대 앞 진열 81~85 (같은 순서)
		-- ② 진열 가구 칸 번호 간격 8 → 10 (테이블보 진열 테이블 9칸): 101 + (가구 번호 - 1) × 8 + k → 101 + (가구 번호 - 1) × 10 + k
		if type(data.stock) ~= "table" then
			return
		end
		local stall = not G.shopOpen(data)
		local base = G.FurnitureShop.slotBase
		for _, it in ipairs(data.stock) do
			local sl = type(it) == "table" and tonumber(it.sl) or nil
			if sl then
				if sl >= base then
					local id = (sl - base) // 8 + 1
					local k = (sl - base) % 8
					it.sl = base + (id - 1) * G.FurnitureShop.slotsEach + k
				elseif stall and sl >= 1 and sl <= 5 then
					it.sl = G.WorkbenchDisplay.first + sl - 1
				end
			end
		end
	end,
	[21] = function(data)
		-- v20 → v21 (2026-12-14 D77·D78, 묶음 1214, GDD 25-5·25-7 ③)
		-- 처음 온 플레이어는 빈 데이터({})가 v0부터 모든 단계를 지나므로 건드리지 않음 (기본값: 1,000원, 도구 없음, 인트로 봄)
		if data.coins == nil then
			return
		end
		-- ① 돈 단위 = 원: 가진 돈과 저장 안에 돈으로 적힌 값 × 25 (EXP·개수·시간은 그대로)
		local k = G.MoneyScale or 25
		local function scale(t, key)
			if type(t) == "table" and type(t[key]) == "number" then
				t[key] = math.floor(t[key] * k + 0.5)
			end
		end
		scale(data, "coins")
		-- 보관함·진열 달고나: 기본값 b, 판매가 p
		for _, it in ipairs(type(data.stock) == "table" and data.stock or {}) do
			scale(it, "b")
			scale(it, "p")
		end
		-- 대량 납품 상자: 담은 것 도매가 합 coins
		local dl = type(data.delivery) == "table" and data.delivery
		for _, o in pairs(dl and type(dl.orders) == "table" and dl.orders or {}) do
			scale(o, "coins")
		end
		-- 통계 (번 돈·낸 급여)
		scale(data.stats, "coinsEarned")
		scale(data.stats, "wagesPaid")
		-- 오늘 목표 "판매로 N 벌기": 목표·진행 × 25, 글은 새 모양으로
		local daily = type(data.daily) == "table" and data.daily
		for _, g in ipairs(daily and type(daily.goals) == "table" and daily.goals or {}) do
			if type(g) == "table" and g.kind == "earn" then
				scale(g, "n")
				scale(g, "p")
				g.text = string.format("판매로 %s 벌기", G.won(g.n or 0))
			end
		end
		-- ② 도구·인트로 (D77): 이전 저장은 레벨·돈과 상관없이 누름판·모양틀을 다 가진 것으로, 인트로·새 안내는 안 봄 (재료·돈 안 건드림)
		data.tools = { presser = true, cutters = true }
		data.introDone = true
		data.tutorialDone = true
	end,
	[22] = function(data)
		-- v21 → v22 (2026-12-02 묶음 1222 사용자 "처음 월세 내고 들어가면 놓인 작은 탁자 3개·벽면 진열장 없애기"):
		-- 새로 가게를 여는 저장만 그 가구를 숨기고 칸(35~73)을 닫음 (G.DisplayCompact). 이미 가게를 빌렸거나 가졌던 저장,
		-- 진열장 단계를 산 저장, 그 칸에 달고나가 놓인 저장은 예전대로(builtinDisplay = true) → 진열품이 안 사라짐.
		-- 처음 온 플레이어(빈 데이터)는 건드리지 않음 → 기본값 false
		if data.coins == nil then
			return
		end
		local shop = type(data.shop) == "table" and data.shop or {}
		local keep = shop.state == "rented" or shop.state == "owned" or (tonumber(data.displayTier) or 0) > 0
		for _, it in ipairs(type(data.stock) == "table" and data.stock or {}) do
			local sl = type(it) == "table" and tonumber(it.sl)
			if sl and sl >= 35 and sl <= 73 then
				keep = true
			end
		end
		data.builtinDisplay = keep
	end,
	[23] = function(data)
		-- v22 → v23 (2026-12-05 묶음 1244 D80 리어카 출장): 리어카 없음·별 0으로 시작. 칸은 reconcile이 G.DefaultData.cart로 채움.
		-- 혹시 이름이 겹친 옛 칸이 표가 아니면 비움
		if data.cart ~= nil and type(data.cart) ~= "table" then
			data.cart = nil
		end
	end,
	[24] = function(data)
		-- v23 → v24 (2026-12-08 묶음 1258 마을로 옮기기): 마을 성장 가게를 정식으로. 처음 단계 = 지금까지 진행 (G.storeStageFromProgress),
		-- 꾸미기는 하나로(성장 가게) → 골목 가게에 놓았던 가구 자리(layout "f<id>")는 비움 = 가구는 보관함에 그대로 (산 목록 furniture는 안 건드림)
		data.storeStage = G.storeStageFromProgress(data)
		data.storeDecor = { colors = {}, furn = {} }
		if type(data.layout) == "table" then
			for k in pairs(data.layout) do
				if type(k) == "string" and k:match("^f%d+$") then
					data.layout[k] = nil
				end
			end
		end
	end,
	[25] = function(data)
		-- v24 → v25 (2026-12-08 묶음 1263 사용자 "남은 월세 코드랑 문구 다 지워"): 월세·임대·매입·문 닫힘 없앰 → 가게 상태 칸(shop) 지움.
		-- 가게는 항상 열림. 돈·레벨·진행(storeStage 등)은 그대로 (월세 밀림이었어도 돈을 빼지 않음)
		data.shop = nil
	end,
	[26] = function(data)
		-- v25 → v26 (2026-12-08 묶음 1263 "백점 달고나"): 도감 collection[id].bq = 손으로 만든 최고 점수.
		-- 예전 판 점수는 저장에 없어서 모름 → 비워 두고 지금부터 셈 (옮길 것 없음)
	end,
	[27] = function(data)
		-- v26 → v27 (2026-12-09 묶음 1277 사용자 "꾸미기에서 파라솔 색상 색상1, 색상2로"): 파라솔 갓이 두 색 줄무늬로.
		-- 예전에는 파라솔 한 색(colors.parasol)이 갓 전체를 칠했음 → 색 1 = 그 색 그대로, 색 2(parasol2)도 같은 번호로 넣어 겉모습이 안 바뀌게.
		-- 진열장 테두리 색(caseMetal)은 새 칸이라 옮길 것 없음 (안 골랐으면 원래 모습)
		local dec = type(data.storeDecor) == "table" and data.storeDecor or nil
		local cols = dec and type(dec.colors) == "table" and dec.colors or nil
		if cols and cols.parasol ~= nil and cols.parasol2 == nil then
			cols.parasol2 = cols.parasol
		end
	end,
}

local JOB_ID = (game.JobId ~= "" and game.JobId) or ("studio-" .. HttpService:GenerateGUID(false))

local changed = Instance.new("BindableEvent")
PlayerDataService.Changed = changed.Event -- (player, data)

local profiles = {} -- [player] = { data, canSave, released, saving, lost, loaded }
local store = nil
local inFlight = 0 -- 지금 진행 중인 저장 수 (BindToClose가 다 끝날 때까지 기다림)

local function deepCopy(t)
	if type(t) ~= "table" then
		return t
	end
	local c = {}
	for k, v in pairs(t) do
		c[k] = deepCopy(v)
	end
	return c
end

-- 기본 데이터에 있는데 저장본에 없는 칸을 채운다 (배열은 통째로 기본값만)
local function reconcile(data, default)
	for k, v in pairs(default) do
		if data[k] == nil then
			data[k] = deepCopy(v)
		elseif type(v) == "table" and type(data[k]) == "table" and #v == 0 and next(v) ~= nil then
			reconcile(data[k], v)
		end
	end
end

local function migrate(data)
	data.version = tonumber(data.version) or 0
	if data.version > G.SchemaVersion then
		-- 더 새 서버가 쓴 데이터: 모르는 칸은 그대로 두고 읽기만 (덮어써도 칸은 남음)
		warn("[Data] newer schema", data.version, ">", G.SchemaVersion)
	end
	for v = data.version + 1, G.SchemaVersion do
		local fn = PlayerDataService.MIGRATIONS[v]
		if fn then
			fn(data)
		end
		data.version = v
	end
	reconcile(data, G.DefaultData)
	return data
end

function PlayerDataService.newData()
	local d = deepCopy(G.DefaultData)
	d.version = G.SchemaVersion
	return d
end

local function keyFor(player)
	return "u_" .. tostring(player.UserId)
end

local function getStore()
	if store then
		return store
	end
	local ok, s = pcall(function()
		return DataStoreService:GetDataStore(SAVE.storeName)
	end)
	if ok then
		store = s
	end
	return store
end

-- 불러오기 + 잠금 잡기. 반환: data(또는 nil), 오류 문자열
local function loadRecord(player)
	local st = getStore()
	if not st then
		return nil, "no datastore"
	end
	local key = keyFor(player)
	local waited = 0
	local delay = SAVE.retryDelay
	local lastErr = "?"
	for attempt = 1, SAVE.retries + 1 do
		local steal = waited >= SAVE.loadWaitSeconds
		local blocked = false
		local ok, res = pcall(function()
			return st:UpdateAsync(key, function(old)
				old = type(old) == "table" and old or {}
				local lock = old.lock
				if type(lock) == "table" and lock.job ~= JOB_ID and not steal then
					local age = os.time() - (tonumber(lock.t) or 0)
					if age < SAVE.lockStaleSeconds then
						blocked = true
						return nil -- 다른 서버가 쓰는 중: 바꾸지 않고 기다림
					end
				end
				old.lock = { job = JOB_ID, t = os.time() }
				return old
			end)
		end)
		if ok and res then
			if type(res.lock) == "table" and res.lock.job == JOB_ID then
				return type(res.data) == "table" and res.data or {}, nil
			end
			lastErr = "lock mismatch"
		elseif ok and blocked then
			lastErr = "locked by another server"
			task.wait(2)
			waited += 2
		else
			lastErr = tostring(res)
			if lastErr:find("API Services") or lastErr:find("StudioAccessToApisNotAllowed") or lastErr:find("403") or lastErr:find("publish") then
				return nil, lastErr -- Studio에서 API 접근이 꺼져 있음: 재시도해도 안 됨
			end
			task.wait(delay)
			delay *= 2
		end
		if not player.Parent then
			return nil, "left"
		end
	end
	return nil, lastErr
end

-- 저장 (release면 잠금도 품). 반환: 성공 여부
local function saveRecord(player, profile, release)
	local st = getStore()
	if not st or not profile.canSave or profile.lost then
		return false
	end
	local key = keyFor(player)
	-- 마지막 접속 시각 (D29): 오프라인 정산이 끝난 뒤부터만 갱신 (정산 전에 덮어쓰면 자리 비운 시간을 잃음)
	if profile.seenOK then
		profile.data.lastSeen = os.time()
	end
	local payload = deepCopy(profile.data)
	local delay = SAVE.retryDelay
	for _ = 1, SAVE.retries + 1 do
		local lostLock = false
		local ok, err = pcall(function()
			st:UpdateAsync(key, function(old)
				old = type(old) == "table" and old or {}
				if type(old.lock) == "table" and old.lock.job ~= JOB_ID then
					lostLock = true
					return nil -- 다른 서버가 잠금을 가져감: 덮어쓰지 않음
				end
				old.data = payload
				old.lock = (not release) and { job = JOB_ID, t = os.time() } or nil
				return old
			end)
		end)
		if ok then
			if lostLock then
				profile.lost = true
				warn("[Data] lock lost, not saving", player.Name)
				return false
			end
			return true
		end
		warn("[Data] save failed", player.Name, err)
		task.wait(delay)
		delay *= 2
	end
	return false
end

-- 오프라인 정산이 끝났음 (이제 저장할 때 lastSeen을 갱신해도 됨)
function PlayerDataService.allowSeen(player)
	local profile = profiles[player]
	if profile then
		profile.seenOK = true
	end
end

function PlayerDataService.save(player, release)
	local profile = profiles[player]
	if not profile or not profile.loaded or profile.released then
		return false
	end
	while profile.saving do
		task.wait(0.1)
	end
	if profile.released then
		return false
	end
	profile.saving = true
	if release then
		profile.released = true
	end
	inFlight += 1
	local ok = saveRecord(player, profile, release)
	inFlight -= 1
	profile.saving = false
	if ok then
		print(string.format("[Data] saved %s coins=%d lv=%d stock=%d%s", player.Name, profile.data.coins, profile.data.level, #profile.data.stock, release and " (release)" or ""))
	end
	return ok
end

-- 데이터 (불러오는 중이면 기다림, 실패/퇴장이면 nil)
function PlayerDataService.get(player, wait)
	local profile = profiles[player]
	if wait then
		local t = 0
		while player.Parent and (not profile or not profile.loaded) and t < 30 do
			task.wait(0.1)
			t += 0.1
			profile = profiles[player]
		end
	end
	return profile and profile.loaded and profile.data or nil
end

function PlayerDataService.canSave(player)
	local profile = profiles[player]
	return profile ~= nil and profile.canSave and not profile.lost
end

-- 데이터를 바꾸고 알림: fn(data)가 false를 돌려주면 바꾼 게 없다고 봄
function PlayerDataService.update(player, fn)
	local data = PlayerDataService.get(player)
	if not data then
		return false
	end
	local r = fn(data)
	if r == false then
		return false
	end
	changed:Fire(player, data)
	-- 바뀐 뒤 changeSaveSeconds 안에 한 번 저장 (이미 예약돼 있으면 그대로; DataStore 쓰기 횟수 아낌)
	local profile = profiles[player]
	if profile and profile.canSave and not profile.saveQueued then
		profile.saveQueued = true
		task.delay(SAVE.changeSaveSeconds, function()
			profile.saveQueued = false
			if profiles[player] == profile and not profile.released then
				PlayerDataService.save(player, false)
			end
		end)
	end
	return true
end

local function onPlayerAdded(player)
	if profiles[player] then
		return
	end
	local profile = { loaded = false, canSave = false }
	profiles[player] = profile
	local raw, err = loadRecord(player)
	if not player.Parent then
		-- 불러오는 중에 나감: 잡은 잠금만 풀어 둠
		if raw then
			profile.data = migrate(raw)
			profile.loaded = true
			profile.canSave = true
			PlayerDataService.save(player, true)
		end
		profiles[player] = nil
		return
	end
	if raw then
		profile.data = migrate(raw)
		profile.canSave = true
	else
		warn("[Data] load failed, playing without save:", player.Name, err)
		profile.data = PlayerDataService.newData()
		profile.canSave = false
	end
	profile.loaded = true
	print(string.format("[Data] loaded %s v%d coins=%d lv=%d stock=%d save=%s", player.Name, profile.data.version, profile.data.coins, profile.data.level, #profile.data.stock, tostring(profile.canSave)))
	changed:Fire(player, profile.data)
end

local function onPlayerRemoving(player)
	local profile = profiles[player]
	if profile and profile.loaded then
		PlayerDataService.save(player, true)
	end
	profiles[player] = nil
end

function PlayerDataService.init()
	Players.PlayerAdded:Connect(function(p)
		task.spawn(onPlayerAdded, p)
	end)
	for _, p in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, p)
	end
	Players.PlayerRemoving:Connect(onPlayerRemoving)

	-- 자동 저장: 플레이어마다 시간을 조금씩 나눠서
	task.spawn(function()
		while true do
			task.wait(SAVE.autosaveSeconds)
			local list = {}
			for p, prof in pairs(profiles) do
				if prof.loaded and not prof.released then
					table.insert(list, p)
				end
			end
			local gap = #list > 0 and math.min(1, SAVE.autosaveSeconds / (#list * 2)) or 0
			for _, p in ipairs(list) do
				task.spawn(PlayerDataService.save, p, false)
				task.wait(gap)
			end
		end
	end)

	game:BindToClose(function()
		-- 아직 안 푼 플레이어는 저장하고, PlayerRemoving에서 이미 시작된 저장도 끝날 때까지 기다린다
		for p, prof in pairs(profiles) do
			if prof.loaded and not prof.released then
				task.spawn(PlayerDataService.save, p, true)
			end
		end
		task.wait() -- 위 저장들이 inFlight를 올릴 시간
		local t0 = os.clock()
		while inFlight > 0 and os.clock() - t0 < SAVE.closeTimeout do
			task.wait(0.1)
		end
	end)
end

return PlayerDataService
