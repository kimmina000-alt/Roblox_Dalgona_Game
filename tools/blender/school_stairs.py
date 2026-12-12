# 달고나 마을 학교 올라가는 계단 (2026-12-13 사용자 사진: 동네 콘크리트 계단 — 가운데 스테인리스 난간이 계단을 둘로 나누고,
#   옆에 같은 기울기 콘크리트 비탈길 + 띄엄띄엄 하얀 연석 블록, 중간 쉼참, 위쪽 양옆 스테인리스 난간, 디딤판 앞쪽 미끄럼 방지 홈).
# 마을 2줄 (편집 화면 DalgonaVillage.North.Stair1·Stair2 자리): 1번 = 1층 → 2층 (높이 14, 길이 48), 2번 = 2층 → 3층 (높이 14, 길이 54).
# 1 Blender 단위 = 1 스터드. 원점 = 계단 첫 단 앞 바닥 가운데, +Y = 올라가는 쪽, +Z = 위, 폭 X ±9.6.
#   Roblox로 가져오면 (x,y,z) → (-x, z, y)라서 내보낼 때만 X를 뒤집음 → Roblox에서 +Z = 올라가는 쪽, +X = 비탈길 쪽.
# 가벼움: 계단 한 줄 약 1,500 삼각형, 그림은 색·노멀 몇 장. 밟는 판정은 Studio에서 투명 Part로 (메시는 충돌 끔).
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/school_stairs.py -- <출력 폴더> [quick]
#   → <출력>/dalgona_school_stairs.glb (S1_*, S2_* 메시), stairs_*.png 미리보기, stairs.txt (치수·삼각형)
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
def tex_tread(size=512, seed=1):
    """디딤판: u = 폭 방향 (한 장 4 스터드), v 0 = 단 앞 코 → 1 = 단 뒤. 앞쪽에 미끄럼 방지 홈 4줄"""
    U, V = grid(size)
    col = np.ones((size, size, 3)) * rgb(176, 172, 164)
    col *= (0.88 + 0.2 * pfbm(U, V, 6, 6, seed, 5))[..., None]
    groove = np.zeros_like(U)
    for c in (0.07, 0.13, 0.19, 0.25):
        groove = np.maximum(groove, 1 - sstep(0.008, 0.018, np.abs(V - c)))
    col = mix(col, rgb(110, 108, 104), groove * 0.85)
    nose = 1 - sstep(0.0, 0.03, V)  # 코 모서리 닳은 자국
    col = mix(col, rgb(150, 146, 138), nose * 0.5)
    dirt = sstep(0.55, 0.85, pfbm(U, V, 3, 3, seed + 4, 4))
    col = mix(col, rgb(130, 124, 112), dirt * 0.25)
    h = -groove * 0.02 + pfbm(U, V, 40, 40, seed + 2, 2) * 0.004
    return col, to_normal(h, 4, 3), 0.9 + 0 * U


def tex_concrete(size=512, seed=11, tint=(184, 180, 172)):
    """옆벽·챌판·쉼참: 거푸집 자국 살짝 + 빗물 얼룩. 한 장 = 4 × 4"""
    U, V = grid(size)
    col = np.ones((size, size, 3)) * rgb(*tint)
    col *= (0.88 + 0.2 * pfbm(U, V, 5, 5, seed, 5))[..., None]
    seam = 1 - sstep(0.004, 0.01, np.abs(((V * 2) % 1) - 0.5))  # 거푸집 이음 (가로 2줄)
    col *= (1 - 0.08 * seam)[..., None]
    rain = sstep(0.5, 0.9, pfbm(U, V, 28, 2, seed + 3, 3))
    col = mix(col, rgb(140, 136, 128), rain * 0.18)
    pores = sstep(0.8, 0.84, pfbm(U, V, 64, 64, seed + 5, 2))
    col *= (1 - 0.15 * pores)[..., None]
    h = -seam * 0.006 - pores * 0.004 + pfbm(U, V, 32, 32, seed + 7, 2) * 0.004
    return col, to_normal(h, 4, 4), 0.92 + 0 * U


