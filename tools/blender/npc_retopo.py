# 손님 NPC 리토폴로지 교체 (2026-11-29 사용자: 레퍼런스/npc/강아지.glb · 곰.glb · 다람쥐.glb "새 3d 파일로 교체, 리깅과 메테리얼 이미지 굽기",
#   이어서 부엉이.glb · 토끼.glb · 고양이.glb · 병아리.glb "교체" → 손님 7마리 모두)
#   새 파일 = 사용자가 예전 손님 3D를 Blender에서 고친 것. 같은 자리(발 가운데 바닥 = 원점, 앞 = Blender -Y)에
#     UV 있는 예전 조각(대개 머리) + UV 없는 리토폴로지 조각(Retopo_<id>_<부품>)이 섞여 있음. 다람쥐는 왼다리 하나만.
#   색 원본 = 게임에 들어가 있는 예전 손님 3D (사용자가 고른 "수정 전" 색: 레퍼런스/npc/rig, npc/gomdol)
#   1) 조각 6개(Head·Body·ArmL·ArmR·LegL·LegR)를 정함: 새 파일에 있으면 새 것, 없으면 예전 것. mirror = 반대쪽 다리를 거울로 만듦
#   2) 6조각을 합쳐 새 UV(1024 한 장)를 펴고, npc_bake.transfer로 예전 표면의 그림 색을 그대로 옮김 (얼룩 정리 clean은 안 함 — 원래 색 유지)
#   3) 리깅 = 손님 리그 방식(뼈 대신 조각을 관절 점에서 돌림): 관절 점·손·입 위치를 다시 재서 src/shared/CustomerRig.lua의 그 id 칸을 씀
#      (팔 내리기·어깨 채우기·이음새 뚜껑은 안 함 — 사용자가 다듬은 모양 그대로)
#   4) Customer_<id> 아래 <id>_<부품>으로 내보냄 (Studio ServerStorage.Assets.Customers.Customer_<id> 교체용)
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/npc_retopo.py -- <레퍼런스/npc 폴더> <출력 폴더> [저장소 루트] [id ...]
# 결과: <출력>/dalgona_customers_retopo.glb, <id>_color.png, <id>_preview.png (서기·걷기·먹기), <id>_turn.png (앞·옆·뒤)

import math
import os
import re
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import npc_bake  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:]
NPC = os.path.abspath(argv[0])
OUT = os.path.abspath(argv[1])
REPO = os.path.abspath(argv[2]) if len(argv) > 2 and os.path.isdir(argv[2]) else None
ONLY = set(argv[3:]) if len(argv) > 3 else None
os.makedirs(OUT, exist_ok=True)
TEX = 1024
PARTS = ("Head", "Body", "ArmL", "ArmR", "LegL", "LegR")

# id = 게임 손님 id, new = 새 파일, new_name = 새 파일 조각 이름 속 id, old = 예전(색 원본) glb, old_name = 그 안 조각 이름 앞
CHARS = [
    dict(id="Ppogeuli", label="뽀글이", new="강아지.glb", new_name="Ppogeuli", old="rig/dalgona_customers_npc.glb", old_name="Ppogeuli"),
    dict(id="Kkuldanji", label="꿀단지", new="곰.glb", new_name="Gomdol", old="gomdol/dalgona_gomdol.glb", old_name="Gomdol"),
    # 다람쥐: 처음 파일엔 왼다리만 있어 거울로 채웠는데, 사용자가 다시 내보낸 파일(2026-11-29)엔 몸·팔·두 다리가 다 있음.
    #   mirror는 그 다리가 새 파일에 없을 때만 씀 (src 정할 때 확인)
    dict(id="Dotori", label="도토리", new="다람쥐.glb", new_name="Dotori", old="rig/dalgona_customers_npc.glb", old_name="Dotori", mirror={"LegR": "LegL"}),
    # 2026-11-29 사용자 두 번째: 부엉이·토끼·고양이·병아리 (새 파일 머리 = rig 수정 전 머리와 같아서 색 원본도 rig)
    dict(id="Owl", label="부엉이", new="부엉이.glb", new_name="Owl", old="rig/dalgona_customers_npc.glb", old_name="Owl"),
    dict(id="Mochi", label="설기", new="토끼.glb", new_name="Mochi", old="rig/dalgona_customers_npc.glb", old_name="Mochi"),
    dict(id="Godeungeo", label="고등어 아저씨", new="고양이.glb", new_name="Godeungeo", old="rig/dalgona_customers_npc.glb", old_name="Godeungeo"),
    # 퐁퐁이: 새 몸·팔이 아주 단순해(몸 468면) 면 방향 맞춰 옮기기는 빈 곳·줄무늬가 남음 → Cycles 굽기 (cage, ray),
    #   날개는 예전보다 위에 붙어 있어 색 원본 날개를 새 자리로 옮겨 구움 (align)
    dict(id="Pongpong", label="퐁퐁이", new="병아리.glb", new_name="Pongpong", old="rig/dalgona_customers_npc.glb", old_name="Pongpong", cycles=(0.25, 0.6), align=("ArmL", "ArmR"),
         plain=dict(parts=("Body", "ArmL", "ArmR"))),   # 2026-12-11 사용자: 몸·날개는 노란색 (하늘색 옷·가방끈 없음)
]

