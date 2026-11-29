-- 주문 대기 의자를 사용자 둥근 의자(가구 상점 stool)로 바꿈 (묶음 1204, 사용자 요청, 3D 세션)
--   틀: Workspace.PlotLayout.OrderChair (Model) = MeshPart "OrderChair"(예전 3D 세션 분홍 방석 의자) + Part "OrderSeat"(투명, 윗면에 손님이 앉음, LookVector = 손님이 보는 쪽)
--   서버 SalesService.orderSeat: 산 손님 의자(stool)가 없으면 FindFirstChild("OrderSeat", true) 윗면에 앉힘 → 코드는 안 바꿈.
--   이 스크립트: 의자 MeshPart만 ServerStorage.Assets.Furniture.stool 메시(나무 Wood (196,140,90))로 바꾸고, OrderSeat를 새 의자 윗면으로 올림.
--   자리·방향은 예전 의자 그대로 (바닥 가운데·LookVector). 예전 의자 메시는 ServerStorage.Backup_1204.OrderChair_Old.
-- 실행: Studio Edit에서 MCP execute_luau로 이 파일 내용 그대로 (묶음 시험 때 시험 담당 세션). 장소 저장은 머지 때.
local SS = game:GetService("ServerStorage")
local PL = workspace:FindFirstChild("PlotLayout")
local chair = PL and PL:FindFirstChild("OrderChair")
local old = chair and chair:FindFirstChild("OrderChair")
local seat = chair and chair:FindFirstChild("OrderSeat")
local src = SS:FindFirstChild("Assets") and SS.Assets:FindFirstChild("Furniture") and SS.Assets.Furniture:FindFirstChild("stool")
local srcPart = src and src:FindFirstChildWhichIsA("BasePart", true)
if not (chair and old and seat and srcPart) then
	return "찾지 못함: chair " .. tostring(chair ~= nil) .. " mesh " .. tostring(old ~= nil) .. " seat " .. tostring(seat ~= nil) .. " stool " .. tostring(srcPart ~= nil)
end
if old:GetAttribute("FromStool") then
	return "이미 바꿈"
end
local rot = old.CFrame - old.CFrame.Position
local bottom = old.Position - Vector3.new(0, old.Size.Y / 2, 0)    -- 예전 의자 바닥 가운데
local new = srcPart:Clone()
new.Name = "OrderChair"
new.Anchored = true
new.CanCollide = false
new.CanQuery = false
new.CanTouch = false
new.CFrame = CFrame.new(bottom + Vector3.new(0, new.Size.Y / 2, 0)) * rot
new:SetAttribute("Role", "주문 대기 의자 (가구 상점 손님 의자 stool, 2026-11-30 사용자 요청)")
new:SetAttribute("FromStool", true)
-- 앉는 판: 새 의자 윗면에 딱 맞게 (판 윗면 = 의자 윗면), 손님이 보는 방향은 예전 판 그대로
local top = bottom.Y + new.Size.Y
seat.Size = Vector3.new(math.min(new.Size.X, new.Size.Z) * 0.75, 0.1, math.min(new.Size.X, new.Size.Z) * 0.75)
seat.CFrame = CFrame.new(bottom.X, top - 0.05, bottom.Z) * (seat.CFrame - seat.CFrame.Position)
local bk = SS:FindFirstChild("Backup_1204") or Instance.new("Folder")
bk.Name = "Backup_1204"
bk.Parent = SS
old.Name = "OrderChair_Old"
old.Parent = bk
new.Parent = chair
chair.PrimaryPart = new
return string.format("바꿈: 의자 %s 크기 %s, 앉는 판 윗면 y %.2f, 보는 쪽 %s", tostring(new.Position), tostring(new.Size), top, tostring(seat.CFrame.LookVector))
