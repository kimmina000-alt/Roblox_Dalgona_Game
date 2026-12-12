# 달고나 마을 집 경계 (담·울타리) 후보 (2026-12-13 사용자 "시골 마을 각각 집마다 경계선 어떻게 되어 있는지 조사한 후 구현").
#   조사 요약: 전통 농가 경계는 주변에서 구한 돌·흙·나무·대나무로 만들었고 (자연석 돌담, 흙에 돌을 박은 토석담 + 기와 지붕,
#   싸리·수수깡 바자울과 사립문, 탱자·측백 생울타리), 1960~70년대 새마을 사업 때 시멘트 블록담으로 많이 바뀜.
#   그래서 지금 시골 마을은 집마다 경계가 제각각 (돌담 옆집이 블록담, 그 옆은 생울타리).
# 1 Blender 단위 = 1 스터드. 담은 X 방향으로 길게, 두께 Y, 위 +Z. 원점 = 담 한쪽 끝 바닥 가운데.
# 휴대폰 가벼움: 담 한 줄을 한 메시(로프트)로, 돌·블록·잎은 그림(색·노멀)으로. 14 스터드 한 토막 약 100~300 삼각형.
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/village_walls.py -- <출력 폴더> [quick]
#   → <출력>/wall_<번호>.png (후보 미리보기, 사람 키 5 스터드), <출력>/dalgona_wall_stone.glb (고른 1번 돌담 한 토막)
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
rng = np.random.default_rng(7)


# ───────────── 이어지는 노이즈 ─────────────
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


def material(name, t):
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
    mr = np.stack([np.ones_like(r), r, np.zeros_like(r)], -1)
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tex(image(name + "_Rough", mr, True)).outputs[0], sep.inputs[0])
    nt.links.new(sep.outputs["Green"], b.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], b.inputs["Metallic"])
    n = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex(image(name + "_Normal", nrm[::2, ::2], True)).outputs[0], n.inputs["Color"])
    nt.links.new(n.outputs[0], b.inputs["Normal"])
    return m


# ───────────── 그림 (한 장 = TILE 스터드) ─────────────
def tex_stone(size=512, seed=1, tint=(150, 140, 126)):
    """자연석 쌓기: 눕힌 돌 + 어두운 틈 (메쌓기). 한 장 = 4 × 4 스터드"""
    U, V = grid(size)
    f1, f2, idv = voronoi(U, V, 8, 11, seed, 0.85, 1.6)
    edge = f2 - f1
    gap = 1 - sstep(0.04, 0.13, edge)
    base = rgb(*tint) * (0.78 + 0.4 * idv)[..., None]
    warm = np.where((idv * 7 % 1 > 0.6)[..., None], rgb(168, 146, 112), base)  # 누런 돌 섞임
    col = mix(base, warm, 0.5)
    col *= (0.86 + 0.28 * pfbm(U, V, 8, 8, seed + 5, 4))[..., None]
    moss = sstep(0.6, 0.85, pfbm(U, V, 4, 4, seed + 9, 4)) * sstep(0.02, 0.12, edge)
    col = mix(col, rgb(108, 124, 74), moss * 0.35)
    col = mix(col, rgb(52, 46, 40), gap)
    h = sstep(0.0, 0.35, edge) * 0.05 + pfbm(U, V, 24, 24, seed + 3, 2) * 0.008
    return col, to_normal(h, 4, 4), 0.85 + 0.1 * gap


def tex_mud(size=512, seed=11):
    """흙돌담 몸: 누런 흙 + 박힌 둥근 돌 + 짚 부스러기. 한 장 = 4 × 4"""
    U, V = grid(size)
    col = np.ones((size, size, 3)) * rgb(196, 160, 112)
    col *= (0.86 + 0.24 * pfbm(U, V, 6, 6, seed, 5))[..., None]
    f1, f2, idv = voronoi(U, V, 4, 5, seed + 3, 0.9, 1.4)
    stone = (idv > 0.55) * (1 - sstep(0.18, 0.26, f1))
    scol = rgb(138, 130, 120) * (0.8 + 0.4 * idv)[..., None]
    col = mix(col, scol, stone)
    ring = sstep(0.17, 0.2, f1) * (1 - sstep(0.22, 0.28, f1)) * (idv > 0.55)
    col = mix(col, rgb(120, 90, 60), ring * 0.6)
    straw = sstep(0.82, 0.86, pfbm(U, V, 64, 6, seed + 7, 2))
    col = mix(col, rgb(222, 196, 130), straw * 0.5)
    rain = sstep(0.4, 0.9, pfbm(U, V, 30, 2, seed + 9, 3)) * (V > 0.5)  # 빗물 자국 (위쪽)
    col *= (1 - 0.1 * rain)[..., None]
    h = stone * (0.04 - f1 * 0.1) + pfbm(U, V, 32, 32, seed + 2, 2) * 0.01
    return col, to_normal(h, 4, 4), 0.92 - 0.1 * stone


