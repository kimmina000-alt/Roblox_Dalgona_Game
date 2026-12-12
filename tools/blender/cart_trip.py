# 출장용 리어카 (2026-12-12 사용자 고름: 후보 2번 "나무 상자 + 빨간 쇠틀 + 파라솔·전구", 게임 크기, 사실적으로).
#   참고: 사용자 사진 4 (파란 파라솔 두 개·전구·나무 판벽·빨간 쇠틀 리어카), 사진 5 (시장 리어카 바퀴·손잡이), 사진 1 (판 높이 92cm).
# 게임 크기 = 지금 Carts.Cart1 약속 그대로 (tools/studio/cart_trip_1244.lua, 노트 cart-trip-1244-api.md 5장):
#   윗판 윗면 y 3.4, 판 12 × 5 (손 작업대 자리, 비워 둠), 앞(-Z) 진열 선반 윗면 y 3.05 (z -2.5 ~ -4.1),
#   그 뒤쪽 계단 윗면 y 3.55 (z -2.5 ~ -3.2), 바퀴 지름 2.6 (가운데 x 0, 양옆 z ±2.78), 손잡이 +X 끝, 장사하는 사람 +Z.
#   1 Blender 단위 = 1 스터드. 앞 = Blender -Y (Roblox -Z), 위 = Blender +Z. 원점 = 바닥 가운데. 내보낼 때 X를 뒤집어 Roblox에서도 손잡이 +X (아래 MIR).
# 결과: <출력>/dalgona_cart.glb
#   Cart1_<재질> (펼친 모습: 파라솔 펴짐·전구·앞 진열 선반, 약 1.5만 삼각형) / Cart1Stand_<재질> (접은 모습: 파라솔 접힘, 선반 접어 올림,
#   가게 옆이라 마을에 6대까지 보여서 가벼운 판 약 3,600)
#   디자인 컨셉(docs/DESIGN_CONCEPT.md) 맞춤 2026-12-12: 파라솔 산호 #E57E6A·크림 줄무늬, 모서리 기둥 주황 원목 #C77533,
#   쇠틀 벽돌 빨강 #B4402F, 녹·때 적게. (물결 간판 SignL·SignR은 1298-2 사용자 요청으로 뺌)
#   재질: Frame(빨간 쇠틀) Wood(상자) Post(주황 원목 기둥·간판 테) Board(윗판·선반) Metal(테·바큇살·기둥·경첩) Tyre(타이어·손잡이 고무·전선) Fabric(파라솔; 드림천 한 면 → Studio DoubleSided)
#   펼친 파라솔 기둥·살 = ParasolMetal, 전구 줄 = ParasolWire (Fabric과 함께 출장지 만들기 화면에서 숨김, 1298-2)
#   전구 알은 메시에 없음: cart_parts.txt의 자리에 Studio에서 Neon 공을 단다 (2026-12-12 단순화: 전구·바퀴·천·모서리 깎기 줄임, 펼친 모습 약 7천)
#   그림은 numpy로 그림 (나무결은 긴 방향, 이어 붙여도 이음매 없는 그림). cart_parts.txt = 부품 크기·삼각형.
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/cart_trip.py -- <출력 폴더> [quick]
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
rng = np.random.default_rng(12)


# ───────────── 이어지는(타일) 노이즈 ─────────────
def _h(ix, iy, seed):
    h = (ix * 374761393 + iy * 668265263 + seed * 974634777) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFF) / 65535.0


def pnoise(u, v, fu, fv, seed):
    """0..1 값 노이즈, u·v 0..1에서 칸 수 fu·fv로 되풀이 (가장자리 이어짐)"""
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


def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    return a + (np.asarray(b) - a) * t[..., None]


def rgb(*c):
    return np.array(c, float) / 255


def grid(n, m=None):
    m = m or n
    u = (np.arange(n) + 0.5) / n
    v = (np.arange(m) + 0.5) / m
    return np.meshgrid(u, v)  # 첫 줄 = v 0 (아래)


def to_normal(h, size_u, size_v):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * h.shape[1] / (2 * size_u)
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * h.shape[0] / (2 * size_v)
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


def material(name, col, nrm=None, rough=None, metal=0.0, emit=None):
    """rough: 2D 배열(0..1) → 거칠기·금속 그림 (G = 거칠기, B = 금속)"""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]

    def tex(img):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = img
        return t
    nt.links.new(tex(image(name + "_Color", col)).outputs[0], b.inputs["Base Color"])
    if rough is not None:
        rough = rough[::2, ::2]
        mr = np.stack([np.ones_like(rough), rough, np.full_like(rough, metal)], -1)
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(tex(image(name + "_Rough", mr, True)).outputs[0], sep.inputs[0])
        nt.links.new(sep.outputs["Green"], b.inputs["Roughness"])
        nt.links.new(sep.outputs["Blue"], b.inputs["Metallic"])
    if nrm is not None:
        n = nt.nodes.new("ShaderNodeNormalMap")
        nrm = nrm[::2, ::2]
        nt.links.new(tex(image(name + "_Normal", nrm, True)).outputs[0], n.inputs["Color"])
        nt.links.new(n.outputs[0], b.inputs["Normal"])
    if emit is not None:
        nt.links.new(nt.nodes["Image Texture"].outputs[0], b.inputs["Emission Color"])
        b.inputs["Emission Strength"].default_value = 4.0
    return m


