# 1301 광장 ① 흙 마당 장터: 네모 시멘트 화단 2가지 + 흙 마당 판 + 블록 그림 견본
# "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/plaza_1301.py -- <out dir>
#   (먼저 python tools/blender/plaza_1301_tex.py <out dir> 로 dirt_1301.png · block_1301.png)
# 규칙 (1289와 같음): 1 = 1 스터드, 원점 = 바닥 가운데, 앞 = Blender -Y (가져오면 앞 -Z)
#   빈 루트 아래 재질마다 자식 메시 하나 (이름 = <glb>_<재질>) → Studio에서 MeshPart 색을 칠함
#   흙 마당·블록 견본만 그림이 들어 있음 (가져오면 TextureID). 블록 견본의 그림 id는 Studio에서 길 Part의 Texture로 씀
import bpy, sys, os, math, random, json
OUT = sys.argv[sys.argv.index('--')+1:][0]
os.makedirs(OUT, exist_ok=True)
PAL = {  # 넓은 면 바랜 색, 꽃은 중간 채도 (DESIGN_CONCEPT 7장 7번). 그림 있는 재질은 흰색(그림 그대로)
 'BrickWall': '#FFFFFF', 'Cap': '#FFFFFF', 'Soil': '#FFFFFF', 'Stem': '#6E8F4E',
 'Leaf': '#6F9A5A', 'LeafDark': '#4F7A45', 'LeafLight': '#8DB36C',
 'Salvia': '#C7322E', 'Cockscomb': '#9E2342', 'Balsam': '#E987A8', 'BalsamDeep': '#D2557E', 'Yellow': '#E8B84A', 'White': '#F4EFE2',
 'Dirt': '#FFFFFF', 'Block': '#FFFFFF',
}
TEX = {'Dirt': 'dirt_1301.png', 'Block': 'block_1301.png', 'BrickWall': 'wall_1301.png', 'Cap': 'cap_1301.png', 'Soil': 'soil_1301.png'}
DOUBLE = ('Leaf', 'LeafDark', 'LeafLight', 'Stem', 'Salvia', 'Cockscomb', 'Balsam', 'BalsamDeep', 'Yellow', 'White')  # 잎 한 장짜리 → 양면
def lin(h): h = h.lstrip('#'); return [((int(h[i:i+2], 16)/255)**2.2) for i in (0, 2, 4)]+[1]
MAT = {}
def M(name):
    if name not in MAT:
        m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = nt.nodes['Principled BSDF']
        b.inputs['Base Color'].default_value = lin(PAL[name]); b.inputs['Roughness'].default_value = 0.9
        if name in TEX:
            t = nt.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(os.path.join(OUT, TEX[name]))
            nt.links.new(t.outputs['Color'], b.inputs['Base Color'])
        m.use_backface_culling = name not in DOUBLE  # glTF doubleSided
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

# ---- 화단 v2 (2026-12-12 사용자: "화단 별로야. 화단 실제 자료 조사하고 사실적으로 구현하라고")
# 근거 (조사 요약은 노트 1301-planters-v2-notes.md, 링크는 커밋·PM 보고):
#   틀: 시멘트 벽돌 190×90×57 (KS F 4004 콘크리트 벽돌) 6켜 ≈ 0.4 m + 위 미장 턱, 흰 석회 칠이 바래 벗겨지고 아래는 흙 얼룩
#   흙: 턱보다 조금 낮게 가운데가 볼록, 포기 사이로 흙이 조금 보임
#   꽃: 관공서·학교 화단은 한해살이를 빽빽하게 구획 지어 심음. 키 순서 띠(뒤 봉숭아·샐비어, 가운데 맨드라미, 앞 채송화),
#       (v2.1: 기획 세션 참고 사진 1301-plaza-refs.png 6번 — 교정 맨드라미가 길고 볏이 큼 → 맨 뒤 줄, 진홍)
#       띠 경계는 들쭉날쭉, 포기는 엇갈린 격자 + 흔들림, 몇 포기는 옆 띠에 섞임
#   잎·꽃은 원뿔·공 대신 잎 한 장(사각 2삼각형)씩 → 덩어리감·높낮이. Studio에서 잎·꽃 MeshPart는 DoubleSided
import bmesh, mathutils
ST = 1/0.28  # 1 m = 3.57 스터드
GEO = {}
def G(mn):
    if mn not in GEO: GEO[mn] = ([], [], [])  # verts, faces, uvs(face별 루프)
    return GEO[mn]