def tex_tile(size=512, seed=21):
    """기와 지붕: u = 담 길이 방향 (암키와·수키와 골, 한 장에 8줄), v = 처마 → 마루. 한 장 = 4 × 4"""
    U, V = grid(size)
    s = np.abs(np.sin(np.pi * U * 8))
    rows = (V * 5) % 1
    col = np.ones((size, size, 3)) * rgb(84, 90, 98)
    col *= (0.75 + 0.35 * s)[..., None]
    col *= (0.9 + 0.15 * pfbm(U, V, 8, 8, seed, 4))[..., None]
    col *= (1 - 0.25 * sstep(0.85, 1.0, rows))[..., None]  # 기와 한 장씩 겹친 턱
    lichen = sstep(0.72, 0.9, pfbm(U, V, 6, 6, seed + 3, 4))
    col = mix(col, rgb(150, 150, 120), lichen * 0.3)
    h = s * 0.06 - sstep(0.85, 1.0, rows) * 0.02
    return col, to_normal(h, 4, 4), 0.7 + 0.1 * (1 - s)


def tex_sticks(size=512, seed=31):
    """싸리 바자울: 세로로 촘촘한 가는 가지 (u = 길이 방향), 사이 틈 어둡게. 한 장 = 4 × 4"""
    U, V = grid(size)
    n = 60
    k = np.floor(U * n)
    t = U * n - k
    lean = (pnoise(k / n, V, n, 3, seed) - 0.5) * 0.6  # 가지가 살짝 휘고 기욺
    t2 = (t + lean) % 1
    stick = 1 - sstep(0.32, 0.48, np.abs(t2 - 0.5))
    hue = _h(k.astype(np.int64), 0, seed + 1)
    c1 = mix(np.ones((size, size, 3)) * rgb(150, 112, 74), rgb(112, 82, 56), hue)
    c1 *= (0.85 + 0.3 * pfbm(U, V, 120, 8, seed + 3, 2))[..., None]
    col = mix(rgb(40, 32, 26) * np.ones((size, size, 3)), c1, stick)
    h = stick * 0.04 * (1 - np.abs(t2 - 0.5) * 2)
    return col, to_normal(h, 4, 4), 0.85 + 0 * U


def tex_hedge(size=512, seed=41):
    """생울타리 잎: 작은 잎 덩어리 + 그늘 틈 + 새순 연두. 한 장 = 4 × 4"""
    U, V = grid(size)
    f1, f2, idv = voronoi(U, V, 26, 26, seed, 0.9, 1.0)
    leaf = 1 - sstep(0.25, 0.55, f1)
    col = mix(np.ones((size, size, 3)) * rgb(46, 84, 44), rgb(84, 132, 62), leaf * (0.6 + 0.4 * idv))
    big = pfbm(U, V, 4, 4, seed + 3, 4)
    col *= (0.75 + 0.45 * big)[..., None]
    new = sstep(0.75, 0.9, pfbm(U, V, 10, 10, seed + 5, 3)) * leaf
    col = mix(col, rgb(150, 184, 84), new * 0.5)
    h = leaf * 0.05 + big * 0.05
    return col, to_normal(h, 4, 4), 0.8 + 0 * U


