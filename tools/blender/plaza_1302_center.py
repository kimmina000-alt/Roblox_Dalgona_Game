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
 'Bark': '#9C8775', 'BarkDark': '#7A6858', 'Leaf': '#7FA35E', 'LeafDark': '#5E8A4C', 'LeafLight': '#A3C27A',
 'Blossom': '#F4C3D0', 'BlossomDeep': '#E79DB3', 'CherryBark': '#6E4E3E',
 'StoneLight': '#D2C8B6', 'StoneMid': '#B9AE9B', 'StoneDark': '#9F9482', 'Grass': '#8FA86E', 'Soil': '#7A5A40',
 'Wood': '#C77533', 'WoodDark': '#9B5C2A', 'Iron': '#4A4744', 'Mortar': '#5E574D',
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


# ================= v2 (사용자 "블렌더로 만들어", 1안을 실제로 들어갈 모델로) =================
def frame(t):
    t = t.normalized(); up = V3((0, 0, 1)) if abs(t.z) < 0.95 else V3((1, 0, 0))
    u = t.cross(up).normalized(); return u, t.cross(u)
def loft(mn, pts, radii, sides, rnd, lobes=None, wob=0.05, cap=False, pre=None, tip=0.0, rx=None):
    # 1304: pre = (점, 반지름) 맨 앞에 덧붙이는 고리 (가지가 굵은 가지 속에서 시작해 이음매가 안 보이게)
    #       tip > 0 = 끝을 둥근 혹으로 막음 (열린 관 끝 = 잘린 면이 안 보이게). rx = 새 정점용 난수 (기존 모양 그대로)
    # 길 pts를 따라 원 고리를 이어 붙인 관 (가지·줄기). lobes[i] = (갈래 수, 세기, 위상) → 뿌리 벌어짐
    vs = []; prev_u = None
    for i, p in enumerate(pts):
        t = (pts[min(i+1, len(pts)-1)]-pts[max(i-1, 0)])
        u, w = frame(t)
        if prev_u is not None:  # 고리가 꼬이지 않게 앞 고리 방향을 이어 받음
            u = (prev_u - t.normalized()*prev_u.dot(t.normalized())).normalized(); w = t.normalized().cross(u)
        prev_u = u
        for k in range(sides):
            a = k/sides*6.2832; r = radii[i]*(1+rnd.uniform(-wob, wob))
            if lobes and lobes[i][1] > 0:
                n, amp, ph = lobes[i]; r *= 1+amp*max(0.0, math.cos(n*(a-ph)))**2
            vs.append(p+(u*math.cos(a)+w*math.sin(a))*r)
    fs = []
    for i in range(len(pts)-1):
        for k in range(sides):
            k2 = (k+1) % sides; fs.append((i*sides+k, i*sides+k2, (i+1)*sides+k2, (i+1)*sides+k))
    if cap: fs.append(tuple(range((len(pts)-1)*sides, len(pts)*sides)))
    if pre is not None or tip > 0:
        rx = rx or random.Random(7); ns = sides
        def ring(p, t, r, u0):
            u = (u0 - t*u0.dot(t)).normalized(); w = t.cross(u)
            return [p+(u*math.cos(k/ns*6.2832)+w*math.sin(k/ns*6.2832))*r*(1+rx.uniform(-wob, wob)*0.5) for k in range(ns)]
        def u_of(i):  # 그 고리의 u 방향 (고리 0번 정점 - 가운데)
            return (vs[i*ns]-pts[i]).normalized()
        if tip > 0:
            t = (pts[-1]-pts[-2]).normalized(); r = radii[-1]; base = len(vs); last = (len(pts)-1)*ns
            vs += ring(pts[-1]+t*r*tip*0.4, t, r*0.7, u_of(len(pts)-1)); vs.append(pts[-1]+t*r*tip*0.7)
            for k in range(ns):
                k2 = (k+1) % ns; fs.append((last+k, last+k2, base+k2, base+k)); fs.append((base+k, base+k2, base+ns))
        if pre is not None:
            pp, pr = pre; t = (pts[0]-pp).normalized(); base = len(vs)
            vs += ring(pp, t, pr, u_of(0))
            for k in range(ns):
                k2 = (k+1) % ns; fs.append((base+k, base+k2, k2, k))
    add(mn, vs, fs)