def tex_ramp(size=512, seed=21):
    """비탈길: 미끄럼 방지 가로 홈 (0.5마다, v = 올라가는 쪽), 바퀴 자국. 한 장 = 4 × 4"""
    U, V = grid(size)
    col = np.ones((size, size, 3)) * rgb(168, 164, 156)
    col *= (0.86 + 0.22 * pfbm(U, V, 5, 5, seed, 5))[..., None]
    g = 1 - sstep(0.03, 0.09, np.abs(((V * 8) % 1) - 0.5) * 2 * 0.5)
    col = mix(col, rgb(118, 114, 108), g * 0.7)
    track = sstep(0.6, 0.9, pfbm(U, V, 2, 8, seed + 3, 3))
    col = mix(col, rgb(140, 134, 124), track * 0.2)
    h = -g * 0.02 + pfbm(U, V, 32, 32, seed + 5, 2) * 0.004
    return col, to_normal(h, 4, 4), 0.92 + 0 * U


def tex_curb(size=256, seed=31):
    """연석 블록: 하얗게 칠한 콘크리트, 모서리 깨짐·때"""
    U, V = grid(size)
    col = np.ones((size, size, 3)) * rgb(226, 224, 216) * (0.9 + 0.14 * pfbm(U, V, 4, 4, seed, 4))[..., None]
    chip = sstep(0.75, 0.78, pfbm(U, V, 8, 8, seed + 3, 5))
    col = mix(col, rgb(160, 156, 148), chip)
    grime = sstep(0.0, 0.5, 1 - V) * 0.25
    col = mix(col, rgb(130, 126, 116), grime)
    return col, to_normal(-chip * 0.006, 2, 2), 0.85 + 0 * U


def tex_steel(size=256, seed=41):
    """스테인리스 관: 길이 방향 헤어라인 (u = 관 둘레, v = 길이)"""
    U, V = grid(size)
    s = pfbm(U, V, 96, 2, seed, 3)
    col = np.ones((size, size, 3)) * rgb(204, 206, 210) * (0.88 + 0.18 * s)[..., None]
    return col, to_normal(s * 0.001, 1, 4), 0.22 + 0.12 * s


# ───────────── 메시 ─────────────
class Group:
    def __init__(s, name):
        s.name = name
        s.bm = bmesh.new()
        s.uv = s.bm.loops.layers.uv.new("UVMap")

    def quad(s, pts, uvs, smooth=False):
        vs = [s.bm.verts.new(Vector(p)) for p in pts]
        f = s.bm.faces.new(vs)
        f.smooth = smooth
        for l, t in zip(f.loops, uvs):
            l[s.uv].uv = t
        return f

    def add(s, verts, faces, uvs, smooth=True):
        vs = [s.bm.verts.new(Vector(v)) for v in verts]
        for f, fu in zip(faces, uvs):
            face = s.bm.faces.new([vs[i] for i in f])
            face.smooth = smooth
            for l, t in zip(face.loops, fu):
                l[s.uv].uv = t


G = {}


def grp(name):
    if name not in G:
        G[name] = Group(name)
    return G[name]


def prism(g, pts, x0, x1, tile=4.0, ends=True):
    """옆에서 본 다각형 pts [(y, z) …, 반시계] 를 X 방향으로 x0..x1 두께로 세움 (볼록 다각형만)"""
    n = len(pts)
    for k in range(n):
        (ya, za), (yb, zb) = pts[k], pts[(k + 1) % n]
        L = math.hypot(yb - ya, zb - za)
        s0 = sum(math.hypot(pts[i + 1][0] - pts[i][0], pts[i + 1][1] - pts[i][1]) for i in range(k))
        g.quad([(x0, ya, za), (x0, yb, zb), (x1, yb, zb), (x1, ya, za)][::-1],
               [(x0 / tile, s0 / tile), (x0 / tile, (s0 + L) / tile), (x1 / tile, (s0 + L) / tile), (x1 / tile, s0 / tile)][::-1])
    if ends:
        g.add([(x0, y, z) for y, z in pts], [list(range(n))[::-1]], [[(y / tile, z / tile) for y, z in pts][::-1]], False)
        g.add([(x1, y, z) for y, z in pts], [list(range(n))], [[(y / tile, z / tile) for y, z in pts]], False)


