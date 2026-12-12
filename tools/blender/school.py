# 달고나 마을 학교 (2026-12-13 사용자 사진 3장: 시골 초등학교 — 2층 긴 교사, 분홍·초록·노랑 칸이 번갈아,
#   가운데 하얀 시계탑(파란 아치 창·둥근 시계)과 파란 현관 지붕, 갈색 모임지붕 + 남색 처마띠, 끝에 작은 박공,
#   앞에 벽돌 화단 축대(계단 3곳, 가운데 계단은 스테인리스 난간) 위로 다듬은 소나무·둥근 나무, 국기 게양대,
#   운동장(누런 흙·잔디), 작은 축구 골대, 화강암 돌기둥 교문(초록 갓), 꽃 화분 줄).
# 마을 3층 (DalgonaVillage.North, 바닥 위 y 29.39, z 983.25~1059.25, 학교 계단 2번 끝 z 983.2, 가운데 x 0.49)에 맞춘 한 덩어리.
# 1 Blender 단위 = 1 스터드. 원점 = 교사 앞면 가운데 바닥(축대 위 = 3층 바닥 + 2.4), -Y = 앞(운동장·마을 쪽), +Z = 위.
#   X는 뒤집지 않고 내보냄: Roblox 가져오기 (x,y,z) → (-x, z, y) = 돌리기만 한 것이라 미리보기와 같은 모습 (앞 = Roblox -Z).
# 가벼움: 창·벽돌·잎은 그림, 나무는 낮은 다면체. 전체 약 1만 삼각형 이하.
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/school.py -- <출력 폴더> [quick]
#   → <출력>/dalgona_school.glb (Sch_* 메시), school_*.png, school.txt
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
OUT = os.path.abspath(argv[0])
QUICK = "quick" in argv
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
def _h(ix, iy, seed):
    h = (ix * 374761393 + iy * 668265263 + seed * 974634777) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFF) / 65535.0


def pnoise(u, v, fu, fv, seed):
    x, y = u * fu, v * fv
    ix, iy = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64)
    tx, ty = x - ix, y - iy
    tx = tx * tx * (3 - 2 * tx)
    ty = ty * ty * (3 - 2 * ty)
    a = _h(ix % fu, iy % fv, seed)
    b = _h((ix + 1) % fu, iy % fv, seed)
    c = _h(ix % fu, (iy + 1) % fv, seed)
    d = _h((ix + 1) % fu, (iy + 1) % fv, seed)
    return (a + (b - a) * tx) + ((c + (d - c) * tx) - (a + (b - a) * tx)) * ty


def pfbm(u, v, fu, fv, seed, octv=4, gain=0.5):
    s, a, n = 0, 1.0, 0
    for k in range(octv):
        s = s + a * pnoise(u, v, fu * 2 ** k, fv * 2 ** k, seed + k)
        n += a
        a *= gain
    return s / n


def voronoi(u, v, nu, nv, seed, jit=0.8, sy=1.0):
    """이어지는 보로노이: (F1, F2, 칸 번호 해시). nu·nv = 칸 수, sy = 세로로 납작하게(돌을 눕힘)"""
    x, y = u * nu, v * nv
    ix, iy = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64)
    f1 = np.full(u.shape, 9.0)
    f2 = np.full(u.shape, 9.0)
    idv = np.zeros(u.shape)
    for dx in (-1, 0, 1):
        for dy in (-1, 0, 1):
            cx, cy = ix + dx, iy + dy
            px = cx + 0.5 + (_h(cx % nu, cy % nv, seed) - 0.5) * jit
            py = cy + 0.5 + (_h(cx % nu, cy % nv, seed + 1) - 0.5) * jit
            d = np.hypot(x - px, (y - py) * sy)
            better = d < f1
            f2 = np.where(better, f1, np.minimum(f2, d))
            idv = np.where(better, _h(cx % nu, cy % nv, seed + 2), idv)
            f1 = np.where(better, d, f1)
    return f1, f2, idv


def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    return a + (np.asarray(b) - a) * np.asarray(t)[..., None]


def rgb(*c):
    return np.array(c, float) / 255


def grid(n, m=None):
    m = m or n
    return np.meshgrid((np.arange(n) + 0.5) / n, (np.arange(m) + 0.5) / m)


def to_normal(h, su, sv):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * h.shape[1] / (2 * su)
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * h.shape[0] / (2 * sv)
    n = np.stack([-gx, -gy, np.ones_like(h)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True) * 0.5 + 0.5


def image(name, arr, data=False):
    h, w = arr.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=False)
    if data:
        img.colorspace_settings.name = "Non-Color"
    px = np.ones((h, w, 4), np.float32)
    px[:, :, :3] = np.clip(arr, 0, 1)
    img.pixels.foreach_set(px.ravel())
    img.pack()
    return img


def material(name, t, metal=0.0):
    col, nrm, rough = t
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]

    def tex(img):
        x = nt.nodes.new("ShaderNodeTexImage")
        x.image = img
        return x
    nt.links.new(tex(image(name + "_Color", col)).outputs[0], b.inputs["Base Color"])
    r = rough[::2, ::2]
    mr = np.stack([np.ones_like(r), r, np.full_like(r, metal)], -1)
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tex(image(name + "_Rough", mr, True)).outputs[0], sep.inputs[0])
    nt.links.new(sep.outputs["Green"], b.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], b.inputs["Metallic"])
    n = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex(image(name + "_Normal", nrm[::2, ::2], True)).outputs[0], n.inputs["Color"])
    nt.links.new(n.outputs[0], b.inputs["Normal"])
    return m



# ───────────── 그림 ─────────────
BW, WH, FH = 14.0, 16.6, 8.0  # 칸 폭, 벽 높이 (2층 + 처마 밑 띠), 층 높이
BAY_COLORS = [(240, 184, 164), (168, 204, 148), (246, 214, 136), (248, 241, 226)]  # 피치·세이지·버터·크림 (12-13 사용자 "너무 쨍해" → "좀 더 코지하게": 따뜻한 파스텔)


def tex_facade(pw=512, ph=640, seed=1):
    """칸 벽 모음 (가로 4칸 = 피치·세이지·버터·크림). 한 칸 = BW × WH. 손으로 바른 회벽 결 + 아래쪽 빗물 자국 + 돌 굽. 창은 입체"""
    U, V = grid(pw * 4, ph)
    col_i = np.floor(U * 4).astype(int)
    z = V * WH
    base = np.array(BAY_COLORS, float)[col_i] / 255
    trow = pfbm(U, V, 24, 6, seed, 5)
    col = base * (0.94 + 0.1 * trow)[..., None]
    col *= (1 - 0.06 * sstep(0.5, 0.9, pfbm(U, V, 40, 3, seed + 4, 3)) * sstep(2.5, 0.8, z))[..., None]
    plinth = z < 1.0
    stone = rgb(170, 160, 146) * (0.88 + 0.16 * pfbm(U, V, 40, 4, seed + 2, 3))[..., None]
    col = np.where(plinth[..., None], stone, col)
    h = trow * 0.02
    return col, to_normal(h, BW * 4, WH), 0.9 + 0 * U


