# 손님 7마리를 한 번에 가져오기(Import 3D) 좋게 glb 하나로 묶고, 줄 세운 미리 보기(서기 / 걷기·먹기)를 찍음 (2026-12-11)
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/npc_pack.py -- <npc_tidy 출력 폴더> <저장소 루트> [병아리 파일 이름]
# 결과: <폴더>/dalgona_customers_tidy.glb (Customer_<id> 7개), lineup_stand.png, lineup_move.png (CustomerRig.lua 관절 값으로 움직임)
import math
import os
import re
import sys

import bpy
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
D, REPO = os.path.abspath(argv[0]), os.path.abspath(argv[1])
CHICK = argv[2] if len(argv) > 2 else "dalgona_customer_Pongpong.glb"
IDS = ["Ppogeuli", "Kkuldanji", "Mochi", "Godeungeo", "Dotori", "Owl", "Pongpong"]
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
roots = {}
for i, c in enumerate(IDS):
    b = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(D, CHICK if c == "Pongpong" else f"dalgona_customer_{c}.glb"))
    new = [o for o in bpy.data.objects if o not in b]
    r = next(o for o in new if o.type == "EMPTY")
    r.name = "Customer_" + c
    for o in new:
        if o.type == "MESH":
            o.name = o.data.name = c + "_" + re.search(r"_(Head|Body|Arm[LR]|Leg[LR])", o.name).group(1)
    r.location = ((i - 3) * 2.9, 0, 0)
    roots[c] = r
for o in sc.objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(D, "dalgona_customers_tidy.glb"), export_format="GLB", use_selection=True, export_image_format="JPEG", export_jpeg_quality=94)

for m in bpy.data.materials:
    m.use_backface_culling = True                      # 게임처럼 뒷면은 안 그림
w = bpy.data.worlds.new("W")
w.use_nodes = True
w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.97, 0.96, 0.94, 1)
w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.72
sc.world = w
bpy.ops.mesh.primitive_plane_add(size=80)
fm = bpy.data.materials.new("F")
fm.use_nodes = True
fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.9, 0.89, 0.87, 1)
bpy.context.active_object.data.materials.append(fm)
s = bpy.data.objects.new("S", bpy.data.lights.new("S", "SUN"))
s.data.energy, s.data.angle = 2.3, 0.2
s.rotation_euler = (0.8, 0.15, -0.35)
sc.collection.objects.link(s)
c = bpy.data.objects.new("C", bpy.data.cameras.new("C"))
c.data.lens = 60
sc.collection.objects.link(c)
sc.camera = c
sc.render.engine = "BLENDER_EEVEE"
sc.render.resolution_x, sc.render.resolution_y = 2200, 620
sc.view_settings.view_transform = "Standard"


def shoot(loc, tgt, n):
    c.location = loc
    c.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(D, n)
    bpy.ops.render.render(write_still=True)


shoot((0, -36, 4.5), (0, 0, 1.95), "lineup_stand.png")
lua = open(os.path.join(REPO, "src", "shared", "CustomerRig.lua"), encoding="utf-8").read()
R = lambda a, ax: Matrix.Rotation(math.radians(a), 4, ax)
for i, cid in enumerate(IDS):
    seg = lua[re.search(r"\t\t" + cid + r" = \{", lua).start():]
    for n, rot in (("LegL", R(-34, "X")), ("LegR", R(34, "X")), ("ArmL", R(27, "X")), ("ArmR", R(-95 if i % 2 else -27, "X")), ("Head", R(-3, "Y"))):
        m = re.search(r"\t" + n + r" = \{ center = Vector3\.new\(([^)]*)\), size = Vector3\.new\([^)]*\), joint = Vector3\.new\(([^)]*)\)", seg)
        cc, jj = ([float(v) for v in m.group(k).split(",")] for k in (1, 2))
        ce, j = Vector((-cc[0], cc[2], cc[1])), Vector((-jj[0], jj[2], jj[1]))
        o = next(x for x in roots[cid].children if x.name == f"{cid}_{n}")
        o.matrix_basis = Matrix.Translation(j) @ rot @ Matrix.Translation(ce - j)
    roots[cid].rotation_euler = (0, 0, math.radians(28))
shoot((0, -36, 6.0), (0, 0, 1.9), "lineup_move.png")
print("[pack] done")
