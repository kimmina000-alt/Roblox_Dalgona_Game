# 4단계 둥근 유리 진열장(1202 store.blend의 Cube.042, 메시 Cube.043)에서 가게 안쪽(+Y, Roblox +Z) 유리 면만 지우고
# 그 물체만 glb로 내보낸다. 원본 blend는 저장하지 않는다.
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup "<1202 store.blend>" -P tools/blender/case_open_back.py -- <out.glb>
import bpy, bmesh, sys
out = sys.argv[sys.argv.index('--') + 1]
o = bpy.data.objects['Cube.042']
me = o.data
N3 = o.matrix_world.to_3x3().inverted().transposed()
glass = [i for i, m in enumerate(me.materials) if m and m.name == 'glass']
bm = bmesh.new(); bm.from_mesh(me)
kill = [f for f in bm.faces if f.material_index in glass and (N3 @ f.normal).normalized().y > 0.9]
print('OPEN removed faces', len(kill))
bmesh.ops.delete(bm, geom=kill, context='FACES_ONLY')
bm.to_mesh(me); bm.free()
for x in bpy.data.objects:
    x.select_set(x == o)
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_apply=True, export_yup=True)
print('OPEN exported', out)