def bez(a, b, c, n):
    return [a*(1-t)**2+b*2*t*(1-t)+c*t*t for t in (i/(n-1) for i in range(n))]
def cloud(mn, c, r, sz, rnd, flat=0.35):  # 잎 덩어리: 울퉁불퉁 + 바닥 평평 (사진 느티나무 잎 층)
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1)
    ph = [rnd.uniform(0, 6.28) for _ in range(3)]; vs = []
    for v in bm.verts:
        d = v.co.normalized()
        k = 1+0.13*math.sin(3*d.x+ph[0])*math.cos(3*d.y+ph[1])+0.08*math.sin(4*d.z+ph[2])+rnd.uniform(-0.05, 0.05)
        q = V3((d.x*r*k, d.y*r*k, d.z*r*sz*k))
        q.z = max(q.z, -r*sz*flat); vs.append(c+q)
    fs = [tuple(v.index for v in f.verts) for f in bm.faces]; bm.free(); add(mn, vs, fs)

def zelkova2(seed=11):
    rnd = random.Random(seed)
    # 줄기: 굵고 짧음, 밑동 5갈래 뿌리 벌어짐, 살짝 기울어짐 (사진: 왼쪽으로 기운 줄기)
    # 턱 안 잔디(높이 1.4) 위로 뿌리 벌어짐이 보이게 1.3~3.2에서 벌어짐
    zs = [-0.3, 1.25, 1.9, 2.6, 3.5, 4.5, 5.4, 6.2]
    pts = [V3((0.05*z, 0.02*z, z)) for z in zs]
    radii = [4.0, 3.9, 3.15, 2.8, 2.6, 2.55, 2.5, 2.3]
    lob = [(5, 0.5, 0.3), (5, 0.5, 0.3), (5, 0.28, 0.3), (5, 0.1, 0.3), (0, 0, 0), (0, 0, 0), (0, 0, 0), (0, 0, 0)]
    loft('Bark', pts, radii, 12, rnd, lob, 0.04)
    top = pts[-1]; tips = []; secs = []
    limbs = [(0.35, 20, 12), (1.35, 16, 17), (2.3, 19, 13), (3.3, 17, 16), (4.3, 21, 11), (5.35, 15, 18)]
    for a, out, up in limbs:
        a += rnd.uniform(-0.12, 0.12)
        d = V3((math.cos(a), math.sin(a), 0))
        p0 = top - V3((0, 0, 1.2)) + d*0.6
        p1 = p0 + d*out*0.5 + V3((0, 0, up*0.38))
        p2 = V3((d.x*out, d.y*out, top.z+up))
        path = bez(p0, p1, p2, 6)
        loft('Bark', path, [1.35, 1.1, 0.9, 0.7, 0.5, 0.3], 8, rnd, None, 0.06)
        tips.append(p2)
        for j, side in enumerate((-1, 1)):  # 잔가지 2: 가지 중간에서 양옆 위로
            t = 0.45+0.2*j; st = bez(p0, p1, p2, 11)[int(t*10)]
            b = a+side*rnd.uniform(0.55, 0.85); L = rnd.uniform(6.5, 8.5)
            e = st+V3((math.cos(b)*L, math.sin(b)*L, rnd.uniform(3.5, 5.5)))
            m = st.lerp(e, 0.5)+V3((0, 0, 0.6))
            loft('BarkDark', [st, m, e], [0.5, 0.33, 0.16], 6, rnd, None, 0.05)
            secs.append(e)
    # 잎: 가지 끝 덩어리 3, 잔가지 끝 2, 위 가운데 3 — 바닥 평평한 층층 구름 (아래 층은 진한 색)
    for t in tips:
        cloud('LeafDark', t+V3((0, 0, -0.6)), rnd.uniform(5.2, 6.2), 0.5, rnd)
        for k in range(2):
            o = V3((rnd.uniform(-2.5, 2.5), rnd.uniform(-2.5, 2.5), rnd.uniform(1.6, 2.6)))
            cloud(rnd.choice(('Leaf', 'LeafLight')), t+o, rnd.uniform(4.2, 5.2), 0.55, rnd)
    for e in secs:
        cloud('LeafDark', e+V3((0, 0, -0.4)), rnd.uniform(4.0, 4.8), 0.5, rnd)
        cloud(rnd.choice(('Leaf', 'Leaf', 'LeafLight')), e+V3((rnd.uniform(-1.5, 1.5), rnd.uniform(-1.5, 1.5), 1.8)), rnd.uniform(3.4, 4.2), 0.55, rnd)
    for k in range(3):
        a = k*2.09+0.4; cloud('LeafLight' if k else 'Leaf', V3((math.cos(a)*5, math.sin(a)*5, top.z+19)), rnd.uniform(6, 7), 0.45, rnd)