def tex_block(size=512, seed=51, paint=(176, 212, 196)):
    """시멘트 블록담 (칠함): 블록 1.4 × 0.7 스터드, 줄눈, 칠 벗겨짐, 아래 흙때. 한 장 = 4.2 × 4.2 (블록 3 × 6줄)"""
    U, V = grid(size)
    row = np.floor(V * 6)
    uu = (U * 3 + 0.5 * (row % 2)) % 1
    vv = (V * 6) % 1
    joint = 1 - sstep(0.015, 0.04, np.minimum(np.minimum(uu, 1 - uu) / 2, np.minimum(vv, 1 - vv)) * 1)
    col = np.ones((size, size, 3)) * rgb(*paint)
    col *= (0.9 + 0.16 * pfbm(U, V, 6, 6, seed, 4))[..., None]
    chip = sstep(0.74, 0.77, pfbm(U, V, 10, 10, seed + 3, 5))
    col = mix(col, rgb(150, 148, 140), chip)
    col = mix(col, rgb(120, 118, 112), joint * 0.8)
    streak = sstep(0.55, 0.9, pfbm(U, V, 24, 2, seed + 5, 3))
    col *= (1 - 0.08 * streak)[..., None]
    h = -joint * 0.02 - chip * 0.006 + pfbm(U, V, 48, 48, seed + 7, 2) * 0.004
    return col, to_normal(h, 4.2, 4.2), 0.88 + 0 * U


def tex_concrete(size=256, seed=61):
    U, V = grid(size)
    col = np.ones((size, size, 3)) * rgb(186, 182, 172) * (0.85 + 0.25 * pfbm(U, V, 8, 8, seed, 4))[..., None]
    h = pfbm(U, V, 32, 32, seed + 1, 2) * 0.01
    return col, to_normal(h, 4, 4), 0.9 + 0 * U


def tex_wood(size=256, seed=71):
    U, V = grid(size)
    g = np.sin(2 * np.pi * (V * 14 + (pfbm(U, V, 2, 6, seed, 3) - 0.5) * 1.2))
    col = mix(np.ones((size, size, 3)) * rgb(128, 96, 66), rgb(84, 62, 44), sstep(0.3, 0.9, g) * 0.6)
    col *= (0.85 + 0.25 * pfbm(U, V, 4, 16, seed + 2, 3))[..., None]
    return col, to_normal(sstep(0.3, 0.9, g) * 0.004, 4, 4), 0.85 + 0 * U


def tex_flower(size=512, seed=81, paint=(176, 212, 196)):
    """꽃무늬 구멍 블록 (70~80년대 담 위쪽 장식 블록): 블록마다 네 잎 무늬 구멍(어둡게 = 뚫린 것처럼). 한 장 = 4.2 × 4.2 (3 × 6줄)"""
    U, V = grid(size)
    uu = (U * 3) % 1
    vv = (V * 6) % 1
    cx, cy = uu - 0.5, vv - 0.5
    a = np.arctan2(cy, cx)
    r = np.hypot(cx * 1.0, cy * 1.0)
    petal = r < (0.2 + 0.12 * np.abs(np.cos(2 * a)))
    hole = petal & (r > 0.05)
    frame = np.minimum(np.minimum(uu, 1 - uu), np.minimum(vv, 1 - vv))
    joint = frame < 0.03
    col = np.ones((size, size, 3)) * rgb(*paint) * (0.9 + 0.15 * pfbm(U, V, 6, 6, seed, 4))[..., None]
    col = np.where(hole[..., None], rgb(36, 40, 38), col)
    col = np.where(joint[..., None], rgb(120, 118, 112), col)
    h = -hole.astype(float) * 0.05 - joint.astype(float) * 0.02
    return col, to_normal(h.astype(float), 4.2, 4.2), 0.88 + 0 * U


# ───────────── 메시 ─────────────
class Group:
    def __init__(s, name):
        s.name = name
        s.bm = bmesh.new()
        s.uv = s.bm.loops.layers.uv.new("UVMap")

    def add(s, verts, faces, uvs, M=Matrix.Identity(4)):
        vs = [s.bm.verts.new(M @ Vector(v)) for v in verts]
        for f, fu in zip(faces, uvs):
            try:
                face = s.bm.faces.new([vs[i] for i in f])
            except ValueError:
                continue
            face.smooth = True
            for l, t in zip(face.loops, fu):
                l[s.uv].uv = t


G = {}


def grp(name):
    if name not in G:
        G[name] = Group(name)
    return G[name]


