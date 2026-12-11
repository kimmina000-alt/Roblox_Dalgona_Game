# 빨간 고무대야 화분 5종 (2026-12-12 사용자 사진: 골목 계단 옆 고무대야 화분 → "그대로, 사실적으로").
#   Basin1 큰 둥근 대야 + 매발톱꽃(맨 앞), Basin2 큰 타원 대야(테두리 휨) + 새싹, Basin3 작은 대야 + 새싹,
#   Basin4 긴 타원 대야 + 흰 데이지, Basin5 키 큰 고무통 + 붉은 꽃
# 크기 = 실제 m로 만들고 내보낼 때 1 스터드 = 0.28 m. 원점 = 바닥 가운데, 앞 = Blender -Y (Roblox -Z).
# 대야마다 메시 3개: Basin<i>_Tub(대야), _Soil(흙), _Plant(화초). 텍스처는 numpy로 그림 (색·요철·거칠기).
#   먼 곳용 가벼운 판 Basin<i>_Far_Tub/_Far_Soil/_Far_Plant도 같은 glb에 (같은 크기·그림, 삼각형 약 40%).
#   그림은 대야 5개가 한 벌(BasinTub_*)을 같이 씀. 가까운 판 5개 합계 삼각형 약 2.4만, 먼 곳용 약 1만, glb 약 3.3MB.
#   대야 무늬는 표면의 3D 자리(m)로 노이즈를 뽑아서 이음매·늘어남이 없음.
# 잎은 투명 그림이 아니라 실제 잎 모양 면. Roblox에서 Plant는 DoubleSided를 켜야 뒷면이 보임.
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/rubber_basin.py -- <출력 폴더> [quick]
# 결과: dalgona_rubber_basins.glb, basins_parts.txt, preview_*.png
import math
import os
import random
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
OUT = os.path.abspath(argv[0])
QUICK = "quick" in argv
os.makedirs(OUT, exist_ok=True)
STUD = 0.28
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


# ───────────── 노이즈 ─────────────
def _hash(ix, iy, iz, seed):
    h = (ix * 374761393 + iy * 668265263 + iz * 2147483647 + seed * 974634777) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFF) / 65535.0


def noise(p, seed=0):
    """값 노이즈 0..1, p = (..., 3)"""
    f = np.floor(p)
    i = f.astype(np.int64)
    t = p - f
    t = t * t * t * (t * (t * 6 - 15) + 10)
    out = 0
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1):
                w = (t[..., 0] if a else 1 - t[..., 0]) * (t[..., 1] if b else 1 - t[..., 1]) * (t[..., 2] if c else 1 - t[..., 2])
                out = out + w * _hash(i[..., 0] + a, i[..., 1] + b, i[..., 2] + c, seed)
    return out


def fbm(p, freq, seed=0, octv=4, gain=0.5):
    s, a, n = 0, 1.0, 0
    for k in range(octv):
        s = s + a * noise(p * freq * (2.03 ** k) + 17.3 * k, seed + k)
        n += a
        a *= gain
    return s / n


def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    return a + (np.asarray(b) - a) * t[..., None]


def srgb(*c):
    return np.array(c, float) / 255


# ───────────── 그림·재질 ─────────────
def image(name, arr, data=False):
    """arr = sRGB 값 그대로, 첫 줄 = 아래(v 0)"""
    h, w = arr.shape[:2]
    img = bpy.data.images.new(name, w, h, alpha=False)
    if data:
        img.colorspace_settings.name = "Non-Color"
    px = np.ones((h, w, 4), np.float32)
    px[:, :, :3] = np.clip(arr, 0, 1)
    img.pixels.foreach_set(px.ravel())
    img.update()
    img.pack()
    return img


def material(name, col, nrm=None, rough=None, rough_v=0.8, double=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = not double
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = rough_v
    b.inputs["Specular IOR Level"].default_value = 0.4

    def tex(img):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = img
        return t
    nt.links.new(tex(col).outputs[0], b.inputs["Base Color"])
    if rough is not None:
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(tex(rough).outputs[0], sep.inputs[0])
        nt.links.new(sep.outputs["Green"], b.inputs["Roughness"])
        nt.links.new(sep.outputs["Blue"], b.inputs["Metallic"])
    if nrm is not None:
        n = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(tex(nrm).outputs[0], n.inputs["Color"])
        nt.links.new(n.outputs[0], b.inputs["Normal"])
    return m


def normal_from(h, dx, dy):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / (2 * dx)
    gy = np.gradient(h, axis=0) / dy
    n = np.stack([-gx, -gy, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


def half(a):
    return (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]) / 4


def build(name, V, F, UV, mat, normals=None):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(map(float, v)) for v in V], [], [tuple(f) for f in F])
    uvl = me.uv_layers.new(name="UVMap")
    uvl.data.foreach_set("uv", np.array([c for f in UV for c in f], np.float32).ravel())
    me.polygons.foreach_set("use_smooth", [True] * len(F))
    me.materials.append(mat)
    me.update()
    if normals is not None:
        me.normals_split_custom_set_from_vertices([tuple(n) for n in normals])
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    return o