def tex_window(w=256, ht=320, seed=3):
    """유리창 속 (가로 4가지): 위쪽 하늘 비침, 커튼 (크림·분홍·노랑·하늘) 양옆으로 묶음, 아래 따뜻한 방 안 빛"""
    U, V = grid(w * 4, ht)
    k = np.floor(U * 4).astype(int)
    x = U * 4 % 1
    room = mix(np.ones((ht, w * 4, 3)) * rgb(150, 120, 92), rgb(255, 214, 150), sstep(0.0, 0.6, 1 - V) * 0.7)
    sky = mix(room, rgb(214, 232, 238), sstep(0.45, 1.0, V) * 0.6)
    refl = sstep(0.55, 0.62, (x + V * 0.6) % 1) * (1 - sstep(0.62, 0.7, (x + V * 0.6) % 1))
    col = mix(sky, rgb(250, 250, 246), refl * 0.35)
    curc = np.array([(250, 238, 214), (244, 196, 196), (248, 226, 160), (196, 222, 232)], float)[k] / 255
    sw = 0.16 + 0.08 * np.sin(V * 9)  # 묶어 둔 커튼 (가운데가 잘록)
    cur = (x < sw) | (x > 1 - sw)
    fold = 0.85 + 0.15 * np.sin(x * 90)
    col = np.where(cur[..., None], curc * fold[..., None], col)
    valance = V > 0.9
    col = np.where(valance[..., None], curc * 0.95, col)
    return col, to_normal(cur * 0.01, 4, 4), 0.15 + 0.6 * cur


def tex_tower(w=512, ht=1024, seed=11):
    """시계탑 앞면 12 × 27: 크림 벽 (창·문 테는 입체), 아치 창 속·현관 유리"""
    U, V = grid(w, ht)
    x, z = U * 12 - 6, V * 27
    col = np.ones((ht, w, 3)) * rgb(248, 241, 226) * (0.94 + 0.08 * pfbm(U, V, 6, 12, seed, 5))[..., None]
    door = (np.abs(x) < 3.2) & (z < 6.6)
    col = np.where(door[..., None], mix(np.ones((ht, w, 3)) * rgb(150, 118, 88), rgb(255, 214, 150), sstep(0, 6, 6.6 - z) * 0.6), col)
    cz, r = 15.6, 3.6
    inner = ((np.abs(x) < r) & (z > 9.6) & (z < cz)) | ((np.hypot(x, z - cz) < r) & (z >= cz))
    glass = mix(np.ones((ht, w, 3)) * rgb(150, 170, 172), rgb(255, 220, 160), sstep(9.6, 15, 15 - z + 9.6) * 0.5)
    col = np.where(inner[..., None], glass, col)
    return col, to_normal(pfbm(U, V, 30, 60, seed + 2, 2) * 0.01, 12, 27), 0.85 + 0 * U


def tex_roof(size=512, seed=21):
    """코코아색 기와: u = 가로 (한 장 2 스터드에 골 3개), v = 한 줄 (아래 0 → 위 1, 위쪽은 다음 줄 그늘)"""
    U, V = grid(size)
    sw = np.abs(np.sin(np.pi * U * 3))
    tone = _h(np.floor(U * 3).astype(np.int64), 0, seed) * 0.12
    col = np.ones((size, size, 3)) * rgb(150, 92, 74) * (0.8 + 0.22 * sw + tone - 0.06)[..., None]
    col *= (0.92 + 0.12 * pfbm(U, V, 6, 3, seed + 2, 4))[..., None]
    col *= (1 - 0.3 * sstep(0.7, 1.0, V))[..., None]
    moss = sstep(0.75, 0.9, pfbm(U, V, 5, 2, seed + 5, 4)) * sstep(0.5, 1.0, V)
    col = mix(col, rgb(128, 132, 90), moss * 0.3)
    return col, to_normal(sw * 0.04, 2, 1), 0.6 + 0.15 * (1 - sw)


def tex_brick(size=512, seed=31):
    """화단 축대 붉은 벽돌 (한 장 4 × 4, 벽돌 1.0 × 0.33)"""
    U, V = grid(size)
    row = np.floor(V * 12)
    uu = (U * 4 + 0.5 * (row % 2)) % 1
    vv = (V * 12) % 1
    joint = (np.minimum(uu, 1 - uu) < 0.035) | (np.minimum(vv, 1 - vv) < 0.09)
    hue = _h(np.floor(U * 4 + 0.5 * (row % 2)).astype(np.int64), row.astype(np.int64), seed)
    col = mix(np.ones((size, size, 3)) * rgb(146, 88, 74), rgb(120, 72, 60), hue)
    col *= (0.88 + 0.18 * pfbm(U, V, 16, 16, seed + 2, 3))[..., None]
    col = np.where(joint[..., None], rgb(170, 160, 146), col)
    return col, to_normal(-joint.astype(float) * 0.02, 4, 4), 0.9 - 0.1 * joint


def tex_granite(size=512, seed=41):
    """교문 화강암 기둥: 혹두기 마감 (울퉁불퉁 돌 면) + 이음. 한 장 4 × 4, 돌 2 × 1.33"""
    U, V = grid(size)
    row = np.floor(V * 3)
    uu = (U * 2 + 0.5 * (row % 2)) % 1
    vv = (V * 3) % 1
    joint = (np.minimum(uu, 1 - uu) < 0.012) | (np.minimum(vv, 1 - vv) < 0.018)
    bump = pfbm(U, V, 12, 12, seed, 5)
    edge = sstep(0.0, 0.12, np.minimum(np.minimum(uu, 1 - uu), np.minimum(vv, 1 - vv)))
    speck = sstep(0.62, 0.66, pfbm(U, V, 128, 128, seed + 3, 2))
    col = np.ones((size, size, 3)) * rgb(196, 194, 190) * (0.85 + 0.25 * bump)[..., None]
    col *= (1 - 0.3 * speck)[..., None]
    col = np.where(joint[..., None], rgb(150, 146, 140), col)
    h = bump * 0.12 * edge - joint.astype(float) * 0.03
    return col, to_normal(h, 4, 4), 0.9 + 0 * U


def tex_leaf(size=512, seed=51):
    U, V = grid(size)
    f1, f2, idv = voronoi(U, V, 26, 26, seed, 0.9, 1.0)
    leaf = 1 - sstep(0.25, 0.55, f1)
    col = mix(np.ones((size, size, 3)) * rgb(34, 70, 38), rgb(74, 120, 56), leaf * (0.6 + 0.4 * idv))
    big = pfbm(U, V, 4, 4, seed + 3, 4)
    col *= (0.75 + 0.45 * big)[..., None]
    return col, to_normal(leaf * 0.05 + big * 0.05, 4, 4), 0.85 + 0 * U


