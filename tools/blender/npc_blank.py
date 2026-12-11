# 손님을 처음부터 새로 그릴 수 있게: 예전 그림을 지운 백지 모델 + 그리기 쉬운 새 UV (2026-12-12, 병아리)
#   모양·부품 이름·자리는 그대로(정점 안 옮김), UV만 다시 폄: 얼굴 앞·뒤통수, 몸통 앞·뒤를 옆선에서 나눔(얼굴 한가운데는 안 자름), 모자 겉은 위에서 본 한 장
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/npc_blank.py -- <원본 glb(옛 그림: 부위 나누기에만 씀)> <출력 폴더>
# 결과: blank.glb(백지), islands.json(섬마다 이름·텍스처·UV 상자)
import json
import math
import os
import sys
from collections import Counter

import bmesh
import bpy
import numpy as np
from mathutils import Vector

SRC, OUT = (os.path.abspath(a) for a in sys.argv[sys.argv.index("--") + 1:][:2])
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
obs = {o.name.split("_")[1].split(".")[0]: o for o in bpy.data.objects if o.type == "MESH"}
WEIGHT = dict(face=1.5, head_back=0.75, torso_back=0.95, hat=0.9, brim=0.6, neck=0.2, torso=1.25, belly=0.7, collar_top=0.3, bag_f=2.4, bag_b=0.8, leg=1.3)


