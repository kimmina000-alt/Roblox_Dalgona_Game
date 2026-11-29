# 사용자 가구 3개 색칠 (2026-11-29): 모양은 사용자 것 그대로. 사용자 "모두 나무 재질로 통일, 테이블보만 깅엄으로 플레이어가 종류별로 선택"
#   → 이어서 "현재 들어가 있는 나무 재질로 통일": 가구 3개는 Studio의 지금 Wood 재질(196,140,90)로 맞춤 → glb에는 천(table3_Cloth)만 내보냄.
#     테이블보는 따로 텍스처(깅엄 한 장, 0~1 전체)라 코드가 TextureID만 바꿔 종류를 고름. 원본 천 윗면이 뒤집혀 있어 법선도 바로잡음.
#   원본 = 레퍼런스/store 1128.glb (Studio ServerStorage.Assets.Furniture의 출처)
#     stool       = Cylinder   (둥근 의자)          → 방석 밝은 나무, 다리 짙은 나무
#     miniCounter = Cube.057   (손 작업대 앞 긴 진열장) → 윗판·앞 들어간 판 밝은 나무, 몸통 짙은 나무
#     table3      = Cube.023 (탁자, 나무) + Cube.064 (천) → 천은 깅엄(흰 바탕 + 분홍 체크) 테이블보
#   텍스처 = 512 × 256 한 장 공용: 왼쪽 256² = 단색 칸 4×4, 오른쪽 256² = 깅엄 8×8 체크 (천 한 장에 한 번 펼침, 체크 약 0.4칸).
#   좌표·방향은 원본 그대로 (각 MeshPart 가운데 = 원본과 같음) → Studio에서 새 MeshPart.CFrame = 예전 MeshPart.CFrame 으로 바꾸면 그대로 맞음.
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/furniture_paint.py -- "<store 1128.glb>" <출력 폴더>
# 결과: dalgona_furniture_paint.glb (stool, miniCounter, table3, table3_Cloth), furniture_paint_atlas.png, furniture_paint_preview.png

import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = argv[0], os.path.abspath(argv[1])
GINGHAM = os.path.abspath(argv[2]) if len(argv) > 2 else os.path.join(OUT, "gingham_pink.png")   # 기본 천 = 분홍 깅엄 (tools/gingham.py로 만든 것)
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)

WOOD = (198, 144, 98)
WOOD_D = (146, 98, 62)
WOOD_L = (222, 176, 122)
CREAM = (246, 234, 212)
PINK = (246, 178, 196)
PINK_D = (226, 150, 170)
COLORS = [WOOD, WOOD_D, WOOD_L, CREAM, PINK, PINK_D]
AW, AH = 512, 256
CELL = 64

