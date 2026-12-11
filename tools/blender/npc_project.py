# 그림 AI가 다시 그린 손님 시트를 3D 모델 텍스처로 되입히기 (2026-12-11)
#   npc_sheet.py가 찍은 카메라(sheet_info.json) 그대로, 텍셀마다 네 방향 중 잘 보이는 쪽 그림을 골라 섞음.
#   어느 방향에서도 안 보이는 곳(모자 꼭대기·겨드랑이·꼬리 뒤 등)은 지금 텍스처에, 가까운 같은 색 자리에서 바뀐 만큼을 더해 씀. 앞 얼굴은 얼굴 확대 그림을 먼저 씀.
#   AI 결과가 조금 밀리거나 크기가 달라도, 칸마다 흰 바탕과 구분한 윤곽 상자를 원본 윤곽 상자에 맞춰 바로잡음 (많이 다르면 경고).
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/npc_project.py -- <npc/tidy> <npc/ai_pack> <결과 폴더> <출력 폴더> [id ...]
#   결과 폴더: <한글이름>_시트.png (필수), <한글이름>_얼굴.png (있으면)
# 결과: <출력>/dalgona_customer_<id>.glb (UV·모양·리그는 그대로, 그림만 바뀜)

import json
import os
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

A = sys.argv[sys.argv.index("--") + 1:]
TIDY, PACK, RES, OUT = (os.path.abspath(a) for a in A[:4])
KO = dict(Ppogeuli="강아지", Kkuldanji="곰", Mochi="토끼", Godeungeo="고양이", Dotori="다람쥐", Owl="부엉이", Pongpong="병아리")
IDS = A[4:] or list(KO)
os.makedirs(OUT, exist_ok=True)
INFO = json.load(open(os.path.join(PACK, "sheet_info.json"), encoding="utf-8"))
CELL = dict(front=(0, 0), back=(1, 0), left=(0, 1), right=(1, 1))
N = 1024


def load(path, size):
    im = bpy.data.images.load(path)
    if tuple(im.size) != (size, size):
        print(f"[project] 크기 {tuple(im.size)} → {size}로 맞춤: {os.path.basename(path)}")
        im.scale(size, size)
    a = np.empty(size * size * 4, dtype=np.float32)
    im.pixels.foreach_get(a)
    bpy.data.images.remove(im)
    return a.reshape(size, size, 4)[::-1, :, :3].copy()        # 0행 = 위


def bbox(a):
    m = (a.min(2) < 0.93)
    r, c = np.where(m.sum(1) > 3)[0], np.where(m.sum(0) > 3)[0]
    return (c[0], r[0], c[-1] + 1, r[-1] + 1), m


def sample(a, u, v):
    u, v = np.clip(u - 0.5, 0, N - 1.001), np.clip(v - 0.5, 0, N - 1.001)
    i, j = u.astype(int), v.astype(int)
    f, g = (u - i)[:, None], (v - j)[:, None]
    return (a[j, i] * (1 - f) + a[j, i + 1] * f) * (1 - g) + (a[j + 1, i] * (1 - f) + a[j + 1, i + 1] * f) * g


def erode(m, k):
    for _ in range(k):
        m = m & np.roll(m, 1, 0) & np.roll(m, -1, 0) & np.roll(m, 1, 1) & np.roll(m, -1, 1)
    return m


def raster(me, M, size):
    """텍스처 칸 → 자리 P, 면 방향 N (이 메시가 덮는 칸만)"""
    me.calc_loop_triangles()
    uv = np.empty(len(me.loops) * 2)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2) * size - 0.5
    co = np.array([(M @ v.co)[:] for v in me.vertices])
    idx = np.full((size, size), -1, dtype=np.int32)
    bw = np.zeros((size, size, 3))
    tv = np.array([t.vertices[:] for t in me.loop_triangles])
    for n, t in enumerate(me.loop_triangles):
        a, b, c = uv[list(t.loops)]
        d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(d) < 1e-9:
            continue
        q = np.array([a, b, c])
        x0, y0 = np.maximum(np.floor(q.min(0)).astype(int) - 1, 0)
        x1, y1 = np.minimum(np.ceil(q.max(0)).astype(int) + 1, size - 1)
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        w0 = ((b[1] - c[1]) * (gx - c[0]) + (c[0] - b[0]) * (gy - c[1])) / d
        w1 = ((c[1] - a[1]) * (gx - c[0]) + (a[0] - c[0]) * (gy - c[1])) / d
        W = np.stack([w0, w1, 1 - w0 - w1], -1)
        e = 1.2 / max(np.sqrt(abs(d)), 1)
        sl = (slice(y0, y1 + 1), slice(x0, x1 + 1))
        use = (W.min(-1) >= 0) | ((W.min(-1) > -e) & (idx[sl] < 0))
        idx[sl][use] = n
        bw[sl][use] = W[use]
    m = idx >= 0
    P = co[tv[idx[m]]]
    fn = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0])
    fn /= np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-12)
    # 이어진 껍질 번호 (가방처럼 따로 얹은 조각이 몸 색을 따라가지 않게)
    root = {}

    def find(a):
        while root.setdefault(a, a) != a:
            root[a] = a = root[root[a]]
        return a
    key = [tuple(np.round(c, 4)) for c in co]
    for t in tv:
        a = find(key[t[0]])
        for i in t[1:]:
            root[find(key[i])] = a
    names = {}
    shell = np.array([names.setdefault(find(key[t[0]]), len(names)) for t in tv])
    return m, np.einsum("ij,ijk->ik", bw[m], P), fn, shell[idx[m]]


