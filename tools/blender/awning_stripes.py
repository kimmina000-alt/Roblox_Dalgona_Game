# 가게 1층 차양 줄무늬 (2026-11-29 사용자 "차양을 지금 색 + 아이보리로 번갈아 칠하기").
# store-1.glb의 "1-1 차양"(한 덩어리 메시)을 물결 한 칸씩 나눠 짝수 칸 = Awning_A(지금 색), 홀수 칸 = Awning_B(아이보리) 두 물체로 내보냄.
# 좌표는 원본 그대로 (Studio에서 예전 차양 자리에 맞춰 놓음).
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/awning_stripes.py -- <store-1.glb> <출력 glb>
import sys

import bmesh
import bpy

argv = sys.argv[sys.argv.index("--") + 1:]
src, dst = argv[0], argv[1]

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
aw = next(o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith("1-1") and "차양" in o.name)
for o in list(bpy.data.objects):
    if o is not aw:
        bpy.data.objects.remove(o, do_unlink=True)

me = aw.data
bm = bmesh.new()
bm.from_mesh(me)
# 물결 끝(가장 낮은 점)들의 x = 칸 가운데. 차양 앞쪽 끝 아래선에 있는 점들
ys = [v.co.y for v in bm.verts]
zs = [v.co.z for v in bm.verts]
# glTF 가져오기: 위 = +Z
low = min(zs)
tips = sorted({round(v.co.x, 3) for v in bm.verts if v.co.z < low + 0.05})
# 같은 끝이 두 점(두께)일 수 있어 가까운 것 합침
merged = []
for x in tips:
    if merged and abs(x - merged[-1][-1]) < 0.3:
        merged[-1].append(x)
    else:
        merged.append([x])
centers = [sum(g) / len(g) for g in merged]
print("scallops", len(centers), [round(c, 2) for c in centers])

def idx(x):
    best, bi = 1e9, 0
    for i, c in enumerate(centers):
        if abs(x - c) < best:
            best, bi = abs(x - c), i
    return bi

odd = [f for f in bm.faces if idx(f.calc_center_median().x) % 2 == 1]
even = [f for f in bm.faces if idx(f.calc_center_median().x) % 2 == 0]
print("faces even", len(even), "odd", len(odd))

def make(name, keep):
    b2 = bm.copy()
    keepset = {f.index for f in keep}
    b2.faces.ensure_lookup_table()
    bmesh.ops.delete(b2, geom=[f for f in b2.faces if f.index not in keepset], context="FACES")
    m2 = bpy.data.meshes.new(name)
    b2.to_mesh(m2)
    b2.free()
    o = bpy.data.objects.new(name, m2)
    o.matrix_world = aw.matrix_world.copy()
    bpy.context.scene.collection.objects.link(o)
    return o

bm.faces.ensure_lookup_table()
make("Awning_A", even)
make("Awning_B", odd)
bpy.data.objects.remove(aw, do_unlink=True)
bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_apply=True)
print("saved", dst)