def loft(g, L, section, step=1.0, jit=None, tile=4.0, x0=0.0, caps=True, seed=0):
    """담 몸을 X 방향으로 길게: section = [(y, z), ...] 아래 왼쪽 → 위 → 아래 오른쪽 (열린 단면, 바닥 없음).
    jit(x, i, y, z) → (dy, dz) 정거장마다 흔들기 (돌 불룩·윗선 물결). UV: u = x/tile, v = 단면 둘레/tile"""
    n = max(1, int(round(L / step)))
    xs = [x0 + L * i / n for i in range(n + 1)]
    m = len(section)
    per = [0.0]
    for k in range(1, m):
        per.append(per[-1] + math.dist(section[k - 1], section[k]))
    verts, faces, uvs = [], [], []
    for i, x in enumerate(xs):
        for k, (y, z) in enumerate(section):
            dy, dz = jit(x, i, y, z) if jit else (0, 0)
            verts.append((x, y + dy, z + dz))
    for i in range(n):
        for k in range(m - 1):
            a, b = i * m + k, i * m + k + 1
            faces.append([a, a + m, b + m, b])
            uvs.append([(xs[i] / tile, per[k] / tile), (xs[i + 1] / tile, per[k] / tile), (xs[i + 1] / tile, per[k + 1] / tile), (xs[i] / tile, per[k + 1] / tile)])
    if caps:  # 양 끝 마구리 (단면 다각형, 아래 두 점을 잇는 바닥선 포함)
        for i, rev in ((0, True), (n, False)):
            ids = [i * m + k for k in range(m)]
            faces.append(ids[::-1] if rev else ids)
            uvs.append([(section[k][0] / tile, section[k][1] / tile) for k in (range(m - 1, -1, -1) if rev else range(m))])
    g.add(verts, faces, uvs)


