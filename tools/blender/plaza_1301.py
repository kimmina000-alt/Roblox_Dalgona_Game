# 1301 광장 ① 흙 마당 장터: 네모 시멘트 화단 2가지 + 흙 마당 판 + 블록 그림 견본
# "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/plaza_1301.py -- <out dir>
#   (먼저 python tools/blender/plaza_1301_tex.py <out dir> 로 dirt_1301.png · block_1301.png)
# 규칙 (1289와 같음): 1 = 1 스터드, 원점 = 바닥 가운데, 앞 = Blender -Y (가져오면 앞 -Z)
#   빈 루트 아래 재질마다 자식 메시 하나 (이름 = <glb>_<재질>) → Studio에서 MeshPart 색을 칠함
#   흙 마당·블록 견본만 그림이 들어 있음 (가져오면 TextureID). 블록 견본의 그림 id는 Studio에서 길 Part의 Texture로 씀
import bpy, sys, os, math, random, json
OUT = sys.argv[sys.argv.index('--')+1:][0]
os.makedirs(OUT, exist_ok=True)
PAL = {  # 넓은 면 바랜 색, 꽃은 중간 채도 (DESIGN_CONCEPT 7장 7번)
 'Cement': '#C9C4BA', 'CementCap': '#DAD5CB', 'Soil': '#6B4A33', 'Leaf': '#7FA56A', 'LeafDark': '#5F8A55',
 'Salvia': '#D9534A', 'Cockscomb': '#B5456F', 'Balsam': '#EE93B3', 'Yellow': '#E8B84A', 'Coral': '#E57E6A', 'White': '#FFF4E0',
 'Dirt': '#FFFFFF', 'Block': '#FFFFFF',
}
TEX = {'Dirt': 'dirt_1301.png', 'Block': 'block_1301.png'}
def lin(h): h = h.lstrip('#'); return [((int(h[i:i+2], 16)/255)**2.2) for i in (0, 2, 4)]+[1]
MAT = {}
def M(name):
    if name not in MAT:
        m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = nt.nodes['Principled BSDF']
        b.inputs['Base Color'].default_value = lin(PAL[name]); b.inputs['Roughness'].default_value = 0.9
        if name in TEX:
            t = nt.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(os.path.join(OUT, TEX[name]))
            nt.links.new(t.outputs['Color'], b.inputs['Base Color'])
        MAT[name] = m
    return MAT[name]
PARTS = []
def reg(o, mn):
    o.data.materials.clear(); o.data.materials.append(M(mn)); PARTS.append((o, mn)); return o
def box(sx, sy, sz, loc, mn, rz=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc); o = bpy.context.object; o.scale = (sx, sy, sz)
    o.rotation_euler.z = rz; bpy.ops.object.transform_apply(location=False, rotation=True, scale=True); return reg(o, mn)
def cone(r, h, loc, mn, v=6, r2=0.0, rz=0.0):
    bpy.ops.mesh.primitive_cone_add(vertices=v, radius1=r, radius2=r2, depth=h, location=loc); o = bpy.context.object
    o.rotation_euler.z = rz; bpy.ops.object.transform_apply(rotation=True); return reg(o, mn)
def ball(r, loc, mn, sz=1.0, seg=6, ring=4, sx=1.0, sy=1.0):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=ring, radius=r, location=loc); o = bpy.context.object
    o.scale = (sx, sy, sz); bpy.ops.object.transform_apply(scale=True); return reg(o, mn)
def reset():
    PARTS.clear()
    for o in list(bpy.data.objects): bpy.data.objects.remove(o)

# ---- 꽃 (한 포기 삼각형 약 30~60). 모양 근거 (2026-12-12 조사, 링크는 커밋 메시지·PM 보고):
#   샐비어(깨꽃): 빨간 통꽃이 꽃대에 빽빽이 돌려나 뭉툭한 이삭, 잎은 마주나는 둥근 달걀꼴, 키 30~60cm
#   맨드라미: 얇게 물결치는 닭볏 꽃(뇌처럼 주름), 잎은 어긋나는 긴 타원, 키 15~60cm
#   봉숭아: 키 60cm 안팎으로 가장 큼, 잎겨드랑이에서 꽃 2~3송이가 아래로 늘어져 핌 (분홍·빨강·흰)
#   채송화: 땅에 낮게 깔림, 원통 다육 잎, 장미 같은 꽃 (분홍·빨강·노랑·흰)
#   1 스터드 = 0.28 m 이지만 게임 그림체라 조금 크게 (K)
K = 1.3
def leaf(x, y, z, a, L, mn):  # 납작한 긴 타원 잎 하나 (a = 향하는 쪽)
    ball(L/2, (x+math.cos(a)*L*0.45, y+math.sin(a)*L*0.45, z), mn, 0.12/(L/2)*0.5, 4, 3, 1.0, 0.36)
    o = bpy.context.object
    import mathutils
    o.data.transform(mathutils.Matrix.Translation((-(x+math.cos(a)*L*0.45), -(y+math.sin(a)*L*0.45), -z)))
    o.data.transform(mathutils.Matrix.Rotation(a, 4, 'Z'))
    o.data.transform(mathutils.Matrix.Translation((x+math.cos(a)*L*0.45, y+math.sin(a)*L*0.45, z)))
