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
BAY_COLORS = [(224, 190, 182), (166, 196, 152), (230, 212, 156), (236, 234, 226)]  # 분홍·초록·노랑·하양 (12-13 사용자 "너무 쨍해" → 빛바랜 파스텔)


def tex_facade(pw=512, ph=640, seed=1):
    """칸 벽 모음 (가로 4칸 = 분홍·초록·노랑·하양). 한 칸 = BW × WH. 2층마다 창 3개 (회색 새시, 하늘색 유리, 커튼 몇 개)"""
    U, V = grid(pw * 4, ph)
    col_i = np.floor(U * 4).astype(int)
    x = (U * 4 % 1) * BW
    z = V * WH
    base = np.array(BAY_COLORS, float)[col_i] / 255
    col = base * (0.92 + 0.12 * pfbm(U, V, 16, 4, seed, 4))[..., None]
    h = np.zeros_like(U)
    # 층 사이 띠·처마 밑 띠·바닥 굽
    band = ((z > FH) & (z < FH + 0.45)) | (z > WH - 0.6)
    col = np.where(band[..., None], col * 0.86, col)
    plinth = z < 1.0
    col = np.where(plinth[..., None], rgb(132, 130, 126) * (0.9 + 0.15 * pfbm(U, V, 40, 4, seed + 2, 3))[..., None], col)
    h += band * 0.03
    # 창
    for f in range(2):
        z0, z1 = f * FH + 2.3, f * FH + 6.7
        for c in (BW / 6, BW / 2, BW * 5 / 6):
            x0, x1 = c - 1.85, c + 1.85
            inwin = (x > x0) & (x < x1) & (z > z0) & (z < z1)
            lx, lz = x - x0, z - z0
            fr = (lx < 0.16) | (lx > x1 - x0 - 0.16) | (lz < 0.16) | (lz > z1 - z0 - 0.16)
            mull = (np.abs(lx - (x1 - x0) / 2) < 0.07) | (np.abs(lz - (z1 - z0) * 0.72) < 0.07)
            sky = 0.75 + 0.25 * (lz / (z1 - z0))
            glass = rgb(126, 148, 160) * sky[..., None]
            glass = mix(glass, rgb(205, 225, 235), sstep(0.55, 0.9, pfbm(U, V, 8, 3, seed + 5, 2)) * 0.35)
            # 커튼 (창마다 다르게: 왼쪽 반·오른쪽 반·없음)
            k = int(_h(int(c * 10), f, seed + 7) * 3)
            cur = ((k == 0) & (lx < (x1 - x0) * 0.45)) | ((k == 1) & (lx > (x1 - x0) * 0.6))
            cur = cur & (lz < (z1 - z0) * 0.7)
            glass = np.where(cur[..., None], rgb(238, 230, 208) * (0.9 + 0.1 * np.sin(lx * 30))[..., None], glass)
            win = np.where((fr | mull)[..., None], rgb(206, 210, 212), glass)
            col = np.where(inwin[..., None], win, col)
            h -= inwin * (~(fr | mull)) * 0.12
            sill = (x > x0 - 0.2) & (x < x1 + 0.2) & (z > z0 - 0.3) & (z <= z0)
            col = np.where(sill[..., None], rgb(214, 212, 206), col)
            h += sill * 0.05
    return col, to_normal(h, BW * 4, WH), 0.85 - 0.6 * (h < -0.05).astype(float)