# ───────────── 대야 ─────────────
class Tub:
    """a,b = 테두리 안쪽 반지름(가로, 세로), H = 높이, taper = 바닥이 안으로 들어간 길이, corner = 바닥 모서리 둥글기
    warp(th) → (바깥으로, 위로): 오래 써서 휜 모양, 위로 갈수록 커짐"""

    def __init__(s, i, a, b, H, taper, corner, soil, lip=0.024, pw=2.0, warp=None, seed=1, seg=48, rep=1):
        s.i, s.a, s.b, s.H, s.taper, s.corner, s.soil, s.lip, s.pw, s.seed, s.seg, s.rep = i, a, b, H, taper, corner, soil, lip, pw, seed, seg, rep
        s.warp = warp
        s.profile()

    def profile(s):
        H, T, C, L = s.H, s.taper, s.corner, s.lip

        def wall(z):  # 살짝 배부른 벽
            return -T * (1 - z / H) ** 1.12 + 0.006 * math.sin(math.pi * z / H)
        p = [(-T - C - 0.05, 0.010), (-T - C - 0.02, 0.008), (-T - C - 0.008, 0.0)]  # 0~2 밑면 (안쪽이 살짝 떠 있음)
        zc = C * 0.9
        d1 = wall(zc)
        for k in range(1, 6):  # 3~7 바닥 모서리
            t = math.pi / 2 * k / 5
            p.append((-T - C + (d1 + T + C) * math.sin(t), zc * (1 - math.cos(t))))
        for f in (0.3, 0.52, 0.74, 0.88):  # 8~11 벽 (낮은 대야는 11이 테두리 밑과 겹치지 않게)
            z = min(H * f, H - 0.03 - 0.25 * (H - 0.03) * (0.88 - f) - 0.012 * (f == 0.88))
            p.append((wall(z), z))
        r = 0.0105  # 말린 테두리 두께 반
        p.append((wall(H - 0.030), H - 0.030))  # 12
        p.append((L * 0.30, H - 0.020))  # 13
        for ang in (-110, -50, 0, 45, 90):  # 14~18 바깥으로 말린 둥근 테
            t = math.radians(ang)
            p.append((L + r * math.cos(t), H - r + r * math.sin(t)))
        p.append((L * 0.35, H - 0.0015))
        p.append((-0.004, H - 0.007))
        p.append((-0.0095, H - 0.020))  # 21
        for f in (0.5, 1.0):  # 22~23 안쪽 벽, 흙 아래까지
            z = H - 0.02 + (s.soil - 0.03 - (H - 0.02)) * f
            p.append((wall(z) - 0.0095, z))
        s.p = np.array(p)
        seglen = np.linalg.norm(np.diff(s.p, axis=0), axis=1)
        w = np.ones(len(seglen))
        w[:7] = 0.75
        w[12:20] = 1.5  # 테두리는 그림을 더 촘촘히
        w[20:] = 0.7
        v = np.concatenate([[0], np.cumsum(seglen * w)])
        s.v = 0.02 + 0.96 * v / v[-1]
        s.real = np.concatenate([[0], np.cumsum(seglen)])

    def pos(s, th, d, z):
        c, n = np.cos(th), np.sin(th)
        e = 2 / s.pw
        c2, n2 = np.sign(c) * np.abs(c) ** e, np.sign(n) * np.abs(n) ** e
        rad, up = s.warp(th)
        k = np.clip(z / s.H, 0, 1.1) ** 2.2
        d = d + rad * k
        return np.stack([(s.a + d) * c2, (s.b + d) * n2, z + up * k], -1)

    def texture(s):
        W, HH = 1024, 512
        u = (np.arange(W) + 0.5) / W
        v = (np.arange(HH) + 0.5) / HH
        col1 = lambda x: np.repeat(np.interp(v, s.v, x)[:, None], W, 1)
        TH = np.repeat((u * 2 * np.pi)[None], HH, 0)
        Z, K, arc = col1(s.p[:, 1]), col1(np.arange(len(s.v))), col1(s.real)
        P = s.pos(TH, col1(s.p[:, 0]), Z)
        sd = s.seed * 100
        circ = math.pi * (s.a + s.b)
        outer = sstep(3, 6, K) * (1 - sstep(12.5, 14, K))
        rim = sstep(12.5, 14, K) * (1 - sstep(19.5, 21, K))
        inner = sstep(19.5, 21, K)
        under = 1 - sstep(2, 5, K)
        hz = np.clip(Z / s.H, 0, 1)

        # 바탕: 햇빛에 바랜 벽돌빛 고동색
        col = np.ones((HH, W, 3)) * srgb(114, 57, 39)
        big = fbm(P, 5, sd + 1, 3)
        col = mix(col, srgb(97, 46, 32), sstep(0.45, 0.75, big) * 0.65)
        col = mix(col, srgb(132, 72, 51), sstep(0.5, 0.8, fbm(P, 7, sd + 5, 4)) * 0.55)
        # 위쪽과 테두리는 더 바램
        fade = sstep(0.45, 1.0, hz) * 0.28 * (1 - inner) + rim * 0.22
        col = mix(col, srgb(146, 86, 64), fade * (0.55 + 0.9 * fbm(P, 12, sd + 9, 3)))
        # 재생 고무 알갱이 얼룩과 성형 때 생긴 가로 결
        gr = fbm(P, 160, sd + 13, 3, 0.7)
        col *= (1 + (gr - 0.5) * 0.17)[..., None]
        band = noise(np.stack([P[..., 0] * 3, P[..., 1] * 3, Z * 190], -1), sd + 17) * 0.6 + noise(np.stack([P[..., 0] * 5, P[..., 1] * 5, Z * 420], -1), sd + 18) * 0.4
        col *= (1 + (band - 0.5) * 0.10 * outer)[..., None]
        # 물 흐른 자국: 테두리에서 아래로 (벽을 따라 가로로만 변하는 노이즈)
        wob = (fbm(P, 9, sd + 70, 2) - 0.5) * 0.10
        Q = np.stack([np.cos(TH + wob) * s.a, np.sin(TH + wob) * s.b, Z * 0.06], -1)
        run = sstep(0.1, 0.95, hz) * outer
        col = mix(col, srgb(176, 128, 108), sstep(0.62, 0.92, noise(Q * 24, sd + 21)) * run * 0.24)
        col = mix(col, srgb(74, 38, 30), sstep(0.62, 0.95, noise(Q * 60, sd + 22)) * run * 0.22)
        # 흙 튄 자국·먼지: 바닥 쪽
        body = (K < 13) * 1.0
        low = (1 - sstep(0.02, 0.17, Z + (fbm(P, 16, sd + 31, 3) - 0.5) * 0.12)) * body
        col = mix(col, srgb(124, 100, 80), low * (0.25 + 0.55 * fbm(P, 45, sd + 33, 3)) * 0.85)
        spl = sstep(0.64, 0.82, fbm(P, 70, sd + 35, 2)) * (1 - sstep(0.1, 0.32, Z)) * body
        col = mix(col, srgb(140, 116, 94), spl * 0.42)
        # 안쪽: 흙물 배고 어두움
        soilz = np.clip((Z - s.soil) / max(0.02, s.H - s.soil), 0, 1)
        col = mix(col, srgb(84, 54, 40), inner * (0.75 - 0.55 * soilz))
        col = mix(col, srgb(120, 98, 78), inner * sstep(0.5, 0.75, fbm(P, 30, sd + 41, 3)) * (1 - soilz) * 0.6)
        col = mix(col, srgb(88, 62, 50), under * 0.8)
        # 테두리 닳은 자국
        wear = sstep(0.60, 0.74, fbm(P, 38, sd + 51, 3)) * rim
        col = mix(col, srgb(176, 118, 100), wear * 0.28)

        h = (gr - 0.5) * 0.0007 + (band - 0.5) * 0.00045 * outer + (big - 0.5) * 0.004 - wear * 0.0002
        # 긁힌 자국
        rs = np.random.default_rng(s.seed)
        X = TH / (2 * np.pi) * circ
        for _ in range(38):
            cx, cy = rs.uniform(0, circ), rs.uniform(s.real[7], s.real[13])
            L = rs.uniform(0.015, 0.13)
            a = rs.normal(0, 0.35) if rs.random() < 0.75 else rs.uniform(0, 3.14)
            dx = (X - cx + circ / 2) % circ - circ / 2
            dy = arc - cy
            t = dx * math.cos(a) + dy * math.sin(a)
            o = -dx * math.sin(a) + dy * math.cos(a) + 0.06 * t * t / L * rs.uniform(-1, 1)
            w = rs.uniform(0.0009, 0.0018)
            m = np.exp(-(o / w) ** 2) * (1 - sstep(L * 0.4, L, np.abs(t) * 2)) * rs.uniform(0.12, 0.42)
            col = mix(col, srgb(184, 122, 104), m)
            h = h - m * 0.00035
        rough = 0.60 + 0.16 * (fbm(P, 20, sd + 61, 3) - 0.5) + 0.25 * low + 0.15 * inner + 0.1 * wear - 0.10 * rim
        rough = np.clip(rough, 0.42, 0.95)
        dv = np.maximum(np.gradient(np.interp(v, s.v, s.real)), 1e-5)[:, None]
        n = half(normal_from(h, circ / W, dv))  # 요철·거칠기는 반 크기로
        n = (n - 0.5) / np.linalg.norm(n - 0.5, axis=-1, keepdims=True) * 0.5 + 0.5
        rough = half(rough)
        mr = np.stack([0 * rough + 1, rough, 0 * rough], -1)
        return material("BasinTub", image("BasinTub_Color", col), image("BasinTub_Normal", n, True), image("BasinTub_Rough", mr, True))

    def mesh(s, mat, seg=None, name=None):
        n, m = seg or s.seg, len(s.p)
        th = np.arange(n) / n * 2 * np.pi
        V = np.concatenate([s.pos(th, np.full(n, d), np.full(n, z)) for d, z in s.p])
        F, UV = [], []
        for j in range(m - 1):
            for i in range(n):
                i2 = (i + 1) % n
                F.append((j * n + i, j * n + i2, (j + 1) * n + i2, (j + 1) * n + i))
                q = s.rep / n
                UV.append([(i * q, s.v[j]), ((i + 1) * q, s.v[j]), ((i + 1) * q, s.v[j + 1]), (i * q, s.v[j + 1])])
        c = len(V)  # 밑면 가운데
        V = np.concatenate([V, [[0, 0, 0.010]]])
        for i in range(n):
            F.append(((i + 1) % n, i, c))
            q = s.rep / n
            UV.append([((i + 1) * q, s.v[0]), (i * q, s.v[0]), ((i + 0.5) * q, 0.0)])
        return build(name or f"Basin{s.i}_Tub", V, F, UV, mat)

    def soil_mesh(s, mat, far=False, name=None):
        rng = np.random.default_rng(s.seed + 40)
        z0 = s.soil
        dw = float(np.interp(z0, s.p[8:13, 1], s.p[8:13, 0])) - 0.006
        n, rings = (16, 3) if far else (28, 4)
        V, F = [], []
        th = np.arange(n) / n * 2 * np.pi
        edge = s.pos(th, np.full(n, dw), np.full(n, z0))
        for r in range(1, rings + 1):
            f = (r / rings) ** 0.8
            q = edge.copy()
            q[:, :2] *= f
            b = (fbm(np.concatenate([q[:, :2], 0 * q[:, :1]], 1), 14, s.seed + 3, 3) - 0.5) * 0.045
            q[:, 2] = z0 + (edge[:, 2] - z0) * f + b * (1 if r < rings else 0.4) + 0.018 * (1 - f)
            V += q.tolist()
        V.append([0, 0, z0 + 0.018])
        c = len(V) - 1
        for i in range(n):
            F.append((i, (i + 1) % n, c))
        for r in range(rings - 1):
            for i in range(n):
                i2 = (i + 1) % n
                F.append((r * n + i, (r + 1) * n + i, (r + 1) * n + i2, r * n + i2))
        for _ in range(0 if far else 14):  # 흙덩이·잔돌
            t, f = rng.uniform(0, 6.28), rng.uniform(0, 0.93) ** 0.5
            e = s.pos(np.array([t]), np.array([dw]), np.array([z0]))[0]
            o = Vector((e[0] * f, e[1] * f, z0 + (e[2] - z0) * f + 0.006))
            rr = rng.uniform(0.005, 0.015)
            k = len(V)
            R = Matrix.Rotation(rng.uniform(0, 6.28), 3, Vector(rng.normal(size=3)).normalized())
            for d in ((1, 0, 0), (0, 1, 0), (-1, 0, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)):
                V.append(list(o + R @ Vector((d[0], d[1], d[2] * 0.7)) * rr * rng.uniform(0.7, 1.2)))
            for i in range(4):
                F += [(k + i, k + (i + 1) % 4, k + 4), (k + (i + 1) % 4, k + i, k + 5)]
        UV = [[(V[i][0] / 1.3 + 0.5, V[i][1] / 1.3 + 0.5) for i in f] for f in F]
        return build(name or f"Basin{s.i}_Soil", V, F, UV, mat)


