-- 성장 가게 1~5단계 모델 안 자리 부품 (2026-12-08 묶음 1258, 노트 1258-spots.md B).
-- Studio 편집 모드에서 실행(MCP execute_luau): ServerStorage.Assets.Store1230_Stage1..5 안에 Spot_* 부품을 넣음.
-- 다시 돌리면 있던 Spot_*를 지우고 새로 만듦 (사용자가 옮긴 자리도 사라지니 다시 돌리기 전에 물어볼 것).
-- 좌표 = 모델 기준점(바닥 가운데, 앞 -Z = 손님 쪽) 기준. 부품 LookVector = 그 자리에 선 사람이 보는 쪽.
-- 투명·고정·충돌/조회/닿기 끔, 두께 0.2, 가운데 y = 바닥(또는 진열 윗면) + 0.1.
--   Spot_Stand     주인이 만들 때 서는 자리 (작업대 뒤, 손님 쪽을 봄)
--   Spot_Customer  계산대(진열대) 앞 첫 줄 손님 (가게를 봄), 줄은 여기서 뒤(-Z)로 2.6씩
--   Spot_Cashier   계산 알바 (3~5단계, 진열대 뒤에서 손님을 봄)
--   Spot_OrderSeat 주문 손님 기다리는 자리 (작업대 앞)
--   Spot_Helper1..3 알바생 미니미 (2~5단계, 작업대 뒤)
--   Spot_Display1..n 진열 하나씩 (진열대 윗면, 앞 = 손님 쪽). 1=6, 2=6, 3=10, 4=14, 5=14 (1258 사용자: 5단계도 4단계보다 줄지 않게)

local Assets = game:GetService("ServerStorage"):WaitForChild("Assets")

local FACE_FRONT = CFrame.new() -- -Z (손님 쪽)를 봄
local FACE_SHOP = CFrame.Angles(0, math.pi, 0) -- +Z (가게)를 봄

-- 진열 칸: 가운데 (x, z), 윗면 y, 열 수·행 수, 간격
local function grid(cx, y, cz, cols, rows, dx, dz)
	local list = {}
	for r = 1, rows do
		for c = 1, cols do
			table.insert(list, Vector3.new(cx + (c - (cols + 1) / 2) * dx, y, cz + (r - (rows + 1) / 2) * dz))
		end
	end
	return list
end

-- 단계별 자리 (값은 각 모델 ToolBoard·DisplaySpot·유리 진열장·FootSize를 재서 정함)
local LAYOUT = {
	[1] = { -- 손 작업대만 (8 × 5.5, 윗판 y 2.2, 도구는 가운데·왼쪽, 오른쪽 끝을 진열로)
		stand = Vector3.new(0, 0, 1.8),
		customer = Vector3.new(0, 0, -5),
		order = Vector3.new(-3, 0, -5),
		display = grid(3.0, 2.2, -1.6, 2, 3, 0.8, 0.8),
	},
	[2] = { -- 작업대 + 파라솔 (도구판 x -2.8, 진열 DisplaySpot x 4.7 z -3.1 바닥 y 3.6)
		stand = Vector3.new(-2.8, 0, 0.5),
		customer = Vector3.new(4.7, 0, -9.5),
		order = Vector3.new(-2.8, 0, -9.5),
		helpers = { Vector3.new(-5.8, 0, 1.6), Vector3.new(0.2, 0, 1.6), Vector3.new(-2.8, 0, 3.6) },
		display = grid(4.7, 3.6, -3.1, 3, 2, 1.6, 1.6),
	},
	[3] = { -- 작은 가게 (도구판 x -4.5 z -4.2, 둥근 진열장 x 1.8 z -4.2 바닥 y 3.75)
		stand = Vector3.new(-4.5, 0, -1.2),
		cashier = Vector3.new(1.8, 0, -1.6),
		customer = Vector3.new(1.8, 0, -12),
		order = Vector3.new(-4.5, 0, -12),
		helpers = { Vector3.new(-7.4, 0, 0.4), Vector3.new(-1.4, 0, 0.4), Vector3.new(-4.5, 0, 2.8) },
		display = grid(1.8, 3.75, -4.2, 5, 2, 0.9, 0.9),
	},
	[4] = { -- 가게 (도구판 x 0.7 z -6.1, 유리 진열장 x 10.9 z -5.5 폭 8.1 바닥 y 3.6)
		stand = Vector3.new(0.7, 0, -3),
		cashier = Vector3.new(10.9, 0, -2.5),
		customer = Vector3.new(10.9, 0, -14.5),
		order = Vector3.new(0.7, 0, -14.5),
		helpers = { Vector3.new(-3, 0, -2), Vector3.new(5.6, 0, -2), Vector3.new(0.7, 0, 0.6) },
		display = grid(10.9, 3.6, -5.5, 7, 2, 1.0, 1.2),
	},
	[5] = { -- 큰 가게 (도구판 x 4.6 z -10.6, 둥근 진열장 x 11.6 z -10.6 폭 5.8 바닥 y 3.8, 문 x -11.4), 진열 14
		stand = Vector3.new(4.6, 0, -7.5),
		cashier = Vector3.new(11.6, 0, -7.5),
		customer = Vector3.new(11.6, 0, -19.5),
		order = Vector3.new(-4, 0, -19.5),
		helpers = { Vector3.new(0.6, 0, -7), Vector3.new(8.1, 0, -5), Vector3.new(4.6, 0, -4.5) },
		display = grid(11.6, 3.8, -10.6, 7, 2, 0.8, 1.0), -- 7 × 2 = 14
	},
}

local out = {}
for stage = 1, 5 do
	local m = Assets:FindFirstChild("Store1230_Stage" .. stage)
	local L = LAYOUT[stage]
	if m and L then
		for _, c in ipairs(m:GetChildren()) do
			if c:IsA("BasePart") and c.Name:match("^Spot_") then
				c:Destroy()
			end
		end
		local pv = m:GetPivot()
		local n = 0
		local function spot(name, pos, face, size)
			local p = Instance.new("Part")
			p.Name = name
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			p.Transparency = 1
			p.Size = size or Vector3.new(2, 0.2, 2)
			p.CFrame = pv * CFrame.new(pos + Vector3.new(0, 0.1, 0)) * face
			p.Parent = m
			n += 1
		end
		spot("Spot_Stand", L.stand, FACE_FRONT)
		spot("Spot_Customer", L.customer, FACE_SHOP)
		spot("Spot_OrderSeat", L.order, FACE_SHOP)
		if L.cashier then
			spot("Spot_Cashier", L.cashier, FACE_FRONT)
		end
		for k, h in ipairs(L.helpers or {}) do
			spot("Spot_Helper" .. k, h, FACE_FRONT)
		end
		for k, d in ipairs(L.display) do
			spot("Spot_Display" .. k, d, FACE_FRONT, Vector3.new(0.7, 0.2, 0.7))
		end
		m:SetAttribute("SpotsVersion", 1258)
		table.insert(out, string.format("Stage%d: %d개 (진열 %d)", stage, n, #L.display))
	end
end
return table.concat(out, ", ")
