# 시작 경험 3D (GDD 25장 D77, 묶음 1214, PM → 3D 세션, 2026-12-14)
#   brazier: 낡은 화로 WornBrazier — 사용자 화로(레퍼런스/dalgona_wharo.glb "화로")를 그대로 쓰고
#            찌그러짐(옆면 움푹 2~3곳)만 넣은 뒤 녹·그을음 색을 텍스처 한 장(512)으로 구움.
#            크기·기준점 = BrazierMesh와 같음 → WorkstationBuilder가 BrazierMesh 대신 그대로 바꿔 끼우면 됨.
#            위 테두리(연탄이 앉는 높이)는 안 건드림.
#   shelf:   골목 슈퍼 선반 상품 — ShelfPresser(누름판 상자, 앞 창으로 누름판이 보임)
#            ShelfCutterSet(모양틀 기본 묶음 상자, 원·네모·세모·뼈다귀·초승달·물방울 6개가 앞 창에 보임)
#            슈퍼 재료 코너 물건(설탕 포대 1.1 x 1.3, 소다 상자 0.8 x 0.9)과 같은 크기대. 원점 = 바닥 가운데, 앞 = -Z(Roblox).
#   junk:    노점 옆 쓰레기 더미 JunkPile (인트로 장면, 묶음 ② 쓰레기장도 같은 그림체로 씀) — 나무 상자·찌그러진 양동이·
#            부러진 의자·접힌 낡은 파라솔·타이어·종이 상자·포대. 원점 = 바닥 가운데, 앞 = -Z. 충돌은 코드에서 Box 하나로.
# 그림체 = cozy_kit (모서리 둥글게, 팔레트 텍스처 한 장). 좌표: Blender (x,y,z) → Roblox (-x, z, y), 앞 = Blender -Y.
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/intro_tools.py -- <출력 폴더(절대 경로)> <brazier|shelf|junk> [화로 glb]
# 결과: dalgona_<종류>.glb (+ shelf·junk는 dalgona_<종류>_parts.txt), 미리 보기 png

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(argv[0] if argv else ".")
KIND = argv[1] if len(argv) > 1 else "brazier"
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
rng = random.Random(1214)


