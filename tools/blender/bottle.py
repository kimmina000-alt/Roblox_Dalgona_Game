"""가구 상점 유리병(뚜껑 있는 사탕 병) 한 개 → dalgona_bottle.glb

예전 glb는 store 1128 bottles5에서 떼어 내며 옆면 삼각형이 절반 빠져 Roblox에서 깨져 보였다.
같은 크기(0.94 x 1.46)로 닫힌 회전체를 새로 만든다. 기준점 = 바닥 가운데.

실행: "D:\\Blender 5.2\\blender.exe" -b --factory-startup -P tools/blender/bottle.py -- <레퍼런스/bottle>
"""
import bpy, bmesh, math, sys, os

out = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "."
SEG = 16
# (반지름, 높이): 바닥 → 몸통 → 어깨 → 목 → 뚜껑
PROF = [
    (0.0, 0.0), (0.44, 0.0), (0.475, 0.1), (0.475, 1.05), (0.44, 1.15), (0.44, 1.2),
    (0.472, 1.2), (0.472, 1.45), (0.0, 1.45),
]

bpy.ops.wm.read_factory_settings(use_empty=True)
bm = bmesh.new()
rings = []
for r, z in PROF:
    if r == 0:
        rings.append([bm.verts.new((0, 0, z))])
    else:
        rings.append([bm.verts.new((math.cos(2 * math.pi * k / SEG) * r, math.sin(2 * math.pi * k / SEG) * r, z)) for k in range(SEG)])
for A, B in zip(rings, rings[1:]):
    for k in range(SEG):
        k2 = (k + 1) % SEG
        if len(A) == 1:
            bm.faces.new((A[0], B[k2], B[k]))
        elif len(B) == 1:
            bm.faces.new((A[k], A[k2], B[0]))
        else:
            bm.faces.new((A[k], A[k2], B[k2], B[k]))
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bmesh.ops.triangulate(bm, faces=bm.faces)

me = bpy.data.meshes.new("DecorBottle")
bm.to_mesh(me)
bm.free()
# 옆면은 부드럽게, 바닥·뚜껑 같은 평면은 각지게
for p in me.polygons:
    p.use_smooth = abs(p.normal.z) < 0.9
ob = bpy.data.objects.new("DecorBottle", me)
bpy.context.scene.collection.objects.link(ob)
mat = bpy.data.materials.new("Glass")
mat.use_nodes = True
mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.45, 0.7, 0.55, 1)
me.materials.append(mat)

os.makedirs(out, exist_ok=True)
path = os.path.join(out, "dalgona_bottle.glb")
bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True)
print("WROTE", path, len(me.vertices), "verts", len(me.polygons), "tris")
