# 손 작업대 ㅁ자 테이블 B (1252 사용자: "연탄 화로 업그레이드한 버전(가스 버너) 놓는 ㅁ자 테이블").
# 지금 ㄷ자 테이블(WorkstationTemplate.HandTable, 메시 rbxassetid://83682098303433)과 같은 크기·윗판 모서리 깎기·다리 8개,
# 다만 윗판이 처음부터 통짜라 화로 홈이 없음 (예전엔 홈을 TableTopMid 판으로 메워서 경계선이 보였음).
# 좌표: Roblox 메시 공간 값(16 × 3.48 × 10.2 HandTable의 메시 크기 ±2.3416 × ±0.8204 × ±1.576)으로 적고
# Blender (x, y, z) = (-X, Z, Y)로 넣음 → glb를 Roblox로 가져오면 (X, Y, Z) 그대로 (CLAUDE.md: Blender (x,y,z) → 모델 (-x, z, y)).
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/table_b.py -- <저장 폴더>
import bpy, bmesh, sys, os

out_dir = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "."
os.makedirs(out_dir, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)

def to_bl(X, Y, Z):
    return (-X, Z, Y)

def box(name, x0, x1, y0, y1, z0, z1, bevel, vertical_only):
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    vs = {}
    for i, X in enumerate((x0, x1)):
        for j, Y in enumerate((y0, y1)):
            for k, Z in enumerate((z0, z1)):
                vs[(i, j, k)] = bm.verts.new(to_bl(X, Y, Z))
    F = [((0,0,0),(1,0,0),(1,1,0),(0,1,0)), ((0,0,1),(0,1,1),(1,1,1),(1,0,1)),
         ((0,0,0),(0,1,0),(0,1,1),(0,0,1)), ((1,0,0),(1,0,1),(1,1,1),(1,1,0)),
         ((0,0,0),(0,0,1),(1,0,1),(1,0,0)), ((0,1,0),(1,1,0),(1,1,1),(0,1,1))]
    for f in F:
        bm.faces.new([vs[v] for v in f])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if vertical_only:
        # Roblox Y(위) = Blender z → 세로 모서리 = Blender z 방향
        edges = [e for e in bm.edges if abs(e.verts[0].co.z - e.verts[1].co.z) > 1e-4]
    else:
        edges = list(bm.edges)
    bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, affect="EDGES", profile=0.5)
    bm.to_mesh(me)
    bm.free()
    return me

parts = []
# 윗판 (통짜 ㅁ), 모서리 0.06 깎기 = ㄷ자 테이블과 같음
parts.append(box("Top", -2.3416, 2.3417, 0.456, 0.8204, -1.576, 1.576, 0.06, False))
LEGS = [
    (1.9127, 2.2484, -1.4741, -1.1383), (-2.2536, -1.9178, -1.4741, -1.1383),
    (1.9127, 2.2484, 1.1632, 1.4990), (-2.2536, -1.9178, 1.1632, 1.4990),
    (0.8636, 1.1994, 1.1632, 1.4990), (-1.2251, -0.8893, 1.1632, 1.4990),
    (0.8636, 1.1994, -0.3461, -0.0103), (-1.2251, -0.8893, -0.3461, -0.0103),
]
for i, (x0, x1, z0, z1) in enumerate(LEGS):
    parts.append(box("Leg%d" % i, x0, x1, -0.8204, 0.456, z0, z1, 0.0546, True))

mat = bpy.data.materials.new("wood")
mat.diffuse_color = (0.455, 0.337, 0.243, 1)
objs = []
for me in parts:
    me.materials.append(mat)
    o = bpy.data.objects.new(me.name, me)
    bpy.context.scene.collection.objects.link(o)
    objs.append(o)
bpy.ops.object.select_all(action="DESELECT")
for o in objs:
    o.select_set(True)
bpy.context.view_layer.objects.active = objs[0]
bpy.ops.object.join()
tb = bpy.context.view_layer.objects.active
tb.name = "HandTableB"
tb.data.name = "HandTableB"
# 평평한 면 그대로 (모서리 깎은 면이 둥글게 번지지 않게)
for p in tb.data.polygons:
    p.use_smooth = False
# UV: 상자 펼치기 (Roblox WoodPlanks 재질을 쓰므로 그림 좌표는 안 쓰지만 가져오기 경고 없게)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.cube_project(cube_size=2.0)
bpy.ops.object.mode_set(mode="OBJECT")
mn = [min(v.co[i] for v in tb.data.vertices) for i in range(3)]
mx = [max(v.co[i] for v in tb.data.vertices) for i in range(3)]
print("TABLEB verts", len(tb.data.vertices), "tris", sum(len(p.vertices) - 2 for p in tb.data.polygons), "bl min", [round(v, 4) for v in mn], "max", [round(v, 4) for v in mx])
path = os.path.join(out_dir, "dalgona_table_b.glb")
bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True)
print("TABLEB saved", path)