def quad(mn, p0, p1, p2, p3, uv=((0, 0), (1, 0), (1, 1), (0, 1))):
    v, f, u = G(mn); i = len(v); v.extend([p0, p1, p2, p3]); f.append((i, i+1, i+2, i+3)); u.append(uv)
def tri(mn, p0, p1, p2):
    v, f, u = G(mn); i = len(v); v.extend([p0, p1, p2]); f.append((i, i+1, i+2)); u.append(((0, 0), (1, 0), (0.5, 1)))
V3 = mathutils.Vector
def leafq(mn, base, yaw, pitch, L, W, droop=0.25, thin=False):  # 잎 한 장 (둥근 타원: 6점 4삼각형, 가는 잎은 4점 2삼각형). 끝이 처짐
    d = V3((math.cos(yaw)*math.cos(pitch), math.sin(yaw)*math.cos(pitch), math.sin(pitch)))
    side = V3((-math.sin(yaw), math.cos(yaw), 0))*(W/2)
    P = lambda t: base + d*(L*t) + V3((0, 0, -droop*L*t*t*0.6))
    tip = P(1.0)
    if thin:
        quad(mn, base, P(0.45)-side, tip, P(0.45)+side); return
    a1, a2 = P(0.3), P(0.68)
    tri(mn, base, a1-side*0.9, a1+side*0.9)
    quad(mn, a1-side*0.9, a2-side, a2+side, a1+side*0.9)
    tri(mn, a2+side, a2-side, tip)
def dome(mn, c, r, h, rnd, seg=7, sq=1.0):  # 잎 덩어리 밑바탕 (울퉁불퉁 반구, 바닥 없음)
    ph = rnd.random()*6
    ring1 = [c+V3((math.cos(ph+i*6.283/seg)*r*rnd.uniform(0.85, 1.1), math.sin(ph+i*6.283/seg)*r*sq*rnd.uniform(0.85, 1.1), h*0.12)) for i in range(seg)]
    ring2 = [c+V3((math.cos(ph+0.4+i*6.283/seg)*r*0.72*rnd.uniform(0.85, 1.1), math.sin(ph+0.4+i*6.283/seg)*r*0.72*sq, h*rnd.uniform(0.6, 0.75))) for i in range(seg)]
    top = c+V3((rnd.uniform(-.05, .05)*r, rnd.uniform(-.05, .05)*r, h))
    for i in range(seg):
        j = (i+1) % seg
        quad(mn, ring1[i], ring1[j], ring2[j], ring2[i])
        tri(mn, ring2[i], ring2[j], top)

def ribbon(mn, c, w, h, yaw, rnd, nu=6):  # 맨드라미 볏: 물결치는 얇은 띠 (주름)
    ax = V3((math.cos(yaw), math.sin(yaw), 0)); nrm = V3((-math.sin(yaw), math.cos(yaw), 0))
    ph = rnd.random()*6
    def P(u, v):
        wav = 0.11*math.sin(u*math.pi*5+ph)*(0.3+v)
        top = 0.1*math.sin(u*math.pi*4+ph*2)*v - 0.12*(2*u-1)**2*v
        return c + ax*((u-0.5)*w*(0.7+0.3*v)) + nrm*wav + V3((0, 0, v*h+top))
    for i in range(nu):
        u0, u1 = i/nu, (i+1)/nu
        quad(mn, P(u0, 0), P(u1, 0), P(u1, 1), P(u0, 1))

