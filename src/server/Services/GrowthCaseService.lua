-- 가게 성장 단계 유리 진열장 (묶음 1243, 사용자 "진열장 기능 추가": 지금 진열 칸을 새 3D 유리 진열장에 연결, 진열하면 그 안에 달고나).
--   성장 자리(Workspace.StoreGrowth, 1253부터 마을 자리 Workspace.StoreGrowthSites.StoreGrowth<i>도) 지금 단계 모델 안 속성 DisplayCase = true인 부품(4단계 카운터 위 유리 진열장, 3D 세션이 표시) =
--   주인 가게의 작업대 앞 진열 칸(D70, G.workbenchSlots() 81~86, 노점에서도 쓰는 칸).
--   - 놓기: 클라 ShelfClient가 이 부품을 누르면 area "wb"로 진열 (SalesService.placeByTouch, 서버는 그대로)
--   - 보이기: 1초마다 주인 부지 DisplayShelf.Look<칸>을 복제해 진열장 바닥에 한 줄로 세움 (보이기만, 충돌·누르기 없음).
--     작업대가 나무판에 있으면 부지의 진열 벤치는 내 화면에서 숨겨지므로(ViewScale) 달고나는 이 진열장 안에만 보임.
--   5단계는 앞 유리창 아래 진열 선반(Cube.064)에 DisplayCase + DisplayHeight(선반 위 높이, 스터드): 선반 윗면에 세움 (1243 사용자 "4·5단계 둘 다").
--   진열장이 없는 단계·주인이 없으면 아무것도 안 함. 단계 모델이 바뀌면(성장) 새 모델에 다시 놓음.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local G = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GrowthConfig"))
local SGR = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("StoreGrowthRules")) -- 1253 마을: 성장 자리 여러 곳

local GrowthCase = {}

local FIT_W = 0.82 -- 칸 폭에서 달고나가 차지하는 비율
local FIT_H = 0.75 -- 진열장 높이에서

local function stageModel(folder)
	for _, c in ipairs(folder:GetChildren()) do
		if c:IsA("Model") and c.Name:match("^Stage%d+$") and not c:GetAttribute("Leaving") then
			return c
		end
	end
	return nil
end

local function caseParts(m)
	local list = {}
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") and d:GetAttribute("DisplayCase") == true then
			table.insert(list, d)
		end
	end
	return list
end

-- 부품들의 상자 (틀 frame 공간)
local function boxIn(frame, parts)
	local mn, mx
	for _, p in ipairs(parts) do
		local l = frame:ToObjectSpace(p.CFrame)
		local h = p.Size / 2
		local e = Vector3.new(
			math.abs(l.RightVector.X) * h.X + math.abs(l.UpVector.X) * h.Y + math.abs(l.LookVector.X) * h.Z,
			math.abs(l.RightVector.Y) * h.X + math.abs(l.UpVector.Y) * h.Y + math.abs(l.LookVector.Y) * h.Z,
			math.abs(l.RightVector.Z) * h.X + math.abs(l.UpVector.Z) * h.Y + math.abs(l.LookVector.Z) * h.Z
		)
		mn = mn and mn:Min(l.Position - e) or l.Position - e
		mx = mx and mx:Max(l.Position + e) or l.Position + e
	end
	return mn, mx
end

local function partsOf(m)
	local list = {}
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(list, d)
		end
	end
	if m:IsA("BasePart") then
		table.insert(list, m)
	end
	return list
end

local function strip(m)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("LuaSourceContainer") or d:IsA("ProximityPrompt") or d:IsA("ClickDetector") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false -- 진열장 유리를 누르는 데 방해 안 되게
			d.CanTouch = false
		end
	end
end

-- 달고나 한 개를 칸 자리에 (frame = 단계 기준 방향, 칸 가운데 바닥 cell, 칸 크기 w·h·d)
local function put(look, frame, cell, w, h, d)
	-- 진열 칸과 같은 세운 모습: 넓은 면이 앞(-Z), 막대 아래 (SalesService 진열과 같은 돌림)
	local rot = frame.Rotation * CFrame.Angles(0, math.pi, 0) * CFrame.Angles(math.rad(90), 0, 0)
	look:PivotTo(CFrame.new(frame * cell) * rot)
	local parts = partsOf(look)
	local mn, mx = boxIn(frame, parts)
	local size = mx - mn
	local s = math.min(1, w * FIT_W / math.max(size.X, 1e-3), h * FIT_H / math.max(size.Y, 1e-3), d * 0.8 / math.max(size.Z, 1e-3))
	if look:IsA("Model") and s < 0.999 then
		look:ScaleTo(look:GetScale() * s)
	end
	mn, mx = boxIn(frame, parts)
	local bottomCenter = Vector3.new((mn.X + mx.X) / 2, mn.Y, (mn.Z + mx.Z) / 2)
	local shift = cell - bottomCenter
	look:PivotTo(look:GetPivot() + frame:VectorToWorldSpace(shift))
