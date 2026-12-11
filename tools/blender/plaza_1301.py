# 1301 광장 덧붙임: 작두펌프 공동 수도(+빨간 고무 대야) · 마을 방송 스피커 전봇대 · 마을 게시판
#   참고 사진(위키미디어 공용)은 레퍼런스/plaza_1301/REF_1301.md 에 적음.
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/plaza_1301.py -- <레퍼런스/plaza_1301>
#   (bpy 모듈이 있으면: python tools/blender/plaza_1301.py -- <폴더>)
#   → <폴더>/import/P01_*.glb (재질마다 메시 하나, 이름 <glb>_<재질>) + _report.json + preview_*.png
# 단위 = Studio 스터드 (1 스터드 ≈ 0.3 m, 1289 광장 물건과 같은 통통한 비율). Blender Z 위, 앞 = +Y (Roblox로 오면 -Z).
# 기준점 = 바닥 가운데. 색은 Studio에서 PAL로 칠함 (tools/studio/plaza_1301.lua) — 여기 색은 미리 보기용.
import bpy, bmesh, sys, os, json, math
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else os.path.join(os.getcwd(), "plaza_1301")
ONLY = argv[1:]  # 이름을 주면 그것만
os.makedirs(os.path.join(OUT, "import"), exist_ok=True)

PAL = {
    "PumpGreen": "4F7F6A", "PumpGreenDark": "3C6553", "Rust": "9A5B3C", "Iron": "4A4A4C", "Steel": "A9B0B4",
    "Cement": "BDB8AE", "CementDark": "9C978E", "Water": "9CC9DE", "Red": "D9534A", "RedDark": "B8423B",
    "Pole": "B9B5AA", "PoleDark": "8F8B82", "Speaker": "C9CDD0", "SpeakerDark": "8E9499", "Wire": "2E2E30",
    "Ceramic": "F3EEE2", "Tin": "8C979C", "Yellow": "E8B84A", "Lamp": "FFF1C4",
    "Wood": "C77533", "WoodDark": "9B5C2A", "BoardGreen": "4E7A5B", "Sage": "6F8975", "Paper": "FFFFFF",
    "Butter": "F6DE8D", "Pink": "F2B8C6", "Sky": "85A1B8", "Cream": "D9BC82", "StoneMid": "BDB4A4",
}


def hexcol(h):
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