def stone_ring2(R=10.0, H=1.4, seed=12, courses=(0.75, 0.7), Lr=(1.4, 2.2), T=None):  # 막돌 쌓은 턱: 크기 다른 둥근 돌 여러 켜, 사이로 줄눈(회색) + 안쪽 흙·잔디
    rnd = random.Random(seed)
    if T is None: T = 0.95 if H < 2 else 1.15  # 높은 턱(1303)은 조금 두껍게
    loft('Mortar', [V3((0, 0, -0.02)), V3((0, 0, H-0.12))], [R-0.05, R-0.08], 32, rnd, None, 0.0)  # 줄눈 벽 (돌 사이로 보임)
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=0, radius=1)
    ico_v = [v.co.copy() for v in bm.verts]; ico_f = [tuple(v.index for v in f.verts) for f in bm.faces]; bm.free()
    def stone(c, L, h, dep, yaw):
        rot = mathutils.Matrix.Rotation(yaw, 3, 'Z'); vs = []
        for v in ico_v:
            q = V3((v.x*dep/2*rnd.uniform(0.85, 1.1), v.y*L/2*rnd.uniform(0.9, 1.05), v.z*h/2*rnd.uniform(0.85, 1.05)))
            q.z = max(min(q.z, h*0.42), -h*0.45)  # 위아래 조금 평평 (쌓은 돌)
            vs.append(c+rot @ q)
        add(rnd.choice(('StoneLight', 'StoneLight', 'StoneMid', 'StoneMid', 'StoneDark')), vs, ico_f)
    z = 0.0
    for k, h in enumerate(courses):
        a0 = rnd.random(); cum = 0.0; circ = 2*math.pi*R
        while cum < 1.0:
            L = rnd.uniform(*Lr); da = L/circ
            ang = (a0+cum+da/2)*6.2832
            hh = h*rnd.uniform(0.85, 1.1)
            stone(V3((math.cos(ang)*R, math.sin(ang)*R, z+hh/2)), L*1.06, hh, T*rnd.uniform(0.95, 1.1), ang)
            cum += da
        z += h*0.93
    # 안쪽 흙 + 잔디 (줄기 자리 비움)
    seg = 24; vs = []; fs = []
    for i in range(seg):
        a = i/seg*6.2832
        vs += [V3((math.cos(a)*(R-0.3), math.sin(a)*(R-0.3), H-0.15)), V3((math.cos(a)*4.6, math.sin(a)*4.6, H+0.05))]
    for i in range(seg):
        j = (i+1) % seg; fs.append((2*i, 2*j, 2*j+1, 2*i+1))
    add('Grass', vs, fs)