def box(g, c, size, tile=4.0):
    sx, sy, sz = size
    v = [(x * sx / 2, y * sy / 2, z * sz / 2) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
    F = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    faces, uvs = [], []
    for f in F:
        faces.append(list(f))
        pts = [v[i] for i in f]
        n = Vector(np.cross(np.subtract(pts[1], pts[0]), np.subtract(pts[2], pts[0])))
        ax = int(np.argmax([abs(n.x), abs(n.y), abs(n.z)]))
        rest = [a for a in (0, 1, 2) if a != ax]
        uvs.append([((p[rest[0]] + c[rest[0]]) / tile, (p[rest[1]] + c[rest[1]]) / tile) for p in pts])
    g.add(v, faces, uvs, Matrix.Translation(Vector(c)))


def cyl(g, c, r, h, sides=8, tile=2.0):
    verts, faces, uvs = [], [], []
    for z in (0, h):
        for k in range(sides):
            a = 2 * math.pi * k / sides
            verts.append((c[0] + r * math.cos(a), c[1] + r * math.sin(a), c[2] + z))
    for k in range(sides):
        k2 = (k + 1) % sides
        faces.append([k, k2, sides + k2, sides + k])
        uvs.append([(k / sides, 0), ((k + 1) / sides, 0), ((k + 1) / sides, h / tile), (k / sides, h / tile)])
    faces.append([sides + k for k in range(sides)])
    uvs.append([(0.5, 0.5)] * sides)
    g.add(verts, faces, uvs)


def noise1(x, seed, f=1.0):
    i = math.floor(x * f)
    t = x * f - i
    t = t * t * (3 - 2 * t)
    return _h(i, 0, seed) * (1 - t) + _h(i + 1, 0, seed) * t


# ───────────── 담 종류 (L = 길이) ─────────────
def wall_stone(pre, L):
    """1. 돌담 (자연석 메쌓기): 아래 넓고 위 좁은 사다리꼴, 윗선 울퉁불퉁, 몸이 군데군데 불룩. 높이 약 3"""
    g = grp(pre + "Stone")
    sec = [(-0.8, 0), (-0.75, 1.0), (-0.62, 2.4), (-0.4, 2.95), (0, 3.1), (0.4, 2.95), (0.62, 2.4), (0.75, 1.0), (0.8, 0)]

    def j(x, i, y, z):
        top = (noise1(x, 3, 1.3) - 0.5) * 0.45 * (z / 3.1)
        bulge = (noise1(x + z * 0.7, 5, 0.9) - 0.5) * 0.18 * (1 if y > 0 else -1) * (1 - abs(z - 1.4) / 2)
        return bulge, top
    loft(g, L, sec, 0.7, j)


def wall_mudtile(pre, L):
    """2. 흙돌담 + 기와 (토석담): 돌 받침 → 흙 몸(돌 박힘) → 기와 지붕. 높이 약 3.6"""
    loft(grp(pre + "Stone"), L, [(-0.75, 0), (-0.72, 0.7), (-0.6, 0.8), (0.6, 0.8), (0.72, 0.7), (0.75, 0)], 1.4,
         lambda x, i, y, z: (0, (noise1(x, 13, 1.0) - 0.5) * 0.12 * (z > 0.5)))
    loft(grp(pre + "Mud"), L, [(-0.58, 0.75), (-0.55, 2.9), (0.55, 2.9), (0.58, 0.75)], 1.4,
         lambda x, i, y, z: ((noise1(x, 15, 0.8) - 0.5) * 0.06 * (1 if y > 0 else -1), 0))
    # 기와: 처마가 양쪽으로 0.35 나옴, 마루 높이 3.55
    loft(grp(pre + "Tile"), L + 0.6, [(-0.95, 2.82), (-0.92, 2.95), (-0.2, 3.38), (0.2, 3.38), (0.92, 2.95), (0.95, 2.82)], 2.0,
         None, x0=-0.3)
    loft(grp(pre + "Tile"), L + 0.6, [(-0.16, 3.33), (-0.14, 3.56), (0.14, 3.56), (0.16, 3.33)], 2.0, None, x0=-0.3)


def wall_sticks(pre, L):
    """3. 싸리 바자울: 가는 가지를 세워 엮은 판 + 나무 말뚝 + 가로 묶음 대. 윗선 들쭉날쭉. 높이 약 3"""
    def j(x, i, y, z):
        return (0, (noise1(x, 33, 4.0) - 0.5) * 0.5 if z > 1 else 0)
    loft(grp(pre + "Sticks"), L, [(-0.1, 0), (-0.1, 2.9), (0.1, 2.9), (0.1, 0)], 0.35, j)
    w = grp(pre + "Wood")
    n = max(1, round(L / 2.4))
    for k in range(n + 1):
        cyl(w, (L * k / n, 0, 0), 0.16, 3.2 + 0.2 * _h(k, 1, 35), 7)
    for z in (0.9, 2.1):  # 가로 묶음 대 (양쪽)
        for s in (-1, 1):
            box(w, (L / 2, s * 0.16, z), (L, 0.1, 0.12))


def wall_hedge(pre, L):
    """4. 생울타리 (쥐똥나무·측백을 네모나게 다듬음) + 낮은 돌 받침. 높이 약 3.2"""
    loft(grp(pre + "Stone"), L, [(-0.85, 0), (-0.8, 0.55), (0.8, 0.55), (0.85, 0)], 1.4,
         lambda x, i, y, z: (0, (noise1(x, 43, 1.0) - 0.5) * 0.1 * (z > 0.3)))
    sec = [(-0.7, 0.5), (-0.8, 1.4), (-0.78, 2.7), (-0.6, 3.15), (0, 3.25), (0.6, 3.15), (0.78, 2.7), (0.8, 1.4), (0.7, 0.5)]

    def j(x, i, y, z):
        b = (noise1(x + z, 45, 0.7) - 0.5) * 0.22
        return (b * (1 if y > 0 else -1) * (z < 3.0), (noise1(x, 47, 0.9) - 0.5) * 0.18 * (z > 2.8))
    loft(grp(pre + "Hedge"), L, sec, 0.7, j)


def wall_block(pre, L, paint=(176, 212, 196)):
    """5. 시멘트 블록담 (새마을 때 흔해짐): 칠한 블록 + 위쪽 꽃무늬 구멍 블록 한 줄 + 시멘트 갓돌 + 기둥(4.2마다). 높이 약 3.1"""
    loft(grp(pre + "Block"), L, [(-0.35, 0), (-0.35, 2.1), (0.35, 2.1), (0.35, 0)], 4.2, None, tile=4.2)
    loft(grp(pre + "Flower"), L, [(-0.33, 2.1), (-0.33, 2.8), (0.33, 2.8), (0.33, 2.1)], 4.2, None, tile=4.2)
    c = grp(pre + "Concrete")
    loft(c, L + 0.2, [(-0.5, 2.8), (-0.5, 3.0), (-0.45, 3.08), (0.45, 3.08), (0.5, 3.0), (0.5, 2.8)], 4.2, None, x0=-0.1)
    n = max(1, round(L / 4.2))
    for k in range(n + 1):
        box(grp(pre + "Block"), (L * k / n, 0, 1.5), (0.8, 0.85, 3.0), 4.2)


KINDS = [
    ("1", "돌담", wall_stone),
    ("2", "흙돌담+기와", wall_mudtile),
    ("3", "싸리 바자울", wall_sticks),
    ("4", "생울타리", wall_hedge),
    ("5", "블록담", wall_block),
]
MATS = {
    "Stone": material("WStone", tex_stone()),
    "Mud": material("WMud", tex_mud()),
    "Tile": material("WTile", tex_tile()),
    "Sticks": material("WSticks", tex_sticks()),
    "Wood": material("WWood", tex_wood()),
    "Hedge": material("WHedge", tex_hedge()),
    "Block": material("WBlock", tex_block()),
    "Flower": material("WFlower", tex_flower()),
    "Concrete": material("WConcrete", tex_concrete()),
}
LEN = 14.0
OBJ = {}
lines = []
for num, label, fn in KINDS:
    pre = f"W{num}_"
    fn(pre, LEN)
    tri = 0
    for name in [n for n in G if n.startswith(pre)]:
        g = G[name]
        me = bpy.data.meshes.new(name)
        bmesh.ops.recalc_face_normals(g.bm, faces=g.bm.faces[:])
        g.bm.to_mesh(me)
        g.bm.free()
        me.materials.append(MATS[name.split("_", 1)[1]])
        o = bpy.data.objects.new(name, me)
        scene.collection.objects.link(o)
        OBJ[name] = o
        tri += sum(len(p.vertices) - 2 for p in me.polygons)
    lines.append(f"{num} {label}: {LEN:.0f} 스터드 한 토막 삼각형 {tri}")
open(os.path.join(OUT, "walls.txt"), "w", encoding="utf-8").write("\n".join(lines))
print("\n".join(lines))

# 사용자 고름 (2026-12-13): 1번 돌담 → 한 토막 glb (원점 = 한쪽 끝 바닥 가운데, X 방향 14 스터드). Studio에서 부지 둘레에 이어 붙임
bpy.ops.object.select_all(action="DESELECT")
for n, o in OBJ.items():
    o.select_set(n.startswith("W1_"))
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "dalgona_wall_stone.glb"), export_format="GLB", use_selection=True)