def run(cid):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(TIDY, f"dalgona_customer_{cid}.glb"))
    ms = [o for o in bpy.data.objects if o.type == "MESH"]
    no, ko, V = INFO[cid]["no"], KO[cid], INFO[cid]["views"]
    V = {k: dict(v, d=np.array(v["dir"]), t=np.array(v["target"])) for k, v in V.items()}
    vs, fs = [], []
    for o in ms:
        k = len(vs)
        vs += [o.matrix_world @ v.co for v in o.data.vertices]
        fs += [[k + i for i in p.vertices] for p in o.data.polygons]
    tree = BVHTree.FromPolygons(vs, fs)
    src = load(os.path.join(RES, f"{ko}_시트.png"), 2 * N)
    org = load(os.path.join(PACK, f"{no}_{ko}", "1_시트_앞뒤옆.png"), 2 * N)
    cut = lambda a, k: a[CELL[k][1] * N:CELL[k][1] * N + N, CELL[k][0] * N:CELL[k][0] * N + N]
    pic = {k: (cut(src, k), cut(org, k)) for k in CELL}
    f = os.path.join(RES, f"{ko}_얼굴.png")
    if os.path.exists(f):
        pic["face"] = (load(f, N), load(os.path.join(PACK, f"{no}_{ko}", "2_얼굴.png"), N))
    for k, (a, b) in pic.items():
        v = V[k]
        ba, ma = bbox(a)
        bb, mb = bbox(b)
        v["map"] = [((ba[2] - ba[0]) / (bb[2] - bb[0]), ba[0], bb[0]), ((ba[3] - ba[1]) / (bb[3] - bb[1]), ba[1], bb[1])] if k != "face" else [(1, 0, 0), (1, 0, 0)]
        jj, ii = np.mgrid[0:N, 0:N]
        x = np.clip((ii - bb[0]) * v["map"][0][0] + v["map"][0][1], 0, N - 1).astype(int)
        y = np.clip((jj - bb[1]) * v["map"][1][0] + v["map"][1][1], 0, N - 1).astype(int)
        if k == "face":
            x, y = ii, jj
        mm = ma[y, x]
        iou = (mm & mb).sum() / max((mm | mb).sum(), 1)
        v["ok"] = erode(mb & (mm | erode(mb, 12)), 3)             # 안쪽의 흰 옷깃·흰 털은 배경으로 치지 않음
        v["a"] = a
        sx, sy = v["map"][0][0], v["map"][1][0]
        print(f"[project] {cid} {k}: 윤곽 일치 {iou * 100:.1f}%, 배율 {sx:.3f}×{sy:.3f}" + ("  ← 확인 필요" if iou < 0.95 or abs(sx / sy - 1) > 0.03 else ""))
    images = {}
    for o in ms:
        im = next(n.image for n in o.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
        images.setdefault(im.name, (im, []))[1].append(o)
    seen = total = 0
    for im, obs in images.values():
        s = im.size[0]
        px = np.empty(s * s * 4, dtype=np.float32)
        im.pixels.foreach_get(px)
        px = px.reshape(s, s, 4)
        done = np.zeros((s, s), dtype=bool)
        for o in obs:
            m, P, Nn, shell = raster(o.data, o.matrix_world, s)
            col, wt = np.zeros((len(P), 3)), np.zeros(len(P))
            for k, v in V.items():
                if "a" not in v:
                    continue
                d = v["d"]
                right = np.array([-d[1], d[0], 0])             # 화면 오른쪽
                rel = P - v["t"]
                u = (rel @ right / v["ortho"] + 0.5) * N
                w = (0.5 - rel[:, 2] / v["ortho"]) * N
                fac = Nn @ d
                c = np.where((fac > 0.12) & (u > 2) & (u < N - 2) & (w > 2) & (w < N - 2))[0]
                c = c[v["ok"][w[c].astype(int), u[c].astype(int)]]
                if k == "face":                                  # 얼굴 그림은 머리에만
                    c = c if "_Head" in o.name else c[:0]
                dv = Vector(d)
                vis = np.array([tree.ray_cast(Vector(P[i] + Nn[i] * 0.004 + d * 0.006), dv)[0] is None for i in c], dtype=bool)
                c = c[vis] if len(c) else c
                # 2.5칸 옆에 다른 깊이의 것이 있으면(팔·가방의 테두리) 그 색이 묻어나므로 안 씀
                px1 = 2.5 * v["ortho"] / N
                offs = [Vector(right * px1), Vector(-right * px1), Vector((0, 0, px1)), Vector((0, 0, -px1))]

                def clean(p):
                    for e in offs:
                        h = tree.ray_cast(p + e + dv * 8, -dv)
                        if h[0] is None or abs(h[3] - 8) > 0.07:
                            return False
                    return True
                keep = np.array([clean(Vector(P[i])) for i in c], dtype=bool)
                c = c[keep] if len(c) else c
                bb, _ = bbox(pic[k][1])
                (sx, ax, bx), (sy, ay, by) = v["map"]
                q = fac[c] ** 3 * (12 if k == "face" else 1)
                col[c] += sample(v["a"], (u[c] - bx) * sx + ax, (w[c] - by) * sy + ay) * q[:, None]
                wt[c] += q
            base = px[m][:, :3]
            t = np.clip(wt / 0.06, 0, 1)[:, None]                # 비스듬해서 흐린 곳은 원래 그림과 섞음
            new = np.where(wt[:, None] > 0, col / np.maximum(wt, 1e-9)[:, None], base) * t + base * (1 - t)
            for sh in np.unique(shell):
                lost = np.where((t[:, 0] < 1) & (shell == sh))[0]
                good = np.where((wt > 0.15) & (shell == sh))[0]
                if len(lost) and len(good) > 50:
                    # 안 보인 곳: (자리 + 예전 색)이 가까운 보인 곳 8개에서 색이 바뀐 양을 가져옴 → 색이 끊기지 않게
                    good = good[np.linspace(0, len(good) - 1, min(len(good), 30000)).astype(int)]
                    # KD트리는 3차원이라 예전 색이 다른 이웃은 뒤에서 걸러 냄
                    kd = KDTree(len(good))
                    for i, g in enumerate(good):
                        kd.insert(P[g], i)
                    kd.balance()
                    soft = np.stack([np.round(P[lost] / 0.03), np.zeros_like(P[lost])], 1)[:, 0]
                    _, first, inv = np.unique(np.c_[soft, np.round(base[lost] * 8)], axis=0, return_index=True, return_inverse=True)
                    dif = np.zeros((len(first), 3))
                    for i, f0 in enumerate(first):
                        j = lost[f0]
                        g = good[[h[1] for h in kd.find_n(P[j], 160)]]
                        dc = np.abs(base[g] - base[j]).sum(1)
                        g = g[np.argsort(dc, kind="stable")[:12]]        # 색이 같으면 가까운 순서 그대로
                        dif[i] = (new[g] - base[g]).mean(0)
                    fill = np.clip(base[lost] + dif[inv.ravel()], 0, 1)
                    tl = t[lost]
                    vis_c = np.where(wt[lost][:, None] > 0, col[lost] / np.maximum(wt[lost], 1e-9)[:, None], fill)
                    new[lost] = vis_c * tl + fill * (1 - tl)
            q = px[m]
            q[:, :3] = new
            px[m] = q
            done |= m
            seen += int((wt > 0.06).sum())
            total += len(wt)
        for _ in range(6):                                       # 섬 바깥 번짐 다시
            g0 = np.zeros((s, s, 3))
            n0 = np.zeros((s, s))
            for ax, dd in ((0, 1), (0, -1), (1, 1), (1, -1)):
                r = np.roll(done, dd, ax)
                g0 += np.roll(px[..., :3], dd, ax) * r[..., None]
                n0 += r
            g = ~done & (n0 > 0)
            px[g, :3] = (g0[g] / n0[g][:, None])
            done |= g
        out = bpy.data.images.new(im.name + "_ai", s, s, alpha=False)
        out.pixels.foreach_set(px.ravel().astype(np.float32))
        out.pack()
        for o in obs:
            for n in o.data.materials[0].node_tree.nodes:
                if n.type == "TEX_IMAGE":
                    n.image = out
    for o in bpy.data.objects:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, f"dalgona_customer_{cid}.glb"), export_format="GLB", use_selection=True, export_image_format="JPEG", export_jpeg_quality=94)
    print(f"[project] {cid}: 새 그림이 덮은 면적 {100 * seen / total:.0f}%")


for c in IDS:
    run(c)
print("[project] done")