def paint(o):
    im = next(n.image for n in o.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
    w, h = im.size
    px = np.array(im.pixels[:]).reshape(h, w, 4)

    def f(face, uv):
        u = sum((l[uv].uv for l in face.loops), Vector((0, 0))) / len(face.loops)
        r, g, b, _ = px[int(u.y % 1 * h) % h, int(u.x % 1 * w) % w]
        return "blue" if b > r + 0.08 else "other"
    return f


def comps(bm):
    seen, out = set(), []
    for f in bm.faces:
        if f in seen:
            continue
        st, c = [f], []
        seen.add(f)
        while st:
            g = st.pop()
            c.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h not in seen:
                        seen.add(h)
                        st.append(h)
        out.append(c)
    return sorted(out, key=len, reverse=True)


info = []
for part, o in obs.items():
    M = o.matrix_world
    bm = bmesh.new()
    bm.from_mesh(o.data)
    uv = bm.loops.layers.uv.active
    col = paint(o)
    key = [tuple(round(x, 4) for v in f.verts for x in v.co) for f in bm.faces]
    blue = {f.index: col(f, uv) == "blue" for f in bm.faces}
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bm.faces.ensure_lookup_table()
    assert len(bm.faces) == len(key)
    bm.normal_update()
    lab = {}
    C = {f: M @ f.calc_center_median() for f in bm.faces}
    for k, c in enumerate(comps(bm)):
        for f in c:
            n, p = f.normal, C[f]
            if part == "Head":
                if blue[f.index]:
                    lab[f] = "brim" if n.z < -0.25 else "hat"
                else:
                    lab[f] = "neck" if n.z < -0.75 and p.z < 1.95 else "face" if p.y < 0.25 else "head_back"
            elif part == "Body" and k == 0:
                lab[f] = "collar_top" if n.z > 0.75 and p.z > 1.5 else "belly" if n.z < -0.62 else "torso" if n.y < 0.1 else "torso_back"
            elif part == "Body":
                lab[f] = f"bag{k}_" + ("f" if n.y < 0.15 else "b")
            elif part.startswith("Arm"):
                s = 1 if part == "ArmL" else -1
                lab[f] = "arm_out" if n.x * s * 0.75 + n.z * 0.5 - n.y * 0.45 > -0.05 else "arm_in"
            else:
                lab[f] = "leg"
    for _ in range(6):                                           # 외톨이 면 없애기: 이웃 다수를 따라감
        new = {}
        for f, l in lab.items():
            c = Counter(lab[h] for e in f.edges for h in e.link_faces if h is not f)
            b, n = c.most_common(1)[0]
            new[f] = b if n >= 2 else l
        lab = new
    while True:                                                  # 12면 안 되는 자투리 조각은 맞닿은 큰 조각에 합침
        seen, small = set(), None
        for f in bm.faces:
            if f in seen:
                continue
            st, c = [f], [f]
            seen.add(f)
            while st:
                for e in st.pop().edges:
                    for h in e.link_faces:
                        if h not in seen and lab[h] == lab[f]:
                            seen.add(h)
                            st.append(h)
                            c.append(h)
            near = Counter(lab[h] for g in c for e in g.edges for h in e.link_faces if lab[h] != lab[f])
            if len(c) < 12 and near:
                small = (c, near.most_common(1)[0][0])
                break
        if not small:
            break
        for g in small[0]:
            lab[g] = small[1]
    cx = 0 if part in ("Head", "Body") else sum(p.x for p in C.values()) / len(C)
    cy = sum(p.y for p in C.values()) / len(C)
    for e in bm.edges:
        a, b = (e.link_faces[0], e.link_faces[-1])
        s = lab[a] != lab[b]
        if not s and lab[a] == "leg":
            m = M @ ((e.verts[0].co + e.verts[1].co) / 2)
            if m.y > cy and (C[a].x - cx) * (C[b].x - cx) < 0:
                s = True                                         # 뒤 가운데 이음새
        e.seam = s
    me = bpy.data.meshes.new(part + "_tmp")
    names = sorted(set(lab.values()))
    for f in bm.faces:
        f.material_index = names.index(lab[f])
    for x in names:
        me.materials.append(bpy.data.materials.new(x))
    bm.to_mesh(me)
    t = bpy.data.objects.new(part + "_tmp", me)
    t.matrix_world = M
    bpy.context.scene.collection.objects.link(t)
    bpy.context.view_layer.update()
    info.append((part, o, t, names, key))

T = [i[2] for i in info]
for o in bpy.data.objects:
    o.select_set(o in T)
bpy.context.view_layer.objects.active = T[0]
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.select_all(action="SELECT")
bpy.ops.uv.unwrap(method="MINIMUM_STRETCH", iterations=80, margin=0.0)
bpy.ops.object.mode_set(mode="OBJECT")


def islands(me):
    """seam으로 나뉜 면 묶음"""
    bm = bmesh.new()
    bm.from_mesh(me)
    seen, out = set(), []
    for f in bm.faces:
        if f.index in seen:
            continue
        st, c = [f], []
        seen.add(f.index)
        while st:
            g = st.pop()
            c.append(g.index)
            for e in g.edges:
                if e.seam:
                    continue
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        st.append(h)
        out.append(c)
    bm.free()
    return out


recs = []
for part, o, t, names, key in info:
    me = t.data
    M = t.matrix_world
    U = np.empty(len(me.loops) * 2)
    me.uv_layers.active.data.foreach_get("uv", U)
    U = U.reshape(-1, 2)
    for c in islands(me):
        name = names[me.polygons[c[0]].material_index]
        L = [l for f in c for l in me.polygons[f].loop_indices]
        P = np.array([(M @ me.vertices[me.loops[l].vertex_index].co)[:] for l in L])
        q = U[L]
        tri = np.array([list(me.polygons[f].loop_indices)[:3] for f in c])
        A, B, D = U[tri[:, 0]], U[tri[:, 1]], U[tri[:, 2]]
        sg = ((B[:, 0] - A[:, 0]) * (D[:, 1] - A[:, 1]) - (D[:, 0] - A[:, 0]) * (B[:, 1] - A[:, 1])) / 2
        a3 = sum(me.polygons[f].area for f in c)
        if sg.sum() < 0:
            q = q * [-1, 1]
        # 똑바로 세우기: 위(+Z)가 그림 위. 모자 겉·챙·배·목은 앞(-Y)이 그림 아래
        up = P[:, 2] if name in ("face", "head_back", "torso", "torso_back", "leg") or name.startswith(("bag", "arm")) else P[:, 1]
        if name in ("brim", "belly", "neck"):
            up = -P[:, 1]                                        # 아래에서 올려다본 모양: 앞이 위
        X = np.c_[q - q.mean(0), np.ones(len(q))]
        g = np.linalg.lstsq(X, up, rcond=None)[0][:2]
        if name in ("face", "torso"):                            # 앞 가운데 부분만으로 방향을 잼
            fr = (P[:, 1] < np.median(P[:, 1])) & (np.abs(P[:, 0]) < 0.5)
            g = np.linalg.lstsq(X[fr], up[fr], rcond=None)[0][:2]
        r = math.pi / 2 - math.atan2(g[1], g[0])
        R = np.array([[math.cos(r), -math.sin(r)], [math.sin(r), math.cos(r)]])
        q = (q - q.mean(0)) @ R.T
        w = WEIGHT.get("bag_" + name[-1] if name.startswith("bag") else name, 1.0)
        if name.startswith("bag") and not name.startswith("bag1"):
            w *= 1.2
        q *= math.sqrt(a3 / abs(sg).sum()) * w
        recs.append(dict(part=part, name=name, L=L, t=t, q=q, n=len(c), flip=float((np.sign(sg) != np.sign(sg.sum())).mean())))


def pack(R, gap):
    """큰 것부터 왼아래 빈자리에 넣기 (돌리지 않음), 칸 격자로 겹침 검사"""
    G = 256
    tot = sum(np.ptp(r["q"][:, 0]) * np.ptp(r["q"][:, 1]) for r in R)
    s = math.sqrt(1.15 / tot)
    while True:
        occ = np.zeros((G, G), bool)
        ok = True
        for r in sorted(R, key=lambda r: -np.ptp(r["q"][:, 0]) * np.ptp(r["q"][:, 1])):
            q = (r["q"] - r["q"].min(0)) * s
            m = np.zeros((int(q[:, 0].max() * G) + 2 + 2 * gap, int(q[:, 1].max() * G) + 2 + 2 * gap), bool)
            for k in range(0, len(q), 3):
                a, b, c = q[k:k + 3] * G + gap
                for i in np.linspace(0, 1, 14):
                    for j in np.linspace(0, 1 - i, 14):
                        p = a + (b - a) * i + (c - a) * j
                        x, y = int(p[0]), int(p[1])
                        m[max(x - gap, 0):x + gap + 1, max(y - gap, 0):y + gap + 1] = True
            w, h = m.shape
            spot = None
            for y in range(0, G - h + 1, 2):
                for x in range(0, G - w + 1, 2):
                    if not (occ[x:x + w, y:y + h] & m).any():
                        spot = (x, y)
                        break
                if spot:
                    break
            if not spot:
                ok = False
                break
            occ[spot[0]:spot[0] + w, spot[1]:spot[1] + h] |= m
            r["uv"] = q + (np.array(spot) + gap) / G
        if ok:
            return s
        s *= 0.97


out = []
for tex, parts in (("head", ("Head",)), ("body", ("Body", "ArmL", "ArmR", "LegL", "LegR"))):
    R = [r for r in recs if r["part"] in parts]
    print("[blank]", tex, "섬", len(R), "배율", round(pack(R, 2), 4))
    for r in R:
        d = r["t"].data.uv_layers.active.data
        for l, q in zip(r["L"], r["uv"]):
            d[l].uv = q
        lo, hi = r["uv"].min(0), r["uv"].max(0)
        out.append(dict(tex=tex, part=r["part"], name=r["name"], faces=r["n"], box=[*map(float, (*lo, *hi))]))
        print("  ", r["part"], r["name"], r["n"], "뒤집힌 면 %.1f%%" % (r["flip"] * 100), np.round([*lo, *hi], 3))
json.dump(out, open(os.path.join(OUT, "islands.json"), "w"), indent=1)

mats = {}
for tex in ("head", "body"):
    im = bpy.data.images.new("Pongpong_" + tex, 1024, 1024)
    im.generated_color = (0.86, 0.86, 0.86, 1)
    im.pack()
    m = bpy.data.materials.new("Pongpong_" + tex)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.85
    n = m.node_tree.nodes.new("ShaderNodeTexImage")
    n.image = im
    m.node_tree.links.new(n.outputs[0], b.inputs["Base Color"])
    mats[tex] = m
for part, o, t, names, key in info:
    d, s = o.data.uv_layers.active.data, t.data.uv_layers.active.data
    for p, q in zip(o.data.polygons, t.data.polygons):           # 면·꼭짓점 순서가 같은지 확인하며 옮김
        for a, b in zip(p.loop_indices, q.loop_indices):
            va, vb = o.data.vertices[o.data.loops[a].vertex_index].co, t.data.vertices[t.data.loops[b].vertex_index].co
            assert (va - vb).length < 1e-3
            d[a].uv = s[b].uv
    o.data.materials[0] = mats["head" if part == "Head" else "body"]
    bpy.data.objects.remove(t)
for o in bpy.data.objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "blank.glb"), export_format="GLB", use_selection=True)
print("[blank] done")