def tex_tower(w=512, ht=1024, seed=11):
    """시계탑 앞면 12 × 27: 하얀 벽, 1층 유리 현관문, 2층 큰 아치 창 (파란 새시), 꼭대기 박공"""
    U, V = grid(w, ht)
    x, z = U * 12 - 6, V * 27
    col = np.ones((ht, w, 3)) * rgb(240, 240, 234) * (0.93 + 0.08 * pfbm(U, V, 6, 12, seed, 4))[..., None]
    h = np.zeros_like(U)
    blue = rgb(78, 106, 152)
    # 1층 현관 유리문
    door = (np.abs(x) < 3.2) & (z < 6.6)
    dfr = door & ((np.abs(x) > 3.0) | (z > 6.4) | (np.abs(x) < 0.1) | (np.abs(np.abs(x) - 1.6) < 0.08) | (np.abs(z - 5.0) < 0.08))
    col = np.where(door[..., None], rgb(70, 96, 110) * (0.8 + 0.3 * V)[..., None], col)
    col = np.where(dfr[..., None], blue, col)
    h -= door * 0.12
    # 2층 아치 창 (사각 + 반원)
    cz, r = 15.6, 3.6
    arch = ((np.abs(x) < r) & (z > 9.6) & (z < cz)) | ((np.hypot(x, z - cz) < r) & (z >= cz))
    inner = ((np.abs(x) < r - 0.35) & (z > 9.95) & (z < cz)) | ((np.hypot(x, z - cz) < r - 0.35) & (z >= cz))
    grid_l = (np.abs(x % 1.2 - 0.6) > 0.52) | (np.abs((z - 9.6) % 1.6 - 0.8) > 0.72)
    glass = rgb(78, 108, 120) * (0.85 + 0.3 * pfbm(U, V, 4, 8, seed + 3, 2))[..., None]
    col = np.where(arch[..., None], blue, col)
    col = np.where((inner & ~grid_l)[..., None], glass, col)
    h -= inner * 0.15
    # 층 띠 (파란 줄) + 박공 테두리
    stripe = (np.abs(z - 8.2) < 0.25)
    col = np.where(stripe[..., None], blue, col)
    gab = (z > 24.0) & (np.abs(z - (27 - np.abs(x) * 0.5)) < 0.3)
    col = np.where(gab[..., None], blue, col)
    return col, to_normal(h, 12, 27), 0.8 + 0 * U


def tex_roof(size=512, seed=21):
    """갈색 금속 기와 지붕: 세로 골 (v 방향 = 물매), 한 장 4 × 4"""
    U, V = grid(size)
    s = np.abs(np.sin(np.pi * U * 4))
    col = np.ones((size, size, 3)) * rgb(122, 86, 78) * (0.82 + 0.22 * s)[..., None]
    col *= (0.9 + 0.14 * pfbm(U, V, 4, 4, seed, 4))[..., None]
    rows = (V * 8) % 1
    col *= (1 - 0.18 * sstep(0.88, 1.0, rows))[..., None]
    return col, to_normal(s * 0.03 - sstep(0.88, 1.0, rows) * 0.01, 4, 4), 0.55 + 0.1 * (1 - s)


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


PAL = [(62, 70, 96), (82, 108, 156), (240, 240, 236), (192, 196, 200), (176, 172, 164), (96, 72, 52), (146, 182, 150), (204, 200, 192),
       (244, 150, 44), (172, 92, 176), (226, 226, 226), (60, 70, 80), (222, 224, 228), (128, 62, 52), (226, 164, 150), (116, 92, 66)]
NAVY, BLUE, WHITE, STEEL, CONC, BARK, GREEN, POT, ORANGE, PURPLE, NET, DARK, SILVER, COPING, SALMON, SOIL = range(16)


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
fac, roof, paint, tower = grp("Sch_Facade"), grp("Sch_Roof"), grp("Sch_Paint"), grp("Sch_Tower")
D = 16.0
ORDER = [0, 1, 2, None, 0, 1, 2]  # 왼쪽 → 오른쪽 (앞에서 볼 때)
x = -48.0
for ci in ORDER:
    if ci is None:
        x += 12
        continue
    x0, x1 = x, x + BW

    def fuv(ax, sg, p, x0=x0, ci=ci):
        if ax == 1:  # 앞뒤
            lx = (p[0] - x0) if sg < 0 else (x0 + BW - p[0])
            return (ci / 4 + lx / BW / 4, p[2] / WH)
        return (ci / 4 + (p[1] / D) / 4 * (1 if sg > 0 else -1) % 0.25, p[2] / WH)  # 옆 (끝 칸만 보임)
    skip = {"-z", "+z"} | ({"-x"} if x0 > -48 else set()) | ({"+x"} if x1 < 48 else set())
    cuboid(fac, (x0, 0, 0), (x1, D, WH), fuv, skip)
    x = x1