# ── 텍스처: 단색 칸 + 깅엄 ──
img_px = np.ones((AH, AW, 4), dtype=np.float32)
for i, c in enumerate(COLORS):
    cx, cy = (i % 4) * CELL, (i // 4) * CELL
    img_px[AH - cy - CELL:AH - cy, cx:cx + CELL, :3] = (np.array(c) / 255.0) ** 2.2
GW = 256
N = 8
w = GW // N
g = np.zeros((GW, GW, 3), dtype=np.float32)
white = np.array((252, 250, 244)) / 255.0
lite = np.array((246, 196, 206)) / 255.0
deep = np.array((232, 150, 170)) / 255.0
for yy in range(GW):
    for xx in range(GW):
        a = (xx // w) % 2 == 0
        b = (yy // w) % 2 == 0
        g[yy, xx] = deep if (a and b) else (lite if (a or b) else white)
img_px[:, 256:256 + GW, :3] = g ** 2.2
img = bpy.data.images.new("FurniturePaint", AW, AH, alpha=False)
img.pixels.foreach_set(img_px.ravel())
img.filepath_raw = os.path.join(OUT, "furniture_paint_atlas.png")
img.file_format = "PNG"
img.save()
img.pack()
mat = bpy.data.materials.new("FurniturePaint")
mat.use_nodes = True
tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
tex.image = img
tex.interpolation = "Closest"
mat.node_tree.links.new(tex.outputs["Color"], mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.7


def cell_uv(c):
    i = COLORS.index(c)
    cx, cy = (i % 4) * CELL + CELL / 2, (i // 4) * CELL + CELL / 2
    return (cx / AW, 1 - cy / AH)


def paint(name, new_name, rule):
    """rule(face, info) → 색. 원본 좌표 그대로 새 오브젝트."""
    o = bpy.data.objects[name]
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.transform(o.matrix_world)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bm.normal_update()
    lo = Vector([min(v.co[i] for v in bm.verts) for i in range(3)])
    hi = Vector([max(v.co[i] for v in bm.verts) for i in range(3)])
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        c = rule(f, lo, hi)
        u = cell_uv(c)
        for l in f.loops:
            l[uv].uv = u
    me = bpy.data.meshes.new(new_name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    ob = bpy.data.objects.new(new_name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def stool_rule(f, lo, hi):
    c = f.calc_center_median()
    seat0 = hi.z - 0.33                 # 방석 두께 (원본 z 1.33~1.64)
    if c.z > seat0:
        return WOOD_L if f.normal.z > 0.7 else WOOD
    return WOOD_D


def counter_rule(f, lo, hi):
    c = f.calc_center_median()
    n = f.normal
    if c.z > hi.z - 0.45:               # 윗판 (튀어나온 판)
        return WOOD_L if n.z > 0.5 else WOOD
    # 앞(-Y)면 들어간 판: 몸통 앞면보다 안쪽, 테두리 안
    if n.y < -0.8:
        front = min(v.co.y for v in f.verts)
        body_front = lo.y + 0.0
        if c.z > lo.z + 0.35 and c.z < hi.z - 0.7 and abs(c.x - (lo.x + hi.x) / 2) < (hi.x - lo.x) / 2 - 0.45:
            return WOOD_L
    return WOOD_D


def table_rule(f, lo, hi):
    return WOOD


stool = paint("Cylinder", "stool", stool_rule)
counter = paint("Cube.057", "miniCounter", counter_rule)
table = paint("Cube.023", "table3", table_rule)

# 천: 깅엄 — 면마다 큰 쪽 두 축으로 평면 투영 (윗면 = x,y / 옆 = x 또는 y, z)
o = bpy.data.objects["Cube.064"]
bm = bmesh.new()
bm.from_mesh(o.data)
bm.transform(o.matrix_world)
bm.normal_update()
lo = Vector([min(v.co[i] for v in bm.verts) for i in range(3)])
hi = Vector([max(v.co[i] for v in bm.verts) for i in range(3)])
# 원본 천 윗면(z 1.65)이 탁자 윗면(1.70)보다 낮아 가운데가 나무 속에 묻힘 → 윗면 점들을 탁자 위 +0.03으로 올림
ttop = max(v.co.z for v in bpy.data.objects["table3"].data.vertices)
lift = 0
for v in bm.verts:
    if v.co.z > hi.z - 0.08:
        v.co.z = ttop + 0.03
        lift += 1
print(f"[paint] 천 윗면 점 {lift}개를 z {ttop + 0.03:.2f}로 올림")
hi = Vector([max(v.co[i] for v in bm.verts) for i in range(3)])
span = max(hi.x - lo.x, hi.y - lo.y)
# 원본 천은 윗면이 아래를 보고 있어(Roblox에서 위에서 안 보임) → 윗면은 위로, 옆 드리움은 탁자 가운데 반대쪽으로 법선을 맞춤
ctr = (lo + hi) / 2
flip = []
for f in bm.faces:
    n = f.normal
    c = f.calc_center_median()
    if abs(n.z) > 0.5:
        if n.z < 0:
            flip.append(f)
    else:
        out = Vector((c.x - ctr.x, c.y - ctr.y, 0))
        if out.length > 1e-6 and n.dot(out) < 0:
            flip.append(f)
if flip:
    bmesh.ops.reverse_faces(bm, faces=flip)
bm.normal_update()
print(f"[paint] 천 면 뒤집음 {len(flip)}/{len(bm.faces)}")
uvl = bm.loops.layers.uv.verify()
for f in bm.faces:
    n = f.normal
    ax = max(range(3), key=lambda i: abs(n[i]))
    for l in f.loops:
        p = l.vert.co
        if ax == 2:
            a, b = (p.x - lo.x) / span, (p.y - lo.y) / span
        elif ax == 0:
            a, b = (p.y - lo.y) / span, (hi.z - p.z) / span
        else:
            a, b = (p.x - lo.x) / span, (hi.z - p.z) / span
        a, b = min(max(a, 0.0), 1.0), min(max(b, 0.0), 1.0)
        l[uvl].uv = (a, 1 - b)        # 천만 자기 텍스처 0~1 전체 (Studio에서 TextureID 바꿔 깅엄 종류 고름)
me = bpy.data.meshes.new("table3_Cloth")
bm.to_mesh(me)
bm.free()
gimg = bpy.data.images.load(GINGHAM)
gimg.pack()
cmat = bpy.data.materials.new("GinghamCloth")
cmat.use_nodes = True
gt = cmat.node_tree.nodes.new("ShaderNodeTexImage")
gt.image = gimg
gt.interpolation = "Closest"
cmat.node_tree.links.new(gt.outputs["Color"], cmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
me.materials.append(cmat)
cloth = bpy.data.objects.new("table3_Cloth", me)
bpy.context.scene.collection.objects.link(cloth)

new = [stool, counter, table, cloth]
for ob in list(bpy.data.objects):
    if ob not in new:
        bpy.data.objects.remove(ob, do_unlink=True)
for ob in new:
    ob.select_set(ob.name == "table3_Cloth")   # 내보내기 = 천만 (가구 나무는 Studio 지금 Wood 재질 그대로, 사용자 11-29)
    vs = [v.co for v in ob.data.vertices]
    c = Vector([(min(v[i] for v in vs) + max(v[i] for v in vs)) / 2 for i in range(3)])
    s = Vector([max(v[i] for v in vs) - min(v[i] for v in vs) for i in range(3)])
    print(f"[paint] {ob.name}: 삼각형 {sum(len(p.vertices) - 2 for p in ob.data.polygons)}, 크기(Roblox x,y,z) {s.x:.2f} {s.z:.2f} {s.y:.2f}")
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "dalgona_furniture_paint.glb"), export_format="GLB", use_selection=True)

# 미리 보기: 셋을 나란히 (원본 자리는 그대로 두고 보기용으로만 옮김)
offs = {"stool": -5.0, "miniCounter": 0.0, "table3": 5.0, "table3_Cloth": 5.0}
for ob in new:
    ref = bpy.data.objects["table3"] if ob.name == "table3_Cloth" else ob
    vs = [v.co for v in ref.data.vertices]
    cx = (min(v.x for v in vs) + max(v.x for v in vs)) / 2
    cy = (min(v.y for v in vs) + max(v.y for v in vs)) / 2
    ob.location = (offs[ob.name] - cx, -cy, 0)
sc = bpy.context.scene
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
sc.collection.objects.link(cam)
sc.camera = cam
cam.data.lens = 35
cam.location = (3, -13, 7)
cam.rotation_euler = (Vector((0, 0, 0.9)) - cam.location).to_track_quat("-Z", "Y").to_euler()
sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
sun.data.energy = 3
sun.rotation_euler = (math.radians(50), 0, math.radians(-25))
sc.collection.objects.link(sun)
world = bpy.data.worlds.new("W")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (1.0, 0.88, 0.75, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.7
sc.world = world
sc.render.engine = "BLENDER_EEVEE"
sc.render.resolution_x, sc.render.resolution_y = 1300, 700
sc.view_settings.view_transform = "Standard"
sc.render.filepath = os.path.join(OUT, "furniture_paint_preview.png")
bpy.ops.render.render(write_still=True)
print("[paint] done")