# ───────────── 그림 ─────────────
def tex_wood(base, dark, size=1024, seed=1, rings=26):
    """나무결: u(가로) 방향으로 길게 흐름. 그림 한 장 = 4 × 4 스터드"""
    U, V = grid(size)
    warp = (pfbm(U, V, 2, 6, seed, 4) - 0.5) * 0.4 + (pfbm(U, V, 6, 3, seed + 9, 3) - 0.5) * 0.25
    g = np.sin(2 * np.pi * (V * rings + warp * 3))
    late = sstep(0.35, 0.95, g)  # 늦재(짙은 줄)
    col = mix(np.ones((size, size, 3)) * rgb(*base), rgb(*dark), late * 0.55)
    pores = pfbm(U, V, 64, 512, seed + 3, 2)  # 가로로 길게 늘어난 물관
    col *= (0.92 + 0.16 * pores)[..., None]
    col *= (0.90 + 0.20 * pfbm(U, V, 3, 3, seed + 5, 3))[..., None]
    knot = 0
    for k in range(2):  # 옹이
        cu, cv = rng.uniform(0, 1), rng.uniform(0, 1)
        du = (U - cu + .5) % 1 - .5
        dv = (V - cv + .5) % 1 - .5
        r = np.hypot(du * 3.5, dv * 10)
        knot = np.maximum(knot, np.exp(-(r / 0.06) ** 2) * 0.8 + np.exp(-((r - 0.09) / 0.02) ** 2) * 0.35)
    col = mix(col, rgb(*dark) * 0.7, knot)
    h = late * 0.002 + pores * 0.0008 - knot * 0.002
    rough = 0.55 + 0.25 * pfbm(U, V, 8, 8, seed + 7, 3) - 0.1 * late
    return col, to_normal(h, 4, 4), rough


def tex_paint(size=512):
    """빨간 칠 쇠: 칠 벗겨진 곳·녹·긁힘. 한 장 = 2 × 2 스터드"""
    U, V = grid(size)
    base = rgb(180, 64, 47)  # 골목 벽돌 빨강 #B4402F
    col = np.ones((size, size, 3)) * base
    col *= (0.88 + 0.22 * pfbm(U, V, 4, 4, 21, 4))[..., None]
    chip = sstep(0.77, 0.79, pfbm(U, V, 16, 16, 23, 4))
    rust = sstep(0.62, 0.8, pfbm(U, V, 6, 6, 25, 4)) * (1 - chip)
    col = mix(col, rgb(120, 60, 34), rust * 0.25)
    col = mix(col, rgb(70, 64, 60), chip)
    col = mix(col, rgb(120, 66, 40), sstep(0.5, 0.9, pfbm(U, V, 24, 24, 27, 2)) * chip * 0.8)
    h = -chip * 0.003 + (pfbm(U, V, 40, 40, 29, 2) - 0.5) * 0.0006
    rough = 0.35 + 0.4 * chip + 0.15 * rust
    return col, to_normal(h, 2, 2), rough


def tex_metal(size=256):
    U, V = grid(size)
    s = pfbm(U, V, 2, 96, 31, 3)  # 가로로 쓸린 결
    col = np.ones((size, size, 3)) * rgb(196, 198, 202) * (0.86 + 0.22 * s)[..., None]
    grime = sstep(0.55, 0.85, pfbm(U, V, 4, 4, 33, 4))
    col = mix(col, rgb(92, 88, 80), grime * 0.22)
    return col, None, 0.28 + 0.12 * s + 0.35 * grime


def tex_tyre(size=512):
    """u = 바퀴 둘레(64칸 무늬), v = 단면 둘레"""
    U, V = grid(size)
    col = np.ones((size, size, 3)) * rgb(46, 45, 46)
    tread = (np.abs(np.sin(np.pi * U * 64)) < 0.35) * sstep(0.25, 0.35, V) * (1 - sstep(0.65, 0.75, V))
    side = np.abs(V - 0.5) > 0.3
    col = mix(col, rgb(70, 66, 62), sstep(0.5, 0.9, pfbm(U, V, 32, 4, 41, 3)) * 0.6)  # 먼지
    col = mix(col, rgb(36, 35, 36), tread * 0.8)
    col = mix(col, rgb(96, 92, 88), side * sstep(0.6, 0.75, pfbm(U, V, 48, 6, 43, 2)) * 0.4)
    h = -tread * 0.02
    return col, to_normal(h, 8.2, 0.75), 0.85 + 0.1 * tread


def tex_fabric(size=512):
    """파라솔 천: u 0..0.42 = 산호 천, 0.44..0.86 = 크림 천 (고어 한 장씩 번갈아 = 줄무늬), u 0.9..1 = 크림 테두리 띠.
    색 = 디자인 컨셉 팔레트 (산호 #E57E6A, 크림, 5단계 가게 천막과 같은 짝). v = 가운데 → 가장자리"""
    U, V = grid(size)
    col = np.where((U < 0.43)[..., None], rgb(229, 126, 106), rgb(246, 232, 204))
    weave = (np.sin(np.pi * U * 200) * np.sin(np.pi * V * 200))
    col *= (0.94 + 0.05 * weave + 0.10 * (pfbm(U, V, 4, 4, 51, 4) - 0.5))[..., None]
    fade = sstep(0.2, 1.0, 1 - V) * 0.12  # 꼭대기 쪽이 햇빛에 살짝 바램
    col = mix(col, rgb(250, 240, 226), fade)
    stain = sstep(0.72, 0.86, pfbm(U, V, 3, 3, 53, 4))
    col = mix(col, rgb(150, 120, 100), stain * 0.12)
    e = np.minimum.reduce([np.abs(U - c) for c in (0.004, 0.416, 0.444, 0.856)])
    seam = np.exp(-(e / 0.006) ** 2) * (U < 0.88)
    col *= (1 - 0.18 * seam)[..., None]
    white = U > 0.88
    col[white] = (rgb(250, 242, 224) * (0.92 + 0.08 * pfbm(U, V, 8, 8, 55, 2))[..., None])[white]
    h = weave * 0.0006 - seam * 0.004
    return col, to_normal(h, 3.2, 4.3), 0.85 + 0 * U