LEAVES = ('Leaf', 'LeafDark', 'LeafLight')
def lf(rnd): return rnd.choice(LEAVES)
def p_salvia(c, rnd, k):  # 30~40 cm 둥근 덤불 (마주나는 넓은 달걀꼴 잎), 그 위로 빨간 이삭 3 (통꽃이 빽빽이 돌려남)
    dome(rnd.choice(('LeafDark', 'Leaf')), c, 0.42*k, 0.5*k, rnd)
    for i in range(4):
        a = i*1.57+rnd.random()*0.5; h = rnd.uniform(0.25, 0.45)*k
        leafq(lf(rnd), c+V3((math.cos(a)*0.2*k, math.sin(a)*0.2*k, h)), a, rnd.uniform(0.0, 0.35), 0.4*k, 0.32*k, 0.4)
    for i in range(3):
        a = i*2.1+rnd.random()*0.8; r = 0.13*k
        b = c+V3((math.cos(a)*r, math.sin(a)*r, 0.4*k)); t = b+V3((rnd.uniform(-.05, .05), rnd.uniform(-.05, .05), rnd.uniform(0.3, 0.4)*k))
        for yaw in (a, a+1.05, a+2.1):  # 세 장 겹쳐 둥근 이삭, 아래 넓고 위 좁게
            sd = V3((math.cos(yaw), math.sin(yaw), 0))
            quad('Salvia', b-sd*0.075*k, b+sd*0.075*k, t+sd*0.045*k, t-sd*0.045*k)
def p_cockscomb(c, rnd, k):  # 교정 맨드라미 사진(한국교육신문 2011): 긴 줄기 끝에 크고 주름진 진홍 볏, 줄기를 따라 긴 타원 잎
    top = rnd.uniform(1.25, 1.55)*k
    quad('Stem', c+V3((-.05, 0, 0)), c+V3((.05, 0, 0)), c+V3((.04, 0, top)), c+V3((-.04, 0, top)))
    quad('Stem', c+V3((0, -.05, 0)), c+V3((0, .05, 0)), c+V3((0, .04, top)), c+V3((0, -.04, top)))
    for i in range(3):
        t = (i+1)/4; a = i*2.4+rnd.random()*0.5
        leafq(rnd.choice(('LeafDark', 'Leaf')), c+V3((0, 0, t*top*0.85)), a, rnd.uniform(0.0, 0.4), (0.6-0.15*t)*k, 0.22*k, 0.5)
    # 볏: 옆으로 넓고 납작한 울퉁불퉁 덩어리(뇌 모양) + 위에 물결 띠 한 겹 (컵·튤립 모양이 안 되게)
    yaw = rnd.random()*6.28; tc = c+V3((0, 0, top-0.12*k))
    o0 = len(G('Cockscomb')[0])
    dome('Cockscomb', tc, 0.4*k, 0.34*k, rnd, 7, 0.55)
    vs = G('Cockscomb')[0]; rot = mathutils.Matrix.Rotation(yaw, 3, 'Z')
    for i in range(o0, len(vs)): vs[i] = tc + rot @ (vs[i]-tc)
    ribbon('Cockscomb', tc+V3((0, 0, 0.18*k)), rnd.uniform(0.6, 0.72)*k, 0.2*k, yaw, rnd, 7)
def p_balsam(c, rnd, k):  # 50~60 cm 곧게 선 잎 기둥 (피침형 잎이 촘촘), 잎겨드랑이에 아래로 늘어진 꽃
    top = 1.3*k
    dome(rnd.choice(('Leaf', 'LeafDark')), c, 0.36*k, top*0.55, rnd, 7)
    dome(rnd.choice(('Leaf', 'LeafLight')), c+V3((0, 0, top*0.4)), 0.26*k, top*0.58, rnd, 6)
    for i in range(6):
        t = i/5; h = (0.2+0.75*t)*top; a = i*2.4+rnd.random()*0.4
        leafq(rnd.choice(('Leaf', 'LeafLight')), c+V3((math.cos(a)*0.12*k, math.sin(a)*0.12*k, h)), a, rnd.uniform(0.1, 0.5), (0.5-0.2*t)*k, 0.2*k, 0.55)
    for i in range(5):  # 꽃: 짧은 꽃자루 끝에 아래로 늘어진 꽃 (꽃잎 두 장 십자), 잎 기둥 겉에
        a = i*1.3+rnd.random()*0.6; h = rnd.uniform(0.35, 0.95)*top; rr = (0.3-0.12*(h/top))*k
        fc = c+V3((math.cos(a)*rr, math.sin(a)*rr, h))
        col = rnd.choice(('Balsam', 'Balsam', 'BalsamDeep', 'White'))
        sd = V3((math.cos(a), math.sin(a), 0))*0.1*k; sd2 = V3((-sd.y, sd.x, 0))
        for q in (sd, sd2):
            quad(col, fc-q, fc+q, fc+q*0.35+V3((0, 0, -0.16*k)), fc-q*0.35+V3((0, 0, -0.16*k)))