def stone_ring3(Rout=12.0, H=3.5, T=1.41, seed=13):  # 1305 사용자 "돌맹이 알갱이들 더 크게 해서 배경 안 보이게": 큰 돌을 촘촘히 겹쳐 3켜 + 위 갓돌 1켜
    rnd = random.Random(seed); Rc = Rout - T*0.55
    loft('Mortar', [V3((0, 0, -0.02)), V3((0, 0, H-0.25))], [Rc+T*0.05, Rc+T*0.05], 32, rnd, None, 0.0)  # 줄눈 벽 (어둡게 = 돌 사이 그림자)
    NS = 8
    def stone(c, L, h, dep, yaw, cap=False):  # 둥근 막돌: 옆 테두리 2고리 + 위 볼록 (바닥은 아래 돌에 가려 안 만듦)
        tilt = mathutils.Matrix.Rotation(rnd.uniform(-0.12, 0.12), 3, 'X')  # 돌마다 조금 기울어짐 (반듯한 벽돌처럼 안 보이게)
        rot = mathutils.Matrix.Rotation(yaw, 3, 'Z') @ tilt; vs = []; fs = []
        e = rnd.uniform(0.7, 0.95) if not cap else 0.6  # 1에 가까울수록 둥긂
        for zr, sc in ((-0.5, 0.9), (0.18 if not cap else 0.05, 1.0)):
            for k in range(NS):
                a = (k+0.5)/NS*6.2832; ca, sa = math.cos(a), math.sin(a)
                x = L/2*math.copysign(abs(sa)**e, sa)*sc; y = dep/2*math.copysign(abs(ca)**e, ca)*sc
                j = rnd.uniform(0.86, 1.08)
                vs.append(c+rot @ V3((y*j, x*rnd.uniform(0.9, 1.06), zr*h+rnd.uniform(-0.1, 0.1)*h)))
        vs.append(c+rot @ V3((rnd.uniform(0.0, 0.2)*dep, rnd.uniform(-0.15, 0.15)*L, h*rnd.uniform(0.5, 0.62))))
        for k in range(NS):
            k2 = (k+1) % NS
            fs.append((k, k2, NS+k2, NS+k)); fs.append((NS+k, NS+k2, 2*NS))
        add(rnd.choice(('StoneLight', 'StoneMid', 'StoneMid', 'StoneDark', 'StoneDark')), vs, fs)
    courses = (1.25, 1.15, 1.1); z = 0.0; a0 = rnd.random()
    for ci, h in enumerate(courses):
        cum = 0.0; circ = 2*math.pi*Rc; a0 += 0.5*2.8/circ+rnd.uniform(-0.01, 0.01)  # 윗켜는 반 돌씩 엇갈림
        while cum < 1.0:
            L = rnd.uniform(1.9, 3.4); da = L/circ; ang = (a0+cum+da/2)*6.2832
            hh = h*rnd.uniform(0.82, 1.18); dep = T*rnd.uniform(1.0, 1.08); r = Rout-dep/2-rnd.uniform(0.0, 0.1)
            stone(V3((math.cos(ang)*r, math.sin(ang)*r, z+hh/2)), L*1.18, hh, dep, ang)  # 1.18배 = 옆 돌과 겹침 (틈 안 보임)
            cum += da
        z += h*0.86
    # 갓돌: 넓적한 돌이 턱 두께 전체를 덮음, 윗면 = H
    cum = 0.0; circ = 2*math.pi*Rc; a0 += 0.3/circ
    while cum < 1.0:
        L = rnd.uniform(2.0, 2.7); da = L/circ; ang = (a0+cum+da/2)*6.2832; hh = rnd.uniform(0.55, 0.65)
        dep = T*rnd.uniform(1.12, 1.2); r = Rout-dep/2-rnd.uniform(0.0, 0.06)
        stone(V3((math.cos(ang)*r, math.sin(ang)*r, H-hh/2)), L*1.16, hh, dep, ang, cap=True)
        cum += da
    # 안쪽 흙 + 잔디 (갓돌 안쪽 끝 아래에서 시작)
    seg = 24; vs = []; fs = []
    for i in range(seg):
        a = i/seg*6.2832
        vs += [V3((math.cos(a)*(Rc-T*0.35), math.sin(a)*(Rc-T*0.35), H-0.12)), V3((math.cos(a)*4.6, math.sin(a)*4.6, H-0.05))]
    for i in range(seg):
        j = (i+1) % seg; fs.append((2*i, 2*j, 2*j+1, 2*i+1))
    add('Grass', vs, fs)
    return Rc

def obox(mn, c, u, v, w, s):  # 기울어진 상자: 축 u·v·w, 크기 s
    vs = []
    for dx in (-1, 1):
        for dy in (-1, 1):
            for dz in (-1, 1):
                vs.append(c+u*(dx*s[0]/2)+v*(dy*s[1]/2)+w*(dz*s[2]/2))
    add(mn, vs, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)])