def sbox(g, a, b, w, h, tile=2.0):
    """두 점 a→b 사이 네모 막대 (폭 w, 높이 h, 위 = +Z 쪽으로 세움), 마구리 없음"""
    a, b = Vector(a), Vector(b)
    d = (b - a)
    z = d.normalized()
    x = Vector((0, 0, 1)).cross(z)
    if x.length < 1e-4:
        x = Vector((1, 0, 0))
    x.normalize()
    y = z.cross(x)
    c = [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)]
    verts = [a + x * cx + y * cy for cx, cy in c] + [b + x * cx + y * cy for cx, cy in c]
    faces, uvs = [], []
    for k in range(4):
        k2 = (k + 1) % 4
        faces.append([k, k2, 4 + k2, 4 + k])
        uvs.append([(k / 4, 0), ((k + 1) / 4, 0), ((k + 1) / 4, d.length / tile), (k / 4, d.length / tile)])
    g.add(verts, faces, uvs, False)


def tube(g, pts, r, sides=8, tile=2.0, cap=True):
    pts = [Vector(p) for p in pts]
    verts, faces, uvs = [], [], []
    L, ring, prev = 0, [], None
    for i, p in enumerate(pts):
        if 0 < i < len(pts) - 1:
            d = ((pts[i + 1] - p).normalized() + (p - pts[i - 1]).normalized()).normalized()
        else:
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        x = d.orthogonal().normalized() if prev is None else (prev - d * prev.dot(d)).normalized()
        prev = x
        y = d.cross(x)
        if i:
            L += (p - pts[i - 1]).length
        ring.append(L)
        for k in range(sides):
            a = 2 * math.pi * k / sides
            verts.append(p + (x * math.cos(a) + y * math.sin(a)) * r)
    for i in range(len(pts) - 1):
        for k in range(sides):
            k2 = (k + 1) % sides
            faces.append([i * sides + k, i * sides + k2, (i + 1) * sides + k2, (i + 1) * sides + k])
            uvs.append([(k / sides, ring[i] / tile), ((k + 1) / sides, ring[i] / tile), ((k + 1) / sides, ring[i + 1] / tile), (k / sides, ring[i + 1] / tile)])
    if cap:
        n = len(pts) - 1
        faces.append(list(range(sides))[::-1])
        uvs.append([(0.5, 0.5)] * sides)
        faces.append([n * sides + k for k in range(sides)])
        uvs.append([(0.5, 0.5)] * sides)
    g.add(verts, faces, uvs)


# ───────────── 계단 한 줄 ─────────────
W_IN, W_OUT = 8.6, 9.6          # 안쪽 폭 끝 / 옆벽 바깥 (X ±)
X_STEP0, X_STEP1 = -8.6, 2.6    # 계단 (폭 11.2)
CURBS = False  # 2026-12-13 사용자: 비탈길 하얀 연석 블록 없앰
X_RAMP0, X_RAMP1 = 2.6, 8.6     # 비탈길 (폭 6), 사이 연석 블록
X_MID = -3.0                    # 가운데 난간 (계단을 둘로 나눔)
RISE_N, LANDING = 16, 6.0       # 단 16개 (8 + 쉼참 + 8)
RAIL_H, WALL_H = 2.8, 1.1       # 난간 높이 (단 코 위), 옆벽 높이 (기울기 선 위)
INFO = []


