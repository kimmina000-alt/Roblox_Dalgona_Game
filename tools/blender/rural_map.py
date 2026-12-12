# 달고나 마을 바깥 시골 풍경 (2026-12-13 사용자 "시골 전경 보고 맵 구현", 드론 사진 3장: 논·밭·비닐하우스·농로·전봇대,
#   하얀 벽 + 테라코타 모임지붕 집(장독대·하얀 그네·잔디), 파란·빨간 지붕 집, 2~3층 읍내 건물·교회 첨탑, 숲 덮인 산).
# 마을(DalgonaVillage, x ±234, z 533~1059, 투명 벽 Bounds1306 안)은 비우고 동·서·남쪽 바깥을 채움. 보기만 하는 풍경 (걸어서 못 감).
# 1 Blender 단위 = 1 스터드. Blender (x, y, z) → Roblox (-x, z, y) (거울 없이 돌리기만): Blender y = Roblox Z, Blender -x = Roblox 동(+X).
#   원점 = Roblox (0, 땅 높이, 0). 메시 하나가 2048 스터드를 넘지 않게 산을 4조각.
# 가벼움: 논·밭은 판 + 그림, 집은 상자, 나무는 낮은 다면체, 산은 36×10 격자. 약 2만 삼각형. Studio에서 ModelStreamingMode = Persistent (멀리서도 보이게).
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/rural_map.py -- <출력 폴더> [quick]
#   → <출력>/dalgona_rural.glb (Rur_* 메시), rural_*.png, rural.txt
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
PAL = [(246, 244, 238), (236, 226, 200), (232, 196, 186), (172, 92, 72), (64, 128, 196), (196, 74, 64), (92, 150, 110), (198, 120, 78),
       (150, 150, 148), (120, 86, 60), (96, 58, 40), (40, 44, 48), (190, 196, 200), (226, 120, 60), (240, 240, 236), (34, 36, 34),
       (214, 206, 190), (118, 160, 78), (205, 120, 150), (230, 200, 90)]
WALL, CREAM, PINK, BRICK, RBLUE, RRED, RGREEN, TERRA, POLE, WOOD, JAR, DARK, STEEL, ORANGE, FRAME, MULCH, STONE, LEAFP, FLOWER, YEL = range(20)


def tex_palette(size=256):
    U, V = grid(size)
    i = (np.floor(U * 8) + 8 * np.floor(V * 8)).astype(int)
    p = np.array(PAL + [(0, 0, 0)] * (64 - len(PAL)), float) / 255
    col = p[i] * (0.94 + 0.08 * pfbm(U, V, 32, 32, 71, 3))[..., None]
    return col, to_normal(np.zeros_like(U), 1, 1), 0.75 + 0 * U


