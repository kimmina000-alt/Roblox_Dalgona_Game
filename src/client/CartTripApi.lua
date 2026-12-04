-- 리어카 출장 화면 ↔ 서버 연결 (묶음 1244, GDD 26장 D80)
-- 서버 약속: 노트 cart-trip-1244-api.md (서버 브랜치 claude/cart-server-1244)
--   CartAction (RemoteFunction): InvokeServer(action, arg) → { ok, msg?, state?, loaded?, ... }
--     state | buy | load {s,plain?,bread?,n} | loadAll | unload {s,plain?,bread?,n} | unloadAll | start {place,diff} | serve custId | leave
--   CartState (RemoteEvent): 리어카·장소·출장 상태 전체 (바뀔 때마다)
--   CartEvent (RemoteEvent): (kind, ...) start · arrive · sold · noItem · miss · rush · result
-- 보관함 목록·레벨·돈은 원래 PlayerState(stockList, level, coins)에서 읽는다.
-- 숫자(값·칸·목표·인내)는 코드에 박지 않고 상태에서 읽는다 (api 문서 약속).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local Api = {}
Api.cart = nil -- CartState 표
Api.player = nil -- PlayerState 표 (stockList · level · coins)

local listeners = { state = {}, event = {} }
function Api.onState(fn) -- fn(cart, player)
	table.insert(listeners.state, fn)
end
function Api.onEvent(fn) -- fn(e): e = { kind = "sold", custId, s, coins, sold, ... } (api 노트 3장)
	table.insert(listeners.event, fn)
end
-- CartEvent 두 모양을 모두 받음 (1244 시험: 서버는 표 하나 { kind = …, 필드… }를 보냄)
--   표: 그대로 / 문자열: (kind, 값…) 순서를 api 노트 3장 표대로 이름 붙임
local POSITIONAL = {
	start = { "place", "diff", "endsAt" },
	arrive = { "custId", "want" },
	sold = { "custId", "s", "coins", "sold" },
	noItem = { "custId", "want" },
	miss = { "custId" },
	rush = { "untilAt" },
}
function Api.toEvent(first, ...)
	if type(first) == "table" then
		return first.kind and first or nil
	end
	if type(first) ~= "string" then
		return nil
	end
	local args = table.pack(...)
	if first == "result" then -- ("result", { … })
		local r = type(args[1]) == "table" and table.clone(args[1]) or {}
		r.kind = "result"
		return r
	end
	local e = { kind = first }
	for i, name in ipairs(POSITIONAL[first] or {}) do
		e[name] = args[i]
	end
	return e
end

local function emitState()
	for _, fn in ipairs(listeners.state) do
		task.spawn(fn, Api.cart or {}, Api.player or {})
	end
end

local function setCart(s)
	if type(s) == "table" then
		Api.cart = s
		emitState()
	end
end

-- 행동 → ok, msg, 돌려받은 표
function Api.act(action, arg)
	local rf = Remotes:FindFirstChild("CartAction")
	if not rf then
		return false, "리어카 준비 중이에요"
	end
	local ok, res = pcall(function()
		return rf:InvokeServer(action, arg)
	end)
	if not ok or type(res) ~= "table" then
		return false, "잠시 뒤에 다시 해 봐요"
	end
	if type(res.state) == "table" then
		setCart(res.state)
	end
	return res.ok == true, res.msg, res
end

function Api.refresh()
	local _, _, res = Api.act("state")
	if not (res and type(res.state) == "table") then
		emitState()
	end
end

-- 장소 찾기 (state.places 안)
function Api.place(id)
	for _, p in ipairs((Api.cart and Api.cart.places) or {}) do
		if p.id == id then
			return p
		end
	end
end

task.spawn(function()
	local ev = Remotes:WaitForChild("CartState", 60)
	if ev then
		ev.OnClientEvent:Connect(setCart)
	end
end)
task.spawn(function()
	local ev = Remotes:WaitForChild("CartEvent", 60)
	if ev then
		ev.OnClientEvent:Connect(function(first, ...)
			local e = Api.toEvent(first, ...)
			if not e then
				return
			end
			for _, fn in ipairs(listeners.event) do
				task.spawn(fn, e)
			end
		end)
	end
end)
task.spawn(function()
	Remotes:WaitForChild("PlayerState").OnClientEvent:Connect(function(s)
		if type(s) == "table" then
			Api.player = s
			emitState()
		end
	end)
	local ok, s = pcall(function()
		return Remotes:WaitForChild("GetPlayerState"):InvokeServer()
	end)
	if ok and type(s) == "table" and not Api.player then
		Api.player = s
		emitState()
	end
end)
task.spawn(function()
	if Remotes:WaitForChild("CartAction", 60) then
		Api.refresh()
	end
end)

return Api