end

function GrowthCase.init(PlotService)
	local states = setmetatable({}, { __mode = "k" }) -- [성장 자리 폴더] = { key, ids } (1253 마을: 자리 6곳마다)
	task.spawn(function()
		while true do
			task.wait(1)
			for _, folder in ipairs(SGR.folders()) do
			local state = states[folder] or {}
			states[folder] = state
			local ok, err = pcall(function()
				local m = folder and stageModel(folder)
				local cases = m and caseParts(m) or {}
				local ownerId = folder and folder:GetAttribute("OwnerUserId")
				local owner = type(ownerId) == "number" and Players:GetPlayerByUserId(ownerId) or nil
				local plot = owner and PlotService.get(owner)
				local shelf = plot and plot.model:FindFirstChild("DisplayShelf")
				-- 1258 마을 부지: 진열 칸 1~n이 이 단계 모델의 Spot_Display에 직접 놓이므로(SalesService) 작업대 칸을 진열장에 또 비추지 않음
				if plot and plot.model:GetAttribute("Village") then
					cases = {}
				end
				-- 지금 칸마다 달고나 (Look 인스턴스로 바뀜을 봄)
				local slots = G.workbenchSlots()
				local looks, keyParts = {}, {}
				local seen = state.ids or setmetatable({}, { __mode = "k" })
				state.ids = seen
				for i, k in ipairs(slots) do
					local look = shelf and shelf:FindFirstChild("Look" .. k)
					looks[i] = look
					-- 달고나가 바뀌면 SalesService가 새 Look을 만듦 → 인스턴스마다 번호를 붙여 바뀜을 봄
					if look and not seen[look] then
						state.nextId = (state.nextId or 0) + 1
						seen[look] = state.nextId
					end
					keyParts[i] = look and tostring(seen[look]) or "-"
				end
				local key = (m and #cases > 0) and (tostring(m) .. "|" .. table.concat(keyParts, ",")) or nil
				local holder = m and m:FindFirstChild("CaseLooks")
				if key == state.key and (holder or not key) then
					return
				end
				state.key = key
				if holder then
					holder:Destroy()
				end
				if not key then
					return
				end
				holder = Instance.new("Model")
				holder.Name = "CaseLooks"
				local frame = CFrame.new(m:GetPivot().Position) * m:GetPivot().Rotation
				-- 진열 방향 돌리기 (도, 진열 자리 부품 속성 DisplayYaw): 줄째 돌려 달고나 넓은 면이 그쪽을 봄.
				-- 2단계 DisplaySpot = -90 → 테이블 왼쪽 끝(모델 +X)을 봄 (2026-12-06 묶음 1250 사용자). 없으면 0 (다른 단계 그대로)
				local yaw = cases[1]:GetAttribute("DisplayYaw")
				if type(yaw) == "number" and yaw ~= 0 then
					frame = frame * CFrame.Angles(0, math.rad(yaw), 0)
				end
				local mn, mx = boxIn(frame, cases)
				local n = #slots
				local w = (mx.X - mn.X) / n
				local h = mx.Y - mn.Y
				local d = mx.Z - mn.Z
				-- 선반형(DisplayHeight): 바닥 = 선반 윗면, 높이 = 속성 값. 유리 진열장: 바닥 = 진열장 아래
				local shelfH = cases[1]:GetAttribute("DisplayHeight")
				local floorY = mn.Y
				if type(shelfH) == "number" and shelfH > 0 then
					floorY = mx.Y
					h = shelfH
				end
				-- 빈 칸은 그 자리를 비워 둠 (진열 칸 번호 = 자리). ipairs면 81번이 빌 때 전부 안 보였음 (1248 시험)
				for i = 1, n do
					local look = looks[i]
					if look then
						local c = look:Clone()
						strip(c)
						c.Parent = holder
						local cell = Vector3.new(mn.X + (i - 0.5) * w, floorY + 0.03, (mn.Z + mx.Z) / 2)
						put(c, frame, cell, w, h, d)
					end
				end
				holder.Parent = m
			end)
			if not ok then
				warn("[GrowthCase]", err)
			end
			end
		end
	end)
end

return GrowthCase