def flight(pre, H, R):
    T = (R - LANDING) / (RISE_N - 1)   # 7T + L + 8T = R
    r = H / RISE_N
    con, tread, ramp, curb, steel = (grp(pre + n) for n in ("Concrete", "Tread", "Ramp", "Curb", "Steel"))
    fronts = []
    y = 0.0
    for k in range(1, RISE_N + 1):
        d = LANDING if k == 8 else (R - y if k == RISE_N else T)
        z0, z1 = (k - 1) * r, k * r
        fronts.append((y, z1))
        # 챌판 (앞 세운 면)
        con.quad([(X_STEP0, y, z0), (X_STEP1, y, z0), (X_STEP1, y, z1), (X_STEP0, y, z1)],
                 [(X_STEP0 / 4, z0 / 4), (X_STEP1 / 4, z0 / 4), (X_STEP1 / 4, z1 / 4), (X_STEP0 / 4, z1 / 4)])
        # 디딤판: 앞 T만큼 홈 무늬 (v 0..1), 쉼참 나머지는 민무늬 (v 0.6..0.95)
        a = min(d, T)
        tread.quad([(X_STEP0, y, z1), (X_STEP1, y, z1), (X_STEP1, y + a, z1), (X_STEP0, y + a, z1)],
                   [(X_STEP0 / 4, 0), (X_STEP1 / 4, 0), (X_STEP1 / 4, 1), (X_STEP0 / 4, 1)])
        if d > a + 1e-6:
            tread.quad([(X_STEP0, y + a, z1), (X_STEP1, y + a, z1), (X_STEP1, y + d, z1), (X_STEP0, y + d, z1)],
                       [(X_STEP0 / 4, 0.6), (X_STEP1 / 4, 0.6), (X_STEP1 / 4, 0.95), (X_STEP0 / 4, 0.95)])
        # 비탈길 쪽 옆면 (단마다 네모, 바닥까지)
        con.quad([(X_STEP1, y, 0), (X_STEP1, y + d, 0), (X_STEP1, y + d, z1), (X_STEP1, y, z1)],
                 [(y / 4, 0), ((y + d) / 4, 0), ((y + d) / 4, z1 / 4), (y / 4, z1 / 4)])
        y += d
    # 비탈길 (같은 기울기, 끝 = 계단 맨 위 높이)
    L = math.hypot(R, H)
    ramp.quad([(X_RAMP0, 0, 0), (X_RAMP1, 0, 0), (X_RAMP1, R, H), (X_RAMP0, R, H)],
              [(X_RAMP0 / 4, 0), (X_RAMP1 / 4, 0), (X_RAMP1 / 4, L / 4), (X_RAMP0 / 4, L / 4)])
    # 옆벽 두 개 (기울기 선 + WALL_H, 쉼참 구간은 계단 쪽만 평평하게 안 함 = 단순)
    for x0, x1 in ((-W_OUT, -W_IN), (W_IN, W_OUT)):
        prism(con, [(0, 0), (R, 0), (R, H + WALL_H), (0, WALL_H)], x0, x1)
    # 하얀 연석 블록: 비탈길 계단 쪽 가장자리에 띄엄띄엄 (사진처럼 2.4 길이, 2.4 간격)
    s = math.atan2(H, R)
    n = 0
    t = 1.2
    while CURBS and t + 2.4 < L - 0.6:
        yc, zc = (t + 1.2) * math.cos(s), (t + 1.2) * math.sin(s)
        M = Matrix.Translation((X_RAMP0 + 0.4, yc, zc)) @ Matrix.Rotation(s, 4, "X")
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=(0.7, 2.4, 0.7), verts=bm.verts)
        bmesh.ops.translate(bm, vec=(0, 0, 0.35), verts=bm.verts)
        bmesh.ops.transform(bm, matrix=M, verts=bm.verts)
        for f in bm.faces:
            nrm = f.normal
            ax = int(np.argmax([abs(nrm.x), abs(nrm.y), abs(nrm.z)]))
            curb.add([tuple(v.co) for v in f.verts], [[0, 1, 2, 3]],
                     [[((v.co.y if ax != 1 else v.co.x) / 2, (v.co.z if ax != 2 else v.co.x) / 2) for v in f.verts]], False)
        bm.free()
        n += 1
        t += 4.8
    # 단 코 선 (난간 기준): 1단 코 → 8단 코 → 쉼참 → 9단 코 한 칸 앞 → 16단 코 → 반 칸 더
    y8, z8 = fronts[7]
    y9 = fronts[8][0]
    y16, z16 = fronts[15]
    nose = [(0.0, r), (y8, z8), (y9 - T, z8), (y16, z16), (min(y16 + T * 0.6, R - 0.3), z16)]
    # 가운데 난간: 윗대 + 아랫대 + 세로살 (사진처럼 촘촘), 기둥은 꺾이는 곳마다
    top = [(X_MID, yy, zz + RAIL_H) for yy, zz in nose]
    low = [(X_MID, yy, zz + 0.55) for yy, zz in nose]
    tube(steel, top, 0.13, 8)
    tube(steel, low, 0.07, 6)
    for (ya, za), (yb, zb) in zip(nose, nose[1:]):
        seg = math.hypot(yb - ya, zb - za)
        m = max(1, round(seg / 0.9))
        for i in range(m + (1 if (yb, zb) == nose[-1] else 0)):
            f = i / m
            yy, zz = ya + (yb - ya) * f, za + (zb - za) * f
            if i == 0:
                tube(steel, [(X_MID, yy, zz - 0.05), (X_MID, yy, zz + RAIL_H)], 0.1, 6)  # 기둥 (단에 박힘)
            else:
                sbox(steel, (X_MID, yy, zz + 0.55), (X_MID, yy, zz + RAIL_H), 0.06, 0.06)
    tube(steel, [(X_MID, nose[-1][0], nose[-1][1] - 0.05), (X_MID, nose[-1][0], nose[-1][1] + RAIL_H)], 0.1, 6)
    # 옆벽 위 난간: 윗대 + 기둥 3마다 (양쪽)
    for xw in (-(W_IN + W_OUT) / 2, (W_IN + W_OUT) / 2):
        def wz(yy):
            return WALL_H + H * yy / R
        ys = [0.3, R - 0.3]
        tube(steel, [(xw, yy, wz(yy) + 2.2) for yy in ys], 0.11, 8)
        m = max(1, round((R - 0.6) / 3.2))
        for i in range(m + 1):
            yy = 0.3 + (R - 0.6) * i / m
            tube(steel, [(xw, yy, wz(yy) - 0.05), (xw, yy, wz(yy) + 2.2)], 0.08, 6, cap=False)
        tube(steel, [(xw, yy, wz(yy) + 1.1) for yy in ys], 0.06, 6)
    INFO.append(f"{pre}: 높이 {H}, 길이 {R}, 단 {RISE_N} (단 높이 {r:.3f}, 디딤 {T:.3f}), 쉼참 {LANDING} (8단 위, y {fronts[7][0]:.2f}~{fronts[8][0]:.2f}), 연석 {n}개")
    INFO.append(f"{pre} 단 앞 y·윗면 z: " + ", ".join(f"{yy:.3f}/{zz:.3f}" for yy, zz in fronts))


