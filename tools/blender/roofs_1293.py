# 1293 지붕 메시: 마을 슈퍼(슬레이트)·문방구(시멘트 기와) + 개인 부지 가게 3~5단계 x 지붕 1~3
#   1 슬레이트 물결 (골 1.15), 2 시멘트 기와 (칸 1.75), 3 함석 세로 골 (골 1.9). 4번 옥상은 Part라 tools/studio/roofs_1293.lua.
# 실행: python tools/blender/roofs_1293.py <레퍼런스/roofs_1293> <저장소 루트>
#   → dalgona_roofs_1293.glb (부품마다 이름 하나) + tools/studio/roofs_1293_data.lua (가운데·크기·삼각형 수)
# 좌표 = 각 모델 피벗 기준 Studio 스터드 (X, Y 위, Z, 앞 = -Z). 경사면 바닥 = 원래 나무 테두리 윗면 (그 아래는 나무가 막음).
# 텍스처 없음: 색은 Part.Color, 명암(골 그늘·장마다 밝기)은 정점 색.
import sys, os, json, struct, math, random
import numpy as np

OUT, ROOT = sys.argv[1], sys.argv[2]
KIND = {1: "Slate", 2: "Tile", 3: "Tin"}


class Mesh:
    def __init__(s):
        s.p, s.n, s.c, s.f = [], [], [], []

    def v(s, p, n, c):
        s.p.append(p); s.n.append(n); s.c.append(c)
        return len(s.p) - 1

    def tri(s, a, b, c):
        A, B, C = (np.array(s.p[i]) for i in (a, b, c))
        g = np.cross(B - A, C - A)
        if np.linalg.norm(g) < 1e-5:
            return
        if np.dot(g, np.array(s.n[a]) + s.n[b] + s.n[c]) < 0:
            b, c = c, b
        s.f.append((a, b, c))

    def quad(s, a, b, c, d):
        s.tri(a, b, c); s.tri(a, c, d)

    def flat(s, pts, n, c):
        i = [s.v(np.array(p, float), np.array(n, float), c) for p in pts]
        for k in range(1, len(i) - 1):
            s.tri(i[0], i[k], i[k + 1])


class Slope:
    """prof = [(h, y), ...] 처마 → 용마루 (h = 가로 좌표), axis = 용마루 방향 ('x'|'z'), u0..u1 = 용마루 방향 범위
    vmin(u) = 다른 지붕과 만나는 골짜기 (그 아래는 안 만듦)"""

    def __init__(s, prof, axis, u0, u1, vmin=None, ends=(True, True)):
        s.prof = [np.array(q, float) for q in prof]
        s.axis, s.u0, s.u1, s.vmin, s.ends = axis, u0, u1, vmin, ends
        s.d = [np.linalg.norm(b - a) for a, b in zip(s.prof, s.prof[1:])]
        s.acc = np.concatenate([[0], np.cumsum(s.d)])
        s.L = s.acc[-1]
        s.ns = []
        for a, b in zip(s.prof, s.prof[1:]):
            t = (b - a) / np.linalg.norm(b - a)
            n = np.array([-t[1], t[0]])
            s.ns.append(n if n[1] > 0 else -n)

    def at(s, v):
        k = min(int(np.searchsorted(s.acc, v, side="right")) - 1, len(s.d) - 1)
        k = max(k, 0)
        q = s.prof[k] + (s.prof[k + 1] - s.prof[k]) * ((v - s.acc[k]) / s.d[k])
        n = s.ns[k]
        for j in range(1, len(s.acc) - 1):  # 꺾인 곳은 두 면의 가운데 방향
            if abs(v - s.acc[j]) < 1e-6:
                m = s.ns[j - 1] + s.ns[j]
                m /= np.linalg.norm(m)
                n = m / np.dot(m, s.ns[j])
        return q, n

    def P(s, u, v, h):
        q, n = s.at(v)
        w = q + n * h
        return np.array([u, w[1], w[0]] if s.axis == "x" else [w[0], w[1], u])

    def N(s, v, slope_u):
        n = s.at(v)[1]
        n = n / np.linalg.norm(n)
        w = np.array([-slope_u, n[1], n[0]] if s.axis == "x" else [n[0], n[1], -slope_u])
        return w / np.linalg.norm(w)

    def down(s):
        t = -(s.prof[1] - s.prof[0]) / s.d[0]
        return np.array([0, t[1], t[0]] if s.axis == "x" else [t[0], t[1], 0])

    def U(s):
        return np.array([1.0, 0, 0] if s.axis == "x" else [0, 0, 1.0])