def salvia(x, y, z, rnd):  # 샐비어: 둥근 잎 덤불 + 빨간 뭉툭한 이삭 3
    ball(0.34*K, (x, y, z+0.3*K), 'Leaf', 0.85, 5, 3)
    for i in range(3):
        a = i*2.1 + rnd.random()*0.5; d = 0.14*K
        h = (0.55+rnd.uniform(-0.05, 0.1))*K
        cone(0.12*K, h, (x+math.cos(a)*d, y+math.sin(a)*d, z+0.55*K+h/2), 'Salvia', 4, 0.07*K, rnd.random()*6)
def cockscomb(x, y, z, rnd):  # 맨드라미: 줄기 + 긴 잎 2 + 얇고 넓은 물결 볏 (앞뒤로 얇게)
    cone(0.06*K, 0.6*K, (x, y, z+0.3*K), 'LeafDark', 4, 0.05*K)
    for i in range(2):
        leaf(x, y, z+0.28*K, i*math.pi + rnd.uniform(-0.4, 0.4), 0.55*K, 'LeafDark')
    w = (0.42+rnd.uniform(-0.04, 0.06))*K
    ball(w, (x, y, z+0.78*K), 'Cockscomb', 0.62, 5, 4, 1.0, 0.42)
def balsam(x, y, z, rnd):  # 봉숭아: 곧은 원뿔꼴 잎 무더기 (키 가장 큼) + 잎 사이 늘어진 분홍 꽃 4
    cone(0.36*K, 1.5*K, (x, y, z+0.75*K), 'Leaf', 5, 0.1*K, rnd.random()*6)
    for i in range(3):
        a = i*2.2 + rnd.random()*0.6; hz = (0.5+0.3*i)*K; rr = (0.3-0.05*i)*K
        ball(0.14*K, (x+math.cos(a)*rr, y+math.sin(a)*rr, z+hz), 'Balsam', 1.25, 4, 3)
def mossrose(x, y, z, rnd, cols):  # 채송화: 낮게 깔린 잎 매트 + 위를 보는 꽃 3
    ball(0.48*K, (x, y, z+0.08*K), 'LeafDark', 0.35, 5, 3)
    for i in range(3):
        a = i*2.1 + rnd.random()*0.7; d = (0.22+0.12*rnd.random())*K
        ball(0.2*K, (x+math.cos(a)*d, y+math.sin(a)*d, z+0.2*K), cols[(i+int(x*3)) % len(cols)], 0.45, 5, 3)

def planter(W, D, seed):  # 네모 시멘트 턱 화단: 바깥 W×D, 높이 1.4, 벽 두께 0.45, 위 턱 0.15
    rnd = random.Random(seed)
    H, T = 1.4, 0.45
    box(W, T, H, (0, -D/2+T/2, H/2), 'Cement'); box(W, T, H, (0, D/2-T/2, H/2), 'Cement')
    box(T, D-2*T, H, (-W/2+T/2, 0, H/2), 'Cement'); box(T, D-2*T, H, (W/2-T/2, 0, H/2), 'Cement')
    L = 0.06  # 위 턱: 살짝 밖으로
    box(W+2*L, T+2*L, 0.15, (0, -D/2+T/2, H+0.075), 'CementCap'); box(W+2*L, T+2*L, 0.15, (0, D/2-T/2, H+0.075), 'CementCap')
    box(T+2*L, D-2*T-2*L, 0.15, (-W/2+T/2, 0, H+0.075), 'CementCap'); box(T+2*L, D-2*T-2*L, 0.15, (W/2-T/2, 0, H+0.075), 'CementCap')
    zs = H-0.05
    box(W-2*T, D-2*T, 0.1, (0, 0, zs-0.05), 'Soil')
    # 줄 맞춰 심기: 뒤(+Y)부터 키 순서 봉숭아 → 샐비어 → 맨드라미 → 앞 채송화
    inW, inD = W-2*T-0.6, D-2*T-0.5
    rows = [balsam, salvia, cockscomb, mossrose]
    n = max(4, int(inW/1.8))
    for ri, f in enumerate(rows):
        y = inD/2 - ri*inD/(len(rows)-1)
        # 줄마다 낮은 잎 둔덕 (흙 사이가 덜 비어 보이게)
        r = inW/2+0.2
        ball(r, (0, y, zs+0.05), 'LeafDark' if ri % 2 else 'Leaf', 0.32/r, 8, 4, 1.0, 0.6/r)
        for i in range(n):
            x = -inW/2 + (i+0.5)*inW/n + rnd.uniform(-0.08, 0.08)
            if f is mossrose: f(x, y, zs, rnd, ['Yellow', 'Salvia', 'White', 'Balsam'])
            else: f(x, y+rnd.uniform(-0.06, 0.06), zs, rnd)