# ───────────────────────── 낡은 화로 ─────────────────────────
def build_brazier():
    src = argv[2] if len(argv) > 2 else os.path.join(os.path.dirname(OUT), "dalgona_wharo.glb")
    bpy.ops.import_scene.gltf(filepath=src)
    ob = next(o for o in bpy.context.scene.objects if o.type == "MESH" and o.name.startswith("화로"))
    for o in list(bpy.context.scene.objects):
        if o != ob:
            bpy.data.objects.remove(o, do_unlink=True)
    ob.name = "WornBrazier"
    ob.data.name = "WornBrazier"
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    # 찌그러짐: 옆면에 잘게 나눈 뒤 움푹 들어간 자리 3곳 (위 테두리 20%는 그대로)
    bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if e.calc_length() > 0.35], cuts=1, use_grid_fill=True)
    zs = [v.co.z for v in bm.verts]
    z0, z1 = min(zs), max(zs)
    rim = z1 - (z1 - z0) * 0.2
    dents = [(math.radians(a), z0 + (z1 - z0) * h, r, d) for a, h, r, d in ((-70, 0.45, 0.6, 0.16), (35, 0.3, 0.5, 0.12), (160, 0.55, 0.45, 0.1))]
    for v in bm.verts:
        if v.co.z > rim:
            continue
        rr = math.hypot(v.co.x, v.co.y)
        if rr < 0.3:
            continue
        ang = math.atan2(v.co.y, v.co.x)
        push = 0.0
        for a, hz, rad, dep in dents:
            da = (ang - a + math.pi) % (2 * math.pi) - math.pi
            dist = math.hypot(da * rr, v.co.z - hz)
            if dist < rad:
                push += dep * (0.5 + 0.5 * math.cos(math.pi * dist / rad))
        push += 0.012 * noise.noise(v.co * 3.0)  # 손으로 두드린 듯한 잔 울퉁불퉁
        if push:
            k = (rr - push) / rr
            v.co.x *= k
            v.co.y *= k
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = False

    # UV 새로 (겹치지 않게) → 녹·그을음 굽기
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    me.uv_layers.new(name="UV")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.02)
    bpy.ops.uv.pack_islands(margin=0.01)
    bpy.ops.object.mode_set(mode="OBJECT")

    img = bpy.data.images.new("WornBrazier_Color", 512, 512)
    bake = bpy.data.materials.new("BakeRust")
    bake.use_nodes = True
    nt = bake.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    emi = nt.nodes.new("ShaderNodeEmission")
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 2.2
    nz.inputs["Detail"].default_value = 6
    nz2 = nt.nodes.new("ShaderNodeTexNoise")
    nz2.inputs["Scale"].default_value = 9
    nz2.inputs["Detail"].default_value = 3
    # 녹 (주황 갈색 얼룩) ← 큰 노이즈
    rust = nt.nodes.new("ShaderNodeValToRGB")
    rust.color_ramp.elements[0].position = 0.55
    rust.color_ramp.elements[0].color = (0.1, 0.085, 0.075, 1)     # 낡은 쇠 (짙은 회갈색)
    rust.color_ramp.elements[1].position = 0.66
    rust.color_ramp.elements[1].color = (0.36, 0.13, 0.05, 1)       # 녹
    e = rust.color_ramp.elements.new(0.8)
    e.color = (0.52, 0.22, 0.08, 1)                                  # 밝은 녹 (아늑한 주황)
    # 그을음: 높이(위쪽일수록) + 작은 노이즈
    mapz = nt.nodes.new("ShaderNodeMapRange")
    mapz.inputs["From Min"].default_value = z0 + (z1 - z0) * 0.35
    mapz.inputs["From Max"].default_value = z1
    soot_n = nt.nodes.new("ShaderNodeMath")
    soot_n.operation = "MULTIPLY"
    soot_n.use_clamp = True
    soot = nt.nodes.new("ShaderNodeMixRGB")
    soot.inputs["Color2"].default_value = (0.025, 0.022, 0.02, 1)
    L = nt.links.new
    L(tc.outputs["Object"], nz.inputs["Vector"])
    L(tc.outputs["Object"], nz2.inputs["Vector"])
    L(tc.outputs["Object"], sep.inputs["Vector"])
    L(nz.outputs["Fac"], rust.inputs["Fac"])
    L(sep.outputs["Z"], mapz.inputs["Value"])
    L(mapz.outputs["Result"], soot_n.inputs[0])
    boost = nt.nodes.new("ShaderNodeMath")   # 그을음 노이즈를 세게 (위쪽은 거의 다 검게)
    boost.operation = "MULTIPLY"
    boost.inputs[1].default_value = 2.2
    L(nz2.outputs["Fac"], boost.inputs[0])
    L(boost.outputs["Value"], soot_n.inputs[1])
    L(soot_n.outputs["Value"], soot.inputs["Fac"])
    L(rust.outputs["Color"], soot.inputs["Color1"])
    L(soot.outputs["Color"], emi.inputs["Color"])
    L(emi.outputs["Emission"], out.inputs["Surface"])
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = img
    nt.nodes.active = tn
    me.materials.clear()
    me.materials.append(bake)
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 4
    sc.render.bake.margin = 6
    bpy.ops.object.bake(type="EMIT")
    img.filepath_raw = os.path.join(OUT, "WornBrazier_Color.png")
    img.file_format = "PNG"
    img.save()

    # 내보낼 재질: 구운 그림 + 금속 느낌 (Roblox는 색 그림만 가져감, 재질은 Studio에서 CorrodedMetal)
    mat = bpy.data.materials.new("WornBrazier")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    t2 = mat.node_tree.nodes.new("ShaderNodeTexImage")
    t2.image = img
    mat.node_tree.links.new(t2.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.8
    me.materials.clear()
    me.materials.append(mat)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "dalgona_worn_brazier.glb"), export_format="GLB", use_selection=True)
    print(f"[intro] WornBrazier 삼각형 {sum(len(p.vertices) - 2 for p in me.polygons)}")

    # 미리 보기
    sc.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items] else "BLENDER_EEVEE"
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.location = (2.6, -4.6, 2.6)
    cam.rotation_euler = (Vector((0, 0, 0.1)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), 0, math.radians(-30))
    sc.collection.objects.link(sun)
    w = bpy.data.worlds.new("W")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (1.0, 0.86, 0.7, 1)
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.6
    sc.world = w
    sc.render.resolution_x, sc.render.resolution_y = 900, 800
    sc.render.filepath = os.path.join(OUT, "dalgona_worn_brazier_preview.png")
    bpy.ops.render.render(write_still=True)


