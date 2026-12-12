-- 1306 사용자 "투명 벽 세우기" (언덕은 취소, 2026-12-12):
-- 달고나 마을(Workspace.DalgonaVillage) 바깥 경계 = 마을 풀 바닥(Ground.Grass) 가장자리에 보이지 않는 벽 4개 → 마을 밖으로 못 나감.
--   동·서 x ±234 (나무 울타리·돌 턱 x ±231 바로 바깥), 북 z 1059 (3층 학교 뒤 울타리 z 1056 바로 바깥), 남 z 533 (정문 앞 찻길 남쪽 끝).
--   남쪽은 정문 앞마당·찻길(z 533~551)까지 마을 안으로 둠. 마을 ↔ 골목은 순간이동(GatePortal·AlleyPortal)이라 걸어 나갈 길이 필요 없음.
--   높이 y -2 ~ 70 (3층 y 28 위에서 점프해도 못 넘음). Transparency 1, CanCollide true, CanQuery false, CanTouch false, Anchored.
--   틈 없음: 입구 길·트럭 길·공장·리어카·손님 자리(Spots 96개)는 모두 벽 안쪽.
-- 실행: Studio 편집 화면 MCP execute_luau / Command Bar. 다시 돌리면 다시 만듦. 지우기 = DalgonaVillage.Bounds1306 삭제.
local V = workspace:WaitForChild("DalgonaVillage")
local grass = V.Ground:FindFirstChild("Grass")
local gx = grass and grass.Size.X / 2 or 234
local gz0 = grass and grass.Position.Z - grass.Size.Z / 2 or 534.5
local gz1 = grass and grass.Position.Z + grass.Size.Z / 2 or 1059.5
local cx = grass and grass.Position.X or 0
local Y0, Y1, TH = -2, 70, 1
local XO = cx + gx -- 바깥 x (양쪽 대칭)
local ZS = math.min(gz0, 533) -- 찻길(z 533~551)까지 포함
local ZN = gz1

local old = V:FindFirstChild("Bounds1306")
if old then old:Destroy() end
local f = Instance.new("Folder")
f.Name = "Bounds1306"
f:SetAttribute("Note", "1306 마을 바깥 투명 벽 (tools/studio/bounds_1306.lua)")
local function wall(name, size, pos)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Position = pos
	p.Anchored = true
	p.Transparency = 1
	p.CanCollide = true
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Locked = true
	p.Parent = f
end
local H = Y1 - Y0
local yc = (Y0 + Y1) / 2
local zlen = ZN - ZS + TH * 2
local zc = (ZN + ZS) / 2
local xlen = (XO - cx) * 2 + TH * 2
wall("BoundE", Vector3.new(TH, H, zlen), Vector3.new(cx - (XO - cx) - TH / 2, yc, zc)) -- 동 = -X (마을 좌우 뒤집힘)
wall("BoundW", Vector3.new(TH, H, zlen), Vector3.new(XO + TH / 2, yc, zc))
wall("BoundN", Vector3.new(xlen, H, TH), Vector3.new(cx, yc, ZN + TH / 2))
wall("BoundS", Vector3.new(xlen, H, TH), Vector3.new(cx, yc, ZS - TH / 2))
f.Parent = V
return ("투명 벽 4개: x ±%.1f, z %.1f ~ %.1f, y %d ~ %d"):format(XO, ZS, ZN, Y0, Y1)
