# 1248 GasBurner 손잡이 나누기 (PM: 새 버너 Knob(=Cylinder2)이 회색 연결부였음, 빨간 손잡이 머리는 몸체 메시에 붙어 있음)
# 가게 glb(1206 store.glb)에서 버너만 꺼내 부품을 나눠 저장 (부품마다 재질 1개 → Roblox가 더 나누지 않음):
#   Body      = 빨간 몸체 (버너몸체 재질, 손잡이 머리 뺌)
#   Knob      = 빨간 손잡이 머리만 (줄기 방향이 가장 얇은 납작한 원판 → 클라 Station이 그 축으로 돌림)
#   KnobStem  = 회색 줄기 (둥근 기둥이라 안 돌아도 같아 보임)
#   Connector = 캔과 몸체를 잇는 회색 연결부
#   Bowl      = 그릇 (Cylinder.005), Can = 부탄 캔 (Cylinder.010, 썬연료 라벨)
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/burner_split.py -- "<레퍼런스/1206 store.glb>" "<저장할 glb>"
import bpy, sys
argv = sys.argv[sys.argv.index("--") + 1:]
src, out = argv[0], argv[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
keep = {"Cylinder", "Cylinder.005", "Cylinder.010"}
for ob in list(bpy.data.objects):
    if ob.name not in keep:
        bpy.data.objects.remove(ob, do_unlink=True)
bowl, can = bpy.data.objects["Cylinder.005"], bpy.data.objects["Cylinder.010"]
bowl.name, can.name = "Bowl", "Can"

def only(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o

# 몸체 메시를 낱조각으로
body = bpy.data.objects["Cylinder"]
only(body)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.separate(type="LOOSE")
bpy.ops.object.mode_set(mode="OBJECT")
pieces = [o for o in bpy.data.objects if o.name.startswith("Cylinder")]
groups = {"Body": [], "Knob": [], "KnobStem": [], "Connector": []}
for o in pieces:
    ws = [o.matrix_world @ v.co for v in o.data.vertices]
    maxx = max(v.x for v in ws)
    maxy = max(v.y for v in ws)
    mi = o.data.polygons[0].material_index if o.data.polygons else 0
    mat = o.data.materials[mi].name if o.data.materials else ""
    if mat == "metal":
        g = "KnobStem" if maxy < -0.03 else "Connector"
    else:
        g = "Knob" if maxx < -4.0 else "Body"
    groups[g].append((o, mat))
for name, lst in groups.items():
    objs = [o for o, _ in lst]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name, o.data.name = name, name
    # 쓰는 재질 하나만 남김
    want = lst[0][1]
    mat = bpy.data.materials[want]
    o.data.materials.clear()
    o.data.materials.append(mat)
    for p in o.data.polygons:
        p.material_index = 0
for o in bpy.data.objects:
    only(o)
    bpy.ops.object.origin_set(type="ORIGIN_GEOMETRY", center="BOUNDS")
    print("PART", o.name, "mats", [m.name for m in o.data.materials], "dims", tuple(round(a, 4) for a in o.dimensions), "loc", tuple(round(a, 4) for a in o.location), "verts", len(o.data.vertices))
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=False)
print("saved", out)