# ───────────── 미리보기 ─────────────
def flat(name, c, rough=0.9):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*[(v / 255) ** 2.2 for v in c], 1)
    b.inputs["Roughness"].default_value = rough
    return m


bpy.ops.mesh.primitive_plane_add(size=300)
bpy.context.object.data.materials.append(flat("pvGround", (176, 168, 140)))
person = []
for c, s in (((0, 0, 4.4), (0.55, 0.55, 0.55)), ((0, 0, 2.9), (0.75, 0.4, 0.95)), ((0, 0, 1.0), (0.55, 0.35, 1.0))):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1, location=c)
    o = bpy.context.object
    o.scale = s
    o.data.materials.append(flat("pvPerson", (170, 166, 160)))
    person.append(o)
w = bpy.data.worlds.new("w")
scene.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (.78, .86, 1, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = .9
bpy.ops.object.light_add(type="SUN", rotation=(.8, .25, .9))
sun = bpy.context.object.data
sun.energy, sun.angle, sun.color = 2.8, .3, (1, .95, .86)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.engine = "CYCLES"
scene.cycles.samples = 16 if QUICK else 48
scene.cycles.use_denoising = True
scene.view_settings.view_transform = "Standard"
for num, label, fn in KINDS:
    for n, o in OBJ.items():
        o.hide_render = not n.startswith(f"W{num}_")
    for o in person:
        o.location.x, o.location.y = LEN + 2.2, -1.4
    cam.location = (LEN * 0.5 + 9, -17, 7.5)
    cam.rotation_mode = "QUATERNION"
    cam.rotation_quaternion = (Vector((LEN * 0.5 + 1, 0, 1.8)) - cam.location).to_track_quat("-Z", "Y")
    cam.data.lens = 32
    scene.render.resolution_x, scene.render.resolution_y = 760, 520
    scene.render.filepath = os.path.join(OUT, f"wall_{num}.png")
    bpy.ops.render.render(write_still=True)