# 골 단면: (칸 안 위치 0..1, 높이, 기울기 dh/du, 밝기). 물결은 기울기로 부드럽게, 함석은 각지게
def section(kind, u0, u1):
    W = u1 - u0
    if kind == 1:
        n = round(W / 1.15); p = W / n; A = 0.15
        out = []
        for i in range(n * 4 + 1):
            t = i / 4
            out.append((u0 + t * p, A - A * math.cos(2 * math.pi * t), A * 2 * math.pi / p * math.sin(2 * math.pi * t), 0.80 + 0.20 * (0.5 - 0.5 * math.cos(2 * math.pi * t)), int(t // 5)))
        return [(a, b) for a, b in zip(out, out[1:])], 4
    if kind == 2:
        n = round(W / 1.75); p = W / n
        tt = [(0.0, 0.02, 0.10, 0.74), (0.22, 0.24, 0.75, 0.93), (0.48, 0.36, 0.0, 1.0), (0.76, 0.21, -0.75, 0.93), (1.0, 0.02, -0.10, 0.74)]
        segs = []
        for i in range(n):
            q = [(u0 + (i + t) * p, h, g, b, i) for t, h, g, b in tt]
            segs += list(zip(q, q[1:]))
        return segs, 4
    n = round(W / 1.9); p = W / n
    segs = []
    rib, top, H = 0.30, 0.15, 0.26
    for i in range(n):
        a = u0 + i * p
        m = a + p / 2
        x = [a, m - rib / 2, m - top / 2, m + top / 2, m + rib / 2, a + p]
        h = [0, 0, H, H, 0, 0]
        for k in range(5):
            g = (h[k + 1] - h[k]) / (x[k + 1] - x[k])
            b0, b1 = [(0.97, 0.93), (0.80, 0.95), (1, 1), (0.95, 0.80), (0.93, 0.97)][k]
            segs.append(((x[k], h[k], g, b0, i), (x[k + 1], h[k + 1], g, b1, i)))
    return segs, 5


COURSE = {1: 4.2, 2: 2.15, 3: 1e9}
STEP = {1: 0.13, 2: 0.17, 3: 0.0}
BASE = {1: 0.20, 2: 0.20, 3: 0.22}


def slope_mesh(sl, kind, rng):
    m = Mesh()
    segs, _ = section(kind, sl.u0, sl.u1)
    nr = max(1, round(sl.L / COURSE[kind]))
    cuts = [sl.L * i / nr for i in range(nr + 1)]
    kinks = list(sl.acc[1:-1])
    for r in range(nr):
        va, vb = cuts[r], cuts[r + 1]
        vs = [va] + [k for k in kinks if va + 0.05 < k < vb - 0.05] + [vb]
        tone = {}
        for a, b in segs:
            key = a[4] if kind != 3 else a[4] // 2
            if key not in tone:
                tone[key] = {1: rng.uniform(0.90, 1.0), 2: rng.uniform(0.89, 1.0), 3: rng.uniform(0.96, 1.0)}[kind]
            T = tone[key]
            lo = max(sl.vmin(a[0]), 0) if sl.vmin else 0
            lo2 = max(sl.vmin(b[0]), 0) if sl.vmin else 0
            if lo >= vb and lo2 >= vb:
                continue

            def lift(v):
                return BASE[kind] + STEP[kind] * (1 - (v - va) / (vb - va))

            rows = []
            for v in vs:
                q = []
                for s, l in ((a, lo), (b, lo2)):
                    vv = min(max(v, l), vb)
                    q.append(m.v(sl.P(s[0], vv, lift(vv) + s[1]), sl.N(vv, s[2]), T * s[3]))
                rows.append(q)
            for x, y in zip(rows, rows[1:]):
                m.quad(x[0], x[1], y[1], y[0])
            if lo < va + 1e-6 and lo2 < va + 1e-6:  # 장 아래 끝 턱 (맨 아래는 처마 = 나무까지 닫음)
                d = sl.down()
                top = [sl.P(s[0], va, lift(va) + s[1]) for s in (a, b)]
                if r == 0:
                    bot = [sl.P(s[0], va, -0.02) for s in (a, b)]
                elif STEP[kind] > 0:
                    bot = [sl.P(s[0], va, BASE[kind] + s[1] - 0.02) for s in (a, b)]
                else:
                    continue
                g0, g1 = (0.74 * T, 0.62 * T)
                i = [m.v(top[0], d, g0), m.v(top[1], d, g0), m.v(bot[1], d, g1), m.v(bot[0], d, g1)]
                m.quad(*i)
    # 옆 끝 막음 띠 (박공 쪽): 폭 w, 면보다 조금 높음
    w = {1: 0.22, 2: 0.50, 3: 0.40}[kind]
    H = BASE[kind] + STEP[kind] + {1: 0.34, 2: 0.36, 3: 0.20}[kind]
    for on, ue, sg in ((sl.ends[0], sl.u0, -1), (sl.ends[1], sl.u1, 1)):
        if not on:
            continue
        uo, ui = ue + sg * 0.04, ue - sg * w
        st = list(sl.acc)
        lo = max(sl.vmin(ue), 0) if sl.vmin else 0
        st = sorted({max(x, lo) for x in st})
        for v0, v1 in zip(st, st[1:]):
            for (p, q), n, c in (
                (((uo, -0.02), (uo, H)), sl.U() * sg, 0.84),
                (((uo, H), (ui, H)), sl.N((v0 + v1) / 2, 0), 1.0),
                (((ui, H), (ui, 0.1)), -sl.U() * sg, 0.80),
            ):
                m.flat([sl.P(p[0], v0, p[1]), sl.P(q[0], v0, q[1]), sl.P(q[0], v1, q[1]), sl.P(p[0], v1, p[1])], n, c)
        if lo == 0:
            m.flat([sl.P(uo, 0, -0.02), sl.P(uo, 0, H), sl.P(ui, 0, H), sl.P(ui, 0, -0.02)], sl.down(), 0.80)
    return m


def cap_mesh(m, kind, axis, hc, y, pitch_s, u0, u1, rng):
    """용마루: hc = 가로 가운데, y = 꼭대기(나무 윗면을 이은 점), pitch_s = 경사"""
    R = {1: 0.62, 2: 0.60, 3: 0.75}[kind]
    top = {1: 0.74, 2: 0.98, 3: 0.60}[kind]
    if kind == 3:
        sec = [(-R, top - R * pitch_s - 0.10), (-R, top - R * pitch_s), (0, top), (R, top - R * pitch_s), (R, top - R * pitch_s - 0.10)]
    else:
        base = top - 0.62
        sec = [(-R * math.cos(a), base - 0.30 * abs(math.cos(a)) + 0.62 * math.sin(a)) for a in [math.pi * k / 6 for k in range(7)]]
        sec = [(-R, sec[0][1] - 0.35)] + sec + [(R, sec[-1][1] - 0.35)]
    L = 2.1 if kind == 2 else (4.6 if kind == 1 else 1e9)
    n = max(1, round((u1 - u0) / L))

    def P(u, q, k=1.0):
        h, yy = hc + q[0] * k, y + (q[1] if k == 1 else q[1] + 0.05)
        return np.array([u, yy, h] if axis == "x" else [h, yy, u])

    U = np.array([1.0, 0, 0] if axis == "x" else [0, 0, 1.0])
    for i in range(n):
        a, b = u0 + (u1 - u0) * i / n, u0 + (u1 - u0) * (i + 1) / n
        T = rng.uniform(0.92, 1.0)
        big = 1.10 if (kind != 3 and i % 2 == 0) else 1.0
        for k, (p, q) in enumerate(zip(sec, sec[1:])):
            d = np.array([q[0] - p[0], q[1] - p[1]])
            nf = np.array([-d[1], d[0]])
            nf = nf / (np.linalg.norm(nf) + 1e-9)

            def nn(pt):
                if kind == 3 or k in (0, len(sec) - 2):
                    g = nf
                else:
                    g = np.array([pt[0] / R, max(0.0, math.sqrt(max(0, 1 - (pt[0] / R) ** 2)))])
                return np.array([0, g[1], g[0]] if axis == "x" else [g[0], g[1], 0])

            sh = 0.84 if k in (0, len(sec) - 2) else 1.0
            ids = [m.v(P(a, p, big), nn(p), T * sh), m.v(P(a, q, big), nn(q), T * sh), m.v(P(b, q, big), nn(q), T * sh), m.v(P(b, p, big), nn(p), T * sh)]
            m.quad(*ids)
        if big != 1.0 or i == 0 or i == n - 1:
            for u, s in ((a, -1), (b, 1)):
                m.flat([P(u, q, big) for q in sec], U * s, 0.78)


def end_fill(m, kind, axis, hc, y, s, u0, u1, hA, yA, hB):
    """박공 양 끝: 나무 테두리 윗면이 평평한 곳과 두 경사 사이 세모 틈 막음 (용마루 속까지)"""
    t = BASE[kind] + 0.25
    w = abs(hB - hA) / 2 + 0.25
    for u, sg in ((u0, -1), (u1, 1)):
        for d, n in ((0.02, sg), (-0.30, -sg)):  # 바깥쪽·안쪽 두 장
            uu = u + sg * d
            q = [(hc - w, yA - 0.12), (hc + w, yA - 0.12), (hc + w, y - s * w + t), (hc, y + t), (hc - w, y - s * w + t)]
            pts = [np.array([uu, yy, h] if axis == "x" else [h, yy, uu]) for h, yy in q]
            m.flat(pts, np.array([n, 0, 0.0] if axis == "x" else [0, 0, float(n)]), 0.84)


def peak(prof, hmid):
    (h0, y0), (h1, y1) = prof[-2], prof[-1]
    s = (y1 - y0) / (h1 - h0)
    return y1 + s * (hmid - h1), abs(s)


def flash(m, sl):
    """위 끝이 벽에 닿는 지붕(옆 칸)의 벽 쪽 마감 띠"""
    v = sl.L
    a, b = sl.u0 - 0.04, sl.u1 + 0.04
    h = 0.95
    n = sl.N(v, 0)
    m.flat([sl.P(a, v - 0.55, h), sl.P(b, v - 0.55, h), sl.P(b, v, h + 0.05), sl.P(a, v, h + 0.05)], n, 1.0)
    m.flat([sl.P(a, v - 0.55, h), sl.P(b, v - 0.55, h), sl.P(b, v - 0.55, 0.3), sl.P(a, v - 0.55, 0.3)], sl.down(), 0.8)
    for u, s in ((a, -1), (b, 1)):
        m.flat([sl.P(u, v - 0.55, h), sl.P(u, v, h + 0.05), sl.P(u, v, 0), sl.P(u, v - 0.55, 0)], sl.U() * s, 0.84)
    e = np.array([0, 0, 0.0])
    e[2 if sl.axis == "x" else 0] = 1.0 if sl.prof[-1][0] > sl.prof[0][0] else -1.0
    m.flat([sl.P(a, v, h + 0.05), sl.P(b, v, h + 0.05), sl.P(b, v, 0), sl.P(a, v, 0)], e, 0.8)


def gable(axis, A, B, u0, u1, va=None, vb=None, ends=(True, True)):
    """A, B = 두 경사 (처마→꼭대기 평평한 곳 끝). 평평한 윗면 대신 두 경사를 꼭대기에서 만나게 이음"""
    mid = (A[-1][0] + B[-1][0]) / 2
    y, s = peak(A, mid)
    hA, yA, hB = A[-1][0], A[-1][1], B[-1][0]
    A, B = A[:-1] + [(mid, y)], B[:-1] + [(mid, y)]
    return Slope(A, axis, u0, u1, va, ends), Slope(B, axis, u0, u1, vb, ends), (axis, mid, y, s, u0, u1, hA, yA, hB)


def buildings():
    b = {}
    f, k, c = gable("x", [(0.08, 19.00), (10.04, 24.18)], [(21.87, 19.00), (11.91, 24.18)], -19.42, 19.42)
    low = Slope([(-14.35, 18.24), (2.68, 19.16)], "x", -6.79, 19.42)
    b["Market"] = ([("Front", f), ("Back", k), ("Low", low)], [c], [], [1])
    f, k, c = gable("x", [(-15.65, 18.02), (-0.10, 23.19)], [(21.69, 18.02), (6.44, 23.19)], -19.65, 19.65)
    b["Stationery"] = ([("Front", f), ("Back", k)], [c], [], [2])
    r, l, c = gable("z", [(6.02, 13.40), (2.35, 14.44), (-1.33, 15.97)], [(-9.60, 13.40), (-5.93, 14.44), (-2.24, 15.97)], -5.35, 9.11)
    an = Slope([(9.60, 11.08), (7.17, 11.65), (4.75, 12.80)], "z", -2.16, 8.62)
    b["Stage3"] = ([("Right", r), ("Left", l), ("Annex", an)], [c], [an], [1, 2, 3])
    f, k, c = gable("x", [(-7.72, 13.39), (-3.26, 14.30), (1.21, 17.93)], [(11.03, 13.39), (6.56, 14.30), (2.09, 17.93)], -6.49, 17.48)
    f2, k2, c2 = gable("x", [(0.09, 11.93), (5.14, 14.27)], [(10.95, 11.93), (5.90, 14.27)], -17.48, -6.07)
    b["Stage4"] = ([("Front", f), ("Back", k), ("AnnexF", f2), ("AnnexB", k2)], [c, c2], [], [1, 2, 3])
    # 5단계: 앞뒤 경사(본채)와 왼쪽 날개(용마루 z 방향)가 골짜기에서 만남
    ms, ws = (22.17 - 17.42) / (3.92 + 7.03), (21.91 - 17.42) / (22.11 - 17.18)
    cm, cw = math.sqrt(1 + ms * ms), math.sqrt(1 + ws * ws)
    main_v = lambda x: max(0, (-17.18 - x) * ws / ms) * cm - 0.25 if x < -17.18 else 0
    wing_v = lambda z: max(0, min(z + 7.03, 16.06 - z)) * ms / ws * cw - 0.25
    f, k, c = gable("x", [(-7.03, 17.42), (3.92, 22.17)], [(16.06, 17.42), (5.10, 22.17)], -22.3, 29.14, main_v, main_v, (False, True))
    r, l, c2 = gable("z", [(-17.18, 17.42), (-22.11, 21.91)], [(-30.47, 15.57), (-23.52, 21.91)], -7.03, 16.06, wing_v, None)
    b["Stage5"] = ([("Front", f), ("Back", k), ("WingR", r), ("WingL", l)], [c, c2], [], [1, 2, 3])
    return b


def main():
    os.makedirs(OUT, exist_ok=True)
    js = {"asset": {"version": "2.0", "generator": "roofs_1293.py"}, "scene": 0, "scenes": [{"nodes": []}], "nodes": [], "meshes": [], "accessors": [], "bufferViews": [], "buffers": [],
          "materials": [{"name": "roof", "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0, "roughnessFactor": 0.8}}]}
    blob = bytearray()

    def acc(arr, ctype, typ, target, mm=False):
        while len(blob) % 4:
            blob.append(0)
        js["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": arr.nbytes, "target": target})
        blob.extend(arr.tobytes())
        a = {"bufferView": len(js["bufferViews"]) - 1, "componentType": ctype, "count": len(arr), "type": typ}
        if mm:
            a["min"], a["max"] = arr.min(0).tolist(), arr.max(0).tolist()
        js["accessors"].append(a)
        return len(js["accessors"]) - 1

    rng = random.Random(1293)
    data = []
    for bn, (slopes, caps, flashes, kinds) in buildings().items():
        for kind in kinds:
            parts = []
            for nm, sl in slopes:
                m = slope_mesh(sl, kind, rng)
                if sl in flashes:
                    flash(m, sl)
                parts.append((nm, m))
            cm = Mesh()
            for c in caps:
                cap_mesh(cm, kind, c[0], c[1], c[2], c[3], c[4] - 0.06, c[5] + 0.06, rng)
                end_fill(cm, kind, *c)
            parts.append(("Cap", cm))
            for nm, m in parts:
                name = "R1293_%s_%d_%s" % (bn, kind, nm)
                P = np.array(m.p)
                N = np.array(m.n, float)
                N /= np.linalg.norm(N, axis=1, keepdims=True)
                lo, hi = P.min(0), P.max(0)
                ce = (lo + hi) / 2
                # Roblox (X, Y, Z) → glb Y위 좌표: 가져오면 (x, z) 둘 다 뒤집힘 → 미리 뒤집음 (180도 돌린 것과 같아 감는 방향 그대로)
                G = (P - ce) * [-1, 1, -1]
                Gn = N * [-1, 1, -1]
                C = np.array(m.c)[:, None] * [1, 1, 1]
                C = np.concatenate([C, np.ones((len(C), 1))], 1)
                at = {"POSITION": acc(G.astype("<f4"), 5126, "VEC3", 34962, True), "NORMAL": acc(Gn.astype("<f4"), 5126, "VEC3", 34962), "COLOR_0": acc(C.astype("<f4"), 5126, "VEC4", 34962)}
                ix = acc(np.array(m.f, dtype="<u4").reshape(-1), 5125, "SCALAR", 34963)
                js["meshes"].append({"name": name, "primitives": [{"attributes": at, "indices": ix, "material": 0}]})
                js["nodes"].append({"name": name, "mesh": len(js["meshes"]) - 1, "translation": [float(-ce[0]), float(ce[1]), float(-ce[2])]})
                js["scenes"][0]["nodes"].append(len(js["nodes"]) - 1)
                data.append((name, bn, kind, nm, ce, hi - lo, len(m.f)))
    js["buffers"] = [{"byteLength": len(blob)}]
    j = json.dumps(js).encode()
    j += b" " * (-len(j) % 4)
    blob.extend(b"\0" * (-len(blob) % 4))
    with open(os.path.join(OUT, "dalgona_roofs_1293.glb"), "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 28 + len(j) + len(blob)) + struct.pack("<II", len(j), 0x4E4F534A) + j + struct.pack("<II", len(blob), 0x004E4942) + blob)
    tot = {}
    with open(os.path.join(ROOT, "tools/studio/roofs_1293_data.lua"), "w", encoding="utf-8", newline="\n") as f:
        f.write("-- 자동 생성: tools/blender/roofs_1293.py (모델 피벗 기준 가운데·크기, 삼각형 수)\nreturn {\n")
        for n, bn, k, nm, c, s, t in data:
            f.write('\t{ name = "%s", b = "%s", k = %d, part = "%s", c = Vector3.new(%.4f, %.4f, %.4f), s = Vector3.new(%.4f, %.4f, %.4f), tris = %d },\n' % (n, bn, k, nm, *c, *s, t))
            tot[bn, k] = tot.get((bn, k), 0) + t
        f.write("}\n")
    for q, t in tot.items():
        print(q, t)


main()
