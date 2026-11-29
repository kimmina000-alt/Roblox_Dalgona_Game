# 디저트 바 (묶음 1204, 사용자 확정: 가구 상점 "디저트 바" Lv8, 첫 메뉴 달고나 라테)
#   모양 = 지금 가구 카운터(Furniture.counter = store 1128.glb의 Cube.058, 13.1 × 3.7 × 높이 2.37) 위에 소품만 얹음:
#     우유 통(레트로 우유 깡통) · 커피 통(구리 뚜껑 통 + 숟가락) · 달고나 라테 유리컵 3잔(나무 쟁반) · 달고나 조각 사탕병 · 작은 "디저트" 세움 간판
#   + 1209: 카운터에 아이스크림 통·콘 꽂이·토스터, 미니게임 메시 IceTub·IceScoop·IceCone·IceBall·ToastBread(_Crumb·_Crust)·ButterPat·Toaster (x +20~34)
#   + 라테 미니게임 화면용 메시 (제작 화면 세션 Making/Latte.lua, Studio ReplicatedStorage.Assets.Dessert): 빈 유리컵 Latte_Glass, 층 Latte_Coffee / Latte_Milk / Latte_Foam, 우유 주전자 MilkJug(주둥이 Roblox +X)
# 그림체 = cozy_kit (팔레트 한 장). 카운터 메시는 사용자 것 그대로 (Studio에서 Material Wood (165,104,62)로, 텍스처 지움).
# 좌표: 카운터 바닥 가운데 = 원점, 판자 장식 앞면 = Blender -Y (Roblox -Z). 미니게임 메시는 x +12부터 따로 (각자 바닥 가운데 원점 기준 위치는 parts.txt).
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/dessert_bar.py -- "<store 1128.glb>" <출력 폴더>
# 결과: dalgona_dessert_bar.glb, dalgona_dessert_bar_parts.txt, dalgona_dessert_bar_<bar|latte>.png

import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cozy_kit import P, arc_tube, ball, box, cyl, finish, flat_shape, lathe, part, poly_pts, preview, rot, star_pts, text  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = argv[0], os.path.abspath(argv[1])
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)

WOOD = (198, 144, 98)
WOOD_D = (146, 98, 62)
WOOD_L = (222, 176, 122)
CREAM = (246, 234, 212)
WHITE = (250, 248, 242)
MINT = (170, 214, 196)
PINK = (246, 178, 196)
BUTTER = (246, 214, 140)
COPPER = (204, 138, 96)
COPPER_D = (172, 110, 74)
CHOCO = (110, 70, 48)
COFFEE = (120, 78, 52)
MILK = (250, 244, 232)
FOAM = (230, 176, 104)        # 달고나 거품 (금빛)
FOAM_D = (196, 134, 70)
GLASS = (220, 236, 238)
DALGONA = (226, 172, 98)
STEEL = (214, 214, 210)

# ── 카운터 (사용자 메시 그대로, 바닥 가운데로 옮김) ──
src = bpy.data.objects["Cube.058"]
cbm = bmesh.new()
cbm.from_mesh(src.data)
cbm.transform(src.matrix_world)
xs = [v.co.x for v in cbm.verts]
ys = [v.co.y for v in cbm.verts]
zs = [v.co.z for v in cbm.verts]
off = Vector(((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, min(zs)))
for v in cbm.verts:
    v.co -= off
CW, CD, CH = max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs)
counter = part("DessertBar_Counter", f"카운터 = 사용자 Furniture.counter 메시 그대로 ({CW:.2f} × {CH:.2f} × {CD:.2f}). Studio에서 Material Wood (165,104,62), 텍스처 지움. 충돌 켬")
tmp = bpy.data.meshes.new("c")
cbm.to_mesh(tmp)
cbm.free()
counter.bm.from_mesh(tmp)
counter.paint(WOOD_D)
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o, do_unlink=True)

T = CH                           # 카운터 윗면 높이
props = part("DessertBar_Props", "카운터 위 소품 (우유 통·커피 통·쟁반·사탕병 뚜껑·간판·라테 속). 충돌 끔")
glass = part("DessertBar_Glass", "유리 (라테 컵 3·사탕병) — Glass, Transparency 0.5, 충돌 끔")