scene = bpy.context.scene


def imported(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def lohi(ps):
    return Vector([min(p[i] for p in ps) for i in range(3)]), Vector([max(p[i] for p in ps) for i in range(3)])


def uv_mask(me, size, keep):
    """keep(면 번호)인 삼각형이 덮는 텍셀 (가장자리 1.5텍셀 넉넉히)"""
    mask = np.zeros((size, size), dtype=bool)
    uvd = me.uv_layers.active.data
    me.calc_loop_triangles()
    for t in me.loop_triangles:
        if not keep(t.polygon_index):
            continue
        q = np.array([uvd[l].uv[:] for l in t.loops]) * size - 0.5
        x0, y0 = np.maximum(np.floor(q.min(0)).astype(int) - 2, 0)
        x1, y1 = np.minimum(np.ceil(q.max(0)).astype(int) + 2, size - 1)
        if x1 < x0 or y1 < y0:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        area = (q[1][0] - q[0][0]) * (q[2][1] - q[0][1]) - (q[1][1] - q[0][1]) * (q[2][0] - q[0][0])
        if abs(area) < 1e-9:
            continue
        ok = np.ones(gx.shape, dtype=bool)
        for a, b in ((0, 1), (1, 2), (2, 0)):
            e = q[b] - q[a]
            d = (e[0] * (gy - q[a][1]) - e[1] * (gx - q[a][0])) * np.sign(area) / max(np.hypot(*e), 1e-9)
            ok &= d >= -1.5
        mask[y0:y1 + 1, x0:x1 + 1] |= ok
    return mask


def head_base(o):
    """머리 아래 절반 털색 중 밝은 쪽(얼굴색) → 몸을 같은 색으로"""
    me = o.data
    im = next(n.image for n in me.materials[0].node_tree.nodes if n.type == "TEX_IMAGE")
    W = o.matrix_world
    zs = [(W @ v.co).z for v in me.vertices]
    cut = min(zs) + (max(zs) - min(zs)) * 0.5
    m = uv_mask(me, im.size[0], lambda i: (W @ me.polygons[i].center).z < cut)
    px = np.empty(im.size[0] * im.size[1] * 4, dtype=np.float32)
    im.pixels.foreach_get(px)
    c = px.reshape(im.size[1], im.size[0], 4)[m][:, :3]
    c = c[(c[:, 0] > 0.6) & (c[:, 0] - c[:, 2] > 0.15)]   # 노란 털만 (모자 하늘색·그늘 빼고)
    return np.array([np.percentile(c[:, 0], 75), np.percentile(c[:, 1], 75), np.percentile(c[:, 2], 12)])  # 파랑은 낮은 쪽 = 얼굴의 노란빛


def paint_plain(me, img, ids, rgb):
    """part 번호가 ids인 면의 그림을 한 색으로"""
    part = me.attributes["part"].data
    m = uv_mask(me, img.size[0], lambda i: part[i].value in ids)
    others = uv_mask(me, img.size[0], lambda i: part[i].value not in ids)
    m &= ~others
    px = np.empty(img.size[0] * img.size[1] * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    a = px.reshape(img.size[1], img.size[0], 4)
    a[m, :3] = rgb
    a[m, 3] = 1
    img.pixels.foreach_set(a.ravel())
    img.update()
    print("[npc] 한 색으로 칠함", [round(float(v) * 255) for v in rgb], int(m.sum()), "텍셀")


def rbx(v):
    return (-v.x, v.z, v.y)


def v3(v):
    return "Vector3.new(%.3f, %.3f, %.3f)" % rbx(v)


def size3(sz):
    return "Vector3.new(%.3f, %.3f, %.3f)" % (sz.x, sz.z, sz.y)


def part_of(name, key):
    """조각 이름에서 부품 이름 (…_Head, Retopo_X_ArmL.001 등)."""
    m = re.search(key + r"_(Head|Body|ArmL|ArmR|LegL|LegR)", name)
    return m.group(1) if m else None


def bm_world(o):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.transform(o.matrix_world)
    return bm


def build(cfg):
    global scene
    cid = cfg["id"]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene      # 장면을 새로 열면 예전 scene 참조는 못 씀
    # 색 원본: 예전 6조각을 하나로 (부모 변환 적용)
    old = {}
    for o in imported(os.path.join(NPC, cfg["old"])):
        if o.type == "MESH":
            p = part_of(o.name, cfg["old_name"])
            if p:
                old[p] = o
    assert len(old) == 6, f"{cid} 예전 조각 {list(old)}"
    # 새 조각
    new = {}
    for o in imported(os.path.join(NPC, cfg["new"])):
        if o.type == "MESH":
            p = part_of(o.name, cfg["new_name"])
            if p:
                new[p] = o
    hb = bmesh.new()
    for p in PARTS:
        t = bpy.data.meshes.new("t")
        b = bm_world(old[p])
        if p in cfg.get("align", ()) and p in new:
            # 새 조각이 예전 자리에서 옮겨졌으면(퐁퐁이 날개가 위로) 색 원본 조각도 새 자리 가운데로 옮겨 굽기 광선이 닿게
            olo, ohi = lohi([v.co for v in b.verts])
            nlo, nhi = lohi([new[p].matrix_world @ v.co for v in new[p].data.vertices])
            bmesh.ops.translate(b, verts=b.verts, vec=(nlo + nhi) / 2 - (olo + ohi) / 2)
        b.to_mesh(t)
        b.free()
        hb.from_mesh(t)
        bpy.data.meshes.remove(t)
    hme = bpy.data.meshes.new(cid + "_High")
    hb.to_mesh(hme)
    hb.free()
    hme.materials.append(old["Head"].data.materials[0])
    high = bpy.data.objects.new(cid + "_High", hme)
    scene.collection.objects.link(high)
    src = {}
    for p in PARTS:
        src[p] = ("new", new[p]) if p in new else ("old", old[p])
    for p, q in cfg.get("mirror", {}).items():
        if q in new and p not in new:
            src[p] = ("mirror", new[q])
    print(f"[npc] {cid} 조각: " + ", ".join(f"{p}={s[0]}" for p, s in src.items()))
    # 그대로 둘 조각 = UV·그림이 이미 있는 것 (대개 머리, 예전 조각). 다시 구우면 얼굴·안경이 깨져서 손대지 않음.
    keep = [p for p in PARTS if src[p][0] in ("new", "old") and src[p][1].data.uv_layers]
    bake = [p for p in PARTS if p not in keep]
    print(f"[npc] {cid} 그대로 {keep}, 새로 굽기 {bake}")
    subs, verts, mats = {}, {}, {}
    for p in keep:
        o = src[p][1]
        b = bm_world(o)
        uvs = b.loops.layers.uv
        for uv in list(uvs.values())[1:]:
            uvs.remove(uv)
        subs[p] = b
        m = o.data.materials[0]
        mats[p] = m
    mat = None
    if bake:
        # 새로 구울 조각만 합쳐 UV를 촘촘히 펴고 (섬 사이 0.004), 예전 표면 그림 색을 옮김
        jb = bmesh.new()
        pl = jb.faces.layers.int.new("part")
        for i, p in enumerate(PARTS):
            if p not in bake:
                continue
            kind, o = src[p]
            b = bm_world(o)
            if kind == "mirror":
                bmesh.ops.transform(b, matrix=Matrix.Scale(-1, 4, Vector((1, 0, 0))), verts=b.verts)
                bmesh.ops.reverse_faces(b, faces=b.faces[:])
            for uv in list(b.loops.layers.uv.values()):
                b.loops.layers.uv.remove(uv)
            # 2026-12-11 사용자 "병아리 친구 메시 뒤집어짐?": 자동 면 방향 계산이 병아리 몸통을 거꾸로(안쪽이 앞면) 만들어
            #   게임에서 몸 앞면이 안 그려지고 속의 다리·반대쪽 안벽이 보였음 → 부피가 줄면(= 뒤집히면) 원본 방향을 씀
            v0 = b.calc_volume(signed=True)
            orig = [f.normal.copy() for f in b.faces]
            bmesh.ops.recalc_face_normals(b, faces=b.faces[:])
            b.normal_update()
            if b.calc_volume(signed=True) < v0 - 1e-3:
                bmesh.ops.reverse_faces(b, faces=[f for f, n in zip(b.faces[:], orig) if f.normal.dot(n) < 0])
                b.normal_update()
                print(f"[npc] {cid}_{p} 면 방향 계산이 뒤집어서 원본 방향으로 되돌림 (부피 {b.calc_volume(signed=True):.3f})")
            t = bpy.data.meshes.new("t")
            b.to_mesh(t)
            b.free()
            n0 = len(jb.faces)
            jb.from_mesh(t)
            bpy.data.meshes.remove(t)
            jb.faces.ensure_lookup_table()
            pl = jb.faces.layers.int.get("part")
            for f in jb.faces[n0:]:
                f[pl] = i
        jme = bpy.data.meshes.new(cid + "Joined")
        jb.to_mesh(jme)
        jb.free()
        for p in jme.polygons:
            p.use_smooth = True
        joined = bpy.data.objects.new(cid + "Joined", jme)
        scene.collection.objects.link(joined)
        jme.uv_layers.new(name="UVMap")
        bpy.context.view_layer.objects.active = joined
        joined.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.004)
        scene.tool_settings.use_uv_select_sync = True       # 배경 실행에서도 섬 전체가 골라져 촘촘히 채우게
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.pack_islands(margin=0.004, rotate=True, scale=True, shape_method="CONCAVE")
        bpy.ops.object.mode_set(mode="OBJECT")
        tsize = TEX if len(bake) > 2 else TEX // 2          # 다리 둘만이면 512
        img = bpy.data.images.new(cid + "_Body_Color", tsize, tsize)
        mat = bpy.data.materials.new(cid + "_Body")
        mat.use_nodes = True
        nt = mat.node_tree
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.links.new(tex.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
        nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8
        nt.nodes.active = tex
        jme.materials.append(mat)
        lo, hi = lohi([v.co for v in jme.vertices])
        if cfg.get("cycles"):
            # 아주 단순하게 다듬은 몸(면 방향이 원본과 많이 다름)은 Cycles "선택→활성" 굽기가 빈 곳 없이 나옴
            cage, ray = cfg["cycles"]
            npc_bake.cycles_bake(scene, high, joined, img, cage, ray)
            print(f"[npc] {cid} Cycles 굽기 (cage {cage}, ray {ray}, {tsize}²)")
        else:
            got, miss = npc_bake.transfer(joined, high, img, hi.z - lo.z, margin=8, part_attr="part", bury=False, off=cfg.get("off", 0.05), ray=cfg.get("ray", 0.15))
            print(f"[npc] {cid} 색 옮김 {got} 텍셀, 못 찾아 메움 {miss} ({tsize}²)")
        if cfg.get("plain"):
            paint_plain(jme, img, [PARTS.index(p) for p in cfg["plain"]["parts"]], head_base(src["Head"][1]))
        img.filepath_raw = os.path.join(OUT, cid + "_body_color.png")
        img.file_format = "PNG"
        img.save()
        img.pack()
        sb = bmesh.new()
        sb.from_mesh(jme)
        pl = sb.faces.layers.int["part"]
        uvl = sb.loops.layers.uv.active
        for i, n in enumerate(PARTS):
            if n not in bake:
                continue
            sub = bmesh.new()
            uv2 = sub.loops.layers.uv.new("UVMap")
            vm = {}
            for f in sb.faces:
                if f[pl] != i:
                    continue
                vs = []
                for v in f.verts:
                    if v not in vm:
                        vm[v] = sub.verts.new(v.co)
                    vs.append(vm[v])
                try:
                    nf = sub.faces.new(vs)
                except ValueError:
                    continue
                for a, b in zip(f.loops, nf.loops):
                    b[uv2].uv = a[uvl].uv
            subs[n] = sub
            mats[n] = mat
        sb.free()
        bpy.data.objects.remove(joined, do_unlink=True)
    root = bpy.data.objects.new("Customer_" + cid, None)
    scene.collection.objects.link(root)
    for n in PARTS:
        verts[n] = [v.co.copy() for v in subs[n].verts]
    # 관절 (npc_customers.py와 같은 식, 팔 내리기·바깥 빼기 없음)
    hlo, hhi = lohi(verts["Head"])
    legtop = max(lohi(verts["LegL"])[1].z, lohi(verts["LegR"])[1].z)
    joints = {"Head": Vector((0, 0, hlo.z + (hhi.z - hlo.z) * 0.08)), "Body": Vector((0, 0, legtop * 0.85))}
    for n in ("LegL", "LegR"):
        a, b = lohi(verts[n])
        top = [p for p in verts[n] if p.z > b.z - (b.z - a.z) * 0.15]
        joints[n] = Vector((sum(p.x for p in top) / len(top), sum(p.y for p in top) / len(top), b.z - (b.z - a.z) * 0.12))
    bc = sum(lohi(verts["Body"]), Vector()) / 2
    aL, bL = lohi(verts["ArmL"])
    aR, bR = lohi(verts["ArmR"])
    sx = max(aL.x - bc.x, bc.x - bR.x, 0.05)
    for n, (a, b), side in (("ArmL", (aL, bL), 1), ("ArmR", (aR, bR), -1)):
        joints[n] = Vector((bc.x + side * sx, (a.y + b.y) / 2, (a.z + b.z) / 2 + (b.z - a.z) * 0.25))
    objs, boxes = {}, {}
    for n in PARTS:
        sub = subs[n]
        a, b = lohi([v.co for v in sub.verts])
        c = (a + b) / 2
        bmesh.ops.translate(sub, verts=sub.verts, vec=-c)
        me = bpy.data.meshes.new(f"{cid}_{n}")
        sub.to_mesh(me)
        sub.free()
        for p in me.polygons:
            p.use_smooth = True
        me.materials.append(mats[n])
        o = bpy.data.objects.new(f"{cid}_{n}", me)
        scene.collection.objects.link(o)
        o.parent = root
        o.location = c
        objs[n], boxes[n] = o, (c, b - a)
    jr = joints["ArmR"]
    cr = boxes["ArmR"][0]
    hand = max((cr + v.co for v in objs["ArmR"].data.vertices), key=lambda p: (p - jr).length)
    hc_, hs = boxes["Head"]
    zs = (hc_.z - hs.z * 0.35, hc_.z - hs.z * 0.1)
    front = [hc_ + v.co for v in objs["Head"].data.vertices]
    front = [p for p in front if abs(p.x) < hs.x * 0.15 and zs[0] < p.z < zs[1]] or [hc_ + Vector((0, -hs.y / 2, 0))]
    mouth = Vector((0, min(p.y for p in front) - 0.05, sum(zs) / 2))
    for o in list(bpy.data.objects):
        if o.type == "MESH" and o not in objs.values():
            bpy.data.objects.remove(o, do_unlink=True)
        elif o.type == "EMPTY" and o is not root:
            bpy.data.objects.remove(o, do_unlink=True)
    tris = sum(len(o.data.polygons) for o in objs.values())
    print(f"[npc] {cid} 면 {tris}")
    return dict(cfg=cfg, root=root, objs=objs, boxes=boxes, joints=joints, hand=hand, mouth=mouth)


def rot(x=0, y=0, z=0):
    return Matrix.Rotation(math.radians(z), 4, "Z") @ Matrix.Rotation(math.radians(y), 4, "Y") @ Matrix.Rotation(math.radians(x), 4, "X")


def export_and_preview(r):
    cid = r["cfg"]["id"]
    bpy.ops.object.select_all(action="DESELECT")
    r["root"].select_set(True)
    for o in r["objs"].values():
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, f"dalgona_customer_{cid}.glb"), export_format="GLB", use_selection=True, export_image_format="AUTO")
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.98, 0.94, 0.88, 1)
    scene.world = world
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(-25))
    scene.collection.objects.link(sun)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    cam.data.lens = 50
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_y = 700
    scene.view_settings.view_transform = "Standard"
    sheets = [("_preview.png", [(0, {}), (0, {"LegL": rot(x=-28), "LegR": rot(x=26), "ArmL": rot(x=24), "ArmR": rot(x=-24)}), (0, {"ArmR": rot(x=-110), "Head": rot(x=8)})], 1500),
              ("_turn.png", [(0, {}), (90, {}), (180, {}), (270, {})], 2000)]
    for o in r["objs"].values():
        o.hide_render = True
    for suffix, poses, resx in sheets:
        scene.render.resolution_x = resx
        made = []
        for k, (yaw, pose) in enumerate(poses):
            r2 = r["root"].copy()
            scene.collection.objects.link(r2)
            r2.location = ((k - (len(poses) - 1) / 2) * 3.2, 0, 0)
            r2.rotation_euler = (0, 0, math.radians(yaw))
            made.append(r2)
            for n, o in r["objs"].items():
                o2 = o.copy()
                scene.collection.objects.link(o2)
                o2.parent = r2
                o2.hide_render = False
                j = r["joints"][n]
                c, _ = r["boxes"][n]
                o2.matrix_basis = Matrix.Translation(j) @ pose.get(n, Matrix()) @ Matrix.Translation(c - j)
                made.append(o2)
        cam.location = (0, -15 * len(poses) / 3, 3.0)
        cam.rotation_euler = (Vector((0, 0, 1.8)) - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = os.path.join(OUT, cid + suffix)
        bpy.ops.render.render(write_still=True)
        for o in made:
            bpy.data.objects.remove(o, do_unlink=True)


results = []
for cfg in CHARS:
    if ONLY and cfg["id"] not in ONLY:
        continue
    r = build(cfg)
    export_and_preview(r)
    results.append(dict(cfg=r["cfg"], boxes=r["boxes"], joints=r["joints"], hand=r["hand"], mouth=r["mouth"]))

if REPO:
    path = os.path.join(REPO, "src", "shared", "CustomerRig.lua")
    with open(path, encoding="utf-8") as f:
        text = f.read()
    for r in results:
        cid, cfg, boxes, joints = r["cfg"]["id"], r["cfg"], r["boxes"], r["joints"]
        height = max(boxes[n][0].z + boxes[n][1].z / 2 for n in boxes)
        L = [f"\t\t{cid} = {{ -- tools/blender/npc_retopo.py (레퍼런스/npc/{cfg['new']}, 사용자 리토폴로지 2026-11-29)", f'\t\t\tlabel = "{cfg["label"]}",',
             f"\t\t\theight = {height:.3f},", f"\t\t\tmouth = {v3(r['mouth'])},", f"\t\t\thand = {v3(r['hand'])},", "\t\t\tparts = {"]
        for n in PARTS:
            c, sz = boxes[n]
            L.append(f"\t\t\t\t{n} = {{ center = {v3(c)}, size = {size3(sz)}, joint = {v3(joints[n])} }},")
        L += ["\t\t\t},", "\t\t},"]
        block = "\n".join(L) + "\n"
        pat = re.compile(r"\t\t" + cid + r" = \{.*?\n\t\t\},\n", re.S)
        assert pat.search(text), cid
        text = pat.sub(lambda m: block, text, count=1)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    print("[npc] wrote", path)
print("[npc] done")
