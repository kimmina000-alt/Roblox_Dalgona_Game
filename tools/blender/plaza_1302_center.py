# 1302 광장 가운데: 정자나무 + 둘레 앉는 자리 (사용자: "광장 가운데 2번 참고해서 구현할 것")
# 참고: 2021 경북매일 "느티나무는 그늘 궁전을 만들고" (kbmaeil.com/article/20210707311002) — 마을 입구 큰 느티나무,
#   굵고 짧은 줄기가 여러 갈래 긴 가지로 벌어지고 잎은 층층이 넓게 퍼짐, 밑동 둘레 낮은 막돌 턱, 그 앞 나무 벤치(쇠 다리)
# "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/plaza_1302_center.py -- <out dir>
# 규칙 (1289·1301과 같음): 1 = 1 스터드, 원점 = 바닥 가운데 = 나무 줄기 가운데, 앞 = Blender -Y (가져오면 -Z)
#   Blender +Y = 북쪽(게시판 (0,805) 쪽) → 둘레 자리는 북쪽 60°를 비움
#   빈 루트 아래 재질마다 자식 메시 하나 (이름 = <glb>_<재질>), 텍스처 없음 (색면, Studio에서 칠함)
import bpy, bmesh, sys, os, math, random, json, mathutils
V3 = mathutils.Vector
OUT = sys.argv[sys.argv.index('--')+1:][0]; os.makedirs(OUT, exist_ok=True)
PAL = {
 'Bark': '#7C6E62', 'BarkDark': '#5E5249', 'Leaf': '#7FA35E', 'LeafDark': '#5E8A4C', 'LeafLight': '#A3C27A',
 'Blossom': '#F4C3D0', 'BlossomDeep': '#E79DB3', 'CherryBark': '#6E4E3E',
 'StoneLight': '#D2C8B6', 'StoneMid': '#B9AE9B', 'StoneDark': '#9F9482', 'Grass': '#8FA86E', 'Soil': '#7A5A40',
 'Wood': '#C77533', 'WoodDark': '#9B5C2A', 'Iron': '#4A4744',
}
def lin(h): h = h.lstrip('#'); return [((int(h[i:i+2], 16)/255)**2.2) for i in (0, 2, 4)]+[1]
MAT = {}
def M(n):
    if n not in MAT:
        m = bpy.data.materials.new(n); m.use_nodes = True; b = m.node_tree.nodes['Principled BSDF']
        b.inputs['Base Color'].default_value = lin(PAL[n]); b.inputs['Roughness'].default_value = 0.85; m.diffuse_color = lin(PAL[n]); MAT[n] = m
    return MAT[n]
GEO = {}
def add(mn, verts, faces):
    v, f = GEO.setdefault(mn, ([], []))
    o = len(v); v.extend(verts); f.extend([tuple(i+o for i in fc) for fc in faces])
def frustum(mn, a, b, ra, rb, seg=8, caps=False, rnd=None, wob=0.0):  # a → b 원뿔대
    ax = (b-a).normalized(); up = V3((0, 0, 1)) if abs(ax.z) < 0.95 else V3((1, 0, 0))
    u = ax.cross(up).normalized(); w = ax.cross(u)
    vs = []
    for p, r in ((a, ra), (b, rb)):
        for i in range(seg):
            t = i/seg*6.2832; k = 1+(rnd.uniform(-wob, wob) if rnd else 0)
            vs.append(p+(u*math.cos(t)+w*math.sin(t))*r*k)
    fs = [(i, (i+1) % seg, seg+(i+1) % seg, seg+i) for i in range(seg)]
    if caps: fs.append(tuple(range(seg-1, -1, -1))); fs.append(tuple(range(seg, 2*seg)))
    add(mn, vs, fs)