# 우유 통 (레트로 우유 깡통: 어깨 좁아지는 몸 + 목 + 뚜껑 + 민트 띠 + 손잡이)
mx, my = 4.6, 0.7
lathe(props, [(0, 0), (0.55, 0), (0.6, 0.06), (0.6, 0.95), (0.42, 1.25), (0.26, 1.35), (0.26, 1.55), (0.3, 1.58), (0, 1.6)], CREAM, seg=20, c=(mx, my, T))
lathe(props, [(0.605, 0.4), (0.612, 0.4), (0.612, 0.58), (0.605, 0.58)], MINT, seg=20, c=(mx, my, T))
lathe(props, [(0, 1.55), (0.32, 1.55), (0.33, 1.62), (0.22, 1.7), (0, 1.72)], STEEL, seg=16, c=(mx, my, T))
for sx in (-1, 1):
    arc_tube(props, [(mx + sx * 0.42, my, T + 1.2), (mx + sx * 0.62, my, T + 1.32), (mx + sx * 0.66, my, T + 1.1)], 0.04, STEEL, seg=6)
flat_shape(props, (mx, my - 0.61, T + 0.75), poly_pts(0.16, 16), 0.02, PINK, m=rot(x=90))     # 앞 작은 하트 자리 동그라미

# 커피 통 (구리 원통 + 뚜껑 + 손잡이 단추) + 나무 숟가락
kx, ky = 3.0, 0.8
lathe(props, [(0, 0), (0.42, 0), (0.45, 0.05), (0.45, 0.85), (0.42, 0.9), (0, 0.9)], COPPER, seg=18, c=(kx, ky, T))
lathe(props, [(0, 0.88), (0.47, 0.88), (0.47, 0.98), (0.3, 1.02), (0, 1.02)], COPPER_D, seg=18, c=(kx, ky, T))
ball(props, (kx, ky, T + 1.08), 0.08, CREAM, seg=(10, 6))
lathe(props, [(0.452, 0.35), (0.46, 0.35), (0.46, 0.55), (0.452, 0.55)], CREAM, seg=18, c=(kx, ky, T))
cyl(props, (kx + 0.55, ky - 0.3, T + 0.02), (kx + 1.2, ky - 0.5, T + 0.05), 0.04, 0.04, WOOD_L, seg=6)
ball(props, (kx + 0.5, ky - 0.28, T + 0.04), (0.12, 0.09, 0.04), WOOD_L, seg=(10, 6))


def latte(p, g, c, h=0.8, r=0.24):
    """달고나 라테 한 잔: 유리 컵(g) + 속 커피·우유·달고나 거품(p)."""
    x, y, z = c
    lathe(g, [(0, 0), (r * 0.85, 0), (r, 0.05), (r, h), (r * 0.94, h), (r * 0.94, 0.06), (0, 0.06)], GLASS, seg=16, c=(x, y, z))
    lathe(p, [(0, 0.06), (r * 0.9, 0.06), (r * 0.9, h * 0.35), (0, h * 0.35)], COFFEE, seg=14, c=(x, y, z))
    lathe(p, [(0, h * 0.35), (r * 0.9, h * 0.35), (r * 0.9, h * 0.75), (0, h * 0.75)], MILK, seg=14, c=(x, y, z))
    lathe(p, [(0, h * 0.75), (r * 0.9, h * 0.75), (r * 0.88, h * 0.9), (r * 0.5, h * 0.98), (0, h), ], FOAM, seg=14, c=(x, y, z))
    for k in range(3):   # 위에 달고나 조각
        a = k * 2.1
        box(p, (x + math.cos(a) * r * 0.4, y + math.sin(a) * r * 0.4, z + h + 0.02), (0.1, 0.08, 0.03), FOAM_D, bev=0, seg=1, m=rot(z=k * 40))


