-- 가게가 커지는 연출(StoreGrowthFx) 중에 제작을 시작하면 연출을 바로 끝냄 (1296 사용자 "고쳐").
--   연출은 부품을 내 화면에서 잠깐 숨기고 옮기는데, 그때 제작 화면(StageScene)이 그 모습을 원래 모습으로 기억해
--   나온 뒤에도 지붕·간판 등이 숨은 채 남았음. 제작에 들어가기 전에 완성된 모습으로 맞춰 둠.

local Players = game:GetService("Players")
local SGR = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("StoreGrowthRules"))

local GrowSkip = {}

local WAIT_NEW = 1.5 -- 예전 단계가 사라지고 새 단계가 놓일 때까지 기다리는 최대 초 (서버 NEW_DELAY 0.45)
local ARRIVE = 0.2 -- 새 단계가 막 놓였으면 부품이 다 들어올 틈

local finishers = setmetatable({}, { __mode = "k" }) -- 연출 중인 모델 → 바로 끝내는 함수
local skipped = setmetatable({}, { __mode = "k" }) -- 연출 없이 그대로 둘 모델
local settling = false

-- StoreGrowthFx가 씀
function GrowSkip.isSkipped(m)
	return skipped[m] == true
end
function GrowSkip.began(m, finish)
	finishers[m] = finish
end
function GrowSkip.ended(m)
	finishers[m] = nil
end

-- 내 가게의 지금 단계 모델, 사라지는 예전 모델이 있는지
local function look()
	local f = SGR.folderFor(Players.LocalPlayer.UserId)
	local now, leaving = nil, false
	for _, c in ipairs(f and f:GetChildren() or {}) do
		if c:IsA("Model") then
			if c:GetAttribute("Leaving") then
				leaving = true
			elseif c.Name:match("^Stage%d+$") then
				now = c
			end
		end
	end
	return now, leaving
end

-- 제작 시작 전에 부름. 돌려주는 값: "busy" = 이미 기다리는 중(또 누름), true = 커지던 중이라 끝냄, false = 할 일 없음
function GrowSkip.settle()
	if settling then
		return "busy"
	end
	settling = true
	local ok, grew = pcall(function()
		local t0 = os.clock()
		local m, leaving = look()
		while not m and leaving and os.clock() - t0 < WAIT_NEW do
			task.wait()
			m, leaving = look()
		end
		if not m then
			return false
		end
		local age = workspace:GetServerTimeNow() - (m:GetAttribute("GrowAt") or -math.huge)
		if age < ARRIVE then
			task.wait(ARRIVE)
		end
		local finish = finishers[m]
		finishers[m] = nil
		if age < ARRIVE or finish then
			skipped[m] = true
		end
		if finish then
			finish()
		end
		return finish ~= nil or age < ARRIVE or leaving
	end)
	settling = false
	if not ok then
		warn("[GrowSkip]", grew)
	end
	return ok and grew
end

return GrowSkip