def tex_bulb(size=64):
    col = np.ones((size, size, 3)) * rgb(255, 214, 140)
    col[:, size // 2:] = rgb(40, 38, 36)  # 오른쪽 반 = 전선·소켓
    return col, None, np.where(np.arange(size)[None, :] < size // 2, 0.2, 0.6) + np.zeros((size, size))


# ───────────── 메시 모으기 ─────────────
class Group:
    def __init__(s, name):
        s.name = name
        s.bm = bmesh.new()
        s.uv = s.bm.loops.layers.uv.new("UVMap")

    def add(s, verts, faces, uvs, M=Matrix.Identity(4), smooth=True):
        vs = [s.bm.verts.new(M @ Vector(v)) for v in verts]
        for f, fu in zip(faces, uvs):
            try:
                face = s.bm.faces.new([vs[i] for i in f])
            except ValueError:
                continue
            face.smooth = smooth
            for l, t in zip(face.loops, fu):
                l[s.uv].uv = t


G = {}


def grp(name):
    if name not in G:
        G[name] = Group(name)
    return G[name]


def box(g, c, size, rot=Matrix.Identity(4), bev=0.03, tile=4.0, grain=None, segs=1):
    """모서리 깎은 상자. UV = 면 방향으로 평면 투영(스터드/tile), 나무결 = 가장 긴 축(또는 grain 축)"""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    if bev > 0 and not LITE and min(size) >= 0.25:  # 얇은 판·작은 쇠붙이는 깎지 않음
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=min(bev, min(size) * 0.45), segments=segs, affect="EDGES", profile=0.5)
    long = grain if grain is not None else int(np.argmax(size))
    verts = [tuple(v.co) for v in bm.verts]
    idx = {v: i for i, v in enumerate(bm.verts)}
    faces, uvs = [], []
    off = rng.uniform(0, 1, 3)
    for f in bm.faces:
        n = f.normal
        ax = int(np.argmax([abs(n.x), abs(n.y), abs(n.z)]))
        rest = [a for a in (0, 1, 2) if a != ax]
        ua = long if long in rest else rest[0]
        va = [a for a in rest if a != ua][0]
        faces.append([idx[v] for v in f.verts])
        uvs.append([(l.vert.co[ua] / tile + off[0], l.vert.co[va] / tile + off[1]) for l in f.loops])
    bm.free()
    M = Matrix.Translation(Vector(c)) @ rot
    g.add(verts, faces, uvs, M, smooth=False)


def tube(g, pts, r, sides=8, tile=2.0, cap=True, uv_u=None):
    """경로 따라 둥근 관. uv_u = (u0,u1) 고정 범위면 그 칸만 씀"""
    pts = [Vector(p) for p in pts]
    verts, faces, uvs = [], [], []
    L = 0
    ring = []
    prev_x = None
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        if prev_x is None:
            x = d.orthogonal().normalized()
        else:
            x = (prev_x - d * prev_x.dot(d)).normalized()
        prev_x = x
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
            if uv_u:
                u0, u1 = uv_u
                uvs.append([(u0 + (u1 - u0) * k / sides, ring[i] / tile), (u0 + (u1 - u0) * (k + 1) / sides, ring[i] / tile), (u0 + (u1 - u0) * (k + 1) / sides, ring[i + 1] / tile), (u0 + (u1 - u0) * k / sides, ring[i + 1] / tile)])
            else:
                c = 2 * math.pi * r / tile
                uvs.append([(c * k / sides, ring[i] / tile), (c * (k + 1) / sides, ring[i] / tile), (c * (k + 1) / sides, ring[i + 1] / tile), (c * k / sides, ring[i + 1] / tile)])
    if cap:
        n = len(pts) - 1
        faces.append(list(range(sides))[::-1])
        uvs.append([(0.5, 0.5)] * sides)
        faces.append([n * sides + k for k in range(sides)])
        uvs.append([(0.5, 0.5)] * sides)
    g.add(verts, faces, uvs)


def sqtube(g, a, b, w, tile=2.0, up=Vector((0, 0, 1))):
    """네모 쇠파이프 (두 점 사이)"""
    a, b = Vector(a), Vector(b)
    d = b - a
    z = d.normalized()
    x = up.cross(z)
    if x.length < 1e-3:
        x = Vector((1, 0, 0)).cross(z)
    x.normalize()
    y = z.cross(x)
    M = Matrix((x, y, z)).transposed().to_4x4()
    M.translation = (a + b) / 2
    box(g, (0, 0, 0), (w, w, d.length), rot=M, bev=0, tile=tile, grain=2)


def lathe(g, prof, seg, M, tile_u=1.0, uv_v=None):
    """prof = [(r, z)], 축 = 로컬 Z. u = 둘레(0..tile_u), v = 단면 길이"""
    verts, faces, uvs = [], [], []
    acc = [0]
    for (r0, z0), (r1, z1) in zip(prof, prof[1:]):
        acc.append(acc[-1] + math.hypot(r1 - r0, z1 - z0))
    for r, z in prof:
        for k in range(seg + 1):
            a = 2 * math.pi * k / seg
            verts.append((r * math.cos(a), r * math.sin(a), z))
    W = seg + 1
    for j in range(len(prof) - 1):
        for k in range(seg):
            q = [j * W + k, j * W + k + 1, (j + 1) * W + k + 1, (j + 1) * W + k]
            if prof[j][0] < 1e-6:  # 꼭짓점(반지름 0): 세모로
                q = [j * W + k, (j + 1) * W + k + 1, (j + 1) * W + k]
            elif prof[j + 1][0] < 1e-6:
                q = [j * W + k, j * W + k + 1, (j + 1) * W + k]
            faces.append(q)
            v0 = acc[j] / acc[-1] if uv_v is None else uv_v[0] + (uv_v[1] - uv_v[0]) * acc[j] / acc[-1]
            v1 = acc[j + 1] / acc[-1] if uv_v is None else uv_v[0] + (uv_v[1] - uv_v[0]) * acc[j + 1] / acc[-1]
            uq = [(tile_u * k / seg, v0), (tile_u * (k + 1) / seg, v0), (tile_u * (k + 1) / seg, v1), (tile_u * k / seg, v1)]
            if len(q) == 3:
                uq = [uq[0], uq[2], uq[3]] if prof[j][0] < 1e-6 else uq[:2] + [uq[3]]
            uvs.append(uq)
    g.add(verts, faces, uvs, M)


# ───────────── 부품 ─────────────
X = Vector((1, 0, 0))
Y = Vector((0, 1, 0))
Z = Vector((0, 0, 1))
RW = 1.3  # 바퀴 반지름
LITE = False  # 접은 모습(가게 옆, 마을에 6대까지 보임): 모서리 깎기 없음, 바퀴·파라솔 면 줄임
WZ = 2.78  # 바퀴 가운데 (옆으로)


def wheel(pre, y):
    """자전거식 리어카 바퀴: 고무 타이어 + 쇠 테 + 바큇살 36개 + 허브. 축 = Blender Y"""
    M = Matrix.Translation((0, y, RW)) @ Matrix.Rotation(math.pi / 2, 4, "X")
    # 타이어: 단면 둥근 고리 (u = 둘레 4번 되풀이, v = 단면)
    seg, sides, r = (28, 6, 0.13) if LITE else (32, 7, 0.13)
    verts, faces, uvs = [], [], []
    for i in range(seg + 1):
        a = 2 * math.pi * i / seg
        c = Vector((math.cos(a), math.sin(a), 0))
        for k in range(sides + 1):
            b = 2 * math.pi * k / sides
            verts.append(c * (RW - r + r * math.cos(b)) + Vector((0, 0, r * 1.05 * math.sin(b))))
    for i in range(seg):
        for k in range(sides):
            W = sides + 1
            faces.append([i * W + k, (i + 1) * W + k, (i + 1) * W + k + 1, i * W + k + 1])
            uvs.append([(i / seg, k / sides), ((i + 1) / seg, k / sides), ((i + 1) / seg, (k + 1) / sides), (i / seg, (k + 1) / sides)])
    grp(pre + "Tyre").add(verts, faces, uvs, M)
    # 쇠 테 (오목한 단면)
    rim = [(RW - 0.24, -0.09), (RW - 0.20, -0.10), (RW - 0.25, -0.06), (RW - 0.28, 0), (RW - 0.25, 0.06), (RW - 0.20, 0.10), (RW - 0.24, 0.09), (RW - 0.30, 0.0), (RW - 0.24, -0.09)]
    rim = [rim[0], rim[1], rim[3], rim[5], rim[6], rim[7], rim[0]]
    lathe(grp(pre + "Metal"), rim, 20 if LITE else 28, M, 8)
    # 허브 + 축받이
    hub = [(0.0, -0.30), (0.08, -0.30), (0.08, -0.16), (0.14, -0.14), (0.14, -0.10), (0.07, -0.08), (0.07, 0.08), (0.14, 0.10), (0.14, 0.14), (0.08, 0.16), (0.08, 0.30), (0.0, 0.30)]
    if LITE:
        hub = [(0.0, -0.30), (0.1, -0.30), (0.1, 0.30), (0.0, 0.30)]
    else:
        hub = [(0.0, -0.30), (0.08, -0.30), (0.08, -0.14), (0.14, -0.12), (0.14, 0.12), (0.08, 0.14), (0.08, 0.30), (0.0, 0.30)]
    lathe(grp(pre + "Metal"), hub, 8 if LITE else 12, M, 1)
    # 바큇살: 허브 양쪽 판에서 테로 엇갈려
    g = grp(pre + "Metal")
    ns = 16
    for i in range(ns):
        side = 1 if i % 2 else -1
        a = 2 * math.pi * i / ns
        h = Vector((math.cos(a) * 0.12, math.sin(a) * 0.12, side * 0.12))
        t = a + (0.35 if (i // 2) % 2 else -0.35)
        e = Vector((math.cos(t) * (RW - 0.27), math.sin(t) * (RW - 0.27), side * 0.025))
        tube(g, [M @ h, M @ e], 0.016, 3, cap=False)


def frame(pre, stand=False):
    """빨간 쇠틀: 바닥 틀 + 손잡이(+X) + 받침 다리(-X) + 축 + 진열 선반 받침"""
    g = grp(pre + "Frame")
    w = 0.16
    y0 = 1.30  # 틀 높이 = 바퀴 축 높이
    for s in (-1, 1):
        sqtube(g, (-6.1, s * 2.05, y0), (6.4, s * 2.05, y0), w)
        # 손잡이 쪽으로 올라가는 자루
        sqtube(g, (6.4, s * 2.05, y0), (9.6, s * 1.55, 2.55), w)
        tube(g, [(9.6, s * 1.55, 2.55), (10.05, s * 1.45, 2.66), (10.35, s * 1.0, 2.7)], 0.085, 8)
        # 받침 다리 (-X): 땅에 닿음
        sqtube(g, (-5.8, s * 1.85, y0), (-6.0, s * 1.85, 0.12), w)
        box(g, (-6.0, s * 1.85, 0.05), (0.5, 0.36, 0.1), bev=0.02, tile=2)
        # 바퀴 쪽 축 받침 (판스프링 모양)
        sqtube(g, (-1.1, s * 2.05, y0), (0.0, s * 2.05, y0 - 0.18), 0.12)
        sqtube(g, (1.1, s * 2.05, y0), (0.0, s * 2.05, y0 - 0.18), 0.12)
        # 상자 모서리 세움대
        for x in (-5.75, 5.75):
            sqtube(g, (x, s * 2.05, y0), (x, s * 2.05, 3.18), 0.13)
    for x in (-6.1, -3, 3, 6.4):
        sqtube(g, (x, -2.05, y0), (x, 2.05, y0), w)
    tube(g, [(10.35, -1.0, 2.7), (10.35, 1.0, 2.7)], 0.085, 8)  # 손잡이 가로대
    tube(grp(pre + "Metal"), [(0, -WZ - 0.25, RW), (0, WZ + 0.25, RW)], 0.08, 10)  # 바퀴 축
    gm = grp(pre + "Tyre")  # 손잡이 고무 손잡이
    tube(gm, [(10.35, -0.75, 2.7), (10.35, 0.75, 2.7)], 0.12, 10, uv_u=(0, 1))
    if not stand:  # 진열 선반 받침 (삼각 쇠받침 4개)
        for x in (-5.2, -1.75, 1.75, 5.2):
            sqtube(g, (x, -2.25, 2.95), (x, -3.95, 2.95), 0.1)
            sqtube(g, (x, -2.25, 1.95), (x, -3.6, 2.92), 0.1)


def cabinet(pre):
    """나무 상자: 판벽 + 짙은 나무 테두리 + 세움 띠, 뒤(+Y, 장사하는 쪽)는 미닫이 문 두 짝"""
    gw = grp(pre + "Wood")
    x0, x1, y0, y1, z0, z1 = -5.7, 5.7, -2.15, 2.15, 1.38, 3.18
    h = z1 - z0
    cz = (z0 + z1) / 2
    box(gw, (0, y0 + 0.05, cz), (x1 - x0, 0.08, h), bev=0.01)  # 앞판
    box(gw, (0, y1 - 0.05, cz), (x1 - x0, 0.08, h), bev=0.01)  # 뒤판
    for x in (x0 + 0.05, x1 - 0.05):
        box(gw, (x, 0, cz), (0.08, y1 - y0, h), bev=0.01, grain=1)
    box(gw, (0, 0, z0 + 0.05), (x1 - x0, y1 - y0, 0.08), bev=0.01)  # 바닥
    gd = grp(pre + "Board")  # 짙은 테두리·띠는 Board(밝은 나무 그림을 짙게 쓰지 않고 따로 칠한 각재)
    for y, out in ((y0, -1), (y1, 1)):
        for z in (z0 + 0.09, z1 - 0.09):
            box(gd, (0, y + out * 0.035, z), (x1 - x0 + 0.1, 0.1, 0.18), bev=0.02)
        for x in (-5.65, -2.95, 0, 2.95, 5.65) if out < 0 else (-5.65, 0, 5.65):
            box(gd, (x, y + out * 0.035, cz), (0.2, 0.1, h - 0.3), bev=0.02, grain=2)
    gp = grp(pre + "Post")  # 모서리 기둥 = 마을 건물과 같은 주황 원목
    for x in (x0, x1):
        for y in (y0, y1):
            box(gp, (x, y, cz), (0.3, 0.3, h + 0.14), bev=0.03, grain=2)
    # 뒤 미닫이 문 두 짝 + 손잡이 홈
    for i, x in enumerate((-2.85, 2.85)):
        box(gw, (x, y1 + 0.09 + 0.05 * i, cz + 0.02), (5.3, 0.06, h - 0.45), bev=0.01)
        box(grp(pre + "Metal"), (x + (2.0 if i == 0 else -2.0), y1 + 0.14 + 0.05 * i, cz + 0.05), (0.12, 0.05, 0.55), bev=0.02, tile=1)


def sign(pre, name, cx, y, cz, w=2.5, h=1.05):
    """물결 간판 (컨셉 7-5 둥근 선): 크림 판(SignL/SignR, 앞 = -Y = Roblox Front, 글씨는 SurfaceGui) + 주황 원목 테(Post).
    위 선은 가운데가 솟는 물결 2개."""
    n = 16
    top_z = [cz + h / 2 + 0.12 * math.sin(math.pi * k / n) + 0.05 * math.sin(2 * math.pi * k / n * 2) for k in range(n + 1)]
    xs = [cx - w / 2 + w * k / n for k in range(n + 1)]
    bot = cz - h / 2
    verts, faces, uvs = [], [], []
    for k in range(n + 1):  # 앞면(y) + 뒷면(y + 0.06)
        verts += [(xs[k], y, bot), (xs[k], y, top_z[k]), (xs[k], y + 0.06, bot), (xs[k], y + 0.06, top_z[k])]
    zmax = max(top_z)
    for k in range(n):
        a, b = 4 * k, 4 * (k + 1)
        uv = lambda i, kk: ((xs[kk] - xs[0]) / w, (verts[i][2] - bot) / (zmax - bot))
        faces.append([a, b, b + 1, a + 1]); uvs.append([uv(a, k), uv(b, k + 1), uv(b + 1, k + 1), uv(a + 1, k)])
        faces.append([a + 2, a + 3, b + 3, b + 2]); uvs.append([uv(a + 2, k), uv(a + 3, k), uv(b + 3, k + 1), uv(b + 2, k + 1)])
        faces.append([a + 1, b + 1, b + 3, a + 3]); uvs.append([(0, 0)] * 4)
        faces.append([a, a + 2, b + 2, b]); uvs.append([(0, 0)] * 4)
    faces.append([0, 1, 3, 2]); uvs.append([(0, 0)] * 4)
    m = 4 * n
    faces.append([m, m + 2, m + 3, m + 1]); uvs.append([(0, 0)] * 4)
    grp(pre + name).add(verts, faces, uvs, smooth=False)
    gp = grp(pre + "Post")
    edge = [(xs[0], y - 0.03, bot)] + [(xs[k], y - 0.03, top_z[k]) for k in range(n + 1)] + [(xs[-1], y - 0.03, bot), (xs[0], y - 0.03, bot)]
    tube(gp, edge, 0.06, 5, cap=False)


def top(pre, stand=False):
    """윗판 (손 작업대 자리, 비워 둠) + 알루미늄 테 + 앞 진열 선반·계단"""
    gb = grp(pre + "Board")
    box(gb, (0, 0, 3.29), (12.0, 5.0, 0.22), bev=0.04)
    gm = grp(pre + "Metal")
    for s in (-1, 1):
        box(gm, (0, s * 2.51, 3.29), (12.04, 0.04, 0.26), bev=0.01, tile=1)
        box(gm, (s * 6.01, 0, 3.29), (0.04, 5.04, 0.26), bev=0.01, tile=1)
    if stand:  # 접은 모습: 선반을 접어 앞판에 세움
        box(gb, (0, -2.35, 2.25), (12.0, 0.12, 1.6), bev=0.03, grain=0)
        box(gb, (0, -2.5, 2.25), (12.0, 0.2, 0.5), bev=0.03)
        return
    box(gb, (0, -3.3, 2.99), (12.0, 1.6, 0.12), bev=0.03)  # 진열 선반 윗면 y 3.05
    box(gb, (0, -4.1, 3.12), (12.0, 0.08, 0.3), bev=0.02)  # 앞 턱
    # 1298-3 (사용자 "상판 보이게"): 계단은 따로 Step. 출장 만들기 화면(Making/StageScene)은 작업대 판보다 0.12 넘게 솟은 부품을
    # 숨기는데, 계단(윗면 3.55)이 Board에 있으면 윗판까지 같이 숨었음 → Board 윗면 = 윗판 3.40이라 이제 보임
    box(grp(pre + "Step"), (0, -2.85, 3.30), (12.0, 0.7, 0.5), bev=0.04)  # 계단 윗면 3.55
    for x in (-6.0, 6.0):  # 선반 옆막이
        box(gb, (x, -3.3, 3.2), (0.08, 1.6, 0.4), bev=0.02, grain=1)


def parasol(pre, cx, cy, apex, R=3.9, tilt=0.18, n=8):
    """파라솔: 기둥(상자 뒤 +Y 쪽, 쇠 집게) + 천(고어 8장, 살 사이 처짐) + 살·받침살·꼭지 + 흰 띠 술"""
    gm, gf = grp(pre + "ParasolMetal"), grp(pre + "Fabric")  # 1298-2: 파라솔은 따로 (만들기 화면에서 숨김)
    pole_top = Vector((cx, cy, apex - 0.2))
    tube(gm, [(cx, cy, 1.1), pole_top], 0.07, 10)
    for z in (1.5, 3.0):  # 상자 뒤 집게
        box(gm, (cx, cy - 0.15, z), (0.3, 0.3, 0.16), bev=0.03, tile=1)
        box(gm, (cx, cy - 0.3, z), (0.5, 0.06, 0.24), bev=0.02, tile=1)
    T = Matrix.Translation((cx, cy, apex)) @ Matrix.Rotation(-tilt, 4, "X") @ Matrix.Translation((-cx, -cy, -apex))
    drop, rings = 1.35, 5

    def P(a, f, sag=0.0):
        r = R * f
        z = apex - drop * f ** 1.15 - sag
        return T @ Vector((cx + r * math.cos(a), cy + r * math.sin(a), z))
    for i in range(n):
        a0, a1 = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
        verts, faces, uvs = [], [], []
        across = 4
        ub = 0.0 if i % 2 == 0 else 0.44  # 산호·크림 번갈아
        for j in range(rings + 1):
            f = 0.03 + 0.97 * j / rings
            for k in range(across + 1):
                t = k / across
                a = a0 + (a1 - a0) * t
                sag = 0.12 * f * math.sin(math.pi * t)  # 살 사이 천이 처짐
                verts.append(P(a, f, sag) * 1)
        for j in range(rings):
            for k in range(across):
                W = across + 1
                faces.append([j * W + k, (j + 1) * W + k, (j + 1) * W + k + 1, j * W + k + 1])
                v0, v1 = j / rings, (j + 1) / rings
                uvs.append([(ub + 0.42 * k / across, 1 - v0), (ub + 0.42 * k / across, 1 - v1), (ub + 0.42 * (k + 1) / across, 1 - v1), (ub + 0.42 * (k + 1) / across, 1 - v0)])
        gf.add(verts, faces, uvs)
        # 가장자리 드림천 (곧은 띠) + 흰 테두리 관
        # 가장자리 물결 드림천 (살 사이 한 칸 = 물결 하나) + 흰 테두리 관
        cols = 6
        top_e, bot_e = [], []
        for k in range(cols + 1):
            t = k / cols
            e = P(a0 + (a1 - a0) * t, 1, 0.12 * math.sin(math.pi * t))
            top_e.append(e)
            bot_e.append(e - Z * (0.22 + 0.2 * math.sin(math.pi * t)))
        for k in range(cols):
            q = [top_e[k], top_e[k + 1], bot_e[k + 1], bot_e[k]]
            uq = [(ub + 0.42 * k / cols, 0.06), (ub + 0.42 * (k + 1) / cols, 0.06), (ub + 0.42 * (k + 1) / cols, 0.0), (ub + 0.42 * k / cols, 0.0)]
            gf.add(q, [[0, 1, 2, 3]], [uq])
        tube(gf, bot_e, 0.03, 4, cap=False, uv_u=(0.9, 1.0))
        # 살 (천 아래) + 받침살
        rib = [P(a0, f) - (T.to_3x3() @ Z) * 0.04 for f in (0.03, 0.35, 0.7, 1.0)]
        tube(gm, rib, 0.025, 4, cap=False)
        tube(gm, [pole_top - Z * 1.3, rib[2]], 0.02, 4, cap=False)
    # 천 안쪽(아래에서 보이는 면): 같은 고어를 뒤집어 한 번 더 (얇은 천 두 면)
    bm = gf.bm
    # 꼭지 + 받침 고리
    lathe(gm, [(0.0, 0.25), (0.08, 0.2), (0.12, 0.05), (0.1, -0.05), (0.0, -0.06)], 10, Matrix.Translation(T @ Vector((cx, cy, apex))), 1)
    lathe(gm, [(0.07, -0.1), (0.14, -0.08), (0.14, 0.08), (0.07, 0.1)], 10, Matrix.Translation(pole_top - Z * 1.3), 1)


def parasol_closed(pre, cx, cy, top_z):
    """접은 파라솔: 천을 기둥에 말아 끈으로 묶음 (8겹 주름)"""
    gm, gf = grp(pre + "Metal"), grp(pre + "Fabric")
    tube(gm, [(cx, cy, 1.1), (cx, cy, top_z + 0.3)], 0.07, 10)
    for z in (1.5, 3.0):
        box(gm, (cx, cy - 0.15, z), (0.3, 0.3, 0.16), bev=0.03, tile=1)
        box(gm, (cx, cy - 0.3, z), (0.5, 0.06, 0.24), bev=0.02, tile=1)
    L = 4.2
    seg, rings = (10, 5) if LITE else (16, 8)
    verts, faces, uvs = [], [], []
    for j in range(rings + 1):
        t = j / rings
        z = top_z - L * t
        rr = 0.06 + 0.36 * math.sin(math.pi * min(1, t * 1.05) * 0.5) ** 0.8 * (1 - 0.15 * t)
        for k in range(seg + 1):
            a = 2 * math.pi * k / seg
            fold = 1 + 0.22 * (k % 2)
            verts.append((cx + rr * fold * math.cos(a), cy + rr * fold * math.sin(a), z))
    for j in range(rings):
        for k in range(seg):
            W = seg + 1
            faces.append([j * W + k, j * W + k + 1, (j + 1) * W + k + 1, (j + 1) * W + k])
            uvs.append([(0.86 * k / seg, j / rings), (0.86 * (k + 1) / seg, j / rings), (0.86 * (k + 1) / seg, (j + 1) / rings), (0.86 * k / seg, (j + 1) / rings)])
    gf.add(verts, faces, uvs)
    for z in (top_z - 1.6, top_z - 3.0):  # 묶은 끈
        lathe(gf, [(0.40, -0.06), (0.43, 0), (0.40, 0.06)], 12, Matrix.Translation((cx, cy, z)), 1, uv_v=(0.95, 1.0))
    lathe(gm, [(0.0, 0.3), (0.08, 0.22), (0.1, 0.05), (0.0, 0.0)], 10, Matrix.Translation((cx, cy, top_z)), 1)


BULBS = []


def bulbs(pre, pts, n_bulb=9, sag=0.55):
    """전구 줄: 처진 전선 + 소켓 (검정, Tyre 재질). 전구 알은 메시에 없음 → BULBS(자리)를 cart_parts.txt에 적고
    Studio에서 Neon 공(지름 0.34)으로 단다 (glb 빛은 Roblox로 안 넘어옴, 2026-12-12 단순화 1번)"""
    gb = grp(pre + "ParasolWire")  # 1298-2: 파라솔에 걸린 전구 줄도 같이 숨김
    curve = []
    for i in range(14):
        t = i / 13
        p = Vector(pts[0]).lerp(Vector(pts[1]), t) - Z * sag * math.sin(math.pi * t)
        curve.append(p)
    tube(gb, curve, 0.025, 3, cap=False, uv_u=(0.0, 0.1))
    for i in range(n_bulb):
        t = (i + 0.5) / n_bulb
        p = Vector(pts[0]).lerp(Vector(pts[1]), t) - Z * sag * math.sin(math.pi * t)
        tube(gb, [p, p - Z * 0.3], 0.012, 3, cap=False, uv_u=(0.0, 0.1))
        tube(gb, [p - Z * 0.3, p - Z * 0.5], 0.07, 6, uv_u=(0.0, 0.1))  # 소켓
        if pre == "Cart1_":
            BULBS.append(p - Z * 0.72)  # 전구 알 가운데


def build(pre, stand):
    global LITE
    LITE = stand
    wheel(pre, -WZ)
    wheel(pre, WZ)
    frame(pre, stand)
    cabinet(pre)
    top(pre, stand)
    # 1298-2 (2026-12-12 사용자 "달고나랑 뽑기 저 판 자체 삭제"): 물결 간판 SignL·SignR 안 만듦 (sign() 함수는 남겨 둠)
    if stand:
        parasol_closed(pre, -3.3, 2.75, 9.4)
        parasol_closed(pre, 3.3, 2.75, 9.4)
    else:
        # 1298-2 (사용자 "파라솔 너무 높아, 처음 높이로, 만들기 화면에서 안 보이게"): 처음 높이로 되돌림.
        # 출장지 만들기 화면에서는 카메라(윗판 위 y 9~11)가 천 안에 들어가므로 클라이언트 CartMakingHide가
        # 파라솔 부품(Fabric·ParasolMetal·ParasolWire·Bulbs, 속성 HideInMaking)을 내 화면에서만 숨긴다.
        parasol(pre, -3.3, 2.75, 9.6)
        parasol(pre, 3.3, 2.75, 10.5)
        bulbs(pre, [(-3.3, 2.6, 7.7), (3.3, 2.6, 8.4)], 5, 0.5)
        bulbs(pre, [(-3.3, 2.6, 7.7), (-3.3, -1.0, 7.9)], 3, 0.35)
        bulbs(pre, [(3.3, 2.6, 8.4), (3.3, -1.0, 8.7)], 3, 0.35)


build("Cart1_", False)
build("Cart1Stand_", True)

# ───────────── 재질 ─────────────
wood = tex_wood((198, 132, 72), (120, 70, 34), seed=1)
board = tex_wood((226, 196, 150), (176, 136, 92), seed=2, rings=34)
post = tex_wood((199, 117, 51), (140, 72, 28), size=512, seed=4, rings=20)  # 주황 원목 #C77533
paint = tex_paint()
metal = tex_metal()
tyre = tex_tyre()
fabric = tex_fabric()
bulb = tex_bulb()
MATS = {
    "Wood": material("CartWood", wood[0], wood[1], wood[2]),
    "Board": material("CartBoard", board[0], board[1], board[2]),
    "Post": material("CartPost", post[0], post[1], post[2]),
    "SignL": None,
    "Frame": material("CartFrame", paint[0], paint[1], paint[2], 0.6),
    "Metal": material("CartMetal", metal[0], None, metal[2], 1.0),
    "Tyre": material("CartTyre", tyre[0], tyre[1], tyre[2]),
    "Fabric": material("CartFabric", fabric[0], fabric[1], fabric[2]),
}
MATS["ParasolMetal"] = MATS["Metal"]
MATS["Step"] = MATS["Board"]
MATS["ParasolWire"] = MATS["Tyre"]
sign_col = np.ones((64, 128, 3)) * rgb(250, 240, 220)  # 크림 간판 바탕 (글씨는 Studio SurfaceGui)
MATS["SignL"] = MATS["SignR"] = material("CartSign", sign_col, None, np.full((64, 128), 0.8))
OBJ = {}
lines = ["이름 | 크기 (Roblox X·Y·Z 스터드) | 삼각형"]
for name, g in G.items():
    me = bpy.data.meshes.new(name)
    if not name.endswith("Fabric"):  # 천은 한 면(위)만, Roblox에서 DoubleSided
        bmesh.ops.recalc_face_normals(g.bm, faces=g.bm.faces[:])
    g.bm.to_mesh(me)
    g.bm.free()
    kind = name.split("_", 1)[1]
    me.materials.append(MATS[kind])
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    OBJ[name] = o
    if kind == "Fabric":  # 얇은 천: 뒤에서도 보이게
        MATS[kind].use_backface_culling = False
    co = np.array([v.co for v in me.vertices])
    lo, hi = co.min(0), co.max(0)
    tri = sum(len(p.vertices) - 2 for p in me.polygons)
    lines.append(f"{name} | {hi[0] - lo[0]:.2f} × {hi[2] - lo[2]:.2f} × {hi[1] - lo[1]:.2f} | {tri}")
lines.append("전구 알 자리 (Cart1 기준점 = 바닥 가운데, Blender x·y·z 스터드 = 손잡이 +x, 손님 -y, 위 +z; Studio에서 가져온 방향을 보고 옮김. Neon 공 지름 0.34, 색 (255,214,140)):")
for b in BULBS:
    lines.append(f"  Bulb ({b.x:.2f}, {b.y:.2f}, {b.z:.2f})")
for pre in ("Cart1_", "Cart1Stand_"):
    lines.append(f"{pre} 합계 삼각형 {sum(int(l.split('|')[2]) for l in lines[1:] if l.startswith(pre) and '|' in l)}")
open(os.path.join(OUT, "cart_parts.txt"), "w", encoding="utf-8").write("\n".join(lines))
print("\n".join(lines))

# 내보내기: Roblox로 가져오면 Blender (x, y, z) → Roblox (-x, z, y)로 X가 거울처럼 뒤집힌다 (2026-12-12 Studio에서 잼:
#   간판 SignL이 +X로 감). 손잡이가 Roblox +X에 오도록 내보낼 때만 X를 뒤집고(면 방향도 뒤집음) 다시 되돌린다.
#   그래서 Roblox에서 = (x, z, y): 손잡이 +X, 손님 -Z, 위 +Y. 접은 것은 Roblox x +24에 놓임.
MIR = Matrix.Scale(-1, 4, (1, 0, 0))


def mirror_all():
    for o in OBJ.values():
        o.data.transform(MIR)
        o.data.flip_normals()


mirror_all()
for name, o in OBJ.items():
    if name.startswith("Cart1Stand_"):
        o.location.x = -24
bpy.ops.object.select_all(action="DESELECT")
for o in OBJ.values():
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "dalgona_cart.glb"), export_format="GLB", use_selection=True)
for name, o in OBJ.items():
    o.location.x = 0
mirror_all()


# ───────────── 미리보기 ─────────────
def flat(name, c, rough=0.9):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*[(v / 255) ** 2.2 for v in c], 1)
    b.inputs["Roughness"].default_value = rough
    return m