def p_moss(c, rnd, k, cols):  # 10 cm 안팎으로 낮게 깔려 퍼짐, 가는 다육 잎, 장미 같은 꽃이 위를 봄
    dome(rnd.choice(('Leaf', 'LeafLight')), c, 0.34*k, 0.15*k, rnd, 6)
    for i in range(4):
        a = i*1.57+rnd.random()*0.4
        leafq(rnd.choice(('Leaf', 'LeafLight')), c+V3((0, 0, 0.05)), a, rnd.uniform(0.1, 0.4), 0.42*k, 0.09*k, 0.6, True)
    for i in range(rnd.choice((3, 4))):
        a = rnd.random()*6.28; r = rnd.uniform(0.05, 0.28)*k
        fc = c+V3((math.cos(a)*r, math.sin(a)*r, rnd.uniform(0.12, 0.17)*k)); col = rnd.choice(cols); R = 0.13*k
        pts = [fc+V3((math.cos(j*1.2566)*R, math.sin(j*1.2566)*R, 0.02)) for j in range(5)]
        for j in range(5): tri(col, fc, pts[j], pts[(j+1) % 5])

def boxuv(mn, x0, x1, y0, y1, z0, z1, tu, tv, skip=()):  # 상자 (UV = 실제 길이/그림 한 장 크기, 세로는 높이 기준)
    P = lambda x, y, z: V3((x, y, z))
    faces = {
        'f': ((P(x0, y0, z0), P(x1, y0, z0), P(x1, y0, z1), P(x0, y0, z1)), x1-x0),
        'b': ((P(x1, y1, z0), P(x0, y1, z0), P(x0, y1, z1), P(x1, y1, z1)), x1-x0),
        'l': ((P(x0, y1, z0), P(x0, y0, z0), P(x0, y0, z1), P(x0, y1, z1)), y1-y0),
        'r': ((P(x1, y0, z0), P(x1, y1, z0), P(x1, y1, z1), P(x1, y0, z1)), y1-y0),
        't': ((P(x0, y0, z1), P(x1, y0, z1), P(x1, y1, z1), P(x0, y1, z1)), x1-x0),
    }
    for k_, (q, L) in faces.items():
        if k_ in skip: continue
        hz = (q[2].z - q[0].z) if k_ != 't' else (y1-y0)
        quad(mn, *q, uv=((0, 0), (L/tu, 0), (L/tu, hz/tv), (0, hz/tv)))