class Asset:
    """재질 이름마다 bmesh 하나. 다 그린 뒤 save()."""

    def __init__(s, name):
        s.name, s.bm = name, {}

    def _bm(s, mat):
        assert mat in PAL, mat
        if mat not in s.bm:
            s.bm[mat] = bmesh.new()
        return s.bm[mat]

    def _add(s, mat, tmp, M):
        tmp.transform(M)
        me = bpy.data.meshes.new("t")
        tmp.to_mesh(me); tmp.free()
        s._bm(mat).from_mesh(me)
        bpy.data.meshes.remove(me)

    # 상자: 가운데 c, 크기 size, 돌림 rot(오일러 xyz °)
    def box(s, mat, c, size, rot=(0, 0, 0), bevel=0.0):
        t = bmesh.new()
        bmesh.ops.create_cube(t, size=1)
        bmesh.ops.scale(t, vec=size, verts=t.verts)
        if bevel > 0:
            bmesh.ops.bevel(t, geom=t.edges[:], offset=bevel, segments=2, affect="EDGES")
        s._add(mat, t, Matrix.Translation(c) @ _rot(rot))

    # 회전체: prof = [(r, z), ...] 아래 → 위. 축 = 로컬 Z. cap 양 끝 막기
    def lathe(s, mat, prof, c=(0, 0, 0), rot=(0, 0, 0), seg=20, cap=(True, True), sx=1.0, sy=1.0):
        t = bmesh.new()
        rings = []
        for r, z in prof:
            rings.append([t.verts.new((math.cos(2 * math.pi * k / seg) * r * sx, math.sin(2 * math.pi * k / seg) * r * sy, z))
                          for k in range(seg)])
        for a, b in zip(rings, rings[1:]):
            for k in range(seg):
                t.faces.new((a[k], a[(k + 1) % seg], b[(k + 1) % seg], b[k]))
        if cap[0] and prof[0][0] > 1e-6:
            t.faces.new(rings[0][::-1])
        if cap[1] and prof[-1][0] > 1e-6:
            t.faces.new(rings[-1])
        bmesh.ops.remove_doubles(t, verts=t.verts, dist=1e-5)
        s._add(mat, t, Matrix.Translation(c) @ _rot(rot))

    def cyl(s, mat, c, r, h, rot=(0, 0, 0), seg=16, r2=None):
        s.lathe(mat, [(r, -h / 2), (r if r2 is None else r2, h / 2)], c, rot, seg)

    # 두 점 잇는 막대
    def rod(s, mat, a, b, r, seg=10, r2=None):
        a, b = Vector(a), Vector(b)
        d = b - a
        q = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        t = bmesh.new()
        r2 = r if r2 is None else r2
        lo = [t.verts.new((math.cos(2 * math.pi * k / seg) * r, math.sin(2 * math.pi * k / seg) * r, 0)) for k in range(seg)]
        hi = [t.verts.new((math.cos(2 * math.pi * k / seg) * r2, math.sin(2 * math.pi * k / seg) * r2, d.length)) for k in range(seg)]
        for k in range(seg):
            t.faces.new((lo[k], lo[(k + 1) % seg], hi[(k + 1) % seg], hi[k]))
        t.faces.new(lo[::-1]); t.faces.new(hi)
        s._add(mat, t, Matrix.Translation(a) @ q)

    # 점들을 따라가는 관 (굽은 손잡이·늘어진 전선)
    def tube(s, mat, pts, r, seg=8):
        for a, b in zip(pts, pts[1:]):
            s.rod(mat, a, b, r, seg)
        for p in pts[1:-1]:
            s.ball(mat, p, r, seg)

    def ball(s, mat, c, r, seg=10, scale=(1, 1, 1)):
        t = bmesh.new()
        bmesh.ops.create_uvsphere(t, u_segments=seg, v_segments=max(6, seg // 2 + 2), radius=r)
        bmesh.ops.scale(t, vec=scale, verts=t.verts)
        s._add(mat, t, Matrix.Translation(c))

    def save(s):
        for o in list(bpy.data.objects):
            bpy.data.objects.remove(o)
        objs, lo, hi = [], Vector((1e9,) * 3), Vector((-1e9,) * 3)
        tris = 0
        for mat, bm in s.bm.items():
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            bmesh.ops.triangulate(bm, faces=bm.faces)
            me = bpy.data.meshes.new(f"{s.name}_{mat}")
            bm.to_mesh(me); bm.free()
            tris += len(me.polygons)
            for p in me.polygons:
                p.use_smooth = True
            m = bpy.data.materials.get(mat) or bpy.data.materials.new(mat)
            m.diffuse_color = (*hexcol(PAL[mat]), 1)
            m.use_nodes = True
            b = m.node_tree.nodes.get("Principled BSDF")
            if b:
                b.inputs["Base Color"].default_value = (*[c ** 2.2 for c in hexcol(PAL[mat])], 1)
                b.inputs["Roughness"].default_value = 0.7
            me.materials.append(m)
            o = bpy.data.objects.new(f"{s.name}_{mat}", me)
            bpy.context.scene.collection.objects.link(o)
            md = o.modifiers.new("e", "EDGE_SPLIT"); md.split_angle = math.radians(38)
            objs.append(o)
            for v in me.vertices:
                for i in range(3):
                    lo[i] = min(lo[i], v.co[i]); hi[i] = max(hi[i], v.co[i])
        path = os.path.join(OUT, "import", s.name + ".glb")
        bpy.ops.object.select_all(action="SELECT")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_yup=True)
        ctr = (lo + hi) / 2
        rep = {"cx": round(ctr.x, 3), "cy": round(ctr.y, 3), "minz": round(lo.z, 3),
               "size": [round(hi[i] - lo[i], 2) for i in range(3)], "tris": tris, "mats": sorted(s.bm)}
        if "--nopreview" not in sys.argv:
            _preview(s.name, lo, hi)
        s.bm = {}
        return rep


def _rot(rot):
    rx, ry, rz = (math.radians(a) for a in rot)
    return Matrix.Rotation(rz, 4, "Z") @ Matrix.Rotation(ry, 4, "Y") @ Matrix.Rotation(rx, 4, "X")


def _preview(name, lo, hi):
    sc = bpy.context.scene
    ctr = (lo + hi) / 2
    span = max(hi.x - lo.x, hi.y - lo.y, hi.z - lo.z)
    for nm in ("PrevCam", "PrevSun"):
        o = bpy.data.objects.get(nm)
        if o:
            bpy.data.objects.remove(o)
    cam = bpy.data.objects.new("PrevCam", bpy.data.cameras.new("PrevCam"))
    sc.collection.objects.link(cam)
    sun = bpy.data.objects.new("PrevSun", bpy.data.lights.new("PrevSun", "SUN"))
    sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), 0, math.radians(30))
    sc.collection.objects.link(sun)
    sc.camera = cam
    sc.render.engine = "CYCLES"  # 화면 없는 곳(GPU 없음)에서도 그려짐
    sc.cycles.samples = 24
    sc.cycles.device = "CPU"
    w = sc.world or bpy.data.worlds.new("W")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.75, 0.82, 0.9, 1)
        bg.inputs[1].default_value = 0.9
    sc.render.film_transparent = False
    sc.render.resolution_x, sc.render.resolution_y = 900, 900
    for tag, ang, el in (("a", 35, 18), ("b", 145, 12), ("c", -60, 25)):
        d = Vector((math.sin(math.radians(ang)) * math.cos(math.radians(el)), math.cos(math.radians(ang)) * math.cos(math.radians(el)),
                    math.sin(math.radians(el))))
        cam.location = ctr + d * span * 2.1
        cam.rotation_euler = (ctr - cam.location).to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = 50
        sc.render.filepath = os.path.join(OUT, f"preview_{name}_{tag}.png")
        bpy.ops.render.render(write_still=True)


BUILD = {}


def asset(fn):
    BUILD[fn.__name__] = fn
    return fn


# ---- 여기부터 물건 (build_*.py 대신 한 파일) -------------------------------------------------
exec(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "plaza_1301_parts.py"), encoding="utf-8").read())

report = {}
for name, fn in BUILD.items():
    if ONLY and name not in ONLY:
        continue
    a = Asset(name)
    fn(a)
    report[name] = a.save()
    print("[1301]", name, report[name])
rp = os.path.join(OUT, "_report.json")
old = json.load(open(rp)) if os.path.exists(rp) else {}
old.update(report)
json.dump(old, open(rp, "w"), indent=1)