# ───────────────────────── 슈퍼 선반 상품 · 쓰레기 더미 (cozy_kit) ─────────────────────────
def kit():
    import cozy_kit
    return cozy_kit


KRAFT = (214, 180, 132)
KRAFT_D = (180, 142, 98)
CREAM = (246, 234, 212)
WHITE = (250, 248, 242)
CORAL = (226, 112, 96)
PINK = (246, 178, 196)
MINT = (150, 204, 176)
SKY = (160, 196, 226)
BUTTER = (246, 214, 140)
STEEL = (196, 202, 206)
STEEL_D = (150, 156, 162)
WOOD = (198, 144, 98)
WOOD_D = (146, 98, 62)
WOOD_G = (150, 128, 104)     # 비에 바랜 나무
RUST = (150, 92, 62)
IRON = (86, 74, 68)
TIRE = (58, 54, 54)
SACK = (206, 190, 156)
FADE_R = (206, 140, 124)     # 바랜 빨강 (파라솔 천)
FADE_W = (232, 224, 206)


def shelf_box(K, p, w, d, h, rgb, label, label_rgb):
    """앞이 -Y인 상품 상자. 바닥 가운데 = (0,0,0). 앞면에 창 테두리 + 글씨."""
    K.box(p, (0, 0, h / 2), (w, d, h), rgb, bev=0.04, seg=2)
    # 창 (안쪽 밝은 판) — 물건이 붙는 자리
    K.box(p, (0, -d / 2 - 0.005, h * 0.46), (w * 0.8, 0.02, h * 0.56), CREAM, bev=0, seg=1)
    # 글씨 띠
    K.box(p, (0, -d / 2 - 0.006, h * 0.86), (w * 0.86, 0.02, h * 0.18), label_rgb, bev=0.01, seg=1)
    K.text(p, label, (0, -d / 2 - 0.03, h * 0.86), h * 0.12, 0.02, WHITE, m=K.rot(x=90))