# 모임지붕 + 남색 처마
O, RZ = 0.9, 5.2
ex0, ex1, ey0, ey1 = -48 - O, 48 + O, -O, D + O
rx = 48 + O - (D / 2 + O)
roof_pts = {"f": [(ex0, ey0, WH), (ex1, ey0, WH), (rx, D / 2, WH + RZ), (-rx, D / 2, WH + RZ)],
            "b": [(ex1, ey1, WH), (ex0, ey1, WH), (-rx, D / 2, WH + RZ), (rx, D / 2, WH + RZ)],
            "l": [(ex0, ey1, WH), (ex0, ey0, WH), (-rx, D / 2, WH + RZ)],
            "r": [(ex1, ey0, WH), (ex1, ey1, WH), (rx, D / 2, WH + RZ)]}
for k, pts in roof_pts.items():
    if k in "fb":
        uv = [(p[0] / 4, math.hypot(p[1] - D / 2, p[2] - WH - RZ) / 4) for p in pts]
    else:
        uv = [(p[1] / 4, math.hypot(p[0] - (rx if k == "r" else -rx), p[2] - WH - RZ) / 4) for p in pts]
    roof.face(pts, uv)
for a, b in (((ex0, ey0), (ex1, ey0)), ((ex1, ey0), (ex1, ey1)), ((ex1, ey1), (ex0, ey1)), ((ex0, ey1), (ex0, ey0))):
    paint.face([(a[0], a[1], WH - 0.75), (b[0], b[1], WH - 0.75), (b[0], b[1], WH), (a[0], a[1], WH)], [pal(NAVY)] * 4)
paint.face([(ex0, ey0, WH - 0.75), (ex0, ey1, WH - 0.75), (ex1, ey1, WH - 0.75), (ex1, ey0, WH - 0.75)], [pal(NAVY)] * 4)  # 처마 밑
# 지붕 위 작은 박공 2개 (사진: 양쪽 끝 하얀 삼각 + 남색 테)
for gx in (-38.0, 38.0):
    yb, zb = 1.2, WH + RZ * (1.2 + O) / (D / 2 + O)
    w, hh, dp = 2.6, 2.4, 3.5
    tri = [(gx - w, yb, zb), (gx + w, yb, zb), (gx, yb, zb + hh)]
    paint.face(tri, [pal(WHITE)] * 3)
    for s in (-1, 1):
        roof.face([(gx + s * (w + 0.3), yb - 0.2, zb - 0.1), (gx, yb - 0.2, zb + hh + 0.25), (gx, yb + dp, zb + hh + 0.25), (gx + s * (w + 0.3), yb + dp, zb - 0.1)][::(1 if s > 0 else -1)],
                  [(0, 0), (0.8, 0), (0.8, 1), (0, 1)][::(1 if s > 0 else -1)])
# 시계탑 (12 × 18, 높이 24 + 박공 3, 앞으로 2 나옴)
TY0, TH, TG = -2.0, 24.0, 3.0


def tuv(ax, sg, p):
    if ax == 1 and sg < 0:
        return ((p[0] + 6) / 12, p[2] / 27)
    return (0.02 + 0.08 * ((p[1] - TY0) / (D - TY0)), p[2] / 27 * 0.85)
cuboid(tower, (-6, TY0, 0), (6, D + 0.5, TH), tuv, {"-z", "+z"})
tower.face([(-6, TY0, TH), (6, TY0, TH), (0, TY0, TH + TG)], [(0, TH / 27), (1, TH / 27), (0.5, 1)])
tower.face([(6, D + 0.5, TH), (-6, D + 0.5, TH), (0, D + 0.5, TH + TG)], [(0.02, 0.8), (0.1, 0.8), (0.06, 0.85)])
for s in (-1, 1):
    pts = [(s * 6.6, TY0 - 0.6, TH - 0.3), (0, TY0 - 0.6, TH + TG + 0.15), (0, D + 1.0, TH + TG + 0.15), (s * 6.6, D + 1.0, TH - 0.3)]
    roof.face(pts if s > 0 else pts[::-1], [(0, 0), (1.7, 0), (1.7, 5), (0, 5)] if s > 0 else [(0, 5), (1.7, 5), (1.7, 0), (0, 0)])