def bench2(c, a):  # 사진 같은 나무 등받이 벤치: 앉는 판 3 + 등받이 판 2 (주황 원목), 검은 쇠 옆틀 (앞다리·뒷다리 겸 등받이 기둥·앉는 받침)
    out = V3((math.cos(a), math.sin(a), 0)); X = V3((-math.sin(a), math.cos(a), 0)); Z = V3((0, 0, 1))
    Lb = 5.6; seat = 1.65
    for j in range(3):
        obox('Wood', c+out*(0.62*(j-1)+0.05)+Z*seat, X, out, Z, (Lb, 0.52, 0.16))
    rec = math.radians(12); bu = (Z*math.cos(rec)-out*math.sin(rec)); bo = out*math.cos(rec)+Z*math.sin(rec)
    for j, hz in enumerate((2.45, 3.05)):
        obox('Wood', c-out*(0.88+0.17*(hz-2.45)/0.6)+Z*hz, X, bo, bu, (Lb, 0.14, 0.42))
    for sx in (-2.3, 2.3):
        s0 = c+X*sx
        obox('Iron', s0+out*0.72+Z*(seat/2-0.05), X, out, Z, (0.16, 0.2, seat-0.1))  # 앞다리
        b0 = s0-out*0.72; b1 = s0-out*1.12+Z*3.3  # 뒷다리 → 등받이 기둥
        m = (b0+b1)/2; ww = (b1-b0).normalized(); vv = ww.cross(X).normalized()
        obox('Iron', m, X, vv, ww, (0.16, 0.2, (b1-b0).length))
        obox('Iron', s0+Z*(seat-0.14), X, out, Z, (0.16, 1.7, 0.14))  # 앉는 받침
def benches2(R=13.2, angles=(-150, -110, -70, -30, 30, 150)):
    for adeg in angles:
        a = math.radians(adeg); bench2(V3((math.cos(a)*R, math.sin(a)*R, 0)), a)


def trunk3(rnd, zs, base, sides=16, extra=None):  # 우람한 줄기: 밑동 5갈래 뿌리 퍼짐 + 혹 + 비틀림 (갈래 위상이 위로 갈수록 돎)
    vs = []
    lumps = [(rnd.uniform(0, 6.28), rnd.uniform(1.5, 9), rnd.uniform(0.06, 0.12)) for _ in range(5)]  # 혹: (각도, 높이, 세기)
    nz0 = len(zs); rx = random.Random(5)
    if extra: zs = list(zs)+[z for z, r in extra]; base = list(base)+[r for z, r in extra]
    for i, z in enumerate(zs):
        c = V3((0.45*math.sin(z/3.5), 0.25*math.sin(z/5+1), z))
        for k in range(sides):
            a = k/sides*6.2832; r = base[i]
            fl = max(0.0, 1-max(z, 0)/4.5)  # 뿌리 퍼짐은 바닥에서 4.5까지
            r *= 1+0.55*fl**1.6*max(0.0, math.cos(5*(a-0.3-0.06*z)))**2
            r *= 1+0.07*math.sin(3*a+0.35*z)  # 비틀린 결
            for la, lz, amp in lumps:
                da = math.atan2(math.sin(a-la), math.cos(a-la))
                r *= 1+amp*math.exp(-(da/0.45)**2-((z-lz)/1.3)**2)
            r *= 1+(rx.uniform(-0.025, 0.025) if i >= nz0 else rnd.uniform(-0.025, 0.025))
            vs.append(c+V3((math.cos(a)*r, math.sin(a)*r, 0)))
    fs = []
    for i in range(len(zs)-1):
        for k in range(sides):
            k2 = (k+1) % sides; fs.append((i*sides+k, i*sides+k2, (i+1)*sides+k2, (i+1)*sides+k))
    if extra:  # 1304: 위 끝을 한 점으로 모아 둥글게 (옆면과 같은 감김 방향)
        last = (len(zs)-1)*sides; ctr = len(vs); top = zs[-1]
        vs.append(V3((0.45*math.sin(top/3.5), 0.25*math.sin(top/5+1), top+0.6)))
        for k in range(sides): fs.append((last+k, last+(k+1) % sides, ctr))
    else:
        fs.append(tuple(range((len(zs)-1)*sides, len(zs)*sides)))  # 윗면 막음 (위에서 보면 구멍)
    add('Bark', vs, fs)