def build_shelf():
    K = kit()
    # 누름판 상자: 폭 1.0, 깊이 0.5, 높이 1.3. 창에 누름판(둥근 판 + 손잡이) 앞모습
    pr = K.part("ShelfPresser", "누름판 상품 상자 (폭 1.0 · 깊이 0.5 · 높이 1.3). 원점 = 바닥 가운데, 앞 = -Z. ItemId = presser")
    shelf_box(K, pr, 1.0, 0.5, 1.3, KRAFT, "누름판", CORAL)
    fy = -0.25 - 0.03
    K.cyl(pr, (0, fy, 0.4), (0, fy - 0.06, 0.4), 0.3, 0.3, STEEL, seg=20)            # 판 (앞에서 보이는 둥근 면)
    K.cyl(pr, (0, fy - 0.06, 0.4), (0, fy - 0.08, 0.4), 0.22, 0.22, STEEL_D, seg=20)
    K.box(pr, (0, fy - 0.05, 0.72), (0.08, 0.04, 0.3), STEEL_D, bev=0.015, seg=1)     # 손잡이 대
    K.box(pr, (0, fy - 0.07, 0.88), (0.42, 0.06, 0.1), WOOD, bev=0.03, seg=2)         # 나무 손잡이
    K.flat_shape(pr, (0.36, -0.26, 1.06), K.star_pts(0.08), 0.02, BUTTER, m=K.rot(x=90))

    # 모양틀 묶음 상자: 폭 1.5, 깊이 0.35, 높이 1.05. 창에 2줄 x 3 = 6개 도안 틀(금속 테두리)
    cs = K.part("ShelfCutterSet", "모양틀 기본 묶음 상자 (폭 1.5 · 깊이 0.35 · 높이 1.05, 원·네모·세모·뼈다귀·초승달·물방울). 원점 = 바닥 가운데, 앞 = -Z. ItemId = cutters")
    shelf_box(K, cs, 1.5, 0.35, 1.05, PINK, "모양틀 6종", CORAL)
    fy = -0.175 - 0.02
    R = 0.13

    def arc(cx, cy, r, a0, a1, n):
        return [(cx + math.cos(math.radians(a0 + (a1 - a0) * k / n)) * r, cy + math.sin(math.radians(a0 + (a1 - a0) * k / n)) * r) for k in range(n + 1)]

    outlines = [
        arc(0, 0, R, 0, 360, 20),                                                     # 원
        [(-R, -R), (R, -R), (R, R), (-R, R), (-R, -R)],                                # 네모
        K.poly_pts(R * 1.2, 3, 90) + [K.poly_pts(R * 1.2, 3, 90)[0]],                  # 세모
        arc(-0.11, 0.04, 0.05, -30, 250, 6) + arc(-0.11, -0.04, 0.05, 110, 390, 6)[1:] # 뼈다귀 (왼쪽 두 혹 → 아래 → 오른쪽 두 혹 → 위)
        + arc(0.11, -0.04, 0.05, 150, 430, 6)[1:] + arc(0.11, 0.04, 0.05, -70, 210, 6)[1:] + [None],
        arc(0, 0, R, 50, 310, 14) + arc(0.07, 0, R * 0.8, 285, 75, 12) + [None],      # 초승달 (바깥 호 → 안쪽 호)
        arc(0, -0.03, R * 0.8, 200, 340, 8) + [(0, R * 1.1)] + [None],                # 물방울 (아래 둥글고 위 뾰족)
    ]
    for i, pts in enumerate(outlines):
        if pts[-1] is None:      # 닫기
            pts = pts[:-1] + [pts[0]]
        cx = -0.4 + (i % 3) * 0.4
        cz = 0.6 - (i // 3) * 0.34
        K.arc_tube(cs, [(cx + x, fy - 0.02, cz + y) for x, y in pts], 0.018, STEEL, seg=6)
    K.flat_shape(cs, (0.6, -0.18, 0.95), K.star_pts(0.07), 0.02, BUTTER, m=K.rot(x=90))
    return [pr, cs], "shelf"


def build_junk():
    K = kit()
    jp = K.part("JunkPile", "노점 옆 쓰레기 더미 (약 폭 6 · 깊이 3.5 · 높이 3). 원점 = 바닥 가운데, 앞 = -Z. 충돌은 코드에서 Box 하나")
    P = jp
    # 나무 상자 2개 (하나는 기울어짐)
    K.box(P, (-1.9, 0.6, 0.55), (1.4, 1.1, 1.1), WOOD_G, bev=0.05, seg=2)
    for z in (0.3, 0.8):
        K.box(P, (-1.9, 0.04, z), (1.42, 0.04, 0.12), WOOD_D, bev=0.02, seg=1)
    K.box(P, (-1.6, 0.7, 1.5), (1.1, 0.9, 0.8), WOOD, bev=0.05, seg=2, m=K.rot(z=14, y=6))
    # 종이 상자 (찌그러져 비스듬히)
    K.box(P, (0.2, 0.9, 0.5), (1.2, 1.0, 1.0), KRAFT, bev=0.06, seg=2, m=K.rot(z=-10, x=4))
    K.box(P, (0.2, 0.38, 1.02), (1.1, 0.1, 0.05), KRAFT_D, bev=0.02, seg=1, m=K.rot(z=-10, x=-30))
    # 포대 2개
    K.box(P, (1.5, 0.3, 0.35), (1.0, 0.7, 0.7), SACK, bev=0.28, seg=3, m=K.rot(z=20))
    K.box(P, (0.9, 1.5, 0.3), (0.9, 0.7, 0.6), SACK, bev=0.25, seg=3, m=K.rot(z=-35))
    # 타이어 (눕힘)
    K.lathe(P, [(0.25, 0.0), (0.5, 0.02), (0.56, 0.14), (0.5, 0.26), (0.25, 0.28), (0.22, 0.14), (0.25, 0.0)], TIRE, seg=16, c=(2.4, 1.3, 0))
    # 찌그러진 양동이 (녹)
    K.lathe(P, [(0.0, 0.0), (0.28, 0.0), (0.36, 0.6), (0.34, 0.62), (0.27, 0.06), (0.0, 0.06)], RUST, seg=12, c=(-0.6, -0.5, 0), m=K.rot(x=12, z=30))
    # 부러진 나무 의자 (다리 하나 짧음, 기대 세움)
    cx, cy = -0.7, 1.7
    K.box(P, (cx, cy, 0.95), (0.9, 0.9, 0.08), WOOD_G, bev=0.02, seg=1, m=K.rot(x=-8))
    for sx, sy, h in ((-0.38, -0.38, 0.9), (0.38, -0.38, 0.55), (-0.38, 0.38, 0.95), (0.38, 0.38, 0.95)):
        K.box(P, (cx + sx, cy + sy, h / 2), (0.08, 0.08, h), WOOD_D, bev=0.015, seg=1)
    K.box(P, (cx, cy + 0.4, 1.4), (0.9, 0.06, 0.8), WOOD_G, bev=0.02, seg=1, m=K.rot(x=-12))
    # 접힌 낡은 파라솔 (더미에 기대 비스듬히)
    a, b = Vector((1.9, 1.9, 0.0)), Vector((0.6, 1.6, 2.9))
    K.cyl(P, a, b, 0.04, 0.04, STEEL_D, seg=6)
    d = (b - a).normalized()
    K.cyl(P, a + d * 1.2, a + d * 2.9, 0.32, 0.06, FADE_R, seg=8)          # 접힌 천 (바랜 빨강)
    K.cyl(P, a + d * 1.55, a + d * 1.75, 0.29, 0.26, FADE_W, seg=8)        # 흰 줄무늬 띠
    K.cyl(P, a + d * 2.2, a + d * 2.38, 0.2, 0.17, FADE_W, seg=8)
    # 바닥 신문지 몇 장
    for x, y, r in ((-2.6, -0.9, 10), (1.0, -1.2, -25), (2.6, -0.2, 40)):
        K.box(P, (x, y, 0.01), (0.7, 0.5, 0.02), FADE_W, bev=0, seg=1, m=K.rot(z=r))
    return [jp], "junk"


if KIND == "brazier":
    build_brazier()
else:
    parts, base = build_shelf() if KIND == "shelf" else build_junk()
    K = kit()
    objs = K.finish(OUT, f"dalgona_{base}", f"시작 경험 3D ({base}) — intro_tools.py")
    if base == "shelf":
        for o in objs:   # 미리 보기에서만 나란히 (glb는 이미 내보냄)
            o.location.x = -0.7 if o.name == "ShelfPresser" else 0.7
        cams = {"front": ((0.6, -4.2, 1.6), (0, 0, 0.6), 40)}
    else:
        cams = {"front": ((5.0, -8.0, 4.6), (0, 0.6, 0.9), 35)}
    K.preview(OUT, f"dalgona_{base}", objs, cams)