def blob(mn, c, r, sz, rnd, sub=1, sx=1.0, sy=1.0):  # 잎 덩어리 (울퉁불퉁 이코스피어)
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1)
    vs = []
    for v in bm.verts:
        k = rnd.uniform(0.85, 1.12); vs.append(c+V3((v.co.x*r*sx*k, v.co.y*r*sy*k, v.co.z*r*sz*k)))
    fs = [tuple(v.index for v in f.verts) for f in bm.faces]; bm.free(); add(mn, vs, fs)
def box(mn, c, s, yaw=0.0, rnd=None, jit=0.0):
    rot = mathutils.Matrix.Rotation(yaw, 3, 'Z'); vs = []
    for dx in (-1, 1):
        for dy in (-1, 1):
            for dz in (-1, 1):
                p = V3((dx*s[0]/2, dy*s[1]/2, dz*s[2]/2))
                if rnd and jit: p += V3((rnd.uniform(-jit, jit), rnd.uniform(-jit, jit), rnd.uniform(-jit, jit)*0.5))
                vs.append(c+rot @ p)
    fs = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    add(mn, vs, fs)
def reset():
    GEO.clear()
    for o in list(bpy.data.objects): bpy.data.objects.remove(o)

# ---------------- 나무 ----------------
def zelkova(seed=1):  # 느티나무: 굵고 짧은 줄기(밑동 벌어짐) → 낮게 6갈래 긴 가지가 옆으로 크게 벌어져 끝이 위로 → 옆으로 넓고 층진 잎 (가지가 군데군데 보임)
    rnd = random.Random(seed)
    H0 = 5.5  # 갈라지는 높이
    frustum('Bark', V3((0, 0, -0.3)), V3((0, 0, 1.4)), 4.0, 2.7, 10, rnd=rnd, wob=0.15)  # 밑동 (뿌리 벌어짐)
    frustum('Bark', V3((0, 0, 1.4)), V3((0, 0, H0)), 2.7, 2.3, 10, rnd=rnd, wob=0.07)
    tips = []; cols = ('Leaf', 'LeafDark', 'LeafLight')
    for i in range(6):
        a = i*1.047+rnd.uniform(-0.3, 0.3); out = rnd.uniform(17, 22); up = rnd.uniform(14, 19)
        p1 = V3((math.cos(a)*out*0.3, math.sin(a)*out*0.3, H0+up*0.35))
        p2 = V3((math.cos(a)*out*0.7, math.sin(a)*out*0.7, H0+up*0.75))
        tip = V3((math.cos(a)*out, math.sin(a)*out, H0+up))
        frustum('Bark', V3((0, 0, H0-0.8)), p1, 1.3, 0.95, 7)
        frustum('Bark', p1, p2, 0.95, 0.6, 6)
        frustum('Bark', p2, tip, 0.6, 0.28, 5)
        for j in range(2):  # 잔가지
            b = a+(1 if j else -1)*rnd.uniform(0.5, 0.9)
            st = p1.lerp(p2, rnd.uniform(0.3, 0.8)); e = st+V3((math.cos(b)*7, math.sin(b)*7, rnd.uniform(3, 6)))
            frustum('BarkDark', st, e, 0.38, 0.14, 5); tips.append(e)
        tips.append(tip)
    # 잎: 가지 끝마다 납작한 덩어리 + 바깥 둘레 아래로 처진 덩어리 + 위 층. 옆으로 넓고(지름 약 50) 높이는 낮게
    for t in tips:
        blob(rnd.choice(cols), t+V3((0, 0, 1.0)), rnd.uniform(6, 7.5), 0.5, rnd, 2)
    for i in range(10):
        a = i*0.628+rnd.uniform(-0.2, 0.2); r = rnd.uniform(19, 24)
        blob(rnd.choice(('Leaf', 'LeafDark')), V3((math.cos(a)*r, math.sin(a)*r, H0+11+rnd.uniform(-1.5, 1.5))), rnd.uniform(5, 6.5), 0.45, rnd, 2)
    for i in range(6):
        a = rnd.random()*6.28; r = rnd.uniform(2, 12)
        blob(rnd.choice(('Leaf', 'LeafLight')), V3((math.cos(a)*r, math.sin(a)*r, H0+21+rnd.uniform(-1, 1.5))), rnd.uniform(6, 8), 0.45, rnd, 2)