FIX1304 = 'nofix1304' not in sys.argv  # 비교용: 인자 nofix1304면 고치기 전 모양
def zelkova3(seed=21):  # 사용자 "줄기 굵게": 밑동 지름 약 10(뿌리 퍼짐 약 15), 높이 약 9에서 굵은 원가지 3갈래 → 그 위에서 잔가지로 퍼짐
    rnd = random.Random(seed)
    zs = [-0.3, 0.6, 1.5, 2.6, 3.8, 5.0, 6.2, 7.4, 8.6, 9.6]
    base = [5.6, 5.3, 5.0, 4.85, 4.75, 4.65, 4.55, 4.4, 4.1, 3.7]
    trunk3(rnd, zs, base, extra=FIX1304 and [(10.4, 3.2), (11.2, 2.3)])  # 1304: 줄기 윗면 테두리가 원가지 사이로 지느러미처럼 튀어나옴 → 위로 가늘게 이어 원가지 속에 묻음
    rx = random.Random(1304)
    tips = []; twigs = []
    for i, a in enumerate((0.5, 2.6, 4.5)):
        a += rnd.uniform(-0.15, 0.15); d = V3((math.cos(a), math.sin(a), 0))
        p0 = V3((0, 0, 8.2)) + d*0.8
        p2 = p0 + d*rnd.uniform(7, 8.5) + V3((0, 0, rnd.uniform(6.5, 8)))
        p1 = p0 + d*2.2 + V3((0, 0, 4.5))
        loft('Bark', bez(p0, p1, p2, 5), [2.6, 2.3, 2.0, 1.6, 1.3] if FIX1304 else [2.6, 2.3, 2.0, 1.75, 1.55], 10, rnd, None, 0.05, tip=FIX1304 and 0.9, rx=rx)  # 1304: 끝 열린 관(잘린 면) → 둥글게 막음, 끝을 더 가늘게 해 잔가지와 굵기 차이(꺾인 마디)를 줄임
        # 원가지 끝에서 2~3갈래 (가운데 가지는 위로)
        for j, (db, out, up) in enumerate(((-0.75, 9, 6), (0.05, 8, 9), (0.8, 9.5, 5.5))[: 3 if i == 0 else 3]):
            b = a+db+rnd.uniform(-0.15, 0.15); e = V3((math.cos(b), math.sin(b), 0))
            q0 = p2 - d*0.6; q2 = q0 + e*out + V3((0, 0, up)); q1 = q0 + e*out*0.45 + V3((0, 0, up*0.75))
            loft('Bark', bez(q0, q1, q2, 4), [1.25 if FIX1304 else 1.2, 0.85, 0.55, 0.3], 8, rnd, None, 0.06,
                 pre=FIX1304 and (q0-(q1-q0).normalized()*1.0, 1.2) or None, tip=FIX1304 and 1.2, rx=rx)  # 1304: 원가지 속에서 시작 + 끝 막음
            tips.append(q2)
            # 잔가지 1
            c = bez(q0, q1, q2, 7)[3]; b2 = b+rnd.choice((-1, 1))*0.9
            t2 = c + V3((math.cos(b2)*4.5, math.sin(b2)*4.5, 3))
            loft('BarkDark', [c, (c+t2)/2+V3((0, 0, 0.4)), t2], [0.38, 0.25, 0.12], 5, rnd, None, 0.05, tip=FIX1304 and 1.5, rx=rx)
            twigs.append(t2)
    # 잎 (크기·색은 앞 판 그대로): 가지 끝 3 덩어리, 잔가지 끝 1, 위 가운데 3
    for t in tips:
        cloud('LeafDark', t+V3((0, 0, -0.6)), rnd.uniform(5.2, 6.2), 0.5, rnd)
        for k in range(2):
            o = V3((rnd.uniform(-2.5, 2.5), rnd.uniform(-2.5, 2.5), rnd.uniform(1.6, 2.6)))
            cloud(rnd.choice(('Leaf', 'LeafLight')), t+o, rnd.uniform(4.2, 5.2), 0.55, rnd)
    for e in twigs:
        cloud(rnd.choice(('LeafDark', 'Leaf')), e+V3((0, 0, 0.3)), rnd.uniform(4.0, 4.8), 0.5, rnd)
    for k in range(3):
        a = k*2.09+1.4; cloud('LeafLight' if k else 'Leaf', V3((math.cos(a)*4.5, math.sin(a)*4.5, 27.5)), rnd.uniform(6, 7), 0.45, rnd)