def tex_yard(size=1024, seed=61):
    """운동장: 누렇게 마른 잔디 + 흙 + 깎은 줄무늬 (u = 가로 줄, 한 장 16 × 16)"""
    U, V = grid(size)
    col = np.ones((size, size, 3)) * rgb(190, 156, 100)
    col *= (0.86 + 0.2 * pfbm(U, V, 8, 8, seed, 5))[..., None]
    grass = sstep(0.45, 0.75, pfbm(U, V, 6, 6, seed + 2, 4))
    col = mix(col, rgb(150, 150, 82), grass * 0.35)
    stripe = (np.floor(V * 4) % 2) * 0.06
    col *= (1 - stripe)[..., None]
    blade = pfbm(U, V, 256, 256, seed + 4, 2)
    col *= (0.9 + 0.15 * blade)[..., None]
    return col, to_normal(blade * 0.01, 16, 16), 0.95 + 0 * U


PAL = [(58, 112, 116), (88, 152, 148), (248, 242, 228), (192, 196, 200), (186, 178, 164), (110, 80, 58), (150, 190, 150), (214, 204, 188),
       (244, 150, 44), (172, 92, 176), (240, 238, 232), (60, 70, 80), (222, 224, 228), (150, 92, 72), (232, 176, 156), (124, 98, 72),
       (184, 132, 88), (214, 96, 92), (255, 222, 150), (118, 72, 60)]
NAVY, BLUE, WHITE, STEEL, CONC, BARK, GREEN, POT, ORANGE, PURPLE, NET, DARK, SILVER, COPING, SALMON, SOIL, WOOD, RED, LAMP, CAP = range(20)
# NAVY = 짙은 청록 (처마), BLUE = 부드러운 청록 (현관 지붕·창 화분)


def tex_palette(size=256):
    U, V = grid(size)
    i = (np.floor(U * 8) + 8 * np.floor(V * 8)).astype(int)
    p = np.array(PAL + [(0, 0, 0)] * (64 - len(PAL)), float) / 255
    col = p[i] * (0.94 + 0.08 * pfbm(U, V, 32, 32, 71, 3))[..., None]
    return col, to_normal(np.zeros_like(U), 1, 1), 0.7 + 0 * U


