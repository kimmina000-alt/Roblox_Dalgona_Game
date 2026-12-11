-- 1293 마무리: 5단계 4번(초록 옥상)에서 왼쪽 날개 전구가 흰 난간 앞 허공에 떠 보이던 것
-- 편집 모드에서 실행 (여러 번 돌려도 됨). roofs_1293_top5.lua 뒤에 돌림. 장소 저장 안 함.
--   원래 전구(Cylinder.004 / .0042, 빛 BulbLight)는 그대로 두고, 4번 모델의 날개 앞 난간만 앞으로 두껍게 해 그 안에 들어가게 함
--   난간 아래에 새 전구 5개 (Part, Light 없음 = 빛은 원래 것 하나). 줄 = MatGroup black, 전구 = light. 속성 Bulb4 = true
--   기본 지붕과 1~3번은 손대지 않음
local SS = game:GetService("ServerStorage")
local V3 = Vector3.new
local m = SS.Assets.Roofs1293.Stage5_Roof4
local bk = SS.Backup_1293_Roofs
if not bk:FindFirstChild("Stage5_Roof4_beforeBulbs") then
	local c = m:Clone()
	c.Name = "Stage5_Roof4_beforeBulbs"
	c.Parent = bk
end
for _, d in ipairs(m:GetChildren()) do
	if d:GetAttribute("Bulb4") then
		d:Destroy()
	end
end
local CREAM, LEDGE = Color3.fromHex("E6E3D8"), Color3.fromHex("D2CEC2")
local st = SS.Assets.Store1230_Stage5
local wire, glow = st:FindFirstChild("Cylinder.004", true), st:FindFirstChild("Cylinder.0042", true)
if wire:IsA("Model") then
	wire = wire:FindFirstChildWhichIsA("MeshPart")
end
local function part(name, size, cf, color, group, o)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide = true, not o
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Material, p.Color = o and o.mat or Enum.Material.SmoothPlastic, color
	p.Shape = o and o.shape or Enum.PartType.Block
	p.Size, p.CFrame = size, cf
	p:SetAttribute("Bulb4", true)
	p:SetAttribute("MatGroup", group)
	p.Parent = m
	return p
end
local function box(name, a, b, color, o)
	return part(name, b - a, CFrame.new((a + b) / 2), color, nil, o)
end
local YB = 15.1 -- 두꺼운 난간 아래 끝 (원래 전구 가장 낮은 곳 15.16을 덮음)
box("WingFront", V3(-29.8, YB, -7.3), V3(-17.1, 22.75, -6.3), CREAM)
box("WingFrontCoping", V3(-29.95, 22.75, -7.45), V3(-16.95, 23.03, -6.4), LEDGE, {})
box("WingFrontLedge", V3(-29.92, YB, -7.42), V3(-16.98, YB + 0.35, -6.3), LEDGE, {})
local UP = CFrame.Angles(0, 0, math.rad(90))
for i, len in ipairs({ 0.9, 1.5, 1.05, 1.5, 0.9 }) do
	local x, z = -27.3 + (i - 1) * 2.1, -6.8
	part("BulbWire", V3(len, 0.1, 0.1), CFrame.new(x, YB - len / 2, z) * UP, wire.Color, "black", { shape = Enum.PartType.Cylinder, mat = wire.Material })
	part("BulbSocket", V3(0.5, 0.4, 0.4), CFrame.new(x, YB - len - 0.1, z) * UP, wire.Color, "black", { shape = Enum.PartType.Cylinder, mat = wire.Material })
	part("Bulb", V3(0.76, 0.76, 0.76), CFrame.new(x, YB - len - 0.62, z), glow.Color, "light", { shape = Enum.PartType.Ball, mat = glow.Material }).CastShadow = false
end
return "ok " .. tostring(wire.Color:ToHex()) .. " " .. glow.Color:ToHex()
