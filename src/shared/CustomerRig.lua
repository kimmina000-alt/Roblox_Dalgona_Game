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
		Mochi = { -- tools/blender/npc_customers.py (레퍼런스/NPC.glb, 2026-11-28)
			label = "설기",
			height = 4.000,
			mouth = Vector3.new(-0.000, 2.415, -0.808),
			hand = Vector3.new(1.161, 0.844, 0.019),
			parts = {
				Head = { center = Vector3.new(-0.005, 2.907, 0.014), size = Vector3.new(1.607, 2.187, 1.544), joint = Vector3.new(-0.000, 1.988, 0.000) },
				Body = { center = Vector3.new(-0.013, 1.220, 0.031), size = Vector3.new(1.430, 1.414, 1.358), joint = Vector3.new(-0.000, 0.884, 0.000) },
				ArmL = { center = Vector3.new(-0.725, 1.247, 0.041), size = Vector3.new(0.947, 0.848, 0.480), joint = Vector3.new(-0.374, 1.677, 0.041) },
				ArmR = { center = Vector3.new(0.684, 1.241, 0.071), size = Vector3.new(0.998, 0.873, 0.520), joint = Vector3.new(0.349, 1.673, 0.071) },
				LegL = { center = Vector3.new(-0.297, 0.515, 0.013), size = Vector3.new(0.489, 1.013, 0.559), joint = Vector3.new(-0.303, 0.900, 0.019) },
				LegR = { center = Vector3.new(0.285, 0.520, 0.000), size = Vector3.new(0.512, 1.040, 0.609), joint = Vector3.new(0.286, 0.915, -0.017) },
			},
		},
		Godeungeo = { -- tools/blender/npc_customers.py (레퍼런스/NPC.glb, 2026-11-28)
			label = "고등어 아저씨",
			height = 3.800,
			mouth = Vector3.new(-0.000, 2.652, -0.869),
			hand = Vector3.new(1.265, 1.230, 0.170),
			parts = {
				Head = { center = Vector3.new(-0.000, 3.008, -0.107), size = Vector3.new(1.793, 1.584, 1.500), joint = Vector3.new(-0.000, 2.343, 0.000) },
				Body = { center = Vector3.new(-0.000, 1.581, 0.226), size = Vector3.new(1.550, 1.662, 1.796), joint = Vector3.new(-0.000, 1.186, 0.000) },
				ArmL = { center = Vector3.new(-0.777, 1.716, 0.114), size = Vector3.new(1.093, 1.007, 0.573), joint = Vector3.new(-0.402, 2.196, 0.114) },
				ArmR = { center = Vector3.new(0.795, 1.700, 0.114), size = Vector3.new(1.057, 0.975, 0.573), joint = Vector3.new(0.402, 2.196, 0.114) },
				LegL = { center = Vector3.new(-0.393, 0.698, -0.000), size = Vector3.new(0.765, 1.396, 1.055), joint = Vector3.new(-0.356, 1.228, 0.027) },
				LegR = { center = Vector3.new(0.393, 0.682, -0.000), size = Vector3.new(0.765, 1.365, 1.055), joint = Vector3.new(0.356, 1.201, 0.027) },
			},
		},
		Dotori = { -- tools/blender/npc_retopo.py (레퍼런스/npc/다람쥐.glb, 사용자 리토폴로지 2026-11-29)
			label = "도토리",
			height = 3.700,
			mouth = Vector3.new(-0.000, 2.360, -0.903),
			hand = Vector3.new(1.068, 1.273, -0.025),
			parts = {
				Head = { center = Vector3.new(-0.000, 2.776, -0.223), size = Vector3.new(1.435, 1.848, 1.486), joint = Vector3.new(-0.000, 2.000, 0.000) },
				Body = { center = Vector3.new(0.001, 1.735, 0.882), size = Vector3.new(1.195, 2.318, 3.087), joint = Vector3.new(-0.000, 0.882, 0.000) },
				ArmL = { center = Vector3.new(-0.694, 1.539, -0.019), size = Vector3.new(0.766, 0.721, 0.360), joint = Vector3.new(-0.350, 1.720, -0.019) },
				ArmR = { center = Vector3.new(0.714, 1.571, -0.014), size = Vector3.new(0.723, 0.674, 0.352), joint = Vector3.new(0.352, 1.739, -0.014) },
				LegL = { center = Vector3.new(-0.311, 0.521, 0.000), size = Vector3.new(0.362, 1.035, 0.396), joint = Vector3.new(-0.287, 0.914, 0.018) },
				LegR = { center = Vector3.new(0.309, 0.518, -0.001), size = Vector3.new(0.362, 1.028, 0.390), joint = Vector3.new(0.302, 0.908, 0.020) },
			},
		},
		Owl = { -- tools/blender/npc_customers.py (레퍼런스/NPC.glb, 2026-11-28)
			label = "부엉이",
			height = 3.800,
			mouth = Vector3.new(-0.000, 2.437, -0.862),
			hand = Vector3.new(1.424, 1.449, -0.604),
			parts = {
				Head = { center = Vector3.new(0.030, 2.670, -0.001), size = Vector3.new(1.709, 2.261, 1.623), joint = Vector3.new(-0.000, 2.070, 0.000) },
				Body = { center = Vector3.new(0.003, 1.168, 0.074), size = Vector3.new(2.551, 1.873, 1.713), joint = Vector3.new(-0.000, 0.457, 0.000) },
				ArmL = { center = Vector3.new(-0.920, 1.319, 0.047), size = Vector3.new(1.209, 0.729, 0.893), joint = Vector3.new(-0.447, 1.501, 0.047) },
				ArmR = { center = Vector3.new(0.878, 1.322, -0.073), size = Vector3.new(1.111, 0.832, 1.093), joint = Vector3.new(0.452, 1.530, -0.073) },
				LegL = { center = Vector3.new(-0.440, 0.254, 0.009), size = Vector3.new(0.477, 0.505, 0.665), joint = Vector3.new(-0.346, 0.446, 0.025) },
				LegR = { center = Vector3.new(0.433, 0.269, -0.007), size = Vector3.new(0.491, 0.538, 0.669), joint = Vector3.new(0.329, 0.473, 0.030) },
			},
		},
		Pongpong = { -- tools/blender/npc_customers.py (레퍼런스/NPC.glb, 2026-11-28)
			label = "퐁퐁이",
			height = 3.300,
			mouth = Vector3.new(-0.000, 2.098, -0.851),
			hand = Vector3.new(1.055, 0.794, -0.286),
			parts = {
				Head = { center = Vector3.new(-0.000, 2.471, 0.094), size = Vector3.new(1.878, 1.658, 1.954), joint = Vector3.new(-0.000, 1.775, 0.000) },
				Body = { center = Vector3.new(-0.000, 1.028, 0.088), size = Vector3.new(1.539, 1.358, 1.490), joint = Vector3.new(-0.000, 0.627, 0.000) },
				ArmL = { center = Vector3.new(-0.694, 1.101, -0.163), size = Vector3.new(0.774, 0.681, 0.478), joint = Vector3.new(-0.424, 1.476, -0.163) },
				ArmR = { center = Vector3.new(0.696, 1.093, -0.075), size = Vector3.new(0.772, 0.665, 0.654), joint = Vector3.new(0.424, 1.476, -0.075) },
				LegL = { center = Vector3.new(-0.291, 0.369, 0.000), size = Vector3.new(0.274, 0.738, 0.430), joint = Vector3.new(-0.252, 0.649, 0.112) },
				LegR = { center = Vector3.new(0.291, 0.361, 0.000), size = Vector3.new(0.274, 0.722, 0.430), joint = Vector3.new(0.252, 0.635, 0.112) },
			},
		},
	},
}