def planter(W, D, seed):
    rnd = random.Random(seed)
    H = 0.40*ST; T = 0.12*ST; CT = 0.035*ST; CO = 0.015*ST  # 벽 높이·두께, 미장 턱 두께·밖으로 나온 양
    TW = 0.8*ST  # 벽 그림 한 장 가로
    # 벽 4면 (안쪽 면은 흙에 가려 아랫부분만 보여도 같은 그림)
    boxuv('BrickWall', -W/2, W/2, -D/2, -D/2+T, 0, H, TW, H, skip=('t',))
    boxuv('BrickWall', -W/2, W/2, D/2-T, D/2, 0, H, TW, H, skip=('t',))
    boxuv('BrickWall', -W/2, -W/2+T, -D/2+T, D/2-T, 0, H, TW, H, skip=('t', 'f', 'b'))
    boxuv('BrickWall', W/2-T, W/2, -D/2+T, D/2-T, 0, H, TW, H, skip=('t', 'f', 'b'))
    # 미장 턱 (모서리는 이 빠진 것처럼 살짝 낮춤)
    cw = T+2*CO
    for (x0, x1, y0, y1) in ((-W/2-CO, W/2+CO, -D/2-CO, -D/2-CO+cw), (-W/2-CO, W/2+CO, D/2+CO-cw, D/2+CO),
                             (-W/2-CO, -W/2-CO+cw, -D/2-CO+cw, D/2+CO-cw), (W/2+CO-cw, W/2+CO, -D/2-CO+cw, D/2+CO-cw)):
        boxuv('Cap', x0, x1, y0, y1, H, H+CT, TW, cw)
    # 흙: 격자, 턱보다 0.06 m 아래, 가운데 볼록 + 울퉁불퉁
    iw, idp = W-2*T, D-2*T; nx, ny = 10, 5
    zs = H - 0.06*ST
    def sz(i, j):
        u, v = i/nx, j/ny
        bump = math.sin(u*math.pi)*math.sin(v*math.pi)*0.05*ST
        return zs + bump + (rnd.uniform(-0.012, 0.012)*ST if 0 < i < nx and 0 < j < ny else 0)
    Z = [[sz(i, j) for j in range(ny+1)] for i in range(nx+1)]
    for i in range(nx):
        for j in range(ny):
            pts = [V3((-iw/2+iw*a/nx, -idp/2+idp*b/ny, Z[a][b])) for a, b in ((i, j), (i+1, j), (i+1, j+1), (i, j+1))]
            quad('Soil', *pts, uv=tuple(((p.x)/3.5, (p.y)/3.5) for p in pts))
    def soilz(x, y):
        i = min(nx-1, max(0, int((x+iw/2)/iw*nx))); j = min(ny-1, max(0, int((y+idp/2)/idp*ny)))
        return Z[i][j]
    # 심기: 엇갈린 격자 + 흔들림, 키 순서 띠 (경계 들쭉날쭉), 10%는 옆 띠 꽃
    k = 1.25  # 게임 그림체라 실제보다 조금 크게 (한 포기 = 실제 2~3포기 무리)
    sp = 1.25
    mx, my = iw/2-0.5, idp/2-0.45
    ph = rnd.random()*6
    kinds = ['moss', 'salvia', 'balsam', 'cockscomb']  # 앞(-Y) → 뒤(+Y), 키 순서 (맨드라미는 교정 사진처럼 키가 큼)
    y = -my; row = 0
    while y <= my+1e-6:
        x = -mx + (sp/2 if row % 2 else 0)
        while x <= mx+1e-6:
            px_, py_ = x+rnd.uniform(-0.22, 0.22), y+rnd.uniform(-0.18, 0.18)
            t = (py_+my)/(2*my) + 0.12*math.sin(px_*0.9+ph) + rnd.uniform(-0.05, 0.05)
            band = min(3, max(0, int(t*4)))
            if rnd.random() < 0.1: band = min(3, max(0, band+rnd.choice((-1, 1))))
            if rnd.random() < 0.06: x += sp; continue  # 가끔 빈 자리 (흙이 보임)
            c = V3((px_, py_, soilz(px_, py_)))
            kk = k*rnd.uniform(0.85, 1.12)
            kd = kinds[band]
            if kd == 'moss': p_moss(c, rnd, kk, ('Yellow', 'Salvia', 'White', 'Balsam', 'BalsamDeep'))
            elif kd == 'cockscomb': p_cockscomb(c, rnd, kk)
            elif kd == 'salvia': p_salvia(c, rnd, kk)
            else: p_balsam(c, rnd, kk)
            x += sp
        y += sp*0.87; row += 1
    build()

def build():  # GEO → 재질마다 객체 하나 (export가 합침)
    for mn, (v, f, u) in GEO.items():
        me = bpy.data.meshes.new(mn); bm = bmesh.new(); uvl = bm.loops.layers.uv.new()
        vs = [bm.verts.new(p) for p in v]
        for face, uvs in zip(f, u):
            try: ff = bm.faces.new([vs[i] for i in face])
            except ValueError: continue
            for l, t in zip(ff.loops, uvs): l[uvl].uv = t
        bm.to_mesh(me); bm.free()
        o = bpy.data.objects.new(mn, me); bpy.context.scene.collection.objects.link(o); reg(o, mn)
    GEO.clear()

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
        bpy.ops.object.shade_flat(); o.parent = root; kids.append(o)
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