paint.face([(-6.6, TY0 - 0.6, TH - 0.3), (6.6, TY0 - 0.6, TH - 0.3), (0, TY0 - 0.6, TH + TG + 0.15)][::-1], [pal(NAVY)] * 3)  # 박공 처마 테 (뒤)
# 시계
clock = grp("Sch_Clock")
cz, cr, n = 20.9, 2.1, 20
ring = [(math.cos(2 * math.pi * j / n), math.sin(2 * math.pi * j / n)) for j in range(n)]
clock.face([(cr * c, TY0 - 0.12, cz + cr * s) for c, s in ring][::-1], [(0.5 + 0.5 * c, 0.5 + 0.5 * s) for c, s in ring][::-1])
tube(paint, [(cr * c, TY0 - 0.12, cz + cr * s) for c, s in ring + ring[:1]], 0.16, 6, BLUE, cap=False)
# 파란 현관 지붕 + 기둥
palbox(paint, (-9, -7.5, 7.4), (9, TY0, 8.6), BLUE)
for px in (-8.2, 8.2):
    palbox(paint, (px - 0.35, -7.2, 0), (px + 0.35, -6.5, 7.4), BLUE)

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
        ico(leaf, Vector((xj, yy + rng.uniform(-0.4, 0.4), r * 0.5)), (r, r * 0.9, r * 0.8), 2, rot=rng.uniform(0, 3))
        n_shrub += 1


def pine(c, hgt, seed):
    rr = np.random.default_rng(seed)
    top = Vector((c[0] + rr.uniform(-0.8, 0.8), c[1] + rr.uniform(-0.4, 0.4), c[2] + hgt))
    mid = Vector(c).lerp(top, 0.5) + Vector((rr.uniform(-0.7, 0.7), 0, 0))
    tube(bark, [c, mid, top], 0.32, 6, BARK)
    ico(leaf, top + Vector((0, 0, 0.6)), (2.0, 1.7, 1.2), 2, rot=rr.uniform(0, 3))
    for k in range(4):
        t = 0.38 + 0.15 * k
        p = Vector(c).lerp(top, t)
        a = rr.uniform(0, 2 * math.pi) if k == 0 else a + rr.uniform(1.6, 2.6)
        L = rr.uniform(1.6, 2.6)
        tip = p + Vector((math.cos(a) * L, math.sin(a) * L * 0.6, 0.5))
        tube(bark, [p, tip], 0.14, 5, BARK, cap=False)
        ico(leaf, tip + Vector((0, 0, 0.4)), (rr.uniform(1.9, 2.5), rr.uniform(1.5, 1.9), 0.95), 2, rot=rr.uniform(0, 3))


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
    prof = [(0.55, 0), (0.55, 0.2), (0.35, 0.3), (0.35, 0.6), (0.95, 0.8), (1.15, 1.5), (1.05, 1.55)]
    lathe(pot, (px, Y0 + 4.0, ZY), prof, 10, POT)
    ico(grp("Sch_Flower"), Vector((px, Y0 + 4.0, ZY + 1.55)), (1.0, 1.0, 0.45), 2,
        uvfn=(lambda co, nn, i=n_pot: (0.25 + 0.5 * (i % 2) + 0.2 * math.sin(co.x * 7), 0.5 + 0.2 * math.cos(co.y * 7))))
    n_pot += 1


def tex_flower(size=256):
    """화분 꽃: 왼쪽 반 = 주황·노랑 금잔화, 오른쪽 반 = 보라 팬지 + 잎"""
    U, V = grid(size)
    f1, f2, idv = voronoi(U, V, 24, 24, 91, 0.9, 1.0)
    bloom = (1 - sstep(0.2, 0.4, f1)) * (idv > 0.35)
    left = U < 0.5
    c1 = np.where(left[..., None], mix(np.ones((size, size, 3)) * rgb(244, 150, 40), rgb(250, 206, 60), idv), mix(np.ones((size, size, 3)) * rgb(160, 80, 170), rgb(220, 150, 220), idv))
    col = np.where((bloom > 0.5)[..., None], c1, rgb(60, 100, 50) * (0.7 + 0.5 * idv)[..., None])
    return col, to_normal(bloom * 0.04, 2, 2), 0.85 + 0 * U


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
w.node_tree.nodes["Background"].inputs[0].default_value = (.72, .82, 1, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
bpy.ops.object.light_add(type="SUN", rotation=(.85, .1, -.5))
sun = bpy.context.object.data
sun.energy, sun.angle, sun.color = 3.0, .3, (1, .96, .88)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.engine = "CYCLES"
scene.cycles.samples = 16 if QUICK else 64
scene.cycles.use_denoising = True
scene.view_settings.view_transform = "Standard"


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
