# 그림 AI에 맡길 손님 시트 (2026-12-11): 손님마다 앞·뒤·왼옆·오른옆을 같은 배율 정투영으로 찍은 4칸 그림 + 얼굴 확대
#   AI가 윤곽을 지키고 그 위에 다시 그리면, sheet_info.json의 카메라 값으로 같은 자리에 되입힐 수 있음
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/npc_sheet.py -- <npc_tidy 출력 폴더> <출력 폴더> [clay] [id ...]
#   clay = 백지 모델용: 회색 찰흙처럼 비스듬한 빛으로 찍어 부리·챙 같은 모양이 보이게 함
# 시트 칸: 왼위 = 앞, 오른위 = 뒤, 왼아래 = 손님의 왼쪽 옆(+X에서 봄), 오른아래 = 손님의 오른쪽 옆(-X에서 봄). 칸마다 1024×1024.
import json
import os
import sys

import bpy
from mathutils import Vector

ARG = sys.argv[sys.argv.index("--") + 1:]
D, OUT = (os.path.abspath(a) for a in ARG[:2])
CLAY, ONLY = "clay" in ARG[2:], [a for a in ARG[2:] if a != "clay"]
os.makedirs(OUT, exist_ok=True)
IDS = ["Ppogeuli", "Kkuldanji", "Mochi", "Godeungeo", "Dotori", "Owl", "Pongpong"]
VIEWS = dict(front=(0, -1, 0), back=(0, 1, 0), left=(1, 0, 0), right=(-1, 0, 0))
info = {}
for n, cid in enumerate(IDS, 1):
    if ONLY and cid not in ONLY:
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    bpy.ops.import_scene.gltf(filepath=os.path.join(D, f"dalgona_customer_{cid}.glb"))
    ms = [o for o in sc.objects if o.type == "MESH"]
    P = [o.matrix_world @ v.co for o in ms for v in o.data.vertices]
    lo = Vector([min(p[i] for p in P) for i in range(3)])
    hi = Vector([max(p[i] for p in P) for i in range(3)])
    c = (lo + hi) / 2
    scale = max(hi - lo) * 1.08
    for m in bpy.data.materials:
        m.use_backface_culling = True
        m.node_tree.nodes["Principled BSDF"].inputs["Specular IOR Level"].default_value = 0
    w = bpy.data.worlds.new("W")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (1, 1, 1, 1)
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.42 if CLAY else 0.85
    sc.world = w
    cam = bpy.data.objects.new("C", bpy.data.cameras.new("C"))
    cam.data.type = "ORTHO"
    sc.collection.objects.link(cam)
    sc.camera = cam
    sun = bpy.data.objects.new("S", bpy.data.lights.new("S", "SUN"))
    sun.data.energy = 1.5 if CLAY else 0.7
    sun.data.use_shadow = False
    sc.collection.objects.link(sun)
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x = sc.render.resolution_y = 1024
    sc.render.film_transparent = True
    sc.view_settings.view_transform = "Standard"
    info[cid] = dict(no=n, views={})

    def shoot(key, d, t, sz):
        d = Vector(d)
        cam.location = t + d * 20
        cam.data.ortho_scale = sz
        cam.rotation_euler = sun.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
        if CLAY:                                                 # 빛을 화면 왼쪽 위로 비켜서 입체가 보이게
            L = d + Vector((0, 0, 0.9)) + Vector((d.y, -d.x, 0)) * 0.6
            sun.rotation_euler = (-L).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(OUT, f"_{cid}_{key}.png")
        bpy.ops.render.render(write_still=True)
        info[cid]["views"][key] = dict(dir=list(d), target=list(t), ortho=sz)

    for k, d in VIEWS.items():
        shoot(k, d, c, scale)
    hd = next(o for o in ms if "_Head" in o.name)
    hp = [hd.matrix_world @ v.co for v in hd.data.vertices]
    hl = Vector([min(p[i] for p in hp) for i in range(3)])
    hh = Vector([max(p[i] for p in hp) for i in range(3)])
    shoot("face", VIEWS["front"], (hl + hh) / 2, max(hh.x - hl.x, hh.z - hl.z) * 1.06)
json.dump(info, open(os.path.join(OUT, "sheet_info.json"), "w", encoding="utf-8"), indent=1)
print("[sheet] done")