def pal(i):
    return ((i % 8 + 0.5) / 8, (i // 8 + 0.5) / 8)


def tex_paddy(w=512, seed=1):
    """논: 한 장 = 논 한 배미 (u = 줄 방향 가로, v = 세로 줄), 모가 줄지어 섬, 줄 사이 물빛"""
    U, V = grid(w)
    n = pfbm(U, V, 6, 6, seed, 4)
    base = mix(np.ones((w, w, 3)) * rgb(70, 150, 40), rgb(128, 196, 56), n)
    row = np.abs((U * 40) % 1 - 0.5) * 2  # 0 = 줄 가운데
    plant = sstep(0.75, 0.35, row)
    water = mix(np.ones((w, w, 3)) * rgb(92, 120, 88), rgb(150, 176, 170), pfbm(U, V, 3, 3, seed + 3, 3))
    col = mix(water, base, 0.55 + 0.45 * plant)
    col = col * (0.92 + 0.12 * pnoise(U, V, 64, 128, seed + 5))[..., None]
    return col, to_normal(plant * 0.02, 1, 1), 0.85 - 0.3 * (1 - plant)


def tex_field(w=256, h=512, seed=11):
    """밭 4가지 (u 4칸): 검은 비닐 두둑 + 고추, 맨 흙 고랑, 배추·잎채소 줄, 옥수수·깨 (키 큰 초록)"""
    U, V = grid(w * 4, h)
    k = np.floor(U * 4).astype(int)
    x = U * 4 % 1
    soil = mix(np.ones((h, w * 4, 3)) * rgb(120, 92, 66), rgb(150, 118, 84), pfbm(U, V, 16, 32, seed, 3))
    row = np.abs((x * 10) % 1 - 0.5) * 2
    leafy = pfbm(U * 3, V * 3, 48, 96, seed + 2, 3)
    green = mix(np.ones((h, w * 4, 3)) * rgb(58, 120, 46), rgb(120, 176, 70), leafy)
    c0 = np.where((row < 0.6)[..., None], mix(np.ones((h, w * 4, 3)) * rgb(30, 32, 34), rgb(60, 62, 66), sstep(0.3, 0.6, row)), soil)
    c0 = np.where(((row < 0.35) & (leafy > 0.5))[..., None], green, c0)
    c1 = soil * (0.8 + 0.25 * sstep(0.2, 0.8, row))[..., None]
    c2 = np.where((sstep(0.75, 0.3, row) * leafy > 0.25)[..., None], green * 1.08, soil)
    c3 = mix(green * 0.95, rgb(150, 170, 80), pfbm(U, V, 8, 64, seed + 7, 3) * 0.5) * (0.8 + 0.25 * sstep(0.9, 0.2, row))[..., None]
    col = np.select([(k == 0)[..., None], (k == 1)[..., None], (k == 2)[..., None]], [c0, c1, c2], c3)
    return col, to_normal(sstep(0.8, 0.2, row) * 0.03, 1, 2), 0.9 - 0.4 * ((k == 0) & (row < 0.6))


def tex_grass(w=512, seed=21):
    U, V = grid(w)
    n = pfbm(U, V, 8, 8, seed, 5)
    col = mix(np.ones((w, w, 3)) * rgb(98, 150, 64), rgb(150, 178, 86), n)
    col = mix(col, rgb(170, 160, 110), sstep(0.62, 0.8, pfbm(U, V, 4, 4, seed + 9, 3)) * 0.4)
    return col, to_normal(pnoise(U, V, 128, 128, seed + 1) * 0.01, 1, 1), 0.95 + 0 * U


def tex_road(w=256, h=512, seed=31):
    """농로 콘크리트 (u = 길 폭, v = 길 따라), 가장자리 흙·풀, 금"""
    U, V = grid(w, h)
    col = mix(np.ones((h, w, 3)) * rgb(176, 172, 162), rgb(204, 200, 190), pfbm(U, V, 8, 16, seed, 4))
    joint = (np.abs((V * 8) % 1 - 0.5) > 0.495)
    col = np.where(joint[..., None], rgb(130, 126, 120), col)
    edge = sstep(0.06, 0.0, np.minimum(U, 1 - U))
    col = mix(col, rgb(120, 140, 80), edge * 0.8)
    return col, to_normal(joint * -0.01, 1, 2), 0.9 + 0 * U


def tex_film(w=256, h=256, seed=41):
    """비닐하우스 비닐 (u = 둘레, v = 길이): 흰 반투명, 철골 갈비 줄, 바람에 우글"""
    U, V = grid(w, h)
    col = np.ones((h, w, 3)) * rgb(226, 232, 236) * (0.9 + 0.1 * pfbm(U, V, 4, 8, seed, 3))[..., None]
    rib = np.abs((V * 8) % 1 - 0.5) > 0.47
    col = np.where(rib[..., None], rgb(150, 156, 160), col)
    return col, to_normal(pfbm(U, V, 8, 16, seed + 1, 3) * 0.03, 1, 1), 0.3 + 0 * U


def tex_mount(w=1024, seed=51):
    """산 (위에서 본 평면 uv, 한 장 = 400 스터드): 짙은 숲 우듬지, 드문드문 바위"""
    U, V = grid(w)
    can = voronoi(U, V, 96, 48, seed)[0]
    tree = sstep(0.55, 0.1, can)
    n = pfbm(U, V, 12, 6, seed + 2, 5)
    col = mix(np.ones((w, w, 3)) * rgb(36, 74, 40), rgb(78, 124, 60), n * 0.8 + tree * 0.3)
    rock = sstep(0.7, 0.8, pfbm(U, V, 16, 16, seed + 4, 4))
    col = mix(col, rgb(150, 150, 132), rock * 0.5)
    return col, to_normal(tree * 0.05, 4, 4), 0.95 + 0 * U


def tex_leaf(size=256, seed=61):
    U, V = grid(size)
    f1 = voronoi(U, V, 10, 10, seed)[0]
    col = mix(np.ones((size, size, 3)) * rgb(46, 100, 40), rgb(120, 170, 70), sstep(0.5, 0.1, f1) * 0.7 + pfbm(U, V, 8, 8, seed, 3) * 0.3)
    return col, to_normal(sstep(0.5, 0.0, f1) * 0.05, 2, 2), 0.9 + 0 * U


def tex_tile(size=256, seed=71):
    """기와 지붕 줄 (스페인식 둥근 기와, 테라코타·갈색 섞임). u 가로 4 스터드, v 세로 4 스터드"""
    U, V = grid(size)
    x, y = U * 8, V * 8
    hump = np.abs(np.sin(x * math.pi))
    rowe = sstep(0.75, 1.0, y % 1)
    col = mix(np.ones((size, size, 3)) * rgb(178, 106, 70), rgb(214, 150, 104), hump * 0.7 + pnoise(U, V, 8, 8, seed) * 0.3)
    col = col * (1 - 0.35 * rowe)[..., None]
    return col, to_normal(hump * 0.04 - rowe * 0.02, 4, 4), 0.8 + 0 * U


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

rng = np.random.default_rng(13)
INFO = []
paddy, field, ridge, road = grp("Rur_Paddy"), grp("Rur_Field"), grp("Rur_Ridge"), grp("Rur_Road")
film, paint, tile, leaf = grp("Rur_Film"), grp("Rur_Paint"), grp("Rur_Tile"), grp("Rur_Leaf")


def quad(g, x0, y0, x1, y1, z, uv=None):
    uv = uv or [(x0 / 16, y0 / 16), (x1 / 16, y0 / 16), (x1 / 16, y1 / 16), (x0 / 16, y1 / 16)]
    g.face([(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], uv)


def grass_uv(ax, sg, p):
    r = [k for k in (0, 1, 2) if k != ax]
    return (p[r[0]] / 16, p[r[1]] / 16)


# ── 바닥 풀밭 (마을 바깥, 산 발치까지). 마을 = x ±234, y 533~1059 (Blender x = -Roblox X, y = Roblox Z) ──
VX, VZ0, VZ1 = 240.0, 533.0, 1059.0
for x0, x1, gn in ((-1100, -VX, "Rur_GroundE"), (VX, 1100, "Rur_GroundW")):  # 메시 하나 2048 안 넘게 동·서로 나눔
    quad(grp(gn), x0, 300, x1, 2000, 0.0)
quad(grp("Rur_GroundE"), -VX, VZ1 + 4, 0, 2000, 0.0)
quad(grp("Rur_GroundW"), 0, VZ1 + 4, VX, 2000, 0.0)

# ── 마을 둘레 농로 (콘크리트, 폭 6) + 전봇대 ──
POLES = []


def road_strip(x0, x1, y0, y1):
    """축 정렬 길 (긴 쪽 = v)"""
    if (x1 - x0) < (y1 - y0):
        uv = [(0, y0 / 24), (1, y0 / 24), (1, y1 / 24), (0, y1 / 24)]
    else:
        uv = [(0, x0 / 24), (0, x1 / 24), (1, x1 / 24), (1, x0 / 24)]
    quad(road, x0, y0, x1, y1, 0.1, uv)


for s in (-1, 1):
    road_strip(*sorted((s * 240, s * 246)), 440, 1069)
    for y in np.arange(460, 1060, 60):
        POLES.append((s * 249, y))
road_strip(-246, 246, 1063, 1069)
for x in np.arange(-230, 231, 60):
    POLES.append((x, 1072))

# ── 논·밭 칸 나누기 ──
COLS = [(250, 340), (346, 440), (446, 540), (546, 630), (636, 720)]
ROWS_EW = []
y = 445.0
while y < 1440:
    L = float(rng.uniform(70, 110))
    ROWS_EW.append((y, min(y + L, 1460)))
    y += L + 4
SCOLS = [(-240, -125), (-121, -4), (4, 121), (125, 240)]
SROWS = [(1075, 1170), (1174, 1280), (1284, 1370), (1374, 1460)]
BLOCKS = []
for s in (-1, 1):
    for c0, c1 in COLS:
        for r0, r1 in ROWS_EW:
            BLOCKS.append((*sorted((s * c0, s * c1)), r0, r1))
    for k in range(len(COLS) - 1):  # 칸 사이 세로 농로
        road_strip(*sorted((s * COLS[k][1], s * COLS[k + 1][0])), 440, 1460)
        for yy in np.arange(470, 1450, 92):
            POLES.append((s * (COLS[k][1] + 3) + s * 4, yy))
for c0, c1 in SCOLS:
    for r0, r1 in SROWS:
        BLOCKS.append((c0, c1, r0, r1))
road_strip(-4, 4, 1069, 1460)

HERO = (-300.0, 790.0)  # 하얀 집 (사진 1): Roblox X 300, Z 790, 앞 = 마을 쪽
n_kind = {}


def ridge_box(x0, y0, x1, y1, h=0.6):
    cuboid(ridge, (x0, y0, 0), (x1, y1, h), grass_uv, {"-z"})


def paddy_block(x0, x1, y0, y1):
    n = max(1, int((y1 - y0) // 32))
    ys = np.linspace(y0, y1, n + 1)
    for a, b in zip(ys[:-1], ys[1:]):
        quad(paddy, x0, a, x1, b, 0.18, [(0, 0), ((x1 - x0) / 40, 0), ((x1 - x0) / 40, (b - a) / 40), (0, (b - a) / 40)])
    for yy in ys:
        ridge_box(x0, yy - 0.6, x1, yy + 0.6)
    for xx in (x0, x1):
        ridge_box(xx - 0.6, y0 - 0.6, xx + 0.6, y1 + 0.6)


def field_block(x0, x1, y0, y1):
    n = int(rng.integers(2, 5))
    xs = np.linspace(x0, x1, n + 1)
    for a, b in zip(xs[:-1], xs[1:]):
        k = int(rng.integers(0, 4))
        uv = [(k / 4 + 0.002, 0), ((k + 1) / 4 - 0.002, 0), ((k + 1) / 4 - 0.002, (y1 - y0) / 40), (k / 4 + 0.002, (y1 - y0) / 40)]
        if k == 3:  # 옥수수·깨: 키 큰 덩어리
            hgt = float(rng.uniform(2.2, 3.4))
            field.face([(a + 0.8, y0 + 1, hgt), (b - 0.8, y0 + 1, hgt), (b - 0.8, y1 - 1, hgt), (a + 0.8, y1 - 1, hgt)], uv)
            for p, q in (((a + 0.8, y0 + 1), (b - 0.8, y0 + 1)), ((b - 0.8, y0 + 1), (b - 0.8, y1 - 1)), ((b - 0.8, y1 - 1), (a + 0.8, y1 - 1)), ((a + 0.8, y1 - 1), (a + 0.8, y0 + 1))):
                field.face([(p[0], p[1], 0.1), (q[0], q[1], 0.1), (q[0], q[1], hgt), (p[0], p[1], hgt)], [uv[0], uv[1], (uv[1][0], 0.3), (uv[0][0], 0.3)])
        else:
            quad(field, a + 0.5, y0 + 0.5, b - 0.5, y1 - 0.5, 0.12, uv)


def greenhouse(x0, x1, y0, y1):
    n = int(max(2, (x1 - x0 - 4) // 11))
    for k in range(n):
        cx = x0 + 6.5 + k * 11
        if cx + 5 > x1:
            break
        r, seg = 4.2, 7
        ya, yb = y0 + 4, y1 - 4
        ring = [(cx - r * math.cos(math.pi * j / seg), r * 1.1 * math.sin(math.pi * j / seg)) for j in range(seg + 1)]
        for j in range(seg):
            (xa, za), (xb, zb) = ring[j], ring[j + 1]
            film.face([(xb, ya, zb), (xb, yb, zb), (xa, yb, za), (xa, ya, za)], [((j + 1) / seg, ya / 8), ((j + 1) / seg, yb / 8), (j / seg, yb / 8), (j / seg, ya / 8)])  # 바깥을 봄
        film.face([(xx, ya, zz) for xx, zz in ring][::-1], [(0.5, 0.5)] * (seg + 1))
        film.face([(xx, yb, zz) for xx, zz in ring], [(0.5, 0.5)] * (seg + 1))


def tree(c, r, hgt=None, trunk=True):
    hgt = hgt or r * 1.6
    if trunk:
        palbox(paint, (c[0] - 0.3, c[1] - 0.3, 0), (c[0] + 0.3, c[1] + 0.3, hgt * 0.5), WOOD, {"-z", "+z"})
    ico(leaf, Vector((c[0], c[1], hgt)), (r, r, r * 0.85), 1, rot=float(rng.uniform(0, 3)))


def orchard(x0, x1, y0, y1):
    for xx in np.arange(x0 + 7, x1 - 4, 16):
        for yy in np.arange(y0 + 7, y1 - 4, 16):
            tree((xx, yy), float(rng.uniform(2.6, 3.2)), 3.6, trunk=False)


def gable_house(cx, cy, w, d, h, wall, roofc, rot=False):
    """박공지붕 집 (w = x 폭, d = y 깊이), 지붕 마루는 긴 쪽"""
    x0, x1, y0, y1 = cx - w / 2, cx + w / 2, cy - d / 2, cy + d / 2
    palbox(paint, (x0, y0, 0), (x1, y1, h), wall, {"-z"})
    # 창 (짙은 띠)
    for yy in (y0 - 0.05, y1 + 0.05):
        palbox(paint, (cx - w * 0.3, min(yy, yy + 0.1), h * 0.45), (cx + w * 0.3, max(yy, yy + 0.1), h * 0.75), DARK, {"-z"})
    o = 0.8
    u = pal(roofc)
    rh = min(w, d) * 0.32
    if w >= d:
        A, B, C, D = (x0 - o, y0 - o, h), (x1 + o, y0 - o, h), (x1 + o, y1 + o, h), (x0 - o, y1 + o, h)
        R0, R1 = (x0 - o, cy, h + rh), (x1 + o, cy, h + rh)
        paint.face([A, B, R1, R0], [u] * 4)
        paint.face([C, D, R0, R1], [u] * 4)
        paint.face([(x0, y0, h), (x0, y1, h), (x0, cy, h + rh - 0.3)], [pal(wall)] * 3)
        paint.face([(x1, y1, h), (x1, y0, h), (x1, cy, h + rh - 0.3)], [pal(wall)] * 3)
    else:
        A, B, C, D = (x0 - o, y0 - o, h), (x1 + o, y0 - o, h), (x1 + o, y1 + o, h), (x0 - o, y1 + o, h)
        R0, R1 = (cx, y0 - o, h + rh), (cx, y1 + o, h + rh)
        paint.face([B, C, R1, R0], [u] * 4)
        paint.face([D, A, R0, R1], [u] * 4)
        paint.face([(x1, y0, h), (x0, y0, h), (cx, y0, h + rh - 0.3)], [pal(wall)] * 3)
        paint.face([(x0, y1, h), (x1, y1, h), (cx, y1, h + rh - 0.3)], [pal(wall)] * 3)


def hamlet(x0, x1, y0, y1):
    quad(road, x0 + 2, y0 + 2, x1 - 2, y1 - 2, 0.08, [(0, 0), (1, 0), (1, (y1 - y0) / 24), (0, (y1 - y0) / 24)])
    k = int(rng.integers(2, 4))
    for i in range(k):
        w, d = float(rng.uniform(12, 20)), float(rng.uniform(8, 11))
        cx = float(rng.uniform(x0 + w / 2 + 4, x1 - w / 2 - 4))
        cy = y0 + 8 + d / 2 + i * (y1 - y0 - 10) / k
        if cy + d / 2 > y1 - 4:
            break
        gable_house(cx, cy, w, d, float(rng.uniform(4.5, 6)), int(rng.choice([WALL, CREAM, PINK, BRICK])), int(rng.choice([RBLUE, RBLUE, RRED, RGREEN])))
    for _ in range(3):
        tree((float(rng.uniform(x0 + 4, x1 - 4)), float(rng.uniform(y0 + 4, y1 - 4))), float(rng.uniform(2.5, 4)))


CHURCH = [False]


def town(x0, x1, y0, y1):
    quad(road, x0 + 1, y0 + 1, x1 - 1, y1 - 1, 0.08, [(0, 0), (1, 0), (1, (y1 - y0) / 24), (0, (y1 - y0) / 24)])
    xs = np.arange(x0 + 4, x1 - 14, 26)
    for xx in xs:
        for yy in (y0 + 6, (y0 + y1) / 2 + 2):
            w, d = float(rng.uniform(12, 17)), float(rng.uniform(10, 16))
            fl = int(rng.integers(2, 4))
            h = fl * 4.0
            col = int(rng.choice([CREAM, WALL, PINK, BRICK, CREAM]))
            palbox(paint, (xx, yy, 0), (xx + w, yy + d, h), col, {"-z"})
            for f in range(fl):
                for side in (yy - 0.05,):
                    palbox(paint, (xx + 1, min(side, side + 0.1), f * 4 + 1.4), (xx + w - 1, max(side, side + 0.1), f * 4 + 2.8), DARK, {"-z"})
            if rng.uniform() < 0.4:
                gable_house(xx + w / 2, yy + d / 2, w, d, h + 0.01, col, int(rng.choice([RBLUE, RRED])))
            else:
                palbox(paint, (xx - 0.3, yy - 0.3, h), (xx + w + 0.3, yy + d + 0.3, h + 0.6), STONE)
    if not CHURCH[0]:
        CHURCH[0] = True
        cx, cy = (x0 + x1) / 2, y1 - 12
        palbox(paint, (cx - 6, cy - 9, 0), (cx + 6, cy + 9, 9), WALL, {"-z"})
        gable_house(cx, cy, 12, 18, 9.01, WALL, RRED)
        palbox(paint, (cx - 2.2, cy - 11, 0), (cx + 2.2, cy - 6.6, 22), WALL, {"-z"})
        paint.face([(cx - 2.4, cy - 11.2, 22), (cx + 2.4, cy - 11.2, 22), (cx, cy - 8.8, 30)], [pal(RRED)] * 3)
        paint.face([(cx + 2.4, cy - 11.2, 22), (cx + 2.4, cy - 6.4, 22), (cx, cy - 8.8, 30)], [pal(RRED)] * 3)
        paint.face([(cx + 2.4, cy - 6.4, 22), (cx - 2.4, cy - 6.4, 22), (cx, cy - 8.8, 30)], [pal(RRED)] * 3)
        paint.face([(cx - 2.4, cy - 6.4, 22), (cx - 2.4, cy - 11.2, 22), (cx, cy - 8.8, 30)], [pal(RRED)] * 3)
        palbox(paint, (cx - 0.15, cy - 8.95, 30), (cx + 0.15, cy - 8.65, 33), STEEL)
        palbox(paint, (cx - 1.0, cy - 8.95, 31.6), (cx + 1.0, cy - 8.65, 32.0), STEEL)


for (x0, x1, y0, y1) in BLOCKS:
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    far = abs(cx) > 540 and cy > 1280
    if x0 <= HERO[0] <= x1 and y0 <= HERO[1] <= y1:
        kind = "hero"
    elif far:
        kind = "town"
    else:
        r = rng.uniform()
        kind = "paddy" if r < 0.55 else "field" if r < 0.8 else "green" if r < 0.88 else "orchard" if r < 0.92 else "hamlet"
    n_kind[kind] = n_kind.get(kind, 0) + 1
    if kind == "paddy":
        paddy_block(x0, x1, y0, y1)
    elif kind == "field":
        field_block(x0, x1, y0, y1)
    elif kind == "green":
        greenhouse(x0, x1, y0, y1)
    elif kind == "orchard":
        orchard(x0, x1, y0, y1)
    elif kind == "hamlet":
        hamlet(x0, x1, y0, y1)
    elif kind == "town":
        town(x0, x1, y0, y1)
    elif kind == "hero":
        paddy_block(x0, x1, y1 - 34, y1)  # 집 뒤 논 한 배미


# ── 전봇대 + 전깃줄 ──
def pole(x, y):
    palbox(paint, (x - 0.25, y - 0.25, 0), (x + 0.25, y + 0.25, 12), POLE, {"-z"})
    palbox(paint, (x - 0.15, y - 1.8, 10.6), (x + 0.15, y + 1.8, 10.9), POLE)


for x, y in POLES:
    pole(x, y)


def wires(seq):
    for (xa, ya), (xb, yb) in zip(seq[:-1], seq[1:]):
        for off in (-1.5, 1.5):
            a = Vector((xa, ya + off, 10.95)) if abs(xa - xb) < 1 else Vector((xa + off, ya, 10.95))
            b = Vector((xb, yb + off, 10.95)) if abs(xa - xb) < 1 else Vector((xb + off, yb, 10.95))
            m = (a + b) / 2 - Vector((0, 0, 0.6))
            u = pal(DARK)
            for p, q in ((a, m), (m, b)):
                paint.face([tuple(p), tuple(q), tuple(q + Vector((0, 0, 0.08))), tuple(p + Vector((0, 0, 0.08)))], [u] * 4)


for s in (-1, 1):
    wires([(s * 249, y) for y in np.arange(460, 1060, 60)])
wires([(x, 1072) for x in np.arange(-230, 231, 60)])

# ── 하얀 집 (사진 1): 앞 = Blender +x (마을 쪽). 로컬 (lx 오른쪽, ly 뒤, z) → 월드 (hx - ly, hy + lx) 로 90° 돌림 ──
hx, hy = HERO[0] + 6, HERO[1] - 8


def W(lx, ly, z=0.0):
    return (hx - ly, hy + lx, z)


def hbox(a, b, i, skip=()):
    (ax, ay, az), (bx, by, bz) = a, b
    x0, x1 = sorted((hx - ay, hx - by))
    y0, y1 = sorted((hy + ax, hy + bx))
    sk = set()
    for k in skip:  # 로컬 면 → 월드 면 (로컬 -y = 월드 +x, 로컬 +x = 월드 +y)
        sk.add({"-y": "+x", "+y": "-x", "-x": "-y", "+x": "+y"}.get(k, k))
    palbox(paint, (x0, y0, az), (x1, y1, bz), i, sk)


hbox((-11, 0, 0), (11, 12, 5.2), WALL, {"-z"})
hbox((-12, -4.5, 0), (12, 0, 0.3), STONE, {"-z"})  # 앞 데크
for lx in (-6.6, -1.2, 3.4, 11.4):  # 하얀 기둥
    hbox((lx - 0.35, -4.2, 0.3), (lx + 0.35, -3.5, 4.6), WALL)
hbox((-7, -4.4, 4.4), (-0.8, 0.01, 5.0), WALL)
hbox((3.0, -4.4, 4.4), (11.8, 0.01, 5.0), WALL)
hbox((-5, -0.06, 0.3), (-2.8, 0.01, 3.6), WOOD)  # 나무 문
hbox((0.6, -0.06, 1.2), (2.8, 0.01, 4.0), DARK)  # 큰 창
hbox((-10, -0.06, 1.6), (-7.8, 0.01, 3.6), DARK)
hbox((5, -0.06, 1.2), (10, 0.01, 4.0), DARK)
hbox((3.0, 3.0, 5.4), (4.6, 4.6, 8.8), BRICK)  # 굴뚝


def hip_roof(x0, x1, y0, y1, z, rz, rx0, rx1):
    """모임지붕 (로컬), 마루 = (rx0..rx1, 가운데 y, z + rz), 기와 그림"""
    ym = (y0 + y1) / 2
    A, B, C, D = W(x0, y0, z), W(x1, y0, z), W(x1, y1, z), W(x0, y1, z)
    R0, R1 = W(rx0, ym, z + rz), W(rx1, ym, z + rz)
    sl = math.hypot(ym - y0, rz) / 4
    tile.face([A, B, R1, R0], [(x0 / 4, 0), (x1 / 4, 0), (rx1 / 4, sl), (rx0 / 4, sl)])
    tile.face([C, D, R0, R1], [(x1 / 4, 0), (x0 / 4, 0), (rx0 / 4, sl), (rx1 / 4, sl)])
    sl2 = math.hypot(rx0 - x0, rz) / 4
    tile.face([D, A, R0], [(y1 / 4, 0), (y0 / 4, 0), ((y0 + y1) / 8, sl2)])
    tile.face([B, C, R1], [(y0 / 4, 0), (y1 / 4, 0), ((y0 + y1) / 8, sl2)])


hip_roof(-12.2, 12.2, -1.2, 13.2, 5.2, 4.4, -5, 5)
hip_roof(-7.6, -0.2, -5.2, 1.0, 4.95, 2.4, -3.9, -3.9)  # 앞 현관 작은 지붕 (왼쪽)
hip_roof(2.4, 12.4, -5.2, 1.0, 4.95, 2.4, 5.5, 9.3)  # 앞 현관 작은 지붕 (오른쪽)
# 장독대 (오른쪽 옆 마당): 콘크리트 판 + 항아리
hbox((13, 0, 0), (21, 9, 0.25), STONE, {"-z"})
for k in range(10):
    lx, ly = 14 + (k % 4) * 1.9 + float(rng.uniform(-0.2, 0.2)), 1.2 + (k // 4) * 2.6
    hgt, rr = float(rng.uniform(1.0, 1.6)), float(rng.uniform(0.55, 0.8))
    prof = [(rr * 0.6, 0), (rr, hgt * 0.55), (rr * 0.55, hgt), (rr * 0.6, hgt + 0.15)]
    lathe(paint, W(lx, ly, 0.25), prof, 7, JAR)
# 하얀 그네 (퍼걸러) + 디딤돌 + 꽃밭 + 작은 소나무
for lx, ly in ((-9, -20), (-5, -20), (-9, -17), (-5, -17)):
    hbox((lx - 0.2, ly - 0.2, 0), (lx + 0.2, ly + 0.2, 3.6), FRAME)
hbox((-9.6, -20.6, 3.6), (-4.4, -16.4, 3.9), FRAME)
hbox((-8.4, -18.9, 1.0), (-5.6, -18.1, 1.3), FRAME)
for k in range(7):
    hbox((-1 + k * 0.4, -5 - k * 2.6, 0), (0.6 + k * 0.4, -3.8 - k * 2.6, 0.15), STONE)
for lx, ly in ((6, -11), (8, -11.5), (10, -11), (11, -6), (11, -4), (-13, -5), (-13, -3), (15, -13), (17, -13.5)):  # 꽃 덤불 (분홍·주황 꽃)
    ico(leaf, Vector(W(lx, ly, 0.5)), (1.0, 1.0, 0.7), 1, rot=float(rng.uniform(0, 3)))
    ico(paint, Vector(W(lx + 0.2, ly - 0.2, 1.0)), (0.5, 0.5, 0.35), 0, uvfn=(lambda co, nn, c=int(rng.choice([FLOWER, ORANGE, YEL])): pal(c)), rot=0)
for lx, ly in ((-14, -26), (-2, -27), (12, -24), (17, -8), (-15, 4)):
    tree(W(lx, ly)[:2], float(rng.uniform(1.4, 2.0)), 2.4)

# ── 마을 밖 먼 풀밭: 숲 덩어리 나무 ──
for _ in range(40):
    s = rng.choice([-1, 1])
    if rng.uniform() < 0.6:
        c = (float(s * rng.uniform(730, 960)), float(rng.uniform(450, 1700)))
    else:
        c = (float(rng.uniform(-960, 960)), float(rng.uniform(1470, 1760)))
    tree(c, float(rng.uniform(4, 8)), None)


# ── 산 (부채꼴로 마을 동·남·서를 둘러쌈, 가운데 (0, 800)) ──
CX, CY, R0, R1 = 0.0, 800.0, 1050.0, 1900.0


def mountain(name, a0, a1, NA=36, NR=10, seed=0):
    g = grp(name)
    rs = np.linspace(R0, R1, NR + 1)
    As = np.radians(np.linspace(a0, a1, NA + 1))
    pk = 0.55 + 0.45 * np.array([pnoise(np.array([k / NA]), np.array([0.3]), 5, 1, seed)[0] for k in range(NA + 1)])

    def P(i, j):
        a, r = As[i], rs[j]
        t = r - R0
        u = (math.degrees(a) + 118) / 236  # 조각끼리 이어지게 전체 각도 기준, 같은 시드
        p1 = 0.45 + 0.55 * float(pfbm(np.array([u]), np.array([0.2]), 8, 1, 5, 3)[0])
        p2 = 0.45 + 0.55 * float(pfbm(np.array([u]), np.array([0.7]), 6, 1, 12, 3)[0])
        h = max(300 * p1 * math.exp(-((t - 420) / 240) ** 2), 400 * p2 * math.exp(-((t - 720) / 260) ** 2))
        h *= float(sstep(0, 160, np.array(t)))
        h += 14 * float(pnoise(np.array([u]), np.array([j / NR]), 32, 5, 9))
        return Vector((CX + r * math.sin(a), CY + r * math.cos(a), h)), h
    Vt = [[P(i, j) for j in range(NR + 1)] for i in range(NA + 1)]
    for i in range(NA):
        for j in range(NR):
            q = [Vt[i][j], Vt[i + 1][j], Vt[i + 1][j + 1], Vt[i][j + 1]]
            uv = [(p.x / 400, p.y / 400) for p, _ in q]
            g.face([tuple(p) for p, _ in q], uv, True)  # 각도·반지름 순서 = 위를 봄 (Roblox는 뒷면을 안 그림)


mountain("Rur_MountE", -118, -60, NA=40, seed=1)
mountain("Rur_MountSE", -60, 0, seed=2)
mountain("Rur_MountSW", 0, 60, seed=3)
mountain("Rur_MountW", 60, 118, NA=40, seed=4)
INFO.append("칸: " + ", ".join(f"{k} {v}" for k, v in sorted(n_kind.items())) + f", 전봇대 {len(POLES)}")

# ───────────── 재질·내보내기 ─────────────
MT = {"Ground": material("RGround", tex_grass()), "Paddy": material("RPaddy", tex_paddy()), "Field": material("RField", tex_field()),
      "Road": material("RRoad", tex_road()), "Film": material("RFilm", tex_film()), "Paint": material("RPaint", tex_palette()),
      "Tile": material("RTile", tex_tile()), "Leaf": material("RLeaf", tex_leaf()), "Mount": material("RMount", tex_mount())}
MT["Ridge"] = MT["Ground"]
OBJ = {}
tot = 0
for name, g in G.items():
    if not g.bm.faces:
        continue
    me = bpy.data.meshes.new(name)
    g.bm.to_mesh(me)
    g.bm.free()
    key = name.split("_", 1)[1]
    me.materials.append(MT["Mount" if key.startswith("Mount") else "Ground" if key.startswith("Ground") else key])
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    OBJ[name] = o
    t = sum(len(p.vertices) - 2 for p in me.polygons)
    tot += t
    down = sum(1 for p in me.polygons if p.normal.z < -0.3)
    INFO.append(f"  {name} 아래 보는 면 {down}")
    xs_ = [v.co.x for v in me.vertices]
    ys_ = [v.co.y for v in me.vertices]
    INFO.append(f"{name}: 삼각형 {t}, 크기 {max(xs_) - min(xs_):.0f} × {max(ys_) - min(ys_):.0f}")
INFO.append(f"합계 삼각형 {tot}")
INFO.append("원점 = Roblox (0, 땅 높이, 0). Blender (x, y, z) → Roblox (-x, z, y). 마을 x ±234, z 533~1059 은 비움")
open(os.path.join(OUT, "rural.txt"), "w", encoding="utf-8").write("\n".join(INFO))
print("\n".join(INFO))
bpy.ops.object.select_all(action="DESELECT")
for o in OBJ.values():
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "dalgona_rural.glb"), export_format="GLB", use_selection=True)


# ───────────── 미리보기 (마을 자리 = 연한 판) ─────────────
def flat(name, c, rough=0.9):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*[(v / 255) ** 2.2 for v in c], 1)
    b.inputs["Roughness"].default_value = rough
    return m


bpy.ops.mesh.primitive_plane_add(size=1, location=(0, 796, 0.3))
vp = bpy.context.object
vp.scale = (468, 526, 1)
vp.data.materials.append(flat("pvVillage", (200, 190, 170)))
bpy.ops.mesh.primitive_plane_add(size=6000, location=(0, 800, -0.3))
bpy.context.object.data.materials.append(flat("pvFar", (110, 150, 80)))
w = bpy.data.worlds.new("w")
scene.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (.55, .72, .98, 1)
bpy.ops.object.light_add(type="SUN", rotation=(0.9, .2, -.7))
sun = bpy.context.object.data
sun.energy, sun.angle, sun.color = 3.6, .5, (1, .93, .82)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
scene.collection.objects.link(cam)
scene.camera = cam
cam.data.clip_end = 8000
scene.render.engine = "CYCLES"
scene.cycles.samples = 12 if QUICK else 48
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


look((-200, 700, 60), (-420, 900, 0), 24, (1280, 720), "rural_east.png")        # 마을 동쪽 끝에서 바깥을
look((-262, 760, 22), (-300, 790, 4), 30, (1280, 720), "rural_house.png")       # 하얀 집
if not QUICK:
    look((0, 380, 900), (0, 1000, 0), 22, (1280, 720), "rural_aerial.png")       # 하늘에서
    look((0, 1040, 40), (0, 1500, 30), 24, (1280, 720), "rural_south.png")      # 학교 뒤에서 남쪽