FLIGHTS = [("S1_", 14.0, 48.0), ("S2_", 14.0, 54.0)]
for pre, H, R in FLIGHTS:
    flight(pre, H, R)

MATS = {
    "Concrete": material("SConcrete", tex_concrete()),
    "Tread": material("STread", tex_tread()),
    "Ramp": material("SRamp", tex_ramp()),
    "Curb": material("SCurb", tex_curb()),
    "Steel": material("SSteel", tex_steel(), metal=1.0),
}
OBJ = {}
for name, g in G.items():
    if not g.bm.faces:
        g.bm.free()
        continue
    me = bpy.data.meshes.new(name)
    bmesh.ops.remove_doubles(g.bm, verts=g.bm.verts[:], dist=1e-5) if name.endswith("Steel") is False and False else None
    g.bm.to_mesh(me)
    g.bm.free()
    me.materials.append(MATS[name.split("_", 1)[1]])
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    OBJ[name] = o
for pre, H, R in FLIGHTS:
    tri = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for n, o in OBJ.items() if n.startswith(pre))
    INFO.append(f"{pre} 삼각형 {tri}")
open(os.path.join(OUT, "stairs.txt"), "w", encoding="utf-8").write("\n".join(INFO))
print("\n".join(INFO))

# ───────────── 내보내기 (X 뒤집기: Roblox 가져오기 (x,y,z) → (-x,z,y) 맞춤), 2번은 X +30에 둠 ─────────────
MIR = Matrix.Scale(-1, 4, (1, 0, 0))