def yard(R, seg=96):  # 흙 마당 판 (두께 0.1, 가장자리 살짝 울퉁불퉁), 그림 16 스터드마다 반복
    import bmesh
    rnd = random.Random(62)
    me = bpy.data.meshes.new('yard'); bm = bmesh.new(); uv = bm.loops.layers.uv.new()
    rr = [R + 0.5*math.sin(i*0.9) + rnd.uniform(-0.3, 0.3) for i in range(seg)]
    top = [bm.verts.new((rr[i]*math.cos(2*math.pi*i/seg), rr[i]*math.sin(2*math.pi*i/seg), 0.1)) for i in range(seg)]
    bot = [bm.verts.new((v.co.x, v.co.y, 0.0)) for v in top]
    c = bm.verts.new((0, 0, 0.1))
    for i in range(seg):
        j = (i+1) % seg
        f = bm.faces.new((c, top[i], top[j]))
        s = bm.faces.new((top[j], top[i], bot[i], bot[j]))
        for ff in (f, s):
            for l in ff.loops: l[uv].uv = (l.vert.co.x/16, l.vert.co.y/16)
    bm.normal_update(); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new('yard', me); bpy.context.scene.collection.objects.link(o); return reg(o, 'Dirt')

def swatch():  # 블록 그림 견본: 8×8 판 하나 (그림 1장 = 8 스터드)
    bpy.ops.mesh.primitive_plane_add(size=8, location=(0, 0, 0.02)); o = bpy.context.object
    return reg(o, 'Block')

REPORT = []
def export(name, note=''):
    groups = {}
    for o, mn in PARTS: groups.setdefault(mn, []).append(o)
    root = bpy.data.objects.new(name, None); bpy.context.scene.collection.objects.link(root)
    tris = 0; kids = []
    for mn, objs in groups.items():
        bpy.ops.object.select_all(action='DESELECT')
        for o in objs: o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        if len(objs) > 1: bpy.ops.object.join()
        o = bpy.context.view_layer.objects.active; o.name = name+'_'+mn; o.data.name = o.name
        (bpy.ops.object.shade_flat if mn.startswith('Cement') or mn in ('Soil', 'Dirt', 'Block') else bpy.ops.object.shade_smooth)(); o.parent = root; kids.append(o)
        o.data.calc_loop_triangles(); tris += len(o.data.loop_triangles)
    vs = [k.matrix_world @ v.co for k in kids for v in k.data.vertices]
    mn_ = [min(v[i] for v in vs) for i in range(3)]; mx_ = [max(v[i] for v in vs) for i in range(3)]
    bpy.ops.object.select_all(action='DESELECT'); root.select_set(True)
    for k in kids: k.select_set(True)
    path = os.path.join(OUT, name+'.glb')
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=True, export_yup=True, export_materials='EXPORT')
    REPORT.append({'name': name, 'tris': tris, 'parts': sorted(groups), 'size_xyz_blender': [round(mx_[i]-mn_[i], 2) for i in range(3)],
                   'min_z': round(mn_[2], 3), 'center_xy': [round((mx_[0]+mn_[0])/2, 3), round((mx_[1]+mn_[1])/2, 3)],
                   'bytes': os.path.getsize(path), 'note': note})
    print('EXPORT', name, tris)

reset(); planter(14, 7, 1); export('PZ01_PlanterL', '북쪽 가게 옆 (±64,849) 14×7')
reset(); planter(12, 6, 2); export('PZ01_PlanterS', '남쪽 길가 (±26,707) 12×6')
reset(); yard(62); export('PZ01_Yard', '흙 마당 반지름 62, 나무 (0,790) 가운데')
reset(); swatch(); export('PZ01_BlockSwatch', '블록 길 그림 견본 (Studio에서 그림 id만 씀)')
json.dump(REPORT, open(os.path.join(OUT, '_report.json'), 'w'), ensure_ascii=False, indent=1)