def cherry(seed=2):  # 지금 벚나무 느낌 (비교용 3안): 짧은 줄기 + 둥근 분홍 덩어리
    rnd = random.Random(seed)
    frustum('CherryBark', V3((0, 0, -0.3)), V3((0, 0, 8)), 1.7, 1.2, 9, rnd=rnd, wob=0.08)
    tips = []
    for i in range(4):
        a = i*1.57+rnd.uniform(-0.3, 0.3); tip = V3((math.cos(a)*8, math.sin(a)*8, 16))
        frustum('CherryBark', V3((0, 0, 7.5)), tip, 0.8, 0.35, 6); tips.append(tip)
    for t in tips: blob(rnd.choice(('Blossom', 'BlossomDeep')), t+V3((0, 0, 2)), 6.5, 0.7, rnd, 2)
    for i in range(6):
        a = rnd.random()*6.28; r = rnd.uniform(0, 9)
        blob(rnd.choice(('Blossom', 'BlossomDeep')), V3((math.cos(a)*r, math.sin(a)*r, 20+rnd.uniform(-2, 2))), 6.5, 0.7, rnd, 2)

# ---------------- 밑동 둘레 ----------------
def stone_ring(R=8.5, H=1.8, seed=3, gap=None):  # 막돌 쌓은 낮은 둘레 턱 (사진: 밑동 둘레 낮은 돌 턱) + 안쪽 잔디·흙
    rnd = random.Random(seed)
    rows = 3; rh = H/rows
    for k in range(rows):
        n = int(2*math.pi*R/1.7); ph = rnd.random()
        for i in range(n):
            a = (i+ph+0.5*k)/n*6.2832
            L = 2*math.pi*R/n*rnd.uniform(0.92, 1.05)
            box(rnd.choice(('StoneLight', 'StoneMid', 'StoneDark')), V3((math.cos(a)*R, math.sin(a)*R, rh*(k+0.5))),
                (rnd.uniform(0.7, 0.95), L, rh*rnd.uniform(0.85, 1.0)), a, rnd, 0.06)
    # 위 갓돌 (납작하게 한 줄)
    n = int(2*math.pi*R/2.2)
    for i in range(n):
        a = i/n*6.2832
        box("StoneLight", V3((math.cos(a)*R, math.sin(a)*R, H+0.12)), (1.25, 2*math.pi*R/n*0.98, 0.25), a, rnd, 0.03)
    # 안쪽 잔디 (가운데 줄기 자리 비움)
    seg = 24; vs = []; fs = []
    for i in range(seg):
        a = i/seg*6.2832
        vs += [V3((math.cos(a)*(R-0.4), math.sin(a)*(R-0.4), H-0.05)), V3((math.cos(a)*2.6, math.sin(a)*2.6, H+0.1))]
    for i in range(seg):
        j = (i+1) % seg; fs.append((2*i, 2*j, 2*j+1, 2*i+1))
    add('Grass', vs, fs)

def benches(R=13, angles=(-150, -110, -70, -30, 30, 150)):  # 사진처럼 따로 놓인 나무 벤치 (쇠 다리, 등받이), 나무를 등지고 밖을 봄
    rnd = random.Random(4)
    for adeg in angles:
        a = math.radians(adeg)
        c = V3((math.cos(a)*R, math.sin(a)*R, 0)); yaw = a+math.pi/2  # 벤치 긴 쪽 = 원의 접선
        out = V3((math.cos(a), math.sin(a), 0))
        for j in range(3):  # 앉는 판 3장
            box('Wood', c+out*(0.45*(j-1))+V3((0, 0, 1.55)), (5.0, 0.4, 0.15), yaw)
        for j in range(2):  # 등받이 2장 (나무 쪽)
            box('Wood', c-out*0.75+V3((0, 0, 2.2+0.5*j)), (5.0, 0.12, 0.35), yaw)
        for sx in (-2.1, 2.1):  # 쇠 다리
            side = V3((math.cos(yaw), math.sin(yaw), 0))*sx
            box('Iron', c+side+V3((0, 0, 0.75)), (0.15, 1.5, 1.5), yaw)
            box('Iron', c+side-out*0.75+V3((0, 0, 2.2)), (0.12, 0.12, 1.4), yaw)

