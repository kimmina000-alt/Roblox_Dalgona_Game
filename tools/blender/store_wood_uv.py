# 가게(1202 store.blend) 나무 면 UV를 한 크기·같은 방향 결로 다시 펴고, 이어지는 판자 그림으로 바꿔 새 glb로 내보낸다.
# 원본 blend는 저장하지 않는다 (읽기만, 결과는 copy로 따로 저장).
# 실행:
#   "D:\Blender 5.2\blender.exe" -b --factory-startup "<1202 store.blend>" -P tools/blender/store_wood_uv.py -- <wood_tile.png> <out.glb> [out.blend]
# wood_tile.png = 원래 판자 그림(7e3cdbd5...png) 안쪽 판자 8장만 잘라 위아래를 섞어 이어지게 한 그림.
import bpy, bmesh, sys
from mathutils import Vector

argv = sys.argv[sys.argv.index('--') + 1:]
TILE_PNG, OUT_GLB = argv[0], argv[1]
OUT_BLEND = argv[2] if len(argv) > 2 else None

TILE = 1.6      # 그림 한 장(판자 8장)이 덮는 길이 (Blender 단위) → 판자 한 장 폭 0.2 (기둥 굵기와 같음)
BEAM_H = 0.35   # 세로 면 높이가 이보다 낮고 가로가 2배 넘게 길면 가로대로 보고 결을 가로로
WOOD = 'wood'   # 판자 그림을 쓰는 재질 (다른 wood.0xx 재질은 그림이 달라 그대로 둠)

mat = bpy.data.materials[WOOD]
img = bpy.data.images.load(TILE_PNG)
img.name = 'wood_tile'
for n in mat.node_tree.nodes:
    if n.bl_idname == 'ShaderNodeTexImage':
        n.image = img
        n.extension = 'REPEAT'


def axes_for(n, ext, obj_ext):
    """(u축, v축) 세계 축 번호. v = 결(판자 길이) 방향."""
    ax = max(range(3), key=lambda i: abs(n[i]))
    if ax == 2:  # 윗면·아랫면: 면(비슷하면 물체)의 긴 가로 방향으로 결
        la, lb = ext[0], ext[1]
        if abs(la - lb) < 1e-3:
            la, lb = obj_ext[0], obj_ext[1]
        return (1, 0) if la >= lb else (0, 1)
    h = 1 if ax == 0 else 0  # 세로 면의 가로 축
    if ext[2] < BEAM_H and ext[h] > 2 * ext[2]:
        return 2, h          # 가로대: 결이 가로
    return h, 2              # 보통 세로 면: 세로 결


count = 0
for o in bpy.data.objects:
    if o.type != 'MESH' or not o.data.materials:
        continue
    idx = {i for i, m in enumerate(o.data.materials) if m and m.name == WOOD}
    if not idx:
        continue
    me = o.data
    if me.users > 1:
        o.data = me = me.copy()
    bm = bmesh.new()
    bm.from_mesh(me)
    uv = bm.loops.layers.uv.active or bm.loops.layers.uv.new('UVMap')
    M = o.matrix_world
    N3 = M.to_3x3().inverted().transposed()
    wp = [M @ v.co for v in bm.verts]
    obj_ext = [max(p[i] for p in wp) - min(p[i] for p in wp) for i in range(3)]
    for f in bm.faces:
        if f.material_index not in idx:
            continue
        n = (N3 @ f.normal).normalized()
        ps = [M @ l.vert.co for l in f.loops]
        ext = [max(p[i] for p in ps) - min(p[i] for p in ps) for i in range(3)]
        ua, va = axes_for(n, ext, obj_ext)
        # 세로 면은 바깥에서 봤을 때 가로(u 또는 v) 방향이 오른쪽으로 늘게 해 그림이 뒤집히지 않게
        su = sv = 1.0
        ax = max(range(3), key=lambda i: abs(n[i]))
        if ax != 2:
            right = Vector((0, 0, 1)).cross(Vector((n[0], n[1], 0)))
            h = 1 if ax == 0 else 0
            s = 1.0 if right[h] >= 0 else -1.0
            if ua == h:
                su = s
            else:
                sv = s
        for l in f.loops:
            p = M @ l.vert.co
            l[uv].uv = (su * p[ua] / TILE, sv * p[va] / TILE)
        count += 1
    bm.to_mesh(me)
    bm.free()
print('REUV faces', count)

if OUT_BLEND:
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND, copy=True)
bpy.ops.export_scene.gltf(filepath=OUT_GLB, export_format='GLB', use_selection=False,
                          export_apply=True, export_yup=True)
print('EXPORTED', OUT_GLB)