REPORT = []
def export(name, note=''):
    root = bpy.data.objects.new(name, None); bpy.context.scene.collection.objects.link(root)
    tris = 0; kids = []
    for mn, (v, f) in GEO.items():
        me = bpy.data.meshes.new(name+'_'+mn); me.from_pydata([tuple(p) for p in v], [], f); me.validate(); me.update()
        o = bpy.data.objects.new(name+'_'+mn, me); bpy.context.scene.collection.objects.link(o)
        o.data.materials.append(M(mn)); o.parent = root; kids.append(o)
        for p in o.data.polygons: p.use_smooth = mn.startswith('Leaf') or mn.startswith('Blossom') or mn.startswith('Bark')
        o.data.calc_loop_triangles(); tris += len(o.data.loop_triangles)
    bpy.ops.object.select_all(action='DESELECT'); root.select_set(True)
    for k in kids: k.select_set(True)
    path = os.path.join(OUT, name+'.glb')
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_apply=True, export_yup=True, export_materials='EXPORT')
    vs = [p for v, f in GEO.values() for p in v]
    REPORT.append({'name': name, 'tris': tris, 'parts': sorted(GEO), 'min': [round(min(p[i] for p in vs), 3) for i in range(3)],
                   'max': [round(max(p[i] for p in vs), 3) for i in range(3)], 'note': note})
    print('EXPORT', name, tris); GEO.clear()

reset(); zelkova3(); export('PZ02_Zelkova', 'v3.1 (1304 줄기 위·가지 끝 고침) 느티나무 (사용자 줄기 굵게: 밑동 지름 약 10, 높이 9에서 원가지 3), 원점 = 줄기 가운데 바닥')
reset(); cherry(); export('PZ02_Cherry', '비교용 벚나무 (3안)')
reset(); stone_ring(R=10); export('PZ02_StoneRing', '막돌 둘레 턱 반지름 10 높이 1.8 + 안쪽 잔디')
# 1303 사용자 "돌 턱 더 높게 해": 1.4 → 2.5 (사진 ② 돌 턱 = 어른 무릎~허리, 앉을 수 있는 높이). 돌을 키워 3켜, 삼각형은 크게 안 늚
def high_ring(H):  # 1303 v2 "더 높게": 4켜, 두께는 높이에 비례 (2.5에서 1.15), 바깥 끝은 지금(약 12.1) 그대로 두고 안쪽으로 두꺼워짐
    T = 1.15*(H/2.5)**0.6; Rc = 12.1 - T*0.55
    h = H/4/0.93
    stone_ring2(R=Rc, H=H, courses=(h*1.06, h*1.01, h*0.98, h*0.95), Lr=(2.0, 2.9), T=T)
    return Rc, T
RING_H = 3.5  # 1303 v2 추천 (3.0 / 3.5 / 4.0 비교 → 노트 1303-stone-ring-v2.png)
if 'nofix1305' in sys.argv:  # 비교용: 1303 v5 (작고 납작한 돌 4켜)
    reset(); rc, rt = high_ring(RING_H); export('PZ02_StoneRingLow', 'v5 (1303) 막돌 쌓은 턱 높이 %.1f (4켜), 가운데 반지름 %.2f 두께 %.2f + 줄눈 + 안쪽 잔디' % (RING_H, rc, rt))
else:
    reset(); rc = stone_ring3(Rout=12.0, H=RING_H, T=1.15*(RING_H/2.5)**0.6); export('PZ02_StoneRingLow', 'v6 (1305) 큰 돌 촘촘히 3켜 + 갓돌, 높이 %.1f, 바깥 반지름 약 12.0, 줄눈 어둡게' % RING_H)
if 'cmp' in sys.argv:  # 비교용 (저장소 밖)
    for hh in (3.0, 3.5, 4.0):
        reset(); high_ring(hh); export('PZ02_StoneRingH%d' % int(hh*10), '비교용 높이 %.1f' % hh)
reset(); benches2(R=14.8); export('PZ02_Benches', 'v3 나무 등받이 벤치 6 (쇠 옆틀), 반지름 14.8, 북쪽 비움')
reset(); ring_bench(); export('PZ02_RingBench', '둘레 원형 나무 의자 반지름 10.6~12.4, 북쪽 60° 비움')
json.dump(REPORT, open(os.path.join(OUT, '_report_1302.json'), 'w'), ensure_ascii=False, indent=1)