def ring_bench(R=10.6, gap=60, H=1.6):  # 둘레 원형 나무 의자: 돌 턱 바깥에 붙은 판 의자, 북쪽(+Y) gap° 비움
    rnd = random.Random(5)
    a0 = math.radians(90+gap/2); a1 = math.radians(90-gap/2+360)
    n = 28
    for i in range(n):
        t0 = a0+(a1-a0)*i/n; t1 = a0+(a1-a0)*(i+1)/n
        for (r0, r1) in ((R, R+0.55), (R+0.62, R+1.17), (R+1.24, R+1.8)):  # 판 3줄
            vs = []
            for (r, t) in ((r0, t0), (r1, t0), (r1, t1), (r0, t1)):
                vs.append(V3((math.cos(t)*r, math.sin(t)*r, H)))
            vs += [v+V3((0, 0, -0.15)) for v in vs]
            add('Wood', vs, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)])
        if i % 4 == 0:  # 받침 (나무 다리)
            tm = (t0+t1)/2; c = V3((math.cos(tm)*(R+1.4), math.sin(tm)*(R+1.4), H/2-0.08))
            box('WoodDark', c, (0.5, 0.5, H-0.15), tm)

REPORT = []
def export(name, note=''):
    root = bpy.data.objects.new(name, None); bpy.context.scene.collection.objects.link(root)
    tris = 0; kids = []
    for mn, (v, f) in GEO.items():
        me = bpy.data.meshes.new(name+'_'+mn); me.from_pydata([tuple(p) for p in v], [], f); me.validate(); me.update()
        o = bpy.data.objects.new(name+'_'+mn, me); bpy.context.scene.collection.objects.link(o)
        o.data.materials.append(M(mn)); o.parent = root; kids.append(o)
        for p in o.data.polygons: p.use_smooth = mn.startswith('Leaf') or mn.startswith('Blossom')
        o.data.calc_loop_triangles(); tris += len(o.data.loop_triangles)
    bpy.ops.object.select_all(action='DESELECT'); root.select_set(True)
    for k in kids: k.select_set(True)
    path = os.path.join(OUT, name+'.glb')
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=True, export_yup=True, export_materials='EXPORT')
    vs = [p for v, f in GEO.values() for p in v]
    REPORT.append({'name': name, 'tris': tris, 'parts': sorted(GEO), 'min': [round(min(p[i] for p in vs), 3) for i in range(3)],
                   'max': [round(max(p[i] for p in vs), 3) for i in range(3)], 'note': note})
    print('EXPORT', name, tris); GEO.clear()

reset(); zelkova(); export('PZ02_Zelkova', '느티나무 정자나무, 원점 = 줄기 가운데 바닥')
reset(); cherry(); export('PZ02_Cherry', '비교용 벚나무 (3안)')
reset(); stone_ring(R=10); export('PZ02_StoneRing', '막돌 둘레 턱 반지름 10 높이 1.8 + 안쪽 잔디')
reset(); stone_ring(R=10, H=1.4, seed=6); export('PZ02_StoneRingLow', '2·3안용 낮은 턱 반지름 10 높이 1.4 (둘레 의자 안쪽)')
reset(); benches(); export('PZ02_Benches', '사진처럼 따로 놓인 나무 벤치 6, 반지름 13, 북쪽 비움')
reset(); ring_bench(); export('PZ02_RingBench', '둘레 원형 나무 의자 반지름 10.6~12.4, 북쪽 60° 비움')
json.dump(REPORT, open(os.path.join(OUT, '_report_1302.json'), 'w'), ensure_ascii=False, indent=1)