def soil_material():
    n = 512
    g = (np.arange(n) + 0.5) / n * 1.3
    X, Y = np.meshgrid(g, g)
    P = np.stack([X, Y, 0 * X], -1)
    h = fbm(P, 28, 900, 5, 0.6)
    col = np.ones((n, n, 3)) * srgb(74, 54, 40)
    col = mix(col, srgb(40, 29, 23), sstep(0.35, 0.6, 1 - h))
    col = mix(col, srgb(112, 88, 66), sstep(0.56, 0.75, h) * 0.8)
    col = mix(col, srgb(150, 138, 118), sstep(0.74, 0.8, fbm(P, 95, 930, 2)) * 0.8)
    col = mix(col, srgb(66, 72, 36), sstep(0.6, 0.75, fbm(P, 9, 950, 3)) * 0.4)
    nr = half(normal_from(h * 0.02, 1.3 / n, 1.3 / n))
    return material("BasinSoil", image("BasinSoil_Color", col), image("BasinSoil_Normal", nr, True), None, 0.95)


# ───────────── 화초 그림판 4×4칸 ─────────────
CELL = {}


def plant_material():
    S = 256
    A = np.zeros((4 * S, 4 * S, 3))
    g = (np.arange(S) + 0.5) / S
    X, Y = np.meshgrid(g * 2 - 1, g)  # x -1..1, y 0..1 (아래 = 잎자루)
    P = np.stack([X, Y * 2, 0 * X], -1)

    def put(name, c, r, img):
        A[r * S:(r + 1) * S, c * S:(c + 1) * S] = np.clip(img, 0, 1)
        CELL[name] = (c, r)

    def vein(kind):
        v = np.zeros_like(X)
        if kind == "fan":  # 부채꼴 잎맥
            rr = np.hypot(X, Y)
            an = np.arctan2(X, Y + 1e-4)
            for a in (-1.05, -0.72, -0.42, -0.15, 0.15, 0.42, 0.72, 1.05):
                v = np.maximum(v, np.exp(-((an - a * (0.6 + 0.4 * rr)) * rr / 0.011) ** 2) * sstep(0.02, 0.2, rr) * np.clip(1 - 0.6 * rr, 0, 1))
        elif kind == "pin":  # 깃꼴 잎맥
            v = np.exp(-(X / 0.03) ** 2)
            for k in range(7):
                v = np.maximum(v, 0.65 * np.exp(-((Y - 0.08 - k * 0.12 - np.abs(X) * 0.33) / 0.011) ** 2))
        else:
            v = np.exp(-(X / 0.06) ** 2)
        return v

    def leaf(base, kind, seed, edge=0.0, yellow=0.0):
        c = np.ones((S, S, 3)) * srgb(*base)
        c *= (0.80 + 0.40 * fbm(P + seed, 5, seed, 4))[..., None]
        c = mix(c, srgb(*base) * 1.32 + 0.03, vein(kind) * 0.5)
        c = mix(c, srgb(*base) * 0.72, (1 - sstep(0.0, 0.35, Y)) * 0.5)
        if edge:
            c = mix(c, srgb(150, 150, 80), sstep(0.6, 1.0, np.hypot(X, (Y - 0.5) * 2)) * edge)
        if yellow:
            c = mix(c, srgb(200, 180, 70), sstep(0.3, 0.75, fbm(P + 5, 3, seed + 3, 2) + (Y - 0.5) * 0.5) * yellow)
        return c
    # 매발톱 잎: 청록빛 도는 연두 (밝음·보통·어두움·속잎)
    for k, b in enumerate(((126, 158, 98), (104, 142, 88), (80, 118, 70), (38, 60, 34))):
        put(f"fan{k}", k, 0, leaf(b, "fan", 10 + k, 0.12))
    for k, b in enumerate(((146, 178, 74), (118, 156, 62), (92, 132, 52), (170, 178, 80))):
        put(f"ovate{k}", k, 1, leaf(b, "pin", 20 + k, 0.1, 0.8 if k == 3 else 0))
    for k, b in enumerate(((118, 146, 68), (88, 120, 54), (62, 92, 42), (34, 52, 28))):
        put(f"lance{k}", k, 2, leaf(b, "mid", 30 + k, 0.0, 0.25 if k == 0 else 0))

    def petal(a, b, seed, lines=10):
        c = mix(np.ones((S, S, 3)) * srgb(*a), srgb(*b), sstep(0.0, 0.8, Y))
        return c * (0.92 + 0.10 * np.cos(X * lines * math.pi) * (1 - Y * 0.5) + 0.12 * (fbm(P, 4, seed, 3) - 0.5))[..., None]
    put("violet", 0, 3, petal((78, 62, 140), (104, 88, 178), 41))
    put("white", 1, 3, petal((222, 222, 200), (248, 247, 240), 42, 6))
    # 속 채우는 덩어리용: 어두운 잎이 겹겹이 보이는 무늬
    rs = np.random.default_rng(7)
    c = np.ones((S, S, 3)) * srgb(30, 46, 26)
    for k in range(260):
        cx, cy, q, an = rs.uniform(-1, 1), rs.uniform(0, 1), rs.uniform(.05, .09), rs.uniform(0, 6.28)
        dx, dy = X / 2 - cx / 2, Y - cy
        an0 = np.arctan2(dy, dx) - an
        m = 1 - sstep(.9, 1.0, np.hypot(dx, dy) / (q * (.78 + .22 * np.cos(3 * an0))))
        c = mix(c, srgb(58, 88, 46) * rs.uniform(.65, 1.25), m)
        c = mix(c, srgb(30, 46, 26), np.exp(-((np.hypot(dx, dy) / q - 1.0) / .12) ** 2) * .5)
    put("fan3", 3, 0, c)
    put("red", 2, 3, petal((140, 26, 40), (206, 62, 66), 43))
    # 작은 칸 4개: 줄기·꼬투리·꽃술·마른 줄기
    c = np.zeros((S, S, 3))
    half = S // 2
    for q, b in enumerate(((112, 128, 76), (150, 158, 108), (222, 176, 48), (128, 104, 70))):
        y, x = (q // 2) * half, (q % 2) * half
        c[y:y + half, x:x + half] = np.ones((half, half, 3)) * srgb(*b) * (0.85 + 0.3 * fbm(P[:half, :half], 9, 60 + q, 3))[..., None]
    put("small", 3, 3, c)
    return material("BasinPlant", image("BasinPlant_Color", A), None, None, 0.62, double=True)


class Plant:
    def __init__(s, seed):
        s.V, s.F, s.UV, s.N = [], [], [], []
        s.r = random.Random(seed)

    def uv(s, cell, x, y):
        c, r = CELL[cell]
        return ((c + 0.04 + 0.92 * (x * 0.5 + 0.5)) / 4, (r + 0.04 + 0.92 * y) / 4)

    def small(s, q):
        c, r = CELL["small"]
        return ((c + 0.25 + 0.5 * (q % 2)) / 4, (r + 0.25 + 0.5 * (q // 2)) / 4)

    def blade(s, pts, tris, uvs, cell, M, bias):
        k = len(s.V)
        for p in pts:
            s.V.append(M @ Vector(p))
            s.N.append(bias)
        for t in tris:
            s.F.append(tuple(k + i for i in t))
            s.UV.append([s.uv(cell, *uvs[i]) for i in t])

    def frame(s, o, along, up, size, width=1.0):
        y = along.normalized()
        x = y.cross(up)
        if x.length < 1e-4:
            x = y.orthogonal()
        x.normalize()
        z = x.cross(y)
        return Matrix.Translation(o) @ Matrix((x, y, z)).transposed().to_4x4() @ Matrix.Diagonal((size * width, size, size, 1))

    def fan(s, o, along, up, size, cell, bias):
        """매발톱 작은잎: 쐐기 밑동 + 끝이 세 갈래"""
        out = [(0, 0), (.40, .34), (.52, .62), (.29, .69), (.19, .96), (-.18, .96), (-.29, .68), (-.52, .62), (-.40, .33)]
        j = s.r.uniform
        pts = [(x * j(.9, 1.1), y * j(.95, 1.05), -0.20 * x * x - 0.32 * max(0, y - .45) ** 2 + j(-.025, .025)) for x, y in out] + [(0, .50, .045)]
        n = len(out)
        s.blade(pts, [(i, (i + 1) % n, n) for i in range(n)], [(x * 1.8, y) for x, y in out] + [(0, .5)], cell, s.frame(o, along, up, size), bias)

    def ovate(s, o, along, up, size, cell, bias, width=1.0):
        out = [(0, 0), (.24, .10), (.36, .34), (.28, .64), (0, 1.0), (-.28, .64), (-.36, .34), (-.24, .10)]
        pts = [(x, y, .20 * abs(x) - .22 * y * y + s.r.uniform(-.02, .02)) for x, y in out] + [(0, .36, -.05)]
        n = len(out)
        s.blade(pts, [(i, (i + 1) % n, n) for i in range(n)], [(x * 2.5, y) for x, y in out] + [(0, .36)], cell, s.frame(o, along, up, size, width), bias)

    def lance(s, o, along, up, size, cell, bias, width=1.0, droop=.25):
        w = .13 * width
        pts = [(0, 0, 0), (w, .45, .03 - droop * .2), (0, .5, -droop * .24), (-w, .45, .03 - droop * .2), (0, 1, -droop)]
        tr = [(0, 1, 2), (0, 2, 3), (1, 4, 2), (2, 4, 3)]
        s.blade(pts, tr, [(0, 0), (.9, .45), (0, .5), (-.9, .45), (0, 1)], cell, s.frame(o, along, up, size), bias)

    def stem(s, pts, r0, r1, q=0):
        base = len(s.V)
        pts = [Vector(p) for p in pts]
        c = s.small(q)
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            x = d.orthogonal().normalized()
            y = d.cross(x)
            r = r0 + (r1 - r0) * i / (len(pts) - 1)
            for k in range(3):
                a = k * 2 * math.pi / 3
                n = x * math.cos(a) + y * math.sin(a)
                s.V.append(p + n * r)
                s.N.append(n)
        for i in range(len(pts) - 1):
            for k in range(3):
                a, b = base + i * 3 + k, base + i * 3 + (k + 1) % 3
                s.F.append((a, b, b + 3, a + 3))
                s.UV.append([c] * 4)

    def spindle(s, o, d, L, r, q):
        base = len(s.V)
        d = d.normalized()
        x = d.orthogonal().normalized()
        y = d.cross(x)
        for k in range(4):
            a = k * math.pi / 2
            n = x * math.cos(a) + y * math.sin(a)
            s.V.append(o + d * L * .35 + n * r)
            s.N.append(n)
        s.V += [o, o + d * L]
        s.N += [-d, d]
        c = s.small(q)
        for k in range(4):
            k2 = (k + 1) % 4
            s.F += [(base + k, base + k2, base + 5), (base + k2, base + k, base + 4)]
            s.UV += [[c] * 3] * 2

    def petal(s, o, along, up, size, width, cell, curl=0.0):
        pts = [(0, 0, 0), (width, .55, .06), (0, 1, curl), (-width, .55, .06)]
        s.blade(pts, [(0, 1, 2), (0, 2, 3)], [(0, 0), (.8, .55), (0, 1), (-.8, .55)], cell, s.frame(o, along, up, size), up)

    def blob(s, c, rad, cell, rings=4, seg=12):
        """잎 속을 채우는 어두운 덩어리"""
        base = len(s.V)
        for i in range(rings + 1):
            t = math.pi / 2 * i / rings
            for k in range(seg):
                a = k * 2 * math.pi / seg
                d = Vector((math.cos(a) * math.cos(t), math.sin(a) * math.cos(t), math.sin(t)))
                f = s.r.uniform(.88, 1.08)
                s.V.append(Vector(c) + Vector((d.x * rad[0], d.y * rad[1], d.z * rad[2])) * f)
                s.N.append(d)
        for i in range(rings):
            for k in range(seg):
                k2 = (k + 1) % seg
                s.F.append((base + i * seg + k, base + i * seg + k2, base + (i + 1) * seg + k2, base + (i + 1) * seg + k))
                s.UV.append([s.uv(cell, -.6, .3), s.uv(cell, .6, .3), s.uv(cell, .6, .8), s.uv(cell, -.6, .8)])

    def rnd(s, k=1.0):
        return Vector((s.r.gauss(0, k), s.r.gauss(0, k), s.r.gauss(0, k)))

    def drape(s, t):
        """대야 벽을 뚫는 잎 고치기: 테두리 안쪽 잎은 테두리 위로 올리고, 바깥 잎은 벽 바깥으로 밀어 걸치게"""
        for v in s.V:
            th = math.atan2(v.y / t.b, v.x / t.a)
            rim = t.pos(np.array([th]), np.array([t.lip + .012]), np.array([t.H]))[0]
            q = math.hypot(v.x, v.y) / math.hypot(rim[0], rim[1])
            if v.z < rim[2] + .008 and .80 < q < 1.03:
                if q < .93:
                    v.z = max(v.z, rim[2] + .010 - (.93 - q) * .6)
                else:
                    v.x, v.y = v.x * 1.03 / q, v.y * 1.03 / q

    def done(s, name, mat, t, soft=0.6):
        s.drape(t)
        # 잎 면 방향 + 덩어리 바깥 방향을 섞어 잎 무더기가 부드럽게 보이게
        me = bpy.data.meshes.new("tmp")
        me.from_pydata([tuple(v) for v in s.V], [], s.F)
        me.update()
        N = []
        for v, b in zip(me.vertices, s.N):
            b = Vector(b).normalized()
            n = v.normal * (1 - soft) + b * soft
            N.append(n.normalized() if n.length > 1e-3 else b)
        bpy.data.meshes.remove(me)
        return build(name, s.V, s.F, s.UV, mat, N)


UP = Vector((0, 0, 1))


def columbine(t, seed, dens=1.0):
    """매발톱꽃: 둥근 잎 무더기 + 곧게 선 꼬투리 줄기 + 보라 꽃 몇 송이"""
    p = Plant(seed)
    r = p.r
    z0 = t.H - 0.02
    A, B, Hh = t.a, t.b, t.H * 0.56
    p.blob((-.01, 0, z0 - .03), (A * .84, B * .84, Hh * .86), "fan3")
    total = int(112 * dens)
    big_leaf = (1 / dens) ** .35
    for k in range(total + int(10 * dens)):
        inner = k >= total
        el = r.uniform(.0, 1.2) if inner else math.asin(min(1, ((k + .5) / total) ** 1.08))
        az = k * 2.39996 + r.uniform(-.25, .25)
        lump = 1 + .13 * math.sin(az * 3 + 1.1) * math.cos(el) + r.uniform(-.13, .07)
        if inner:
            lump *= .84
        d = Vector((math.cos(az) * math.cos(el), math.sin(az) * math.cos(el), math.sin(el)))
        o = Vector((d.x * A * lump, d.y * B * lump, z0 + d.z * Hh * lump - .01))
        if el < .25:
            o.z -= r.uniform(0, .02)  # 테두리 밖으로 늘어진 잎
        nrm = Vector((d.x / A, d.y / B, d.z / Hh)).normalized()
        up = (nrm * .55 + UP * .75 + p.rnd(.24)).normalized()
        out = Vector((d.x, d.y, 0)) if el < 1.3 else p.rnd()
        along = out.normalized() + p.rnd(.35) + Vector((0, 0, -.25))
        along = (along - up * along.dot(up)).normalized()
        side = along.cross(up)
        size = r.uniform(.066, .088) * big_leaf
        if inner:
            shade = r.choice(("fan3", "fan2"))
        elif el < .22 and r.random() < .6:
            shade = "fan2"
        else:
            shade = r.choice(("fan0", "fan0", "fan1", "fan1", "fan2"))
        p.fan(o, along, up, size, shade, nrm)
        for q in (-1, 1):
            a2 = (along * .25 + side * q + p.rnd(.08)).normalized()
            p.fan(o - along * .006, a2, (up - side * .12 * q + p.rnd(.07)).normalized(), size * r.uniform(.85, 1), shade, nrm)
    # 꼬투리 줄기: 사진처럼 가운데와 뒤쪽에 몰림
    for k in range(int(20 * dens)):
        x, y = max(-.75 * A, min(.6 * A, r.gauss(-.04, A * .34))), max(-.4 * B, min(.7 * B, r.gauss(B * .22, B * .28)))
        q = math.sqrt(max(0.05, 1 - (x / A) ** 2 - (y / B) ** 2))
        zb = z0 + Hh * q * .75
        top = Vector((x * 1.15 + r.uniform(-.03, .03), y * 1.1 + r.uniform(-.03, .03), z0 + Hh * q + r.uniform(.08, .20)))
        p.stem([(x, y, zb), (x * 1.05, y * 1.04, (zb + top.z) / 2), top], .0022, .0014)
        for m in range(r.choice((1, 1, 2))):
            off = Vector((r.uniform(-.022, .022), r.uniform(-.022, .022), r.uniform(-.045, 0))) if m else Vector((0, 0, 0))
            if m:
                p.stem([top - Vector((0, 0, .06)), top + off], .0013, .0012)
            for _ in range(1):
                p.spindle(top + off, Vector((r.uniform(-.18, .18), r.uniform(-.18, .18), 1)), r.uniform(.026, .038), .0044, 1)
    for x, y, h in ((-.22, -.05, .13), (.02, .02, .17), (.10, .10, .13), (.22, -.06, .07), (.06, -.18, .06), (-.10, -.16, .07), (.12, -.12, .05), (-.05, .18, .15))[:max(5, round(8 * dens))]:
        z = z0 + Hh * math.sqrt(max(.05, 1 - (x / A) ** 2 - (y / B) ** 2))
        o = Vector((x, y, z + h * .75))
        p.stem([(x, y, z - .05), o - Vector((.006, 0, .02)), o], .002, .0014)
        face = (Vector((x * .8, -1 + y, .35)) + p.rnd(.25)).normalized()  # 꽃이 앞을 보게
        e1 = face.orthogonal().normalized()
        e2 = face.cross(e1)
        for k in range(5):
            a = k * 2 * math.pi / 5
            d = e1 * math.cos(a) + e2 * math.sin(a)
            d2 = e1 * math.cos(a + .63) + e2 * math.sin(a + .63)
            p.petal(o, d + face * .15, face, .030, .30, "violet", .05)
            p.petal(o + face * .003, d2 + face * .95, face, .017, .42, "white", .05)
            p.petal(o, d2 * .45 - face, d2, .022, .11, "violet", .12)  # 뒤로 뻗은 꿀주머니
        p.spindle(o, face, .016, .004, 2)
    return p


def inside(t, r, spread):
    a, f = r.uniform(0, 6.28), r.random() ** .5 * spread
    return Vector((math.cos(a) * f * (t.a - t.taper * .4), math.sin(a) * f * (t.b - t.taper * .4), t.soil))


def sprouts(t, seed, n, spread=.75):
    """새싹: 연두 잎 4~8장씩"""
    p = Plant(seed)
    r = p.r
    for _ in range(n):
        o = inside(t, r, spread)
        lean = Vector((r.uniform(-.04, .04), r.uniform(-.04, .04), r.uniform(.05, .15)))
        p.stem([o, o + lean * .5 + Vector((0, 0, .01)), o + lean], .0024, .0015, 0)
        for q in range(r.randint(4, 8)):
            an = q * 2.4 + r.uniform(-.3, .3)
            d = Vector((math.cos(an), math.sin(an), r.uniform(.0, .55)))
            up = (UP - d * .2).normalized()
            p.ovate(o + lean * r.uniform(.45, 1) + d * .008, d, up, r.uniform(.034, .062), r.choice(("ovate0", "ovate0", "ovate1", "ovate1", "ovate2", "ovate3")), up, 1.05)
    return p


def along_path(pts, g, f):
    return pts[0].lerp(pts[1], g / f) if g < f else pts[1].lerp(pts[2], (g - f) / (1 - f))


def daisies(t, seed, dens=1.0):
    """흰 데이지: 길고 가는 줄기가 바깥으로 벌어짐"""
    p = Plant(seed)
    r = p.r
    for k in range(int(44 * dens)):
        o = inside(t, r, .82)
        big = k < int(20 * dens)
        h = r.uniform(.30, .56) if big else r.uniform(.14, .30)
        out = Vector((o.x * .55 + r.gauss(0, .06), o.y * .55 + r.gauss(0, .06), 0))
        pts = [o, o + out * .35 + UP * h * .55, o + out + UP * h]
        p.stem(pts, .0032, .0018)
        for q in range(int((9 if big else 8) * min(1, dens * 1.3))):
            g = r.uniform(.05, .80 if big else .98)
            an = q * 2.4 + k
            d = Vector((math.cos(an), math.sin(an), r.uniform(.2, .9)))
            p.lance(along_path(pts, g, .55), d, UP, r.uniform(.07, .13) * (1.15 - g * .6), r.choice(("lance0", "lance1", "lance1", "lance2")), (d + UP).normalized(), .95, .4)
        if big:
            c = pts[2]
            face = (UP * .9 + Vector((out.x, out.y - .1, 0)) * 1.5 + p.rnd(.18)).normalized()
            e1 = face.orthogonal().normalized()
            e2 = face.cross(e1)
            for m in range(11):
                an = m * 2 * math.pi / 11
                d = e1 * math.cos(an) + e2 * math.sin(an)
                p.petal(c + d * .006, d + face * r.uniform(-.12, .10), face, r.uniform(.026, .031), .17, "white", -.06)
            base = len(p.V)
            for m in range(7):
                an = m * 2 * math.pi / 7
                p.V.append(c + (e1 * math.cos(an) + e2 * math.sin(an)) * .0095 + face * .002)
                p.N.append(face)
            p.V.append(c + face * .0075)
            p.N.append(face)
            for m in range(7):
                p.F.append((base + m, base + (m + 1) % 7, base + 7))
                p.UV.append([p.small(2)] * 3)
    return p


def redbush(t, seed, dens=1.0):
    """붉은 꽃: 가는 잎 무성한 포기 + 위쪽에 붉은 꽃송이 무리"""
    p = Plant(seed)
    r = p.r
    for k in range(int(38 * dens)):
        a, f = k * 2.39996, ((k + .5) / (58 * dens)) ** .5
        o = Vector((math.cos(a) * f * t.a * .7, math.sin(a) * f * t.b * .7, t.soil))
        tall = k % 3 == 0
        f = f * 1.08
        h = (r.uniform(.40, .58) if tall else r.uniform(.22, .38)) * (1 - .28 * f) + (t.H - t.soil)
        out = Vector((math.cos(a), math.sin(a), 0)) * f * r.uniform(.09, .20)
        pts = [o, o + out * .4 + UP * h * .6, o + out + UP * h]
        p.stem(pts, .003, .0016, 3 if tall else 0)
        for q in range(int((9 if tall else 13) * min(1, dens * 1.4))):
            b = along_path(pts, r.uniform(.30, .80) if tall else r.uniform(.12, 1), .6)
            an = q * 2.4 + k
            d = Vector((math.cos(an), math.sin(an), r.uniform(.0, .8)))
            n = (Vector((b.x / t.a, b.y / t.b, 0)) * .6 + UP).normalized()
            p.lance(b, d, UP, r.uniform(.055, .095), r.choice(("lance0", "lance1", "lance1", "lance2", "lance2")), n, 1.35, .3)
        if tall:
            c = pts[2]
            for q in range(r.randint(5, 7)):
                fo = c + Vector((r.gauss(0, .019), r.gauss(0, .019), r.uniform(-.024, .016)))
                face = ((fo - c) * 18 + UP * .7 + Vector((0, -.3, 0)) + p.rnd(.2)).normalized()
                e1 = face.orthogonal().normalized()
                e2 = face.cross(e1)
                for m in range(5):
                    an = m * 2 * math.pi / 5 + q
                    d = e1 * math.cos(an) + e2 * math.sin(an)
                    p.petal(fo, d + face * .28, face, r.uniform(.018, .024), .46, "red", .02)
    return p


# ───────────── 만들기 ─────────────
S, C = np.sin, np.cos


def warp2(a):  # 사진 2번째 대야: 앞은 배가 나오며 내려앉고, 뒤는 위로 솟음
    f, b = np.maximum(0, -S(a)), np.maximum(0, S(a))
    return .030 * f ** 2 - .012 * C(2 * a + .4) + .012 * S(a) ** 2, .058 * np.maximum(0, np.sin(a - .35)) ** 1.5 - .018 * f ** 2 + .012 * C(a + .6)


# 대야 그림은 한 벌을 같이 씀: 키 큰 고무통 비율(둘레 1.5 m × 높이 0.55 m)로 그리고, 낮은 대야는 둘레에 rep번 되풀이해
# 가로·세로 줄어드는 비율을 맞춤 (그림은 3D 자리로 뽑아 u 0과 1이 이어지므로 되풀이해도 이음매 없음). 단면 점 순서가 같아서 v도 같이 씀.
REF = Tub(0, .24, .24, .55, .030, .040, .50, warp=lambda a: (.005 * C(2 * a), .004 * C(a)), seed=3)
TUBS = [
    Tub(1, .435, .405, .47, .072, .080, .435, warp=lambda a: (.010 * C(2 * a + .5) + .006 * S(3 * a), .012 * C(a - .2) + .006 * C(2 * a)), seed=3, rep=2),
    Tub(2, .56, .37, .42, .085, .085, .315, pw=2.25, warp=warp2, seed=8, seg=56, rep=2),
    Tub(3, .30, .265, .25, .062, .045, .175, warp=lambda a: (.006 * C(2 * a), .008 * C(a)), seed=14, seg=40, lip=.020, rep=3),
    Tub(4, .49, .275, .24, .060, .055, .195, pw=2.2, warp=lambda a: (.010 * S(a) ** 2, .012 * C(2 * a)), seed=21, seg=48, lip=.018, rep=4),
    Tub(5, .240, .235, .58, .026, .030, .540, warp=lambda a: (.005 * C(2 * a + 1), .005 * C(a)), seed=27, seg=40, lip=.013),
]
SOIL, PLANT, TUBMAT = soil_material(), plant_material(), REF.texture()
for t in TUBS:
    t.v = REF.v
PL = [columbine(TUBS[0], 5), sprouts(TUBS[1], 12, 20), sprouts(TUBS[2], 13, 9, .7), daisies(TUBS[3], 14), redbush(TUBS[4], 15)]
SETS = [[t.mesh(TUBMAT), t.soil_mesh(SOIL), p.done(f"Basin{t.i}_Plant", PLANT, t)] for t, p in zip(TUBS, PL)]
# 먼 곳용 가벼운 판: 같은 크기·그림, 둘레 칸·잎 수만 줄임 (이름 Basin<i>_Far_Tub/Soil/Plant)
PLF = [columbine(TUBS[0], 5, .34), sprouts(TUBS[1], 12, 8), sprouts(TUBS[2], 13, 4, .7), daisies(TUBS[3], 14, .6), redbush(TUBS[4], 15, .6)]
FAR = [[t.mesh(TUBMAT, 24 if t.i == 2 else 20, f"Basin{t.i}_Far_Tub"), t.soil_mesh(SOIL, True, f"Basin{t.i}_Far_Soil"),
        p.done(f"Basin{t.i}_Far_Plant", PLANT, t)] for t, p in zip(TUBS, PLF)]

# 내보내기: 스터드 크기, 나란히
lines = ["이름 | 크기(스터드 X·Y·Z, Roblox) | 삼각형 | 원점(바닥 가운데)에서 경계 상자 가운데까지 (Blender x,y,z 스터드)"]
bpy.ops.object.select_all(action="DESELECT")
dup = []
for s, x, y in [(a, b, 0) for a, b in zip(SETS, (0, 5.2, 9.6, 13.6, 17.4))] + [(a, b, 6) for a, b in zip(FAR, (0, 5.2, 9.6, 13.6, 17.4))]:
    for o in s:
        m = o.data.copy()
        m.transform(Matrix.Scale(1 / STUD, 4))
        d = bpy.data.objects.new("X", m)
        scene.collection.objects.link(d)
        d.location.x, d.location.y = x, y
        nm = o.name
        o.name = "src_" + nm
        d.name = nm
        o.data.name, m.name = "src_" + nm, nm
        d.select_set(True)
        dup.append((d, o, nm))
        co = np.array([v.co for v in m.vertices])
        lo, hi = co.min(0), co.max(0)
        sz, c = hi - lo, (hi + lo) / 2
        tri = sum(len(f.vertices) - 2 for f in m.polygons)
        lines.append(f"{nm} | {sz[0]:.3f} × {sz[2]:.3f} × {sz[1]:.3f} | {tri} | {c[0]:.3f}, {c[1]:.3f}, {c[2]:.3f}")
bpy.context.view_layer.update()
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "dalgona_rubber_basins.glb"), export_format="GLB", use_selection=True)
open(os.path.join(OUT, "basins_parts.txt"), "w", encoding="utf-8").write("\n".join(lines))
print("\n".join(lines))
for d, o, nm in dup:
    bpy.data.objects.remove(d)
    o.name = nm


# ───────────── 미리보기 ─────────────
def pmat(name, c1, c2, scale):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = .9
    tc = nt.nodes.new("ShaderNodeTexCoord")
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = 10
    n.inputs["Roughness"].default_value = .68
    r = nt.nodes.new("ShaderNodeValToRGB")
    for e, pos, c in zip(r.color_ramp.elements, (.35, .65), (c1, c2)):
        e.position = pos
        e.color = (*[(v / 255) ** 2.2 for v in c], 1)
    bp = nt.nodes.new("ShaderNodeBump")
    bp.inputs["Strength"].default_value = .4
    bp.inputs["Distance"].default_value = .02
    nt.links.new(tc.outputs["Object"], n.inputs["Vector"])
    nt.links.new(n.outputs[0], r.inputs[0])
    nt.links.new(r.outputs[0], b.inputs["Base Color"])
    nt.links.new(n.outputs[0], bp.inputs["Height"])
    nt.links.new(bp.outputs[0], b.inputs["Normal"])
    return m


CONC = pmat("pvConcrete", (128, 122, 112), (168, 162, 150), 5)
TEAL = pmat("pvTeal", (88, 160, 146), (112, 196, 180), 6)
env = []


def pbox(x0, x1, y0, y1, z0, z1, m):
    bpy.ops.mesh.primitive_cube_add(size=1, location=((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2))
    o = bpy.context.object
    o.scale = (x1 - x0, y1 - y0, z1 - z0)
    bpy.ops.object.transform_apply(location=False, rotation=False)
    b = o.modifiers.new("b", "BEVEL")
    b.width = .012
    b.segments = 2
    o.data.materials.append(m)
    env.append(o)


w = bpy.data.worlds.new("w")
scene.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (.80, .88, 1, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = .95
bpy.ops.object.light_add(type="SUN", rotation=(.65, .25, .5))
sun = bpy.context.object.data
sun.energy, sun.angle, sun.color = 2.2, .5, (1, .95, .87)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.engine = "CYCLES"
scene.cycles.samples = 24 if QUICK else 96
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


def place(i, x, y, z, rz=0, rx=0, ry=0):
    for o in SETS[i]:
        o.matrix_world = Matrix.Translation((x, y, z)) @ Matrix.Rotation(rx, 4, "X") @ Matrix.Rotation(ry, 4, "Y") @ Matrix.Rotation(rz, 4, "Z")


# 1) 사진 구도
pbox(-6, 6, -4, 8, -.5, 0, CONC)
for k in range(9):
    pbox(-1.7 + k * .12, 4, .62 + k * .42, 6, 0, .17 * (k + 1), TEAL)
place(0, 0, 0, 0, .15, 0, -.03)
place(1, .78, .42, .12, -.05, 0, -.035)
for y in (.2, .62):
    pbox(.45, 1.15, y - .05, y + .05, 0, .125, CONC)
place(2, .62, 1.22, .36, .1, .05, -.13)
place(3, 1.33, 1.60, .50, .1, .03, -.12)
place(4, -.62, .98, .17, .4)
look((.30, -3.3, 1.30), (.42, .5, .60), 56, (1100, 1000), "preview_photo.png")
for o in env[1:]:
    bpy.data.objects.remove(o)
# 2) 가까운 판 / 먼 곳용 판: 같은 자리, 6 m 떨어져서 (게임에서 먼 곳용을 쓸 거리)
for o in env[1:]:
    pass
ROW = (0, 1.35, 2.55, 3.55, 4.65)


def row(sets, hide):
    for i, x in enumerate(ROW):
        for o in sets[i]:
            o.matrix_world = Matrix.Translation((x, 0, 0))
        for o in hide[i]:
            o.matrix_world = Matrix.Translation((100, 0, 0))


row(SETS, FAR)
look((2.3, -7.4, 2.6), (2.3, 0, .55), 42, (1100, 520), "preview_row_near.png")
row(FAR, SETS)
look((2.3, -7.4, 2.6), (2.3, 0, .55), 42, (1100, 520), "preview_row_far.png")
look((ROW[0] + .9, -2.2, 1.4), (ROW[0], 0, .45), 50, (760, 700), "preview_far_1.png")
for i in range(5):
    for o in FAR[i]:
        o.matrix_world = Matrix.Translation((100, 0, 0))
# 3) 하나씩
for i in range(5):
    for j in range(5):
        place(j, 100 * (j != i), 0, 0)
    t = TUBS[i]
    R = max(t.a, (t.H + (.1, .05, .05, .35, .4)[i]) * .62)
    zc = t.H * (.72, .5, .5, 1.1, .95)[i]
    look((R * 1.6, -R * 3.9, R * 2.3 + t.H * .4), (0, 0, zc), 50, (760, 700), f"preview_{i + 1}.png")
    if i < 2:
        look((0, -R * 1.2, R * 5.6), (0, 0, t.H * .7), 50, (760, 700), f"preview_{i + 1}_top.png")
        look((-R * 2.6, -R * 1.9, t.H * 1.15), (-.04, 0, t.H * .78), 85, (760, 700), f"preview_{i + 1}_close.png")
