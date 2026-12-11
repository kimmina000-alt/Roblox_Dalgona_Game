-- 자동 생성: tools/blender/customers.py (손으로 고치지 말 것)
-- 손님 NPC 7종 리그. 좌표 = 손님 Root 기준 (Root = 두 발 가운데 바닥, 앞 = -Z, 오른쪽 = +X), 단위 stud.
-- parts[이름] = { center = 서 있을 때 부품(MeshPart) 가운데, size = 메시 크기, joint = 돌리는 관절 점 }
--   부품 CFrame = root * CFrame.new(joint) * 회전 * CFrame.new(center - joint)
--   Head = 목, Body = 엉덩이 가운데, ArmL/ArmR = 어깨, LegL/LegR = 엉덩이 관절.
-- 메시는 Studio ServerStorage.Assets.Customers.Customer_<id> 안 <id>_<부품> (dalgona_customers.glb).
-- mouth = 입 앞 (먹기 연출), hand = 오른손(ArmR 끝) 가운데, height = 키.

return {
	order = { "Ppogeuli", "Kkuldanji", "Mochi", "Godeungeo", "Dotori", "Owl", "Pongpong" },
	types = {
		Ppogeuli = { -- tools/blender/npc_retopo.py (레퍼런스/npc/강아지.glb, 사용자 리토폴로지 2026-11-29)
			label = "뽀글이",
			height = 3.700,
			mouth = Vector3.new(-0.000, 2.389, -0.885),
			hand = Vector3.new(1.330, 1.062, 0.227),
			parts = {
				Head = { center = Vector3.new(-0.007, 2.796, -0.052), size = Vector3.new(2.125, 1.809, 1.585), joint = Vector3.new(-0.000, 2.036, 0.000) },
				Body = { center = Vector3.new(-0.014, 1.270, -0.032), size = Vector3.new(1.356, 1.535, 1.296), joint = Vector3.new(-0.000, 0.736, 0.000) },
				ArmL = { center = Vector3.new(-0.852, 1.488, -0.133), size = Vector3.new(0.908, 0.894, 0.675), joint = Vector3.new(-0.398, 1.711, -0.133) },
				ArmR = { center = Vector3.new(0.850, 1.491, 0.157), size = Vector3.new(1.005, 0.923, 0.556), joint = Vector3.new(0.370, 1.722, 0.157) },
				LegL = { center = Vector3.new(-0.306, 0.422, -0.058), size = Vector3.new(0.550, 0.809, 0.613), joint = Vector3.new(-0.281, 0.729, -0.030) },
				LegR = { center = Vector3.new(0.323, 0.434, 0.028), size = Vector3.new(0.517, 0.863, 0.680), joint = Vector3.new(0.326, 0.762, 0.033) },
			},
		},
		Kkuldanji = { -- tools/blender/npc_retopo.py (레퍼런스/npc/곰.glb, 사용자 리토폴로지 2026-11-29)
			label = "꿀단지",
			height = 3.800,
			mouth = Vector3.new(-0.000, 2.296, -0.972),
			hand = Vector3.new(1.193, 0.988, -0.040),
			parts = {
				Head = { center = Vector3.new(-0.000, 2.763, -0.152), size = Vector3.new(1.941, 2.075, 1.540), joint = Vector3.new(-0.000, 1.891, 0.000) },
				Body = { center = Vector3.new(-0.004, 1.210, 0.000), size = Vector3.new(1.343, 1.310, 1.375), joint = Vector3.new(-0.000, 0.807, 0.000) },
				ArmL = { center = Vector3.new(-0.845, 1.353, -0.125), size = Vector3.new(0.755, 0.750, 0.568), joint = Vector3.new(-0.493, 1.541, -0.125) },
				ArmR = { center = Vector3.new(0.850, 1.340, -0.020), size = Vector3.new(0.731, 0.780, 0.470), joint = Vector3.new(0.485, 1.534, -0.020) },
				LegL = { center = Vector3.new(-0.352, 0.485, -0.026), size = Vector3.new(0.492, 0.928, 0.618), joint = Vector3.new(-0.439, 0.838, -0.001) },
				LegR = { center = Vector3.new(0.298, 0.472, 0.000), size = Vector3.new(0.601, 0.944, 0.679), joint = Vector3.new(0.331, 0.831, -0.021) },
			},
		},
		Mochi = { -- tools/blender/npc_retopo.py (레퍼런스/npc/토끼.glb, 사용자 리토폴로지 2026-11-29)
			label = "설기",
			height = 4.000,
			mouth = Vector3.new(-0.000, 2.415, -0.808),
			hand = Vector3.new(1.072, 1.227, 0.032),
			parts = {
				Head = { center = Vector3.new(-0.005, 2.907, 0.014), size = Vector3.new(1.607, 2.187, 1.544), joint = Vector3.new(-0.000, 1.988, 0.000) },
				Body = { center = Vector3.new(-0.014, 1.211, 0.030), size = Vector3.new(1.403, 1.392, 1.344), joint = Vector3.new(-0.000, 0.884, 0.000) },
				ArmL = { center = Vector3.new(-0.691, 1.471, 0.042), size = Vector3.new(0.817, 0.712, 0.457), joint = Vector3.new(-0.343, 1.649, 0.042) },
				ArmR = { center = Vector3.new(0.698, 1.508, 0.040), size = Vector3.new(0.767, 0.681, 0.429), joint = Vector3.new(0.314, 1.678, 0.040) },
				LegL = { center = Vector3.new(-0.297, 0.515, 0.013), size = Vector3.new(0.489, 1.013, 0.559), joint = Vector3.new(-0.320, 0.900, 0.016) },
				LegR = { center = Vector3.new(0.285, 0.520, 0.000), size = Vector3.new(0.512, 1.040, 0.609), joint = Vector3.new(0.285, 0.915, -0.014) },
			},
		},
		Godeungeo = { -- tools/blender/npc_retopo.py (레퍼런스/npc/고양이.glb, 사용자 리토폴로지 2026-11-29)
			label = "고등어 아저씨",
			height = 3.800,
			mouth = Vector3.new(-0.000, 2.652, -0.869),
			hand = Vector3.new(1.302, 1.483, 0.152),
			parts = {
				Head = { center = Vector3.new(-0.000, 3.008, -0.107), size = Vector3.new(1.793, 1.584, 1.500), joint = Vector3.new(-0.000, 2.343, 0.000) },
				Body = { center = Vector3.new(-0.000, 1.584, 0.220), size = Vector3.new(1.529, 1.650, 1.751), joint = Vector3.new(-0.000, 1.183, 0.000) },
				ArmL = { center = Vector3.new(-0.828, 1.851, 0.143), size = Vector3.new(0.976, 0.842, 0.452), joint = Vector3.new(-0.399, 2.061, 0.143) },
				ArmR = { center = Vector3.new(0.856, 1.839, 0.187), size = Vector3.new(0.915, 0.827, 0.367), joint = Vector3.new(0.399, 2.046, 0.187) },
				LegL = { center = Vector3.new(-0.387, 0.702, -0.016), size = Vector3.new(0.736, 1.380, 1.024), joint = Vector3.new(-0.330, 1.226, -0.012) },
				LegR = { center = Vector3.new(0.390, 0.685, -0.014), size = Vector3.new(0.736, 1.352, 1.028), joint = Vector3.new(0.330, 1.199, -0.017) },
			},
		},
		Dotori = { -- tools/blender/npc_retopo.py (레퍼런스/npc/다람쥐.glb, 사용자 리토폴로지 2026-11-29)
			label = "도토리",
			height = 3.700,
			mouth = Vector3.new(-0.000, 2.360, -0.903),
			hand = Vector3.new(1.068, 1.273, -0.025),
			parts = {
				Head = { center = Vector3.new(-0.000, 2.776, -0.223), size = Vector3.new(1.435, 1.848, 1.486), joint = Vector3.new(-0.000, 2.000, 0.000) },
				Body = { center = Vector3.new(-0.092, 1.735, 0.882), size = Vector3.new(1.381, 2.318, 3.087), joint = Vector3.new(-0.000, 0.882, 0.000) },
				ArmL = { center = Vector3.new(-0.694, 1.539, -0.019), size = Vector3.new(0.766, 0.721, 0.360), joint = Vector3.new(-0.350, 1.720, -0.019) },
				ArmR = { center = Vector3.new(0.714, 1.571, -0.014), size = Vector3.new(0.723, 0.674, 0.352), joint = Vector3.new(0.352, 1.739, -0.014) },
				LegL = { center = Vector3.new(-0.311, 0.521, 0.000), size = Vector3.new(0.362, 1.035, 0.396), joint = Vector3.new(-0.287, 0.914, 0.018) },
				LegR = { center = Vector3.new(0.309, 0.518, -0.001), size = Vector3.new(0.362, 1.028, 0.390), joint = Vector3.new(0.302, 0.908, 0.020) },
			},
		},
		Owl = { -- tools/blender/npc_retopo.py (레퍼런스/npc/부엉이.glb, 사용자 리토폴로지 2026-11-29)
			label = "부엉이",
			height = 3.800,
			mouth = Vector3.new(-0.000, 2.437, -0.862),
			hand = Vector3.new(1.411, 1.417, -0.595),
			parts = {
				Head = { center = Vector3.new(0.030, 2.852, -0.001), size = Vector3.new(1.709, 1.864, 1.623), joint = Vector3.new(-0.000, 2.070, 0.000) },
				Body = { center = Vector3.new(0.000, 1.180, 0.080), size = Vector3.new(2.541, 1.839, 1.690), joint = Vector3.new(-0.000, 0.451, 0.000) },
				ArmL = { center = Vector3.new(-1.023, 1.294, 0.005), size = Vector3.new(0.970, 0.680, 0.779), joint = Vector3.new(-0.538, 1.464, 0.005) },
				ArmR = { center = Vector3.new(0.911, 1.314, -0.074), size = Vector3.new(1.026, 0.793, 1.075), joint = Vector3.new(0.539, 1.512, -0.074) },
				LegL = { center = Vector3.new(-0.438, 0.255, 0.005), size = Vector3.new(0.471, 0.493, 0.643), joint = Vector3.new(-0.335, 0.442, 0.072) },
				LegR = { center = Vector3.new(0.444, 0.268, -0.004), size = Vector3.new(0.458, 0.526, 0.646), joint = Vector3.new(0.348, 0.468, 0.046) },
			},
		},
		Pongpong = { -- tools/blender/npc_retopo.py (레퍼런스/npc/병아리.glb, 사용자 리토폴로지 2026-11-29)
			label = "퐁퐁이",
			height = 3.300,
			mouth = Vector3.new(-0.000, 2.098, -0.851),
			hand = Vector3.new(1.051, 1.119, -0.297),
			parts = {
				Head = { center = Vector3.new(-0.000, 2.471, 0.094), size = Vector3.new(1.878, 1.658, 1.954), joint = Vector3.new(-0.000, 1.775, 0.000) },
				Body = { center = Vector3.new(-0.003, 1.035, 0.077), size = Vector3.new(1.487, 1.335, 1.475), joint = Vector3.new(-0.000, 0.627, 0.000) },
				ArmL = { center = Vector3.new(-0.737, 1.363, -0.164), size = Vector3.new(0.665, 0.592, 0.457), joint = Vector3.new(-0.451, 1.511, -0.164) },
				ArmR = { center = Vector3.new(0.760, 1.371, -0.110), size = Vector3.new(0.629, 0.576, 0.569), joint = Vector3.new(0.446, 1.515, -0.110) },
				LegL = { center = Vector3.new(-0.292, 0.373, -0.007), size = Vector3.new(0.247, 0.729, 0.416), joint = Vector3.new(-0.238, 0.650, 0.102) },
				LegR = { center = Vector3.new(0.292, 0.373, -0.007), size = Vector3.new(0.247, 0.729, 0.416), joint = Vector3.new(0.242, 0.627, 0.079) },
			},
		},
	},
}