def mirror_all():
    for o in OBJ.values():
        o.data.transform(MIR)
        o.data.flip_normals()


mirror_all()
for n, o in OBJ.items():
    if n.startswith("S2_"):
        o.location.x = -30
bpy.ops.object.select_all(action="DESELECT")
for o in OBJ.values():
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "dalgona_school_stairs.glb"), export_format="GLB", use_selection=True)
for o in OBJ.values():
    o.location.x = 0
mirror_all()


# ───────────── 미리보기 (마을처럼 1층 → 2층 단 → 2번 계단 → 3층) ─────────────
def flat(name, c, rough=0.9):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*[(v / 255) ** 2.2 for v in c], 1)
    b.inputs["Roughness"].default_value = rough
    return m


GAP = 10.0  # 2층 단 깊이 (마을 1번 끝 z 919 → 2번 시작 z 929)
for n, o in OBJ.items():
    if n.startswith("S2_"):
        o.location = (0, 48 + GAP, 14)
pv = flat("pvGround", (176, 168, 140))
for (y0, y1, z) in ((-40, 0, 0), (48, 48 + GAP, 14), (48 + GAP + 54, 48 + GAP + 54 + 30, 28)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, (y0 + y1) / 2, z / 2 - 0.01 if z else -0.5))
    o = bpy.context.object
    o.scale = (60, y1 - y0, max(z, 1))
    o.data.materials.append(pv)
person = []
for c, sz in (((0, 0, 4.4), (0.55, 0.55, 0.55)), ((0, 0, 2.9), (0.75, 0.4, 0.95)), ((0, 0, 1.0), (0.55, 0.35, 1.0))):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1, location=c)
    o = bpy.context.object
    o.scale = sz
    o.data.materials.append(flat("pvPerson", (210, 110, 120)))
    person.append(o)


def place_person(x, y, z):
    for o, c in zip(person, (4.4, 2.9, 1.0)):
        o.location = (x, y, z + c)


w = bpy.data.worlds.new("w")
scene.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (.78, .86, 1, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = .9
bpy.ops.object.light_add(type="SUN", rotation=(.7, .3, 2.3))
sun = bpy.context.object.data
sun.energy, sun.angle, sun.color = 2.8, .3, (1, .95, .86)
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


place_person(-5.5, 14, 14 * 14 / 48 * 0 + 0.875 * 5)
look((6, -22, 6), (0, 20, 10), 32, (800, 1000), "stairs_photo.png")          # 사진처럼 아래에서 올려다봄
if not QUICK:
    look((40, -10, 30), (0, 45, 10), 30, (1100, 800), "stairs_side.png")
    look((-14, 12, 20), (0, 26, 6), 35, (1000, 800), "stairs_detail.png")
    look((0, 40, 110), (0, 55, 10), 30, (800, 1000), "stairs_top.png")