def pal(i):
    return ((i % 8 + 0.5) / 8, (i // 8 + 0.5) / 8)


def tex_flag(w=384, ht=256):
    """태극기 (3:2). 깃발 면 u 0..1, v 0..1"""
    U, V = grid(w, ht)
    x, y = (U - 0.5) * 3, (V - 0.5) * 2  # 높이 2 기준
    col = np.ones((ht, w, 3)) * rgb(250, 250, 250)
    a = math.atan2(2, 3)  # 대각선 방향
    ca, sa = math.cos(a), math.sin(a)
    # 태극: 대각선(왼쪽 위 → 오른쪽 아래)에 맞춰 돌린 좌표 (p = 대각선 따라, q = 수직)
    p = x * ca - y * sa
    q = x * sa + y * ca
    r = 0.5
    d = np.hypot(p, q)
    red = q > 0
    red = np.where(np.hypot(p + r / 2, q) < r / 2, True, red)
    red = np.where(np.hypot(p - r / 2, q) < r / 2, False, red)
    tg = d < r
    col = np.where((tg & red)[..., None], rgb(205, 46, 58), col)
    col = np.where((tg & ~red)[..., None], rgb(0, 71, 160), col)
    # 4괘: 각 대각선 위 거리 0.75~1.0, 막대 길이 0.5
    k = np.zeros_like(U, bool)
    for (sx, sy, pat) in ((-1, 1, (1, 1, 1)), (1, -1, (0, 0, 0)), (1, 1, (0, 1, 0)), (-1, -1, (1, 0, 1))):
        dx, dy = sx * 3, sy * 2
        L = math.hypot(dx, dy)
        ux, uy = dx / L, dy / L          # 바깥쪽
        vx, vy = -uy, ux                 # 막대 방향
        s = x * ux + y * uy
        t = x * vx + y * vy
        for j, solid in enumerate(pat):
            c = 0.78 + j * 0.1
            bar = (np.abs(s - c) < 0.035) & (np.abs(t) < 0.25)
            if not solid:
                bar &= np.abs(t) > 0.03
            k |= bar
    col = np.where(k[..., None], rgb(20, 20, 20), col)
    return col, to_normal(np.zeros_like(U), 3, 2), 0.9 + 0 * U


def tex_clock(size=256):
    U, V = grid(size)
    x, y = (U - 0.5) * 2, (V - 0.5) * 2
    d = np.hypot(x, y)
    a = np.arctan2(x, y)  # 12시 = 0
    col = np.ones((size, size, 3)) * rgb(250, 250, 246)
    tick = (d > 0.78) & (d < 0.9) & (np.abs(((a / (2 * np.pi) * 12) + 0.5) % 1 - 0.5) < 0.06)
    col = np.where(tick[..., None], rgb(30, 40, 70), col)

    def hand(ang, ln, w):
        px, py = math.sin(ang), math.cos(ang)
        s = x * px + y * py
        t = np.abs(x * py - y * px)
        return (s > -0.08) & (s < ln) & (t < w)
    hands = hand(math.radians(-60), 0.5, 0.05) | hand(math.radians(60), 0.72, 0.035)
    col = np.where(hands[..., None], rgb(30, 30, 40), col)
    col = np.where((d > 0.92)[..., None], rgb(78, 106, 152), col)
    return col, to_normal(np.zeros_like(U), 1, 1), 0.4 + 0 * U


# ───────────── 메시 ─────────────
class Group:
    def __init__(s, name):
        s.name = name
        s.bm = bmesh.new()
        s.uv = s.bm.loops.layers.uv.new("UVMap")

    def face(s, pts, uvs, smooth=False):
        vs = [s.bm.verts.new(Vector(p)) for p in pts]
        f = s.bm.faces.new(vs)
        f.smooth = smooth
        for l, t in zip(f.loops, uvs):
            l[s.uv].uv = t
        return f

    def add_bm(s, bm, uvfn, smooth=True, M=Matrix.Identity(4)):
        bmesh.ops.transform(bm, matrix=M, verts=bm.verts)
        for f in bm.faces:
            s.face([tuple(v.co) for v in f.verts], [uvfn(v.co, f.normal) for v in f.verts], smooth)
        bm.free()


G = {}


def grp(name):
    if name not in G:
        G[name] = Group(name)
    return G[name]


def cuboid(g, a, b, uvf=None, skip=()):
    """a, b = 모서리 두 점 (축 정렬). uvf(축, 부호, 점) → uv. 기본 = 면 방향 평면 4 스터드. skip = {'-z', '+z', ...}"""
    x0, y0, z0 = a
    x1, y1, z1 = b
    P = {(i, j, k): (x1 if i else x0, y1 if j else y0, z1 if k else z0) for i in (0, 1) for j in (0, 1) for k in (0, 1)}
    F = [("-x", 0, -1, [(0, 0, 0), (0, 0, 1), (0, 1, 1), (0, 1, 0)]), ("+x", 0, 1, [(1, 0, 0), (1, 1, 0), (1, 1, 1), (1, 0, 1)]),
         ("-y", 1, -1, [(0, 0, 0), (1, 0, 0), (1, 0, 1), (0, 0, 1)]), ("+y", 1, 1, [(0, 1, 0), (0, 1, 1), (1, 1, 1), (1, 1, 0)]),
         ("-z", 2, -1, [(0, 0, 0), (0, 1, 0), (1, 1, 0), (1, 0, 0)]), ("+z", 2, 1, [(0, 0, 1), (1, 0, 1), (1, 1, 1), (0, 1, 1)])]
    for key, ax, sg, ids in F:
        if key in skip:
            continue
        pts = [P[i] for i in ids]
        if uvf:
            uvs = [uvf(ax, sg, p) for p in pts]
        else:
            r = [k for k in (0, 1, 2) if k != ax]
            uvs = [(p[r[0]] / 4, p[r[1]] / 4) for p in pts]
        g.face(pts, uvs)


def palbox(g, a, b, i, skip=()):
    u = pal(i)
    cuboid(g, a, b, lambda ax, sg, p: u, skip)


def tube(g, pts, r, sides=8, i=STEEL, cap=True):
    pts = [Vector(p) for p in pts]
    verts, prev = [], None
    for k, p in enumerate(pts):
        if 0 < k < len(pts) - 1:
            d = ((pts[k + 1] - p).normalized() + (p - pts[k - 1]).normalized()).normalized()
        else:
            d = (pts[min(k + 1, len(pts) - 1)] - pts[max(k - 1, 0)]).normalized()
        x = d.orthogonal().normalized() if prev is None else (prev - d * prev.dot(d)).normalized()
        prev = x
        y = d.cross(x)
        verts.append([p + (x * math.cos(2 * math.pi * j / sides) + y * math.sin(2 * math.pi * j / sides)) * r for j in range(sides)])
    u = pal(i)
    for k in range(len(pts) - 1):
        for j in range(sides):
            j2 = (j + 1) % sides
            g.face([verts[k][j], verts[k][j2], verts[k + 1][j2], verts[k + 1][j]], [u] * 4, True)
    if cap:
        g.face(verts[0][::-1], [u] * sides)
        g.face(verts[-1], [u] * sides)


def ico(g, c, s, sub=1, uvfn=None, rot=0.0):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
    for v in bm.verts:  # 살짝 울퉁불퉁
        n = _h(int(v.co.x * 97), int(v.co.y * 89 + v.co.z * 61), 5)
        v.co *= 0.9 + 0.2 * n
    M = Matrix.Translation(c) @ Matrix.Rotation(rot, 4, "Z") @ Matrix.Diagonal((*s, 1))
    g.add_bm(bm, uvfn or (lambda co, n: (co.x / 4 + co.y / 7, co.z / 4 + co.y / 5)), True, M)


def lathe(g, c, prof, sides, i):
    """세로 단면 (r, z) 돌려 만든 그릇 (화분)"""
    u = pal(i)
    ring = [[Vector((c[0] + r * math.cos(2 * math.pi * j / sides), c[1] + r * math.sin(2 * math.pi * j / sides), c[2] + z)) for j in range(sides)] for r, z in prof]
    for k in range(len(prof) - 1):
        for j in range(sides):
            j2 = (j + 1) % sides
            g.face([ring[k][j], ring[k][j2], ring[k + 1][j2], ring[k + 1][j]], [u] * 4, True)
    g.face(ring[-1], [u] * sides)


rng = np.random.default_rng(3)
INFO = []

# ── 교사 ──
fac, roof, paint, tower, glass = grp("Sch_Facade"), grp("Sch_Roof"), grp("Sch_Paint"), grp("Sch_Tower"), grp("Sch_Window")
bloom = grp("Sch_Flower")
D = 16.0
ORDER = [0, 1, 2, None, 0, 1, 2]  # 왼쪽 → 오른쪽 (앞에서 볼 때)
BAYS = []
x = -48.0
for ci in ORDER:
    if ci is None:
        x += 12
        continue
    x0, x1 = x, x + BW
    BAYS.append((x0, x1, ci))

    def fuv(ax, sg, p, x0=x0, ci=ci):
        if ax == 1:
            lx = (p[0] - x0) if sg < 0 else (x0 + BW - p[0])
            return (ci / 4 + lx / BW / 4, p[2] / WH)
        return (ci / 4 + (p[1] / D) * 0.25 * 0.99, p[2] / WH)
    skip = {"-z", "+z"} | ({"-x"} if x0 > -48 else set()) | ({"+x"} if x1 < 48 else set())
    cuboid(fac, (x0, 0, 0), (x1, D, WH), fuv, skip)
    x = x1


def wbox(side, a0, a1, z0, z1, d0, d1, i, at, ends=False, caps=False):
    """벽에 붙는 상자: side = 'f'(앞 -y), 'l'(왼 끝 -x), 'r'(오른 끝 +x); a = 벽 따라, d = 벽에서 바깥으로, at = 벽 위 기준 좌표
    ends/caps = 벽 따라 양 끝면 / 위아래 면을 뺌 (다른 틀에 가려 안 보이는 면, 삼각형 줄이기)"""
    ax = "x" if side == "f" else "y"
    sk = ({"-" + ax, "+" + ax} if ends else set()) | ({"-z", "+z"} if caps else set())
    if side == "f":
        palbox(paint, (at + a0, -d1, z0), (at + a1, -d0, z1), i, {"+y"} | sk)
    elif side == "l":
        palbox(paint, (-48 - d1, at + a0, z0), (-48 - d0, at + a1, z1), i, {"+x"} | sk)
    else:
        palbox(paint, (48 + d0, at + a0, z0), (48 + d1, at + a1, z1), i, {"-x"} | sk)


def wquad(side, a0, a1, z0, z1, d, at, uv4):
    if side == "f":
        glass.face([(at + a0, -d, z0), (at + a1, -d, z0), (at + a1, -d, z1), (at + a0, -d, z1)], uv4)
    elif side == "l":
        glass.face([(-48 - d, at + a1, z0), (-48 - d, at + a0, z0), (-48 - d, at + a0, z1), (-48 - d, at + a1, z1)], uv4)
    else:
        glass.face([(48 + d, at + a0, z0), (48 + d, at + a1, z0), (48 + d, at + a1, z1), (48 + d, at + a0, z1)], uv4)


n_win = 0


def window(side, at, z0, w=3.3, h=4.2, box=False):
    """입체 창: 유리(커튼) + 크림 창틀 + 가로 살 + 창턱, box = 청록 화분 상자 + 꽃"""
    global n_win
    k = n_win % 4
    n_win += 1
    wquad(side, -w / 2, w / 2, z0, z0 + h, 0.03, at, [(k / 4, 0), ((k + 1) / 4, 0), ((k + 1) / 4, 1), (k / 4, 1)])
    t = 0.3
    wbox(side, -w / 2 - t, -w / 2, z0, z0 + h, 0, 0.32, WHITE, at, caps=True)
    wbox(side, w / 2, w / 2 + t, z0, z0 + h, 0, 0.32, WHITE, at, caps=True)
    wbox(side, -w / 2 - t, w / 2 + t, z0 + h, z0 + h + t, 0, 0.36, WHITE, at)
    wbox(side, -w / 2 - 0.45, w / 2 + 0.45, z0 - 0.28, z0, 0, 0.6, WHITE, at)
    wbox(side, -w / 2, w / 2, z0 + h * 0.68 - 0.07, z0 + h * 0.68 + 0.07, 0, 0.16, WHITE, at, ends=True)
    if box:
        wbox(side, -w / 2 + 0.1, w / 2 - 0.1, z0 - 1.15, z0 - 0.3, 0.2, 1.05, BLUE, at)  # 밑면은 보임 (아래서 올려다봄)
        c = {"f": Vector((at, -0.62, z0 - 0.2)), "l": Vector((-48.62, at, z0 - 0.2)), "r": Vector((48.62, at, z0 - 0.2))}[side]
        sc = (w / 2 - 0.1, 0.5, 0.42) if side == "f" else (0.5, w / 2 - 0.1, 0.42)
        q = (n_win % 2) * 0.5
        ico(bloom, c, sc, 1, uvfn=(lambda co, nn, q=q: (0.5 + 0.45 * ((co.x * 3 + co.y * 3) % 1), q + 0.45 * ((co.z * 5) % 1))), rot=0)


for x0, x1, ci in BAYS:
    for f in range(2):
        for c in (BW / 6, BW / 2, BW * 5 / 6):
            window("f", x0 + c, f * FH + 2.3, box=(f == 1))
for side in ("l", "r"):
    for f in range(2):
        for yy in (4.5, 11.5):
            window(side, yy, f * FH + 2.3, box=(f == 1))
# 크림 기둥 (칸 사이·끝), 층 띠, 처마 밑 몰딩, 돌 굽
for xx in sorted({b[0] for b in BAYS} | {b[1] for b in BAYS}):
    if abs(abs(xx) - 6) < 0.01:
        continue
    palbox(paint, (xx - 0.5, -0.4, 0), (xx + 0.5, 0.01, WH - 0.6), WHITE, {"+y", "-z"})
for s_ in (-1, 1):
    palbox(paint, (s_ * 48 - 0.5, -0.4, 0), (s_ * 48 + 0.5, D + 0.4, WH - 0.6), WHITE, {"-z"})
for z0, z1, dd, col in ((FH - 0.1, FH + 0.45, 0.35, WHITE), (WH - 0.6, WH, 0.5, WHITE), (0, 1.0, 0.18, CONC)):
    for xa, xb in ((-48.5, -6), (6, 48.5)):
        palbox(paint, (xa, -dd, z0), (xb, 0.01, z1), col, {"+y"} | ({"-z"} if z0 == 0 else set()))
    for s_ in (-1, 1):
        palbox(paint, (s_ * 48 - (dd if s_ < 0 else -0.01), -dd, z0), (s_ * 48 + (0.01 if s_ < 0 else dd), D + dd, z1), col, ({"-z"} if z0 == 0 else set()))


# 지붕: 기와 줄 (줄마다 아래 끝이 들려 겹쳐 보임) + 둥근 마루·추녀 + 청록 처마
def shingles(g, e0, e1, t1, t0, N, lip=0.16):
    e0, e1, t1, t0 = map(Vector, (e0, e1, t1, t0))
    n = (e1 - e0).cross(t0 - e0)
    if n.z < 0:
        n = -n
    n.normalize()
    ed = (e1 - e0).normalized()
    for k in range(N):
        L0, R0 = e0.lerp(t0, k / N), e1.lerp(t1, k / N)
        L1, R1 = e0.lerp(t0, (k + 1) / N), e1.lerp(t1, (k + 1) / N)
        L0o, R0o = L0 + n * lip, R0 + n * lip
        uvq = [((p - e0).dot(ed) / 2, v) for p, v in ((L0o, 0), (R0o, 0), (R1, 1), (L1, 1))]
        quad = [L0o, R0o, R1, L1]
        nn = (quad[1] - quad[0]).cross(quad[3] - quad[0])
        if nn.dot(n) < 0:
            quad, uvq = quad[::-1], uvq[::-1]
        if (quad[0] - quad[1]).length > 1e-4 or (quad[2] - quad[3]).length > 1e-4:
            g.face([tuple(p) for p in quad], uvq)
        lipq = [L0, R0, R0o, L0o]
        dn = (L0 - L1)
        nn = (lipq[1] - lipq[0]).cross(lipq[3] - lipq[0])
        uvl = [((p - e0).dot(ed) / 2, 0.02) for p in lipq]
        if nn.dot(dn) < 0:
            lipq, uvl = lipq[::-1], uvl[::-1]
        if (R0 - L0).length > 1e-3:
            g.face([tuple(p) for p in lipq], uvl)


O, RZ = 1.1, 5.4
ex0, ex1, ey0, ey1 = -48 - O, 48 + O, -O, D + O
rx = 48 + O - (D / 2 + O)
top = WH + RZ
A, B, C_, Dd = (ex0, ey0, WH), (ex1, ey0, WH), (ex1, ey1, WH), (ex0, ey1, WH)
RL, RR = (-rx, D / 2, top), (rx, D / 2, top)
NR = 9
shingles(roof, A, B, RR, RL, NR)
shingles(roof, C_, Dd, RL, RR, NR)
shingles(roof, Dd, A, RL, RL, NR)
shingles(roof, B, C_, RR, RR, NR)
for a, b in ((RL, RR), (A, RL), (B, RR), (C_, RR), (Dd, RL)):
    tube(paint, [Vector(a) + Vector((0, 0, 0.18)), Vector(b) + Vector((0, 0, 0.18))], 0.32, 8, CAP)
for a, b in ((A, B), (B, C_), (C_, Dd), (Dd, A)):
    paint.face([(a[0], a[1], WH - 0.9), (b[0], b[1], WH - 0.9), (b[0], b[1], WH + 0.05), (a[0], a[1], WH + 0.05)], [pal(NAVY)] * 4)
paint.face([(ex0, ey0, WH - 0.9), (ex0, ey1, WH - 0.9), (ex1, ey1, WH - 0.9), (ex1, ey0, WH - 0.9)], [pal(WHITE)] * 4)
# 지붕 위 작은 박공 2개 (크림 + 청록 테)
for gx in (-38.0, 38.0):
    yb, zb = 1.0, WH + RZ * (1.0 + O) / (D / 2 + O) + 0.1
    w, hh, dp = 2.6, 2.5, 3.6
    paint.face([(gx - w, yb, zb), (gx + w, yb, zb), (gx, yb, zb + hh)], [pal(WHITE)] * 3)
    tube(paint, [(gx - w - 0.2, yb - 0.1, zb - 0.1), (gx, yb - 0.1, zb + hh + 0.15), (gx + w + 0.2, yb - 0.1, zb - 0.1)], 0.16, 6, NAVY)
    for s_ in (-1, 1):
        q = [(gx + s_ * (w + 0.3), yb - 0.2, zb - 0.1), (gx, yb - 0.2, zb + hh + 0.25), (gx, yb + dp, zb + hh + 0.25), (gx + s_ * (w + 0.3), yb + dp, zb - 0.1)]
        u = [(0, 0), (1.4, 0), (1.4, 1), (0, 1)]
        roof.face(q if s_ > 0 else q[::-1], u if s_ > 0 else u[::-1])

# 시계탑 (12 × 18.5, 높이 24 + 박공 3, 앞으로 2 나옴)
TY0, TH, TG = -2.0, 24.0, 3.0


def tuv(ax, sg, p):
    if ax == 1 and sg < 0:
        return ((p[0] + 6) / 12, p[2] / 27)
    return (0.02 + 0.08 * ((p[1] - TY0) / (D - TY0)), p[2] / 27 * 0.85)
cuboid(tower, (-6, TY0, 0), (6, D + 0.5, TH), tuv, {"-z", "+z"})
tower.face([(-6, TY0, TH), (6, TY0, TH), (0, TY0, TH + TG)], [(0, TH / 27), (1, TH / 27), (0.5, 1)])
tower.face([(6, D + 0.5, TH), (-6, D + 0.5, TH), (0, D + 0.5, TH + TG)], [(0.02, 0.8), (0.1, 0.8), (0.06, 0.85)])
shingles(roof, (6.7, TY0 - 0.8, TH - 0.35), (6.7, D + 1.2, TH - 0.35), (0, D + 1.2, TH + TG + 0.1), (0, TY0 - 0.8, TH + TG + 0.1), 4)
shingles(roof, (-6.7, D + 1.2, TH - 0.35), (-6.7, TY0 - 0.8, TH - 0.35), (0, TY0 - 0.8, TH + TG + 0.1), (0, D + 1.2, TH + TG + 0.1), 4)
tube(paint, [(0, TY0 - 0.8, TH + TG + 0.3), (0, D + 1.2, TH + TG + 0.3)], 0.3, 8, CAP)
tube(paint, [(-6.8, TY0 - 0.85, TH - 0.4), (0, TY0 - 0.85, TH + TG + 0.15), (6.8, TY0 - 0.85, TH - 0.4)], 0.22, 6, NAVY)
for s_ in (-1, 1):  # 탑 모서리 기둥 + 띠
    palbox(paint, (s_ * 6 - 0.45, TY0 - 0.35, 0), (s_ * 6 + 0.45, TY0 + 0.5, TH), WHITE, {"-z"})
palbox(paint, (-6.4, TY0 - 0.4, 8.0), (6.4, TY0, 8.45), BLUE, {"+y"})
palbox(paint, (-6.5, TY0 - 0.5, TH - 0.6), (6.5, TY0, TH), WHITE, {"+y"})
# 아치 창 테 (입체) + 창턱 + 살
cz, r = 15.6, 3.6
arch = [(-r, 9.6)] + [(-r * math.cos(t), cz + r * math.sin(t)) for t in np.linspace(0, math.pi, 9)] + [(r, 9.6)]
tube(paint, [(xx, TY0 - 0.2, zz) for xx, zz in arch], 0.26, 6, BLUE, cap=True)
palbox(paint, (-r - 0.5, TY0 - 0.7, 9.25), (r + 0.5, TY0, 9.6), WHITE, {"+y"})
for xx in (-1.2, 1.2):
    palbox(paint, (xx - 0.08, TY0 - 0.12, 9.6), (xx + 0.08, TY0, cz + math.sqrt(max(r * r - xx * xx, 0)) - 0.1), WHITE, {"+y"})
for zz in (12.0, cz):
    palbox(paint, (-r + 0.1, TY0 - 0.12, zz - 0.08), (r - 0.1, TY0, zz + 0.08), WHITE, {"+y"})
# 현관 문틀 + 등 2개
for a0, a1, z0, z1 in ((-3.5, -3.2, 0, 6.9), (3.2, 3.5, 0, 6.9), (-3.5, 3.5, 6.6, 6.9), (-0.08, 0.08, 0, 6.6)):
    palbox(paint, (a0, TY0 - 0.25, z0), (a1, TY0, z1), BLUE if a1 - a0 > 0.2 else WHITE, {"+y"})
for xx in (-4.6, 4.6):
    palbox(paint, (xx - 0.35, TY0 - 0.6, 4.6), (xx + 0.35, TY0 - 0.05, 5.6), LAMP)
    palbox(paint, (xx - 0.45, TY0 - 0.7, 5.6), (xx + 0.45, TY0 - 0.05, 5.85), NAVY)
# 시계 (둥근 청록 테 + 작은 차양)
clock = grp("Sch_Clock")
cz2, cr, n = 20.9, 2.1, 16
ring = [(math.cos(2 * math.pi * j / n), math.sin(2 * math.pi * j / n)) for j in range(n)]
clock.face([(cr * c, TY0 - 0.2, cz2 + cr * s) for c, s in ring][::-1], [(0.5 + 0.5 * c, 0.5 + 0.5 * s) for c, s in ring][::-1])
tube(paint, [(cr * c, TY0 - 0.2, cz2 + cr * s) for c, s in ring + ring[:1]], 0.28, 6, BLUE, cap=False)
# 청록 현관 지붕 (앞 끝 둥글게) + 크림 둥근 기둥
palbox(paint, (-9, -7.3, 7.6), (9, TY0, 8.5), BLUE)
tube(paint, [(-9.3, -7.4, 8.05), (9.3, -7.4, 8.05)], 0.5, 8, BLUE)
for px in (-8.2, 8.2):
    tube(paint, [(px, -6.8, 0), (px, -6.8, 7.6)], 0.38, 8, WHITE, cap=False)
    palbox(paint, (px - 0.55, -7.35, 0), (px + 0.55, -6.25, 0.4), CONC, {"-z"})

# ── 화단 축대 (윗면 z 0, 앞 벽 y -10.6, 운동장 z -2.4) ──
brick, soil = grp("Sch_Brick"), grp("Sch_Paint")
YW, ZY = -10.6, -2.4
TX = 50.0
STAIRS = [(-32.0, 2.6), (0.0, 4.0), (32.0, 2.6)]  # (가운데 x, 반폭)


def buv(ax, sg, p):
    r = [k for k in (0, 1, 2) if k != ax]
    return (p[r[0]] / 4, p[r[1]] / 4)
xs = [-TX] + sum([[c - w, c + w] for c, w in STAIRS], []) + [TX]
for a, b in zip(xs[::2], xs[1::2]):
    cuboid(brick, (a, YW, ZY), (b, YW + 0.6, 0.45), buv, {"-z"})
    palbox(paint, (a - 0.05, YW - 0.08, 0.45), (b + 0.05, YW + 0.68, 0.62), COPING, {"-z"})
for s in (-1, 1):
    cuboid(brick, (s * TX - (0.6 if s > 0 else 0), YW, ZY), (s * TX + (0 if s > 0 else 0.6), 19.2, 0.45), buv, {"-z", "+z"})
soil.face([(-TX, YW + 0.6, 0.0), (TX, YW + 0.6, 0.0), (TX, 19.2, 0.0), (-TX, 19.2, 0.0)], [pal(SOIL)] * 4)
for c, w in STAIRS:  # 계단: 4단 (높이 0.6, 디딤 1.0), 축대 안으로 파고듦 + 양옆 벽돌 벽
    for k in range(4):
        z1 = ZY + 0.6 * (k + 1)
        palbox(paint, (c - w, YW + k * 1.0, ZY), (c + w, YW + (k + 1) * 1.0 + (0.0 if k < 3 else 0.0), z1), CONC, {"-z"})
    for s in (-1, 1):
        cuboid(brick, (c + s * w - (0.01 if s > 0 else -0.01), YW, ZY), (c + s * w, YW + 4.0, 0.45), buv)
    if w > 3:  # 가운데 계단 스테인리스 난간
        for s in (-1, 1):
            xr = c + s * (w - 0.35)
            tube(paint, [(xr, YW - 0.2, ZY + 3.0), (xr, YW + 4.2, 0.0 + 3.0)], 0.1, 6, STEEL)
            for yy, zz in ((YW - 0.2, ZY + 0.6), (YW + 4.2, 0.0)):
                tube(paint, [(xr, yy, zz - 0.1), (xr, yy, zz + 3.0 if zz > ZY + 1 else ZY + 3.0)], 0.08, 6, STEEL)

# ── 나무 (다듬은 소나무·둥근 나무), 국기 게양대 ──
leaf, bark = grp("Sch_Leaf"), grp("Sch_Paint")
free = lambda xx, yy: all(abs(xx - c) > w + 1.6 for c, w in STAIRS) and not (abs(xx) < 10 and yy < -1)
n_shrub = 0
for xx in np.arange(-TX + 2.2, TX - 1.5, 2.9):  # 사진처럼 빽빽한 둥근 나무 두 줄 (앞줄 낮게, 뒷줄 높게)
    for yy, big in ((-8.4, 0.85), (-5.0, 1.15)):
        xj = xx + rng.uniform(-0.6, 0.6)
        if not free(xj, yy) or rng.uniform() < 0.12:
            continue
        r = rng.uniform(1.4, 2.0) * big
        ico(leaf, Vector((xj, yy + rng.uniform(-0.4, 0.4), r * 0.5)), (r, r * 0.9, r * 0.8), 1, rot=rng.uniform(0, 3))
        n_shrub += 1


def pine(c, hgt, seed):
    rr = np.random.default_rng(seed)
    top = Vector((c[0] + rr.uniform(-0.8, 0.8), c[1] + rr.uniform(-0.4, 0.4), c[2] + hgt))
    mid = Vector(c).lerp(top, 0.5) + Vector((rr.uniform(-0.7, 0.7), 0, 0))
    tube(bark, [c, mid, top], 0.32, 5, BARK, cap=False)
    ico(leaf, top + Vector((0, 0, 0.6)), (2.0, 1.7, 1.2), 1, rot=rr.uniform(0, 3))
    for k in range(4):
        t = 0.38 + 0.15 * k
        p = Vector(c).lerp(top, t)
        a = rr.uniform(0, 2 * math.pi) if k == 0 else a + rr.uniform(1.6, 2.6)
        L = rr.uniform(1.6, 2.6)
        tip = p + Vector((math.cos(a) * L, math.sin(a) * L * 0.6, 0.5))
        tube(bark, [p, tip], 0.14, 4, BARK, cap=False)
        ico(leaf, tip + Vector((0, 0, 0.4)), (rr.uniform(1.9, 2.5), rr.uniform(1.5, 1.9), 0.95), 1, rot=rr.uniform(0, 3))


PINES = [(-44, -3.0, 9), (-26, -2.6, 11), (-14, -3.2, 10), (14, -3.0, 12), (24, -2.4, 9), (42, -3.0, 11), (-52.5, 6, 10), (52.5, 8, 10)]
for i, (px, py, ph) in enumerate(PINES):
    pine((px, py, 0.0), ph, 100 + i)
for i, px in enumerate((-41.0, -38.0, -35.0)):  # 국기 게양대 (가운데 = 태극기)
    tube(paint, [(px, -1.2, 0), (px, -1.2, 17.0 - abs(i - 1) * 1.2)], 0.12, 6, SILVER)
flag = grp("Sch_Flag")
fx, fz = -38.0 + 0.15, 16.6
flag.face([(fx, -1.2, fz - 2.6), (fx + 3.9, -1.25, fz - 2.6), (fx + 3.9, -1.25, fz), (fx, -1.2, fz)], [(0, 0), (1, 0), (1, 1), (0, 1)])
flag.face([(fx, -1.2, fz), (fx + 3.9, -1.25, fz), (fx + 3.9, -1.25, fz - 2.6), (fx, -1.2, fz - 2.6)], [(0, 1), (1, 1), (1, 0), (0, 0)])

# ── 운동장 (마을 3층 앞끝 z 983.25 = y -56.75 까지), 축구 골대, 교문, 화분 ──
yard = grp("Sch_Yard")
Y0 = -56.75
yard.face([(-TX, Y0, ZY + 0.04), (TX, Y0, ZY + 0.04), (TX, YW, ZY + 0.04), (-TX, YW, ZY + 0.04)],
          [(-TX / 16, Y0 / 16), (TX / 16, Y0 / 16), (TX / 16, YW / 16), (-TX / 16, YW / 16)])
net = grp("Sch_Net")
for s in (-1, 1):  # 작은 골대 2개 (양 끝에서 가운데를 봄)
    gx, gy, gw, gh, gd = s * 44.0, -33.0, 3.2, 4.0, 2.4
    bx = gx + s * gd
    for yy in (gy - gw, gy + gw):
        tube(paint, [(gx, yy, ZY), (gx, yy, ZY + gh)], 0.12, 6, WHITE)
        tube(paint, [(gx, yy, ZY + gh), (bx, yy, ZY + gh * 0.8), (bx, yy, ZY)], 0.08, 5, WHITE, cap=False)
    tube(paint, [(gx, gy - gw, ZY + gh), (gx, gy + gw, ZY + gh)], 0.12, 6, WHITE)
    tube(paint, [(bx, gy - gw, ZY + 0.05), (bx, gy + gw, ZY + 0.05)], 0.08, 5, WHITE)
    quads = [[(gx, gy - gw, ZY + gh), (gx, gy + gw, ZY + gh), (bx, gy + gw, ZY + gh * 0.8), (bx, gy - gw, ZY + gh * 0.8)],
             [(bx, gy - gw, ZY + gh * 0.8), (bx, gy + gw, ZY + gh * 0.8), (bx, gy + gw, ZY), (bx, gy - gw, ZY)]]
    for yy in (gy - gw, gy + gw):
        quads.append([(gx, yy, ZY), (gx, yy, ZY + gh), (bx, yy, ZY + gh * 0.8), (bx, yy, ZY)])
    for q in quads:
        net.face(q, [pal(NET)] * 4)  # 한 면만 (Studio에서 반투명으로)
gran = grp("Sch_Granite")
for s in (-1, 1):  # 교문 돌기둥 (계단 2번 끝 양옆, 사진: 화강암 + 연어색 띠 + 초록 갓)
    gx = s * 12.6
    cuboid(gran, (gx - 1.6, Y0 + 0.6, ZY), (gx + 1.6, Y0 + 3.4, ZY + 5.4), None, {"-z", "+z"})
    palbox(paint, (gx - 1.45, Y0 + 0.75, ZY + 5.4), (gx + 1.45, Y0 + 3.25, ZY + 6.3), SALMON, {"-z"})
    palbox(paint, (gx - 2.2, Y0 + 0.1, ZY + 6.3), (gx + 2.2, Y0 + 3.9, ZY + 7.3), GREEN)
    palbox(paint, (gx - 0.45, Y0 + 0.55, ZY + 0.6), (gx + 0.45, Y0 + 0.6, ZY + 4.6), GREEN, {"+y"})  # 세로 초록 명판
    palbox(paint, (gx - 1.6, Y0 + 0.5, ZY), (gx + 1.6, Y0 + 3.5, ZY + 0.35), GREEN, {"-z"})  # 아래 초록 굽
pot = grp("Sch_Paint")
n_pot = 0
for px in (-30.0, -24.0, -18.0, 18.0, 24.0, 30.0):  # 꽃 화분 줄
    prof = [(0.55, 0), (0.35, 0.3), (0.35, 0.6), (0.95, 0.8), (1.15, 1.5)]
    lathe(pot, (px, Y0 + 4.0, ZY), prof, 8, POT)
    ico(grp("Sch_Flower"), Vector((px, Y0 + 4.0, ZY + 1.55)), (1.0, 1.0, 0.45), 1,
        uvfn=(lambda co, nn, i=n_pot: (0.05 + 0.4 * ((co.x * 2 + co.y * 2) % 1), 0.5 * (i % 2) + 0.05 + 0.4 * ((co.z * 3) % 1))))
    n_pot += 1


def tex_flower(size=256):
    """꽃 4칸: 왼아래 주황 금잔화, 왼위 보라 팬지, 오른아래 분홍 철쭉, 오른위 빨강 제라늄 (사이 잎)"""
    U, V = grid(size)
    f1, f2, idv = voronoi(U, V, 24, 24, 91, 0.9, 1.0)
    bl = (1 - sstep(0.2, 0.4, f1)) * (idv > 0.32)
    q = (np.floor(U * 2) + 2 * np.floor(V * 2)).astype(int)
    c0 = np.array([(244, 150, 60), (246, 178, 196), (176, 110, 186), (222, 92, 88)], float)[q] / 255
    c1 = np.array([(252, 214, 90), (255, 226, 232), (224, 170, 230), (246, 150, 130)], float)[q] / 255
    flower = c0 + (c1 - c0) * idv[..., None]
    col = np.where((bl > 0.5)[..., None], flower, rgb(70, 110, 56) * (0.7 + 0.5 * idv)[..., None])
    return col, to_normal(bl * 0.04, 2, 2), 0.85 + 0 * U


MATS = {
    "Facade": material("SchFacade", tex_facade()),
    "Tower": material("SchTower", tex_tower()),
    "Roof": material("SchRoof", tex_roof()),
    "Paint": material("SchPaint", tex_palette()),
    "Clock": material("SchClock", tex_clock()),
    "Brick": material("SchBrick", tex_brick()),
    "Granite": material("SchGranite", tex_granite()),
    "Leaf": material("SchLeaf", tex_leaf()),
    "Yard": material("SchYard", tex_yard()),
    "Flag": material("SchFlag", tex_flag()),
    "Net": material("SchNet", tex_palette()),
    "Flower": material("SchFlower", tex_flower()),
    "Window": material("SchWindow", tex_window()),
}
OBJ = {}
tot = 0
for name, g in G.items():
    me = bpy.data.meshes.new(name)
    g.bm.to_mesh(me)
    g.bm.free()
    me.materials.append(MATS[name.split("_", 1)[1]])
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    OBJ[name] = o
    t = sum(len(p.vertices) - 2 for p in me.polygons)
    tot += t
    INFO.append(f"{name}: 삼각형 {t}")
INFO.append(f"합계 삼각형 {tot}, 둥근 나무 {n_shrub}, 소나무 {len(PINES)}, 화분 {n_pot}")
INFO.append("원점 = 교사 앞면 가운데 바닥 = 마을 (0.49, 29.39 + 2.4, 1040). 운동장 z = -2.4, 앞 끝 y -56.75 (= 마을 z 983.25)")
open(os.path.join(OUT, "school.txt"), "w", encoding="utf-8").write("\n".join(INFO))
print("\n".join(INFO))

bpy.ops.object.select_all(action="DESELECT")
for o in OBJ.values():
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "dalgona_school.glb"), export_format="GLB", use_selection=True)


