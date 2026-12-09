-- 1278 사용자 "안 겹치게 위치 이동" (1277 부지 옮기기 후속, 2026-12-10)
-- 겹침 표(6부지 × 1~5단계 가게·리어카·기계·손님·공장·납품 자리 vs 모든 울타리·남의 부지·길)에서 실제 겹침은 0.
-- 걸쳐 보인 건 부지마다 앞 모서리 파라솔 탁자(TableTop·TableLeg·ParasolPole·Parasol·ParasolTop): 갓 끝 ↔ 옆 울타리 2.5 (1253부터 그대로)
-- 그리고 리어카 자리(Spots.Cart<i>·PreviewCart<i>, 접은 리어카 폭 6.2): 울타리 0.7
-- → 가장 가까운 울타리에서 부지 안쪽(울타리 수직 방향)으로 밀어 파라솔은 틈 8, 리어카는 울타리 1.3 · 5단계 지붕 1.6 가운데로.
-- 부지 6(1277에서 3과 같은 방향으로 돌림)은 파라솔이 부지 5 앞 울타리 끝과 5.3이라 안쪽(+X)으로 5.5 더.
-- 실행: Studio 편집 화면 Command Bar / MCP execute_luau. 마을 속성 Layout1278이면 건너뜀. 백업 ServerStorage.Backup_1278_Overlap
local PARASOL_GAP = 8 -- 갓(반지름 4) 끝 ↔ 울타리
local CART_HALF = 3.1 -- 접은 리어카(Cart1Stand) 반폭
local CART_GAP = 1.6 -- 울타리 ↔ 리어카 (반대쪽 5단계 지붕과 거의 같은 틈)

local v = workspace:FindFirstChild("DalgonaVillage")
assert(v, "DalgonaVillage 없음")
if v:GetAttribute("Layout1278") then
	return "이미 1278 적용됨"
end
local SS = game:GetService("ServerStorage")
if not SS:FindFirstChild("Backup_1278_Overlap") then
	local b = v:Clone()
	b.Name = "Backup_1278_Overlap"
	b.Parent = SS
end

-- 부지의 울타리 줄(가로 레일 하나 = 한 줄) → { a, b (끝점 XZ), n (안쪽 방향) }
local function fences(plot, center)
	local out = {}
	for _, c in ipairs(plot:GetChildren()) do
		if c.Name == "FenceRail" and c.Position.Y < 2 then
			local dir = c.CFrame.RightVector -- 레일 길이 방향 = 로컬 X
			local d = Vector3.new(dir.X, 0, dir.Z).Unit
			local n = Vector3.new(-d.Z, 0, d.X)
			local p = Vector3.new(c.Position.X, 0, c.Position.Z)
			if (Vector3.new(center.X, 0, center.Z) - p):Dot(n) < 0 then
				n = -n
			end
			table.insert(out, { p = p, d = d, half = c.Size.X / 2, n = n })
		end
	end
	return out
end

-- 물건(XZ 가운데 c, 울타리 쪽 반폭 r)이 울타리 f에 가까우면 틈 gap이 되게 밀 거리
local function push(fs, c, r, gap)
	local best
	for _, f in ipairs(fs) do
		local rel = Vector3.new(c.X, 0, c.Z) - f.p
		local along = rel:Dot(f.d)
		if math.abs(along) <= f.half + r then
			local dist = rel:Dot(f.n) -- 안쪽이면 +
			if dist > -r and dist < r + gap then
				local need = r + gap - dist
				if not best or need > best.need then
					best = { need = need, n = f.n }
				end
			end
		end
	end
	return best and best.n * best.need or Vector3.zero
end

local moved = {}
for i = 1, 6 do
	local plot = v.Plots:FindFirstChild("Plot" .. i)
	local pad = plot and plot:FindFirstChild("Pad")
	if pad then
		local fs = fences(plot, pad.Position)
		-- 파라솔 탁자 (같은 자리 세운 원기둥 5개)
		local par = plot:FindFirstChild("Parasol")
		if par then
			local pp = Vector3.new(par.Position.X, 0, par.Position.Z)
			local parts = {}
			for _, nm in ipairs({ "TableTop", "TableLeg", "ParasolPole", "Parasol", "ParasolTop" }) do
				for _, c in ipairs(plot:GetChildren()) do
					if c.Name == nm and c:IsA("BasePart") and (Vector3.new(c.Position.X, 0, c.Position.Z) - pp).Magnitude < 1 then
						table.insert(parts, c)
					end
				end
			end
			local off = push(fs, par.Position, par.Size.Z / 2, PARASOL_GAP)
			if i == 6 then
				off += Vector3.new(5.5, 0, 0) -- 부지 5 앞 울타리 끝에서 떨어지게
			end
			if off.Magnitude > 0.01 then
				for _, c in ipairs(parts) do
					c.CFrame = c.CFrame + off
				end
				table.insert(moved, string.format("Plot%d 파라솔 +(%.1f,%.1f)", i, off.X, off.Z))
			end
		end
		-- 리어카 자리 + 미리보기 리어카
		local cart = v.Spots:FindFirstChild("Cart" .. i)
		if cart then
			local off = push(fs, cart.Position, CART_HALF, CART_GAP)
			if off.Magnitude > 0.01 then
				cart.CFrame = cart.CFrame + off
				local pv = v:FindFirstChild("PreviewCart" .. i, true)
				if pv and pv:IsA("Model") then
					pv:PivotTo(pv:GetPivot() + off)
				elseif pv and pv:IsA("BasePart") then
					pv.CFrame = pv.CFrame + off
				end
				table.insert(moved, string.format("Cart%d +(%.1f,%.1f)", i, off.X, off.Z))
			end
		end
	end
end
v:SetAttribute("Layout1278", true)
return table.concat(moved, "\n")
