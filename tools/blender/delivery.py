# D47 대량 납품 3D (묶음 1201, 2026-11-29, 달고나 게임 세션 → 3D 세션)
#   ① 공장 뒷벽 롤 셔터: 가게 3D 공장동 '공장 뒤 셔터' 벽 가운데 트럭 문 DockDoor 10 × 10 (판매 세션 feat/delivery-1201)
#      가로 판 8장으로 나눔 → 코드가 아래 판부터 위로 올려 감는 것처럼 보이게 (Shutter_Slat01 = 맨 아래 … 08 = 맨 위).
#      위 감는 통 Shutter_Box · 양옆 레일 Shutter_Rails (움직이지 않음).
#   ② 파스텔 트럭: 민트 운전석 + 분홍 짐칸, 짐칸 양옆에 달고나 그림 + "달고나 골목" 글씨. 짐칸 뒷문 CargoDoor(위 경첩) · 바퀴 4개(Truck_Wheel_*) 따로.
#      짐칸 바닥 높이 2.6 = 출고장 롤러 윗면과 같음 → 상자가 롤러에서 짐칸으로 바로 미끄러짐.
#   ③ 납품 상자 (25개 들이): 골판지 + 테이프 + 앞면은 비움 (코드가 도안 스티커), 한 변 1.6.
#   ④ 출고장 롤러: 틀 + 롤러 묶음 (윗면 2.6, 상자는 -Y 쪽(앞 끝)으로 흘러감).
# 그림체 = cozy_kit (아늑한 가게 + 파스텔 사탕 공장). 원점·앞은 물건마다 아래 표, Blender (x,y,z) → Roblox (-x, z, y), 앞 = Blender -Y = Roblox -Z.
#   glb 하나에 넷을 x로 떨어뜨려 넣음 (셔터 x 0, 트럭 x 32, 상자 x 44, 롤러 x 52). 가져온 뒤 물건마다 따로 옮겨 정리.
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/delivery.py -- <출력 폴더(절대 경로)>
# 결과: dalgona_delivery.glb, dalgona_delivery_parts.txt, dalgona_delivery_<shutter|truck|box|roller>.png

import math
import os
import sys

import bpy
from mathutils import Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from cozy_kit import box, cyl, finish, flat_shape, lathe, part, poly_pts, preview, rot, star_pts, text  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(argv[0] if argv else ".")
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)

MINT = (170, 214, 196)
MINT_L = (204, 232, 220)
MINT_D = (130, 186, 166)
PINK = (246, 178, 196)
PINK_D = (226, 150, 170)
CREAM = (246, 234, 212)
BUTTER = (246, 214, 140)
CORAL = (226, 112, 96)
CHOCO = (110, 70, 48)
WHITE = (250, 248, 242)
GLASS = (200, 228, 236)
TIRE = (70, 64, 64)
IRON = (96, 90, 88)
DALGONA = (226, 172, 98)
DALGONA_D = (182, 126, 64)
KRAFT = (214, 180, 132)
KRAFT_D = (186, 150, 104)
TAPE = (240, 226, 186)
LAMP = (255, 236, 170)
RED_L = (240, 120, 110)