# ───────────── 미리보기 ─────────────
def flat(name, c, rough=0.9):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*[(v / 255) ** 2.2 for v in c], 1)
    b.inputs["Roughness"].default_value = rough
    return m


bpy.ops.mesh.primitive_plane_add(size=400, location=(0, 0, ZY - 0.02))
bpy.context.object.data.materials.append(flat("pvGround", (150, 170, 110)))
person = []
for c, sz in (((0, 0, 4.4), (0.55, 0.55, 0.55)), ((0, 0, 2.9), (0.75, 0.4, 0.95)), ((0, 0, 1.0), (0.55, 0.35, 1.0))):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1, location=c)
    o = bpy.context.object
    o.scale = sz
    o.data.materials.append(flat("pvPerson", (210, 110, 120)))
    person.append(o)
for o, c in zip(person, (4.4, 2.9, 1.0)):
    o.location = (4, -40, ZY + c)
w = bpy.data.worlds.new("w")
scene.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (.58, .74, .98, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
bpy.ops.object.light_add(type="SUN", rotation=(1.05, .15, -.65))
sun = bpy.context.object.data
sun.energy, sun.angle, sun.color = 3.4, .5, (1, .88, .72)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.engine = "CYCLES"
scene.cycles.samples = 16 if QUICK else 64
scene.cycles.use_denoising = True
scene.view_settings.view_transform = "AgX"


def look(loc, tgt, lens, res, name):
    cam.location = loc
    cam.rotation_mode = "QUATERNION"
    cam.rotation_quaternion = (Vector(tgt) - Vector(loc)).to_track_quat("-Z", "Y")
    cam.data.lens = lens
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.filepath = os.path.join(OUT, name)
    bpy.ops.render.render(write_still=True)


look((0, -66, 4), (0, 0, 8), 28, (1280, 720), "school_gate.png")          # 사진 1: 교문에서
if not QUICK:
    look((0, -40, 6), (0, 0, 10), 30, (1280, 720), "school_front.png")    # 사진 2: 운동장 가운데에서
    look((-45, -55, 8), (5, 0, 8), 26, (1280, 720), "school_corner.png")  # 사진 3: 운동장 구석에서
    look((10, -14, 6), (0, 0, 14), 30, (1000, 800), "school_tower.png")