bpy.ops.mesh.primitive_plane_add(size=200)
ground = bpy.context.object
ground.data.materials.append(flat("pvGround", (200, 192, 180)))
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
bpy.ops.object.light_add(type="SUN", rotation=(.75, .2, .6))
sun = bpy.context.object.data
sun.energy, sun.angle, sun.color = 2.6, .3, (1, .95, .86)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.engine = "CYCLES"
scene.cycles.samples = 20 if QUICK else 80
scene.cycles.use_denoising = True
scene.view_settings.view_transform = "Standard"


def show(pre):
    for n, o in OBJ.items():
        o.hide_render = not n.startswith(pre)


def look(loc, tgt, lens, res, name, who=None):
    for o in person:
        o.hide_render = who is None
        if who:
            o.location.x, o.location.y = who
    cam.location = loc
    cam.rotation_mode = "QUATERNION"
    cam.rotation_quaternion = (Vector(tgt) - Vector(loc)).to_track_quat("-Z", "Y")
    cam.data.lens = lens
    scene.render.resolution_x, scene.render.resolution_y = res
    scene.render.filepath = os.path.join(OUT, name)
    bpy.ops.render.render(write_still=True)


neon = bpy.data.materials.new("pvNeon")  # 미리보기에만: Studio에서 달 Neon 전구
neon.use_nodes = True
nb = neon.node_tree.nodes["Principled BSDF"]
nb.inputs["Base Color"].default_value = (1, .67, .26, 1)
nb.inputs["Emission Color"].default_value = (1, .67, .26, 1)
nb.inputs["Emission Strength"].default_value = 5
for b in BULBS:
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.17, location=b, segments=12, ring_count=8)
    o = bpy.context.object
    o.data.materials.append(neon)
    OBJ["Cart1_pvBulb" + o.name] = o
show("Cart1_")
look((14, -22, 9), (1.5, -0.5, 4.2), 40, (1100, 820), "cart_front.png", (12.2, -1.2))
if not QUICK:
    look((-16, 19, 8), (0.5, 0.5, 4.0), 40, (1100, 820), "cart_back.png")
    look((0, -26, 5.5), (0, 0, 4.2), 45, (1100, 820), "cart_side.png", (12.2, 0))
    look((3.5, -7.5, 2.6), (0, -WZ, 1.6), 50, (900, 760), "cart_wheel.png")
    look((-3, -14, 24), (0, -0.8, 3.4), 40, (1000, 820), "cart_top.png")
    show("Cart1Stand_")
    look((14, -22, 8), (1.5, -0.5, 3.8), 40, (1100, 820), "cart_stand.png", (12.2, -1.2))