# 오른쪽(+X) 면·왼쪽(-X) 면에 글자를 똑바로 붙이는 회전 (글자 가로 → 보는 사람 오른쪽, 세로 → 위, 두께 → 바깥)
SIDE_PX = Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
SIDE_NX = Matrix(((0, 0, -1, 0), (-1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


# ───────── ① 롤 셔터 ─────────
def build_shutter(ox):
    W, H, N = 10.0, 10.0, 8   # 판매 세션 자리(feat/delivery-1201): 공장 뒤 셔터 벽 가운데 트럭 문 DockDoor 10 × 10
    sh = H / N
    for i in range(N):
        p = part(f"Shutter_Slat{i + 1:02d}", f"셔터 판 {i + 1}/{N} (01 = 맨 아래). 폭 {W} × 높이 {sh:.2f}. 올릴 때 아래 판부터 위 통 쪽으로 감기게 (코드)")
        z = (i + 0.5) * sh
        col = MINT if i % 2 == 0 else MINT_L
        box(p, (ox, 0, z), (W, 0.28, sh - 0.04), col, bev=0.1, seg=2)
        box(p, (ox, -0.16, z + sh * 0.3), (W - 0.4, 0.06, 0.12), MINT_D, bev=0, seg=1)   # 판 이음 홈
        if i == 0:   # 맨 아래 판: 크림 아래 막대 + 손잡이 2
            box(p, (ox, -0.05, 0.12), (W, 0.4, 0.24), CREAM, bev=0.08, seg=2)
            for sx in (-1, 1):
                box(p, (ox + sx * W * 0.25, -0.32, sh * 0.45), (0.9, 0.16, 0.2), BUTTER, bev=0.05, seg=2)
        if i == N // 2:  # 가운데 판: 큰 사탕 별 하나 (파스텔 사탕 공장 결)
            flat_shape(p, (ox, -0.15, z), star_pts(0.45), 0.05, BUTTER, m=rot(x=90))
    b = part("Shutter_Box", "위 감는 통 (크림 + 분홍 띠). 셔터 판이 이 안으로 말려 들어감. 충돌 켬")
    box(b, (ox, -0.3, H + 0.7), (W + 1.2, 1.4, 1.4), CREAM, bev=0.3, seg=3)
    box(b, (ox, -1.02, H + 0.7), (W + 0.8, 0.06, 0.35), PINK, bev=0, seg=1)
    r = part("Shutter_Rails", "양옆 레일 (버터색 쇠). 충돌 켬")
    for sx in (-1, 1):
        box(r, (ox + sx * (W / 2 + 0.25), -0.05, H / 2), (0.5, 0.6, H), BUTTER, bev=0.1, seg=2)
    return {"shutter": ((ox + 6, -16, 7), (ox, 0, 5), 35)}


# ───────── ② 트럭 ─────────
def build_truck(ox):
    L, Wd = 14.4, 6.4                # 판매 세션 자리: 길이 15 (범퍼 포함), 폭 7 안 (거울 포함)
    yf, yb = -L / 2, L / 2           # 앞(운전석) -Y, 뒤(짐칸 문) +Y
    cab0, cab1 = yf, yf + 5.0
    car0, car1 = cab1 + 0.3, yb
    FLOOR = 2.6                      # 짐칸 바닥 = 롤러 윗면
    TOP = 8.6
    body = part("Truck_Body", "트럭 몸: 민트 운전석·분홍 짐칸·밑판·범퍼·불빛·달고나 그림·'달고나 골목' 글씨 (양옆). 충돌 켬")
    glass = part("Truck_Glass", "트럭 유리 (앞·옆 창, Glass Transparency 0.4) — 충돌 끔")
    # 밑판·범퍼
    box(body, (ox, 0, 1.75), (Wd - 0.6, L - 0.6, 0.6), IRON, bev=0.1, seg=1)
    box(body, (ox, yf + 0.1, 1.5), (Wd + 0.1, 0.6, 0.8), CREAM, bev=0.25, seg=2)
    box(body, (ox, yb + 0.05, 1.7), (Wd + 0.1, 0.5, 0.6), CREAM, bev=0.2, seg=2)
    # 운전석 (민트, 둥글게) + 지붕 + 앞 그릴·불빛
    box(body, (ox, (cab0 + cab1) / 2, 3.2), (Wd, cab1 - cab0, 2.8), MINT, bev=0.6, seg=3)
    box(body, (ox, (cab0 + cab1) / 2 + 0.6, 5.5), (Wd - 0.3, cab1 - cab0 - 1.2, 2.2), MINT, bev=0.6, seg=3)
    box(body, (ox, cab0 - 0.02, 2.6), (3.2, 0.1, 1.0), CREAM, bev=0.08, seg=1)
    for k in range(3):
        box(body, (ox, cab0 - 0.08, 2.3 + k * 0.3), (2.8, 0.06, 0.1), MINT_D, bev=0, seg=1)
    for sx in (-1, 1):
        cyl(body, (ox + sx * 2.5, cab0 + 0.05, 2.7), (ox + sx * 2.5, cab0 - 0.12, 2.7), 0.5, 0.5, CREAM, seg=16)
        cyl(body, (ox + sx * 2.5, cab0 - 0.1, 2.7), (ox + sx * 2.5, cab0 - 0.18, 2.7), 0.38, 0.38, LAMP, seg=16)
        box(body, (ox + sx * (Wd / 2 + 0.25), cab0 + 1.4, 4.8), (0.12, 0.5, 0.7), CREAM, bev=0.05, seg=1)   # 거울
        cyl(body, (ox + sx * (Wd / 2 - 0.1), cab0 + 1.4, 4.8), (ox + sx * (Wd / 2 + 0.25), cab0 + 1.4, 4.8), 0.05, 0.05, IRON, seg=6)
    # 앞 유리 (기울임) + 옆 창
    box(glass, (ox, cab0 + 1.05, 5.45), (Wd - 1.2, 0.1, 1.7), GLASS, bev=0, seg=1, m=rot(x=-18))
    for sx in (-1, 1):
        box(glass, (ox + sx * (Wd / 2 - 0.1), (cab0 + cab1) / 2 + 0.5, 5.4), (0.1, 2.6, 1.5), GLASS, bev=0, seg=1)
        box(body, (ox + sx * (Wd / 2 + 0.03), (cab0 + cab1) / 2 - 0.2, 3.1), (0.06, 2.4, 1.6), MINT_D, bev=0, seg=1)  # 문 선
        box(body, (ox + sx * (Wd / 2 + 0.08), (cab0 + cab1) / 2 + 0.6, 3.6), (0.1, 0.5, 0.15), CREAM, bev=0.03, seg=1)  # 손잡이
    # 짐칸 (분홍 상자, 크림 띠, 위 둥근 모서리)
    cy = (car0 + car1) / 2
    box(body, (ox, cy, FLOOR - 0.15), (Wd, car1 - car0, 0.3), CREAM, bev=0.08, seg=1)
    box(body, (ox, cy - 0.1, (FLOOR + TOP) / 2), (Wd, car1 - car0 - 0.2, TOP - FLOOR), PINK, bev=0.45, seg=3)
    box(body, (ox, cy, TOP - 0.35), (Wd + 0.08, car1 - car0 - 0.3, 0.3), CREAM, bev=0.1, seg=2)
    box(body, (ox, cy, FLOOR + 0.5), (Wd + 0.08, car1 - car0 - 0.3, 0.3), CREAM, bev=0.1, seg=2)
    # 양옆 그림: 달고나(막대 꽂힌 금빛 원 + 별) + 글씨
    for side, M in ((1, SIDE_PX), (-1, SIDE_NX)):
        xo = ox + side * (Wd / 2 + 0.02)
        dy = car0 + 1.9                      # 달고나 그림은 앞쪽
        dz = (FLOOR + TOP) / 2 + 0.3
        def lay(off):  # 짐칸 옆면에서 바깥으로 off만큼 띄운 판 자리
            return Matrix.Translation((xo + side * off, dy, dz)) @ M
        flat_shape(body, (0, 0, 0), poly_pts(1.6, 24), 0.06, DALGONA_D, m=lay(0.0))
        flat_shape(body, (0, 0, 0), poly_pts(1.4, 24), 0.04, DALGONA, m=lay(0.06))
        flat_shape(body, (0, 0, 0), star_pts(0.75), 0.04, DALGONA_D, m=lay(0.1))
        cyl(body, (xo + side * 0.08, dy, dz - 1.5), (xo + side * 0.08, dy, dz - 2.6), 0.1, 0.1, CREAM, seg=6)
        tx = car0 + 6.3                      # 글씨는 뒤쪽
        text(body, "달고나 골목", (xo, tx, dz + 0.1), 1.05, 0.08, CHOCO, m=Matrix.Translation((0, 0, 0)) @ M.to_3x3().to_4x4())
    # 뒤 빨간 불 2
    for sx in (-1, 1):
        box(body, (ox + sx * (Wd / 2 - 0.5), yb + 0.33, 1.95), (0.6, 0.1, 0.35), RED_L, bev=0.05, seg=1)
    # 짐칸 뒷문 1장 CargoDoor (제작 화면 세션 연출 코드: 위 모서리가 경첩, 위로 약 100° 들어 올림)
    dh = TOP - FLOOR - 0.5
    d = part("CargoDoor", "짐칸 뒷문 한 장 (뒤 +Z 쪽). 경첩 = 문 위 모서리 (부품 표의 hinge), 위로 약 100° 들어 올려 엶")
    dw = Wd - 0.3
    dz0 = FLOOR + 0.25
    box(d, (ox, yb + 0.1, dz0 + dh / 2), (dw, 0.2, dh), PINK_D, bev=0.12, seg=2)
    box(d, (ox, yb + 0.22, dz0 + dh / 2), (dw - 0.7, 0.06, dh - 0.8), PINK, bev=0.05, seg=1)
    box(d, (ox, yb + 0.3, dz0 + 0.5), (1.6, 0.12, 0.18), CREAM, bev=0.04, seg=1)          # 아래 손잡이
    for k in range(3):                                                                    # 가로 보강대
        box(d, (ox, yb + 0.25, dz0 + 1.4 + k * 1.4), (dw - 0.8, 0.06, 0.12), PINK_D, bev=0, seg=1)
    flat_shape(d, (ox, yb + 0.26, dz0 + dh * 0.8), [(x * 0.5, y * 0.5) for x, y in star_pts(1)], 0.04, BUTTER, m=rot(x=-90))
    # 바퀴 4 (가운데 = 바퀴 축, 굴릴 때 Roblox X축으로 돌림)
    R, Tw = 1.3, 0.9
    for nm, wy in (("F", yf + 2.6), ("R", yb - 2.6)):
        for sname, sx in (("L", 1), ("R", -1)):
            w = part(f"Truck_Wheel_{nm}{sname}", "바퀴 (MeshPart 가운데 = 축). 달릴 때 Roblox X축으로 돌림")
            x = ox + sx * (Wd / 2 - Tw / 2 + 0.05)
            prof = [(0.0, -Tw / 2), (R * 0.8, -Tw / 2), (R, -Tw / 2 + 0.15), (R, Tw / 2 - 0.15), (R * 0.8, Tw / 2), (0.0, Tw / 2)]
            lathe(w, prof, TIRE, seg=16, c=(x, wy, R), m=rot(y=90))
            lathe(w, [(0, Tw / 2 + 0.01), (R * 0.5, Tw / 2 + 0.01), (R * 0.45, Tw / 2 + 0.06), (0, Tw / 2 + 0.06)], CREAM, seg=12, c=(x, wy, R), m=rot(y=90 if sx > 0 else -90))
    # 바퀴 덮개 (짐칸 밑)
    for wy in (yf + 2.6, yb - 2.6):
        for sx in (-1, 1):
            box(body, (ox + sx * (Wd / 2 - 0.45), wy, 2.75), (1.1, 3.2, 0.25), CREAM, bev=0.08, seg=1)
    return {"truck": ((ox + 16, -14, 9), (ox, 1, 4), 30), "truck_back": ((ox - 9, 22, 7), (ox, 6, 4), 30)}


# ───────── ③ 납품 상자 ─────────
def build_box(ox):
    S, Hh = 1.6, 1.2    # 제작 화면 세션: 한 변 약 1.6, 앞(-Z) 면은 코드가 도안 스티커를 붙이니 비워 둠
    b = part("DeliveryBox", "납품 상자 (25개 들이) 골판지 + 테이프. 앞(-Z) 면은 비움 (코드가 도안 스티커). Studio에서 피벗 = 가운데")
    box(b, (ox, 0, Hh / 2), (S, S, Hh), KRAFT, bev=0.05, seg=2)
    box(b, (ox, 0, Hh + 0.005), (S - 0.04, 0.03, 0.015), KRAFT_D, bev=0, seg=1)          # 뚜껑 이음
    box(b, (ox, 0, Hh + 0.012), (S + 0.02, 0.36, 0.02), TAPE, bev=0, seg=1)             # 위 테이프
    box(b, (ox, S / 2 + 0.01, Hh - 0.18), (0.36, 0.02, 0.36), TAPE, bev=0, seg=1)       # 뒤로 내려온 테이프 (앞은 비움)
    for sx in (-1, 1):                                                                  # 옆면 작은 별 도장
        flat_shape(b, (ox + sx * (S / 2 + 0.01), 0.35, 0.3), star_pts(0.12), 0.01, CHOCO, m=rot(y=90 * sx))
    st = part("DeliveryBox_Sticker", "앞(-Z)면 흰 스티커 판 0.9 × 0.7 (연출 코드가 도안 그림을 붙일 자리, 안 써도 됨). 충돌 끔")
    box(st, (ox, -S / 2 - 0.015, Hh * 0.47), (0.9, 0.02, 0.7), WHITE, bev=0, seg=1)
    return {"box": ((ox + 3.2, -4.5, 2.8), (ox, 0, 0.6), 35)}


# ───────── ④ 출고장 롤러 ─────────
def build_roller(ox):
    Ln, Wd, TOPZ = 12.0, 3.6, 2.6   # 판매 세션 자리 DockRoller: 길이 12, 폭 4 (틀 포함)
    f = part("Roller_Frame", f"출고장 롤러 틀 (길이 {Ln}, 폭 {Wd}, 윗면 {TOPZ} = 트럭 짐칸 바닥). 원점 = 바닥 가운데, 상자는 Roblox -Z 끝으로 흘러감. 충돌 켬")
    for sx in (-1, 1):
        box(f, (ox + sx * (Wd / 2 + 0.1), 0, TOPZ - 0.05), (0.2, Ln, 0.5), BUTTER, bev=0.06, seg=2)
        for k in range(4):
            y = -Ln / 2 + 0.6 + k * (Ln - 1.2) / 3
            box(f, (ox + sx * (Wd / 2 + 0.1), y, (TOPZ - 0.3) / 2), (0.25, 0.25, TOPZ - 0.3), MINT_D, bev=0.05, seg=1)
    for k in range(4):
        y = -Ln / 2 + 0.6 + k * (Ln - 1.2) / 3
        box(f, (ox, y, 0.6), (Wd + 0.2, 0.2, 0.2), MINT_D, bev=0.04, seg=1)
    r = part("Roller_Rollers", "롤러 20개 (한 메시, 돌리려면 Texture 흐르게 하거나 그대로). 충돌 켬 (상자가 위로 미끄러짐)")
    n = 20
    for k in range(n):
        y = -Ln / 2 + 0.3 + k * (Ln - 0.6) / (n - 1)
        cyl(r, (ox - Wd / 2, y, TOPZ - 0.2), (ox + Wd / 2, y, TOPZ - 0.2), 0.2, 0.2, CREAM if k % 2 == 0 else WHITE, seg=10)
    # 끝 멈춤 막대 (뒤 끝)
    box(f, (ox, Ln / 2 + 0.1, TOPZ + 0.2), (Wd + 0.4, 0.2, 0.4), PINK, bev=0.08, seg=2)
    return {"roller": ((ox + 9, -11, 7), (ox, 0, 1.6), 35)}


cams = {}
cams.update(build_shutter(0.0))
cams.update(build_truck(32.0))
cams.update(build_box(44.0))
cams.update(build_roller(52.0))
base = "dalgona_delivery"
objs = finish(OUT, base, f"# {base} — tools/blender/delivery.py. 셔터 x 0(원점 = 문 아래 가운데 벽면), 트럭 x 32·상자 x 44·롤러 x 52(Blender, 원점 = 바닥 가운데). Roblox에서는 x 부호 반대")
preview(OUT, base, objs, cams, glass_suffix=("_Glass",), res=(1200, 800))
# 트럭 뒷문 경첩·바퀴 축 (Roblox 좌표, 원점 = 트럭 바닥 가운데)
L, Wd = 14.4, 6.4
with open(os.path.join(OUT, base + "_parts.txt"), "a", encoding="utf-8") as fh:
    fh.write(f"# 트럭(원점 = 트럭 바닥 가운데, 앞 = Roblox -Z): CargoDoor 경첩 = 문 위 모서리 y = {2.6 + 0.25 + (8.6 - 2.6 - 0.5):.2f}, z = {L / 2 + 0.1:.2f} (가로선, X축으로 위로 돌림)\n")
    fh.write(f"# 바퀴 축 높이 y = 1.3, 앞바퀴 z = {-L / 2 + 2.6:.2f}, 뒷바퀴 z = {L / 2 - 2.6:.2f}\n")
    fh.write("# 셔터: 판 8장 각 높이 1.25, 01 = 맨 아래 (y 0~1.25) … 08 = 맨 위. 감는 통 가운데 y 10.7\n")
print(f"[{base}] done")