# 나무 쟁반 + 라테 3잔 (앞줄)
box(props, (0.0, -0.7, T + 0.04), (2.2, 0.9, 0.08), WOOD_L, bev=0.03, seg=1)
for k, x in enumerate((-0.65, 0.0, 0.65)):
    latte(props, glass, (x, -0.7, T + 0.08))
# 달고나 조각 사탕병 (유리 + 금빛 조각 + 나무 뚜껑)
jx, jy = -2.3, 0.4
lathe(glass, [(0.25, 0), (0.4, 0.02), (0.42, 0.1), (0.42, 0.8), (0.32, 0.9), (0.26, 0.95), (0, 0.95)], GLASS, seg=16, c=(jx, jy, T))
for k in range(9):
    a = k * 0.7
    rr = 0.12 + (k % 3) * 0.08
    box(props, (jx + math.cos(a) * rr, jy + math.sin(a) * rr, T + 0.12 + (k // 3) * 0.16), (0.2, 0.2, 0.05), DALGONA if k % 2 else FOAM_D, bev=0.02, seg=1, m=rot(x=20 * k, z=37 * k))
lathe(props, [(0, 0.93), (0.29, 0.93), (0.3, 1.02), (0, 1.04)], WOOD_D, seg=14, c=(jx, jy, T))
# "디저트" 세움 간판 (크림 판 + 분홍 테 + 글씨 + 라테 컵 그림), 앞(-Y)을 봄
sx_, sy_ = -4.8, -1.0
box(props, (sx_, sy_ + 0.25, T + 0.04), (1.8, 0.55, 0.08), WOOD_D, bev=0.03, seg=1)                     # 받침
box(props, (sx_, sy_, T + 0.62), (1.7, 0.1, 1.05), PINK, bev=0.06, seg=2, m=rot(x=-8))                    # 테
box(props, (sx_, sy_ - 0.06, T + 0.62), (1.5, 0.06, 0.85), CREAM, bev=0.03, seg=1, m=rot(x=-8))
text(props, "디저트", (sx_ + 0.15, sy_ - 0.11, T + 0.6), 0.42, 0.03, CHOCO, m=rot(x=82))
flat_shape(props, (sx_ - 0.52, sy_ - 0.11, T + 0.6), [(-0.12, -0.18), (0.12, -0.18), (0.15, 0.15), (-0.15, 0.15)], 0.03, FOAM, m=rot(x=82))  # 컵 그림
box(props, (sx_ - 0.36, sy_ + 0.05, T + 0.3), (0.06, 0.4, 0.06), WOOD_D, bev=0, seg=1, m=rot(x=30))        # 뒤 받침대
box(props, (sx_ + 0.36, sy_ + 0.05, T + 0.3), (0.06, 0.4, 0.06), WOOD_D, bev=0, seg=1, m=rot(x=30))

# ── 묶음 1209 (사용자: 디저트 바에 아이스크림·토스트): 카운터 위 아이스크림 통 · 콘 꽂이 · 작은 토스터 ──
VANILLA = (250, 240, 210)
STRAW = (246, 178, 196)
CHOCO_I = (150, 100, 70)
MINT_I = (186, 226, 204)
WAFFLE = (222, 170, 100)
WAFFLE_D = (190, 136, 72)
TOAST = (226, 176, 104)
CRUST = (176, 116, 64)
BUTTER_C = (250, 228, 150)


def tub(p, c, r, h, scoops=True):
    """아이스크림 통 (크림 통 + 민트 띠) + 위에 퍼 놓은 맛 3가지."""
    x, y, z = c
    lathe(p, [(0, 0), (r * 0.92, 0), (r, 0.08), (r, h), (r * 0.95, h), (r * 0.95, h * 0.9), (0, h * 0.9)], WHITE, seg=20, c=(x, y, z))
    lathe(p, [(r + 0.005, h * 0.35), (r + 0.015, h * 0.35), (r + 0.015, h * 0.55), (r + 0.005, h * 0.55)], MINT, seg=20, c=(x, y, z))
    if scoops:
        for k, col in enumerate((VANILLA, STRAW, CHOCO_I)):
            a = math.radians(90 + k * 120)
            ball(p, (x + math.cos(a) * r * 0.45, y + math.sin(a) * r * 0.45, z + h * 0.9), (r * 0.42, r * 0.42, r * 0.28), col, seg=(12, 8))


def cone(p, c, h, r, scoop=None):
    """와플 콘 (아래 뾰족, 격자 줄) + 맛 한 덩이."""
    x, y, z = c
    lathe(p, [(0, 0), (r * 0.15, h * 0.05), (r, h), (r * 1.05, h * 1.02), (0, h * 1.02)], WAFFLE, seg=12, c=(x, y, z))
    for k in range(3):
        zz = h * (0.35 + k * 0.22)
        rr = r * (0.35 + k * 0.22) + 0.005
        lathe(p, [(rr, zz), (rr + 0.01, zz), (rr + 0.01, zz + 0.02), (rr, zz + 0.02)], WAFFLE_D, seg=12, c=(x, y, z))
    if scoop:
        ball(p, (x, y, z + h * 1.02 + r * 0.7), r * 1.05, scoop, seg=(14, 10))


tub(props, (1.5, 0.85, T), 0.55, 0.7)                                       # 아이스크림 통 (뒷줄)
box(props, (-1.0, 0.95, T + 0.2), (1.4, 0.5, 0.4), WOOD_L, bev=0.05, seg=2)   # 콘 꽂이 (구멍 셋 받침)
for k, col in enumerate((STRAW, MINT_I, VANILLA)):
    cone(props, (-1.45 + k * 0.45, 0.95, T + 0.12), 0.55, 0.13, scoop=col)
# 작은 토스터 (크림 몸 + 분홍 띠 + 레버) + 위로 튀어나온 식빵 두 장
TX_, TY_ = 5.95, -0.75
box(props, (TX_, TY_, T + 0.4), (0.85, 0.55, 0.8), CREAM, bev=0.18, seg=3)
box(props, (TX_, TY_ - 0.28, T + 0.35), (0.86, 0.02, 0.12), PINK, bev=0, seg=1)
box(props, (TX_ + 0.44, TY_, T + 0.55), (0.06, 0.12, 0.2), CHOCO, bev=0.02, seg=1)
for dy in (-0.11, 0.11):
    box(props, (TX_, TY_ + dy, T + 0.85), (0.6, 0.06, 0.4), TOAST, bev=0.08, seg=2)

# ── 라테 미니게임 메시 (따로, x +12부터) ──
LX = 12.0
LH, LR = 2.0, 0.6                  # 미니게임 컵은 크게 (화면 가까이 봄): 높이 2.0, 반지름 0.6
g = part("Latte_Glass", f"미니게임 빈 유리컵 (높이 {LH}, 안 반지름 {LR * 0.94:.2f}, 바닥 두께 0.12). Glass Transparency 0.5. 원점 = 컵 바닥 가운데 (x {LX})")
lathe(g, [(0, 0), (LR * 0.88, 0), (LR, 0.08), (LR, LH), (LR * 0.94, LH), (LR * 0.94, 0.12), (0, 0.12)], GLASS, seg=28, c=(LX, 0, 0))
for nm, col, note in (("Latte_Coffee", COFFEE, "커피 층"), ("Latte_Milk", MILK, "우유 층"), ("Latte_Foam", FOAM, "달고나 거품 층 (윗면 볼록)")):
    p = part(nm, f"미니게임 {note}: 높이 1의 원기둥(반지름 {LR * 0.92:.2f}), 바닥 = 컵 바닥 안(0.12). 코드가 Size.Y를 늘려 채움")
    if nm == "Latte_Foam":
        lathe(p, [(0, 0), (LR * 0.92, 0), (LR * 0.92, 0.8), (LR * 0.6, 0.97), (0, 1.0)], col, seg=24, c=(LX, 0, 0.12))
    else:
        lathe(p, [(0, 0), (LR * 0.92, 0), (LR * 0.92, 1.0), (0, 1.0)], col, seg=24, c=(LX, 0, 0.12))
j = part("MilkJug", "미니게임 우유 주전자 (스테인리스 + 크림 띠, 주둥이 = Roblox +X 쪽, 손잡이 -X). 원점 = 바닥 가운데 (Blender x 16). 붓기 = 주둥이 쪽으로 기울임")
JX = 16.0
lathe(j, [(0, 0), (0.5, 0), (0.55, 0.06), (0.58, 0.7), (0.5, 1.2), (0.48, 1.4), (0.52, 1.45), (0.5, 1.47), (0.44, 1.42), (0.44, 1.2), (0.52, 0.7), (0.48, 0.1), (0, 0.1)], STEEL, seg=24, c=(JX, 0, 0))
lathe(j, [(0.585, 0.45), (0.595, 0.45), (0.595, 0.62), (0.585, 0.62)], CREAM, seg=24, c=(JX, 0, 0))
flat_shape(j, (JX - 0.48, 0, 1.36), [(0, -0.16), (-0.32, 0), (0, 0.16)], 0.06, STEEL, m=rot(y=12))       # 주둥이 (Blender -X = Roblox +X, 제작 화면 Latte.lua)
arc_tube(j, [(JX + 0.5, 0, 1.25), (JX + 0.85, 0, 1.15), (JX + 0.9, 0, 0.75), (JX + 0.58, 0, 0.45)], 0.07, STEEL, seg=8)  # 손잡이 (Roblox -X)


# ── 아이스크림·토스트 미니게임 메시 (묶음 1209, 제작 화면 세션, ReplicatedStorage.Assets.Dessert) — x +20부터 ──
#   색을 바꿔 쓰는 부품(IceBall·ToastBread_Crumb)은 흰 칸으로 칠해 둠: 코드가 TextureID = "" 로 지우고 Color로 맛·굽기 색을 넣음
IX = 20.0
t_ = part("IceTub", "미니게임 아이스크림 통 (지름 2.4, 높이 1.4, 안쪽 아이스크림 윗면 높이 1.26). 원점 = 바닥 가운데 (Blender x 20)")
lathe(t_, [(0, 0), (1.1, 0), (1.2, 0.1), (1.2, 1.4), (1.12, 1.4), (1.12, 1.3), (0, 1.3)], WHITE, seg=28, c=(IX, 0, 0))
lathe(t_, [(1.205, 0.5), (1.22, 0.5), (1.22, 0.8), (1.205, 0.8)], MINT, seg=28, c=(IX, 0, 0))
lathe(t_, [(0, 1.24), (1.1, 1.24), (0.9, 1.3), (0.5, 1.34), (0, 1.36)], VANILLA, seg=24, c=(IX, 0, 0))   # 통 속 아이스크림 (퍼 간 자국 없는 기본)
sc = part("IceScoop", "미니게임 스쿱 (머리 반구 지름 0.6, 손잡이 = Roblox +Z 쪽, 제작 화면 Latte·Dessert 코드). Studio에서 PivotOffset으로 피벗 = 머리 가운데 (MeshPart 가운데에서 Roblox -Z 약 0.75)")
SX = 23.0
lathe(sc, [(0, -0.3), (0.28, -0.22), (0.3, 0), (0.27, 0.02), (0.25, -0.18), (0, -0.25)], STEEL, seg=18, c=(SX, 0, 0.3))
cyl(sc, (SX, 0.3, 0.32), (SX, 1.5, 0.5), 0.07, 0.07, STEEL, seg=10)          # 손잡이: Blender +Y = Roblox +Z
cyl(sc, (SX, 1.0, 0.43), (SX, 1.7, 0.53), 0.11, 0.12, PINK, seg=12)
cn = part("IceCone", "미니게임 와플 콘 (높이 1.6, 위 반지름 0.4). 원점 = 콘 뾰족한 아래 끝 (Blender x 25)")
cone(cn, (25.0, 0, 0), 1.6, 0.38)
bl = part("IceBall", "미니게임 아이스크림 한 덩이 (지름 0.85). 흰 칸 → 코드가 TextureID 지우고 Color로 맛 색. 원점 = 가운데 (Blender x 26.5)")
ball(bl, (26.5, 0, 0.45), 0.42, WHITE, seg=(18, 12))
for k in range(8):   # 아래 테두리 울퉁불퉁 (퍼 낸 모양)
    a = math.radians(k * 45)
    ball(bl, (26.5 + math.cos(a) * 0.36, math.sin(a) * 0.36, 0.2), 0.12, WHITE, seg=(8, 6))
# 식빵 ToastBread: 속(ToastBread_Crumb, 색 바꿈) + 테두리(ToastBread_Crust)
BX = 29.0
tc = part("ToastBread_Crumb", "미니게임 식빵 속 (Studio Model ToastBread 안, 피벗 = 아래 가운데) (앞뒤 넓은 면, 1.7 × 1.8 × 0.22). 흰 칸 → 코드가 Color로 굽기 단계 색. 원점 = 빵 가운데 (Blender x 29)")
crumb_pts = [(-0.8, -0.85), (0.8, -0.85), (0.8, 0.45), (0.65, 0.75), (0.3, 0.9), (-0.3, 0.9), (-0.65, 0.75), (-0.8, 0.45)]
flat_shape(tc, (BX, 0.11, 0.9), crumb_pts, 0.22, WHITE, m=rot(x=90))
tr = part("ToastBread_Crust", "미니게임 식빵 테두리 (갈색, 이름에 Crust → 코드가 색 그대로 둠). ToastBread_Crumb와 같은 자리")
outer = [(x * 1.08, y * 1.06 + (0.02 if y > 0 else -0.03)) for x, y in crumb_pts]
flat_shape(tr, (BX, 0.1, 0.9), outer, 0.2, CRUST, m=rot(x=90))
bt = part("ButterPat", "미니게임 버터 한 조각 (0.6 × 0.25 × 0.4). 원점 = 가운데 (Blender x 31)")
box(bt, (31.0, 0, 0.13), (0.6, 0.4, 0.25), BUTTER_C, bev=0.06, seg=2)
ts = part("Toaster", "미니게임 토스터 (크림 몸 2.6 × 1.8 × 1.6, 위 빵 구멍 둘(앞뒤 줄), 오른쪽 레버). 구멍 가운데 x = ±0, y = ∓0.3, 윗면 높이 1.8. 원점 = 바닥 가운데 (Blender x 34)")
OX = 34.0
box(ts, (OX, 0, 0.9), (2.6, 1.6, 1.8), CREAM, bev=0.4, seg=3)
box(ts, (OX, -0.81, 0.75), (2.62, 0.02, 0.25), PINK, bev=0, seg=1)
for dy in (-0.3, 0.3):
    box(ts, (OX, dy, 1.79), (1.9, 0.26, 0.04), CHOCO, bev=0, seg=1)       # 빵 구멍 (짙은 판)
box(ts, (OX + 1.33, 0, 1.2), (0.12, 0.3, 0.22), CHOCO, bev=0.04, seg=1)    # 레버
cyl(ts, (OX - 0.7, -0.81, 0.4), (OX - 0.7, -0.9, 0.4), 0.14, 0.14, BUTTER, seg=12)   # 굽기 다이얼
for sx in (-1, 1):
    for sy in (-1, 1):
        cyl(ts, (OX + sx * 1.0, sy * 0.6, 0), (OX + sx * 1.0, sy * 0.6, 0.08), 0.12, 0.1, CHOCO, seg=8)

base = "dalgona_dessert_bar"
objs = finish(OUT, base, f"# {base} — tools/blender/dessert_bar.py. 디저트 바: 원점 = 카운터 바닥 가운데, 앞 = Roblox -Z (카운터 판자 면). 미니게임 메시는 x +12~16 (Roblox -12~-16)")
preview(OUT, base, objs, {"bar": ((5, -12, 7), (0, 0, 2.6), 32), "latte": ((14, -7, 3), (14, 0, 0.9), 32),
                               "icetoast": ((27, -13, 5), (27, 0, 0.8), 32)}, glass_suffix=("_Glass",), res=(1300, 750))
print(f"[{base}] done")
