# 손님 NPC 7마리 그림 새로 칠하기 (2026-12-11 사용자: 참고 그림 주며 "이거 보고 npc 캐릭터 모두 정돈 수정해, 병아리 입도 이상함")
#   지금까지 그림 = 예전 AI 모델의 그림을 다듬은 메시로 옮긴 것 → 얼룩·어긋난 무늬가 많았음.
#   여기서는 사용자가 다듬은 모양(메시)은 그대로 두고 그림만 새로 그림: 새 UV를 펴고, 텍셀마다 3D 자리(x, y, z)와 면 방향으로
#   색을 정함 (2048로 그려 1024로 줄임 = 가장자리 부드럽게). 머리 1장 + 몸·팔·다리 1장.
#   작은 소품만 새로 붙임: 병아리 가방(Pongpong), 우편 가방(Dotori) → 몸통(Body) 조각에 합침. 부엉이 달은 깨진 것을 새로 만듦.
# 입력: npc_retopo.py 결과 dalgona_customer_<id>.glb (병아리는 뒤집힘을 고친 npc/chick_fix 것)
# 실행: "D:\Blender 5.2\blender.exe" -b --factory-startup -P tools/blender/npc_tidy.py -- <레퍼런스/npc> <출력 폴더> [저장소 루트 | -] [id ...]
#   저장소 루트를 주면 src/shared/CustomerRig.lua 의 Body·Head 크기와 가운데를 새로 씀 (소품 때문에 상자가 달라진 것만, 관절 값은 그대로)
# 좌표: 원점 = 두 발 가운데 바닥, 앞 = -Y, 손님의 왼쪽 = +X, 단위 stud.

import math
import os
import re
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
NPC, OUT = os.path.abspath(argv[0]), os.path.abspath(argv[1])
REPO = os.path.abspath(argv[2]) if len(argv) > 2 and argv[2] != "-" else None
os.makedirs(OUT, exist_ok=True)
SRC = {i: f"retopo/dalgona_customer_{i}.glb" for i in ("Ppogeuli", "Kkuldanji", "Mochi", "Godeungeo", "Dotori", "Owl")}
SRC["Pongpong"] = "chick_fix/dalgona_customer_Pongpong.glb"
IDS = argv[3:] or list(SRC)
PARTS = ("Head", "Body", "ArmL", "ArmR", "LegL", "LegR")
SS, TEX = 2048, 1024


# ───────────── 그리기 도구 ─────────────
def rgb(*c):
    return np.array(c, dtype=np.float32) / 255


def hash3(i, j, k, s=0):
    n = (i * 374761393 + j * 668265263 + k * 2147483647 + s * 1274126177) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def noise(P, f, s=0):
    """부드러운 3D 잡음 0~1"""
    q = P * f + 100
    i = np.floor(q).astype(np.int64)
    t = q - i
    t = t * t * (3 - 2 * t)
    out = 0
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1):
                w = (t[:, 0] if a else 1 - t[:, 0]) * (t[:, 1] if b else 1 - t[:, 1]) * (t[:, 2] if c else 1 - t[:, 2])
                out = out + w * hash3(i[:, 0] + a, i[:, 1] + b, i[:, 2] + c, s)
    return out


def curls(P, f):
    """곱슬 털: 가장 가까운 알갱이까지 거리 (0 = 알갱이 가운데)"""
    q = P * f + 100
    i = np.floor(q).astype(np.int64)
    best = np.full(len(P), 9.0)
    for a in (-1, 0, 1):
        for b in (-1, 0, 1):
            for c in (-1, 0, 1):
                g = i + (a, b, c)
                p = g + np.stack([hash3(g[:, 0], g[:, 1], g[:, 2], s) for s in (1, 2, 3)], 1)
                best = np.minimum(best, ((p - q) ** 2).sum(1))
    return np.sqrt(best)


class Canvas:
    """P = 자리, N = 면 방향, part = 조각 이름. put()으로 위에 덧칠."""

    def __init__(self, P, N, part):
        self.P, self.N, self.part = P, N, part
        self.x, self.y, self.z = P[:, 0], P[:, 1], P[:, 2]
        self.nx, self.ny, self.nz = N[:, 0], N[:, 1], N[:, 2]
        self.ax = np.abs(self.x)
        self.C = np.zeros((len(P), 3), dtype=np.float32)
        self.front = self.ny < -0.12

    def put(self, m, c, a=1.0):
        c = np.asarray(c, dtype=np.float32)
        a = np.broadcast_to(np.asarray(a, dtype=np.float32), m.shape)[m][:, None]
        self.C[m] = self.C[m] * (1 - a) + (c if c.ndim == 1 else c[m]) * a

    def ell(self, cx, cz, rx, rz, rot=0):
        """앞에서 본 타원 (안쪽 < 1)"""
        u, v = self.x - cx, self.z - cz
        if rot:
            c, s = math.cos(math.radians(rot)), math.sin(math.radians(rot))
            u, v = u * c + v * s, -u * s + v * c
        return np.hypot(u / rx, v / rz)

    def line(self, pts, w, taper=0, uv=None):
        """앞에서 본 꺾은선 (굵기 w). taper = 끝으로 갈수록 가늘게"""
        u, v = uv or (self.x, self.z)
        pts = np.asarray(pts, dtype=np.float64)
        L = np.r_[0, np.cumsum(np.hypot(*np.diff(pts, axis=0).T))]
        m = np.zeros(len(u), dtype=bool)
        for k in range(len(pts) - 1):
            a, b = pts[k], pts[k + 1]
            d = b - a
            t = np.clip(((u - a[0]) * d[0] + (v - a[1]) * d[1]) / max(d @ d, 1e-12), 0, 1)
            g = (L[k] + t * (L[k + 1] - L[k])) / L[-1]
            ww = w * (1 - taper * np.abs(2 * g - 1) ** 2)
            m |= np.hypot(u - a[0] - t * d[0], v - a[1] - t * d[1]) < ww / 2
        return m

    def arc(self, cx, cz, rx, rz, a0, a1, w, taper=0.5):
        t = np.radians(np.linspace(a0, a1, 15))
        return self.line(np.stack([cx + rx * np.cos(t), cz + rz * np.sin(t)], 1), w, taper)

    def poly(self, pts, uv=None):
        u, v = uv or (self.x, self.z)
        m = np.zeros(len(u), dtype=bool)
        n = len(pts)
        for k in range(n):
            (x1, y1), (x2, y2) = pts[k], pts[(k + 1) % n]
            if y1 == y2:
                continue
            m ^= ((y1 > v) != (y2 > v)) & (u < (x2 - x1) * (v - y1) / (y2 - y1) + x1)
        return m

    def soft(self, d, c, a=1.0):
        """d < 1 안에서 가운데가 진하고 가장자리로 옅어지는 색 (볼터치)"""
        self.put((d < 1) & self.front, c, np.clip((1 - d) * 1.6, 0, 1) * a)

    def star(self, u, v, cu, cv, r, rot=0.0):
        a = np.arctan2(v - cv, u - cu) - math.pi / 2 + rot
        d = np.hypot(u - cu, v - cv)
        k = np.abs(((a / (2 * math.pi) * 5) % 1) - 0.5) * 2          # 1 = 뾰족한 곳
        return d < r * (0.45 + 0.55 * k)

    def fur(self, m, amt=0.05, f=14):
        n = 0.6 * noise(self.P, f, 1) + 0.4 * noise(self.P, f * 2.7, 2) - 0.5
        self.C[m] *= (1 + amt * 2 * n[m])[:, None]

    def shade(self):
        """아래를 보는 면은 살짝 어둡고 따뜻하게"""
        k = 1 - 0.10 * np.clip(-self.nz, 0, 1) + 0.02 * np.clip(self.nz, 0, 1)
        self.C *= k[:, None] * 0.92                    # 게임 햇빛에서 하얗게 날아가지 않게 조금 눌러 둠
        np.clip(self.C, 0, 1, out=self.C)

    def arm(self, a, b):
        """팔 길이 방향 0(어깨)~1(손끝): a, b = 왼팔(+X)의 (|x|, z)"""
        d = np.array(b) - np.array(a)
        return ((self.ax - a[0]) * d[0] + (self.z - a[1]) * d[1]) / (d @ d)


INK = rgb(44, 30, 26)
WHITE = rgb(255, 255, 255)


def smile(k, cx, cz, w, h, lip=None, tongue=rgb(238, 120, 122), inside=rgb(150, 42, 46)):
    """벌린 웃는 입: 위가 완만하게 처진 반달"""
    u = (k.x - cx) / w
    top = cz - 0.18 * h * (1 - u ** 2)
    bot = cz - h * np.sqrt(np.clip(1 - u ** 2, 0, 1))
    m = (np.abs(u) < 1) & (k.z < top) & (k.z > bot) & k.front
    k.put(m, inside)
    k.put(m & (k.ell(cx, cz - h * 0.95, w * 0.62, h * 0.5) < 1), tongue)
    k.put(k.front & k.arc(cx, cz, w * 1.02, 0.18 * h, 180, 360, 0.022, 0), INK if lip is None else lip)


def dot_eye(k, x, z, rx, rz, c=INK):
    f = k.front
    k.put(f & (k.ell(x, z, rx, rz) < 1), c)
    k.put(f & (k.ell(x + rx * 0.3, z + rz * 0.38, rx * 0.34, rz * 0.28) < 1), WHITE)
    k.put(f & (k.ell(x - rx * 0.3, z - rz * 0.4, rx * 0.17, rz * 0.14) < 1), WHITE, 0.8)


# ───────────── 강아지 (뽀글이) ─────────────
def Ppogeuli(k):
    FUR, DARK, LIGHT = rgb(166, 102, 62), rgb(116, 66, 38), rgb(192, 126, 82)
    d = np.clip(curls(k.P, 13.0), 0, 1)
    t = np.clip((d - 0.25) / 0.55, 0, 1)[:, None]
    k.C[:] = LIGHT * (1 - t) + FUR * t
    e = np.clip((d - 0.55) / 0.35, 0, 1)[:, None] * 0.55
    k.C[:] = k.C * (1 - e) + DARK * e
    if k.part == "Head":
        f = k.front
        cx = -0.05                                     # 코가 튀어나온 곳
        face = k.ell(cx, 2.38, 0.46, 0.36)             # 얼굴은 짧은 털이라 매끈하게
        k.put(f & (face < 1), FUR, np.clip((1 - face) * 3, 0, 1) * 0.85)
        muz = k.ell(cx - 0.02, 2.26, 0.27, 0.17)
        k.put(f & (muz < 1), LIGHT, np.clip((1 - muz) * 3, 0, 1) * 0.7)
        k.soft(k.ell(-0.46, 2.24, 0.15, 0.10), rgb(226, 120, 92), 0.6)
        k.soft(k.ell(0.36, 2.24, 0.15, 0.10), rgb(226, 120, 92), 0.6)
        FR = rgb(84, 48, 32)                            # 안경테
        for ex, ez in ((-0.42, 2.556), (0.255, 2.547)):                  # 안경알 구멍 자리 = 메시에서 잰 값
            r = k.ell(ex, ez, 0.186, 0.188)
            k.put((r < 1) & (k.y < -0.45), FUR)
            dot_eye(k, ex + (0.045 if ex < 0 else -0.045), ez - 0.02, 0.074, 0.095)
            ro = k.ell(ex, ez, 0.243, 0.243)
            k.put((r > 0.955) & (ro < 1) & (k.y < -0.60), FR)
            k.put((r > (0.93 if ex < 0 else 0.86)) & (ro < 1.03) & (k.ny > -0.4) & (k.y < -0.62), FR)          # 테 두께(옆면·안벽)
        k.put(f & k.line([(-0.215, 2.60), (-0.15, 2.588), (-0.08, 2.585), (0.04, 2.60)], 0.058), FR)
        k.put(f & (k.ell(cx, 2.385, 0.075, 0.052) < 1), INK)
        k.put(f & (k.ell(cx - 0.02, 2.40, 0.022, 0.012) < 1), WHITE, 0.7)
        k.put(f & k.line([(cx, 2.34), (cx, 2.285)], 0.018), INK)
        smile(k, cx, 2.285, 0.115, 0.13)
        # 베레모: 왼쪽이 낮게 기운 선 위
        line = 3.235 + 0.36 * k.x
        hat = k.z > line - 0.02 - 0.10 * np.clip(np.abs(k.y + 0.05) / 0.7, 0, 1) ** 2 + 0.03
        k.put(hat, rgb(128, 28, 40))
        k.C[hat] *= (1 + 0.10 * (noise(k.P, 22, 5) - 0.5))[hat][:, None]
        rim = hat & (k.z < line + 0.05)
        k.put(rim, rgb(104, 20, 32), 0.7)
        return
    if k.part == "Body":
        for s in (-1, 1):                              # 흰 옷깃
            m = k.poly([(0.0, 1.90), (s * 0.06, 1.87), (s * 0.26, 1.72), (s * 0.46, 1.86), (s * 0.80, 1.88), (s * 0.80, 2.10), (0, 2.10)]) & (k.y < 0.05)
            k.put(m, rgb(250, 246, 238))
        k.put((k.z > 1.88) & (k.y >= 0.05), rgb(250, 246, 238))
        k.put(k.front & (k.line([(0, 1.90), (0.06, 1.87), (0.26, 1.72), (0.46, 1.86)], 0.016) | k.line([(0, 1.90), (-0.06, 1.87), (-0.26, 1.72), (-0.46, 1.86)], 0.016)), rgb(206, 196, 184))
    if k.part in ("LegL", "LegR"):
        k.put(k.z < 0.05, DARK, 0.6)


# ───────────── 곰 (꿀단지) ─────────────
def Kkuldanji(k):
    FUR, DEEP, LIGHT = rgb(246, 198, 62), rgb(232, 160, 46), rgb(253, 218, 112)
    k.C[:] = FUR
    if k.part == "Head":
        f, cx = k.front, -0.07
        ear = (k.ax > 0.5) & (k.z > 2.95) & (k.z < 3.5)
        for s in (-1, 1):
            e = k.ell(s * 0.78 - 0.02, 3.24, 0.145, 0.15)
            k.put(ear & (k.ny < 0.1) & (e < 1), rgb(238, 150, 70), np.clip((1 - e) * 4, 0, 1))
        muz = k.ell(cx, 2.30, 0.27, 0.20)
        k.put(f & (muz < 1), LIGHT, np.clip((1 - muz) * 4, 0, 1))
        k.soft(k.ell(-0.60, 2.30, 0.17, 0.13), rgb(244, 132, 72), 0.8)
        k.soft(k.ell(0.50, 2.30, 0.17, 0.13), rgb(244, 132, 72), 0.8)
        for ex in (-0.41, 0.29):
            dot_eye(k, ex, 2.52, 0.078, 0.102)
            k.put(f & k.arc(ex, 2.70, 0.075, 0.03, 20, 160, 0.026), rgb(196, 128, 36))
        k.put(f & (k.ell(cx - 0.02, 2.385, 0.085, 0.055) < 1), INK)
        k.put(f & (k.ell(cx - 0.04, 2.405, 0.028, 0.014) < 1), WHITE, 0.75)
        k.put(f & k.line([(cx - 0.02, 2.34), (cx - 0.02, 2.27)], 0.018), INK)
        smile(k, cx - 0.02, 2.27, 0.125, 0.15)
        for a in (-0.16, 0.0, 0.16):                  # 앞머리 결
            k.put(f & k.arc(cx + a, 2.96, 0.085, 0.10, 190, 350, 0.018), DEEP, 0.55)
        # 신문지 왕관
        rad = np.hypot(k.x + 0.045, k.y + 0.12)
        cr = (k.z > 3.262 + 0.05 * np.clip(np.abs(k.x + 0.04) / 0.55, 0, 1)) & (rad < 0.64) & ~((np.abs(k.x + 0.02) > 0.50) & (np.abs(k.y - 0.06) < 0.215) & (k.z < 3.48))
        k.put(cr, rgb(240, 234, 220))
        ang = np.arctan2(k.x + 0.045, -(k.y + 0.12))
        row = (k.z * 22) % 1
        word = noise(np.stack([ang * 9, np.floor(k.z * 22), ang * 0], 1), 1.0, 7)
        k.put(cr & (row < 0.36) & (word > 0.42) & (k.z > 3.34) & (np.abs((ang * 2.2) % 1 - 0.5) < 0.42), rgb(150, 146, 140), 0.65)
        k.put(cr & (np.abs(k.z - 3.40 - 0.02 * np.sin(ang * 3)) < 0.008), rgb(200, 192, 176))
    if k.part == "Body":
        b = k.ell(0, 1.10, 0.42, 0.42)
        k.put(k.front & (b < 1), LIGHT, np.clip((1 - b) * 2.2, 0, 1) * 0.55)
    if k.part in ("LegL", "LegR"):
        k.put((k.z < 0.06), DEEP, 0.5)
        for a in (-0.09, 0.09):
            c = 0.33 if k.part == "LegL" else -0.30
            k.put(k.front & k.line([(c + a, 0.07), (c + a, 0.17)], 0.018), DEEP, 0.8)


# ───────────── 토끼 (설기) ─────────────
def Mochi(k):
    FUR, PINK = rgb(252, 240, 238), rgb(246, 176, 182)
    BLUE, SKIRT, SHIRT = rgb(112, 160, 208), rgb(158, 204, 234), rgb(252, 250, 246)
    k.C[:] = FUR
    if k.part == "Head":
        f = k.front
        for ex, ez, r in ((-0.35, 3.45, 8), (0.33, 3.50, -3)):
            e = k.ell(ex, ez, 0.135, 0.31, r)
            k.put((k.ny < 0.05) & (k.z > 3.1) & (e < 1), PINK, np.clip((1 - e) * 5, 0, 1))
        for s in (-1, 1):
            k.soft(k.ell(s * 0.47, 2.33, 0.145, 0.115), rgb(250, 150, 150), 0.85)
            k.put(f & k.arc(s * 0.265, 2.475, 0.088, 0.085, 15, 165, 0.036), INK)   # 웃는 눈 ^^
        k.put(f & (k.ell(0, 2.415, 0.05, 0.034) < 1), rgb(240, 120, 136))
        k.put(f & k.line([(0, 2.385), (0, 2.345)], 0.016), INK)
        smile(k, 0, 2.345, 0.105, 0.135)
        bow = k.poly([(0.0, 3.07), (0.0, 3.36), (0.10, 3.38), (0.24, 3.23), (0.40, 3.19), (0.50, 3.215), (0.64, 3.22), (0.63, 3.03), (0.53, 2.94), (0.41, 2.985), (0.34, 3.06), (0.18, 3.06)]) & (k.y < -0.205)
        k.put(bow, rgb(240, 128, 164))
        k.put(bow & (k.ell(0.31, 3.13, 0.062, 0.085) < 1), rgb(222, 96, 138))
        k.put(bow & (k.line([(0.26, 3.14), (0.13, 3.20)], 0.018) | k.line([(0.36, 3.11), (0.48, 3.08)], 0.018)), rgb(222, 96, 138))
        return
    if k.part == "Body":
        k.C[:] = SHIRT
        edge = np.where(k.y < 0.02, 1.43 + 0.56 * k.ax, 1.34 + 0.95 * k.x ** 2)
        v = (k.y < 0) & (k.ax < 0.60 * (k.z - 1.46))                    # 앞 V
        col = (k.z > edge) & ~v
        k.put(col, BLUE)
        dist = (k.z - edge) * np.where(k.y < 0.02, 0.87, 1.0)
        k.put(col & (dist > 0.045) & (dist < 0.075), WHITE)
        k.put(col & (dist > 0.105) & (dist < 0.135), WHITE)
        k.put(v & (k.z > 1.80), FUR)
        for s in (-1, 1):                                               # 분홍 스카프
            k.put((k.y < 0) & k.poly([(s * 0.01, 1.50), (s * 0.09, 1.46), (s * 0.235, 1.12), (s * 0.13, 1.03), (s * 0.02, 1.28)]), rgb(244, 138, 160))
            k.put((k.y < 0) & k.line([(s * 0.05, 1.42), (s * 0.13, 1.14)], 0.016), rgb(222, 104, 134))
        k.put((k.y < 0) & (k.ell(0, 1.50, 0.075, 0.07) < 1), rgb(232, 112, 142))
        sk = k.z < 1.0                                                  # 주름치마
        ang = np.arctan2(k.x, -k.y)
        p = (ang / (2 * math.pi) * 22) % 1
        k.put(sk, SKIRT)
        k.C[sk] *= (0.90 + 0.12 * p)[sk][:, None]
        k.put(sk & (p < 0.06), rgb(112, 162, 204), 0.8)
        k.put((k.z >= 0.975) & (k.z < 1.02), rgb(112, 162, 204))
        k.put((k.z < 0.655) & (k.nz < -0.4), rgb(112, 162, 204))
        return
    if k.part.startswith("Arm"):
        t = k.arm((0.42, 1.80), (1.06, 1.20))
        k.put(t < 0.66, SHIRT)
        k.put((t > 0.46) & (t < 0.66), BLUE)
        k.put((t > 0.51) & (t < 0.54), WHITE)
        k.put((t > 0.585) & (t < 0.615), WHITE)
    if k.part.startswith("Leg"):
        c = 0.30 if k.part == "LegL" else -0.29
        for a in (-0.08, 0.08):
            k.put(k.front & k.line([(c + a, 0.05), (c + a, 0.15)], 0.016), rgb(226, 190, 190))


# ───────────── 고양이 (고등어 아저씨) ─────────────
def Godeungeo(k):
    FUR, DARK, LIGHT = rgb(146, 142, 140), rgb(92, 88, 88), rgb(178, 174, 170)
    TANK, GREEN = rgb(244, 236, 222), rgb(38, 122, 64)
    k.C[:] = FUR
    if k.part == "Head":
        f = k.front
        for s in (-1, 1):                                               # 귀 안
            m = k.poly([(s * 0.665, 3.46), (s * 0.60, 3.72), (s * 0.53, 3.755), (s * 0.42, 3.60), (s * 0.46, 3.50)]) & (k.ny < 0.1)
            k.put(m, rgb(236, 150, 140))
        top = (k.z > 3.22)                                              # 이마에서 뒤통수로 가는 줄 3개
        for c, w, z0 in ((0, 0.062, 3.26), (0.205, 0.058, 3.36), (-0.205, 0.058, 3.36)):
            ww = w * np.clip((k.z - z0) / 0.14, 0, 1) ** 0.6
            k.put((np.abs(k.x - c) < ww) & (k.z > z0) & (k.y < 0.45), DARK)
        for z0, y1 in ((2.93, 0.5), (2.72, 0.42), (3.14, 0.4)):         # 볼·옆머리 줄
            h = 0.048 * (np.clip((k.y + 0.46) / 0.25, 0, 1) * np.clip((y1 + 0.04 - k.y) / 0.25, 0, 1)) ** 0.7
            k.put((k.ax > 0.55) & (np.abs(k.z - z0 - 0.06 * (k.y + 0.2)) < h) & (k.y < y1), DARK)
        for z0 in (2.70, 2.95, 3.2):                                    # 뒤통수 줄
            k.put((k.y > 0.3) & (np.abs(k.z - z0 + 0.12 * k.ax) < 0.045 * np.clip(1 - k.ax / 0.5, 0, 1) ** 0.5), DARK)
        for s in (-1, 1):
            e = k.ell(s * 0.385, 2.945, 0.185, 0.115)
            lid = k.z < 2.985 + 0.10 * (k.ax - 0.385)                   # 안쪽이 처진 눈꺼풀 = 심술
            k.put(f & (e < 1.14), DARK)
            k.put(f & (e < 1) & ~lid, rgb(122, 118, 116))
            k.put(f & (e < 1) & lid, rgb(250, 208, 70))
            k.put(f & (k.ell(s * 0.345, 2.945, 0.062, 0.088) < 1) & lid, rgb(60, 36, 24))
            k.put(f & (k.ell(s * 0.345 + 0.018, 2.965, 0.018, 0.016) < 1), WHITE)
            k.put(f & k.line([(s * 0.20, 2.975 - 0.012), (s * 0.385, 2.987), (s * 0.565, 3.005)], 0.030), INK)
            k.put(f & k.line([(s * 0.22, 2.83), (s * 0.33, 2.79)], 0.016, 0.8), DARK)
            for a, b in (((s * 0.52, 2.67), (s * 0.80, 2.72)), ((s * 0.52, 2.62), (s * 0.80, 2.60)), ((s * 0.52, 2.57), (s * 0.77, 2.49))):
                k.put(k.line([a, b], 0.014, 0.7) & (k.y < -0.12), INK)
        k.put(f & k.line([(0.20, 3.10), (0.28, 3.14), (0.34, 3.115), (0.44, 3.17)], 0.024, 0.6), INK)     # 꿈틀한 눈썹
        k.put(f & k.line([(-0.44, 3.11), (-0.22, 3.085)], 0.022, 0.6), DARK)
        W, G = rgb(246, 242, 234), rgb(206, 200, 190)                   # 수염
        fr = k.y < -0.50
        k.put(fr & (k.ell(0, 2.42, 0.235, 0.20) < 1), W)
        for s in (-1, 1):
            k.put(fr & (k.ell(s * 0.155, 2.635, 0.20, 0.088, -s * 24) < 1), W)
            k.put(fr & k.line([(s * 0.02, 2.60), (s * 0.15, 2.555), (s * 0.30, 2.515)], 0.018, 0.5), G)
            for a in (0.07, 0.15):
                k.put(fr & k.line([(s * a, 2.47), (s * a * 0.75, 2.30)], 0.014, 0.8), G)
            k.put(fr & k.line([(s * 0.10, 2.67), (s * 0.24, 2.60)], 0.013, 0.8), G)
        k.put(fr & (k.ell(0, 2.555, 0.06, 0.022) < 1), rgb(120, 62, 58))
        k.put(f & (k.poly([(-0.085, 2.775), (0.085, 2.775), (0.03, 2.70), (-0.03, 2.70)]) | (k.ell(0, 2.775, 0.085, 0.032) < 1)), rgb(238, 138, 136))
        return
    if k.part in ("Body", "LegL", "LegR"):
        if k.part == "Body":
            k.put(k.z > 1.36, TANK)
            neck = (k.y < 0.1) & (k.z > 2.02 + 1.9 * k.x ** 2)
            hole = (k.ax > 0.53) & (k.z > 1.72 + 3.0 * np.clip(0.70 - k.ax, 0, 1)) & (np.abs(k.y - 0.12) < 0.42)
            k.put(neck | hole, FUR)
            rim = ((np.abs(k.z - 2.02 - 1.9 * k.x ** 2) < 0.022) & (k.y < 0.1) & (k.ax < 0.5))
            k.put(rim, rgb(222, 210, 192))
            pants = (k.z <= 1.36) & ~((k.y > 0.66) | ((k.y > 0.55) & (np.hypot(k.x, k.z - 1.26) < 0.12)))
        else:
            pants = k.z > 0.17
        k.put(pants, GREEN)
        side = pants & (k.ax > 0.45) & (np.sign(k.x) * k.nx > 0.35)
        yc = -0.02 + 0.05 * (k.z - 0.7)
        for o in (-0.075, 0.055):
            k.put(side & (np.abs(k.y - yc - o) < 0.035), rgb(244, 242, 234))
        k.put(pants & (k.z > 1.285), rgb(30, 102, 52))
        if k.part == "Body":
            for s in (-1, 1):                                          # 허리끈
                k.put((k.y < -0.2) & k.line([(s * 0.03, 1.27), (s * 0.085, 1.16), (s * 0.075, 0.98)], 0.036), rgb(246, 242, 232))
            k.put((k.y < -0.2) & (k.ell(0, 1.27, 0.05, 0.032) < 1), rgb(246, 242, 232))
            tail = k.y > 0.66
            k.put(tail & ((k.y * 9) % 1 < 0.45), DARK)
        else:
            k.put((k.z > 0.17) & (k.z < 0.235), rgb(30, 102, 52))
            c = 0.40 if k.part == "LegL" else -0.40
            for a in (-0.09, 0.09):
                k.put(k.front & k.line([(c + a, 0.02), (c + a, 0.11)], 0.018), DARK)
    if k.part.startswith("Arm"):
        t = k.arm((0.50, 2.16), (1.30, 1.48))
        for a in (0.18, 0.36, 0.54, 0.70):
            k.put((np.abs(t - a) < 0.034 + 0.012 * np.sin(k.y * 14)) & (k.nz > -0.55), DARK)
        k.put(t > 0.84, LIGHT)


# ───────────── 다람쥐 (도토리) ─────────────
def Dotori(k):
    FUR, DARK, LIGHT = rgb(132, 130, 134), rgb(82, 80, 86), rgb(214, 210, 208)
    NAVY, DEEP, GOLD = rgb(42, 82, 148), rgb(28, 56, 108), rgb(240, 190, 74)
    k.C[:] = FUR
    if k.part == "Head":
        f = k.front
        mask = k.ell(0, 2.16, 0.60, 0.36)                                # 밝은 볼·주둥이
        k.put((k.y < 0.0) & (mask < 1), LIGHT, np.clip((1 - mask) * 5, 0, 1))
        for s in (-1, 1):
            e = k.ell(s * 0.30, 2.50, 0.14, 0.17)
            k.put(f & (e < 1), LIGHT, np.clip((1 - e) * 4, 0, 1))
        stripe = (k.ax < 0.085 * np.clip((k.z - 2.46) / 0.25, 0, 1)) & (k.z < 3.05) & (k.y < 0)
        k.put(stripe, DARK)
        for s in (-1, 1):
            k.put(f & k.line([(s * 0.46, 2.60), (s * 0.60, 2.86)], 0.06, 0.6), DARK)
            k.soft(k.ell(s * 0.50, 2.30, 0.135, 0.115), rgb(246, 144, 128), 0.85)
            dot_eye(k, s * 0.305, 2.485, 0.074, 0.098)
        k.put(f & (k.ell(0, 2.375, 0.072, 0.048) < 1), INK)
        k.put(f & (k.ell(-0.02, 2.392, 0.024, 0.012) < 1), WHITE, 0.75)
        k.put(f & k.line([(0, 2.335), (0, 2.275)], 0.018), INK)
        smile(k, 0, 2.275, 0.12, 0.14)
        # 모자
        back = np.clip((k.y + 0.40) / 0.65, 0, 1)
        cap = k.z > 3.20 - 0.27 * back
        cap |= (k.y < -0.40) & (k.z > 3.12)
        visor = (k.y < -0.36) & (k.z > 3.035 - 0.03 * np.clip((-k.y - 0.6) / 0.3, 0, 1)) & (k.z < 3.215 - 0.22 * k.x ** 2)
        k.put(cap, NAVY)
        ear = np.hypot((k.y + 0.10) / 0.27, (k.z - 3.10) / 0.275)
        es = (k.ax > 0.42) & (ear < 1) & (np.abs(k.nx) > 0.2)
        k.put(es, FUR)
        k.put(es & (np.hypot((k.y + 0.12) / 0.14, (k.z - 3.09) / 0.17) < 1), rgb(238, 160, 150))
        zb = 3.318 - 0.36 * k.x ** 2
        band = (np.abs(k.z - zb) < 0.048) & (k.y < -0.36)
        k.put((k.z < zb) & (k.z > 3.10) & (k.y < -0.36), DEEP)
        k.put(visor, rgb(32, 36, 50))
        k.put(band, GOLD)
        k.put(band & (np.abs(k.z - zb) < 0.008), rgb(206, 150, 44))
        fr = k.y < -0.5                                                 # 금 배지 (방패 + 별)
        k.put(fr & k.poly([(-0.115, 3.60), (0, 3.64), (0.115, 3.60), (0.10, 3.47), (0, 3.40), (-0.10, 3.47)]), GOLD)
        k.put(fr & k.star(k.x, k.z, 0, 3.525, 0.066), rgb(255, 232, 150))
        return
    if k.part == "Body":
        tail = (k.y > 0.50) | ((k.y > 0.30) & (k.z < 1.02) & (k.ax < 0.28) & (k.nz > -2) & (k.y > 0.42))
        jac = (k.z > 0.955) & ~tail
        k.put(jac, NAVY)
        k.put(jac & (k.z < 1.0), DEEP)
        fr = jac & (k.y < 0)
        shirt = fr & (k.ax < 0.56 * (k.z - 1.46))
        k.put(shirt, rgb(250, 248, 244))
        k.put(fr & (k.poly([(-0.045, 1.80), (0.045, 1.80), (0.065, 1.60), (0, 1.50), (-0.065, 1.60)])), rgb(30, 38, 66))
        for s in (-1, 1):                                               # 옷깃
            lap = k.poly([(s * 0.02, 1.45), (s * 0.20, 1.80), (s * 0.33, 1.80), (s * 0.30, 1.64), (s * 0.235, 1.63), (s * 0.24, 1.58)])
            k.put(fr & lap, DEEP)
        k.put(fr & (np.abs(k.x) < 0.010) & (k.z < 1.45), DEEP)
        for z in (1.36, 1.20, 1.06):
            k.put(fr & (k.ell(0.055, z, 0.036, 0.036) < 1), GOLD)
        k.put(fr & k.star(k.x, k.z, -0.30, 1.48, 0.07), GOLD)
        k.put((k.z > 1.84) & jac, DEEP)
        # 가방끈 (손님 오른 어깨 → 왼 허리)
        if True:
            s1 = (k.y < 0.02) & k.line([(-0.36, 1.90), (0.50, 1.06), (0.66, 0.90)], 0.085)
            s2 = (k.y >= 0.02) & k.line([(-0.36, 1.90), (0.50, 1.06), (0.66, 0.90)], 0.085)
            k.put((s1 | s2) & jac, rgb(128, 72, 40))
        k.put(tail, FUR)
        stripe = np.abs(np.abs(k.x) - 0.20) < 0.07
        mid = k.ax < 0.055
        k.put(tail & (stripe | mid) & (k.y > 0.62), DARK)
        edge = k.ax > 0.40
        k.put(tail & edge & (k.y > 0.62), rgb(168, 165, 166))
        return
    if k.part.startswith("Arm"):
        t = k.arm((0.42, 1.84), (1.05, 1.24))
        k.put(t < 0.74, NAVY)
        k.put((t > 0.60) & (t < 0.74), DEEP)
        k.put((t > 0.645) & (t < 0.685), GOLD)
    if k.part.startswith("Leg"):
        k.put(k.z < 0.16, DARK, 0.6)


# ───────────── 부엉이 ─────────────
def Owl(k):
    PUR, DEEP, LIL = rgb(122, 78, 172), rgb(92, 54, 142), rgb(206, 178, 226)
    NAVY, GOLD = rgb(42, 52, 130), rgb(246, 196, 72)
    k.C[:] = PUR
    if k.part == "Head":
        f = k.front
        cx = 0.02
        # 이마 깃털 점무늬
        for i, (x, z) in enumerate(((-0.52, 2.98), (-0.26, 2.93), (0.0, 2.96), (0.28, 2.93), (0.54, 2.98), (-0.40, 2.84), (-0.13, 2.80), (0.16, 2.80), (0.43, 2.84))):
            k.put(f & (k.ell(x + cx, z, 0.042, 0.062) < 1), rgb(160, 116, 206))
        for z0 in (2.35, 2.6, 2.85):                                    # 뒤통수 깃털 줄
            ang = np.arctan2(k.x, k.y)
            w = np.abs(((ang * 3.2 + (z0 * 2)) % 1) - 0.5)
            k.put((k.y > 0.0) & (np.abs(k.z - z0 - 0.10 * (w * 2) ** 2) < 0.022 * np.clip(k.y / 0.45, 0, 1)), DEEP)
        disc = np.minimum(k.ell(-0.29 + cx, 2.36, 0.375, 0.395), k.ell(0.31 + cx, 2.36, 0.375, 0.395))
        k.put(f & (disc < 1.07) & (k.y < -0.2), DEEP)
        k.put(f & (disc < 1) & (k.y < -0.2), LIL)
        for s in (-1, 1):
            ex = s * 0.315 + cx
            e = k.ell(ex, 2.365, 0.225, 0.205)
            lid = k.z > 2.425 + 0.05 * (s * (k.x - ex))                  # 나른한 눈꺼풀 (바깥이 올라감)
            k.put(f & (e < 1.07), INK)
            k.put(f & (e < 1), rgb(252, 214, 96))
            k.put(f & (k.ell(ex - s * 0.045, 2.345, 0.105, 0.118) < 1), rgb(52, 32, 40))
            k.put(f & (k.ell(ex - s * 0.045 + 0.032, 2.385, 0.032, 0.032) < 1), WHITE)
            k.put(f & (e < 1.07) & lid, rgb(152, 108, 206))
            k.put(f & (e < 1.07) & lid & (k.z > 2.50 + 0.05 * (s * (k.x - ex))), rgb(176, 134, 222))
            k.put(f & (e < 1.08) & (np.abs(k.z - 2.425 - 0.05 * (s * (k.x - ex))) < 0.017), INK)
            for a, b in (((0.21, 2.46), (0.315, 2.52)), ((0.215, 2.43), (0.335, 2.455)), ((0.19, 2.49), (0.28, 2.575))):
                k.put(f & k.line([(ex + s * a[0], a[1]), (ex + s * b[0], b[1])], 0.026, 0.6), INK)
            k.put((k.z > 3.02) & (k.ell(s * 0.70, 3.06, 0.07, 0.12, -s * 30) < 1) & (k.ny < 0.2), LIL, 0.8)
        beak = (k.ell(0.02, 2.225, 0.12, 0.15) < 1) & (k.y < -0.56)
        k.put(beak, GOLD)
        k.put(beak & k.line([(-0.08, 2.17), (0.02, 2.145), (0.12, 2.17)], 0.018), rgb(206, 138, 36))
        return
    if k.part == "Body":
        belly = (k.z < 1.66) & (k.y < 0.10) & (np.hypot(k.x / 0.90, (k.z - 1.0) / 0.80) < 1.0)
        under = (k.z < 0.42) & (k.ax < 0.62) & (k.y < 0.55)
        bel = belly | under
        k.put(bel, rgb(170, 130, 208))
        # 배 깃털 (물고기 비늘 모양 U)
        row_h = 0.155
        r = np.floor((k.z - 0.42) / row_h)
        u = (k.x / 0.21 + 0.5 * (r % 2)) % 1 - 0.5
        v = (k.z - 0.42) / row_h - r
        d = np.hypot(u * 0.21 / 0.092, (v - 1.0) * row_h / 0.135)
        scal = bel & k.front & (np.abs(d - 0.93) < 0.11) & (k.z < 1.50) & (k.z > 0.5) & (k.ell(0, 1.0, 0.64, 0.58) < 1)
        k.put(scal, rgb(116, 74, 166))
        cape = ~bel
        k.put(cape, NAVY)
        inner = cape & (k.ny < -0.2) & (k.z < 1.55) & (k.y > 0.0)
        k.put(inner, rgb(30, 38, 102))
        out = cape & ~inner
        ang = np.arctan2(k.x, k.y)
        for i, (a, z, r_) in enumerate(((0, 1.62, .10), (.55, 1.78, .06), (-.6, 1.72, .075), (.38, 1.25, .085), (-.35, 1.18, .07), (.95, 1.45, .08),
                                        (-.98, 1.38, .085), (0.05, .82, .09), (.62, .80, .07), (-.66, .78, .085), (1.25, 1.02, .075), (-1.28, .98, .07),
                                        (.28, .55, .055), (-.30, .52, .06), (1.0, .62, .07), (-1.02, .60, .06), (1.5, 1.35, .06), (-1.5, 1.32, .06))):
            k.put(out & (k.y > -0.1) & k.star(ang * 0.95, k.z, a * 0.95, z, r_, 0.3 * i), GOLD)
        for x, z, r_ in ((-0.52, 1.84, .06), (0.52, 1.84, .06), (-0.78, 1.70, .05), (0.78, 1.70, .05), (-0.27, 1.76, .045), (0.29, 1.76, .045)):
            k.put(out & (k.y < -0.05) & k.star(k.x, k.z, x, z, r_), GOLD)
        k.put(out & (k.z < 0.43) & (k.z > 0.0), GOLD, 0.9)
        moon = (k.ell(0.02, 1.80, 0.10, 0.105) < 1) & ~(k.ell(0.065, 1.83, 0.082, 0.088) < 1) & (k.y < -0.3)
        k.put((k.ell(0.02, 1.80, 0.135, 0.14) < 1) & (k.y < -0.3), rgb(30, 38, 102))
        k.put(moon, GOLD)
        return
    if k.part.startswith("Arm"):
        k.C[:] = rgb(112, 70, 164)
        r = np.floor(k.z / 0.14)
        u = (k.x / 0.19 + 0.5 * (r % 2)) % 1 - 0.5
        v = k.z / 0.14 - r
        d = np.hypot(u * 0.19 / 0.083, (v - 1.0) * 0.14 / 0.12)
        k.put((np.abs(d - 0.93) < 0.11) & (np.abs(k.ny) > 0.25), rgb(150, 106, 204))
    if k.part.startswith("Leg"):
        k.C[:] = rgb(170, 130, 208)
        k.put(k.z < 0.235, rgb(240, 172, 62))
        c = 0.44 if k.part == "LegL" else -0.44
        for a in (-0.07, 0.07):
            k.put((k.y < -0.02) & (k.nz > 0.1) & (k.z < 0.14) & (np.abs(k.x - c * 1.08 - a) < 0.011), rgb(196, 122, 34))


# ───────────── 병아리 (퐁퐁이) ─────────────
def Pongpong(k, plain=False):
    YEL, DEEP, LIGHT = rgb(252, 212, 84), rgb(238, 178, 56), rgb(255, 228, 130)
    HAT, HATD, DRESS = rgb(152, 202, 236), rgb(112, 166, 210), rgb(160, 206, 236)
    ORA = rgb(246, 148, 48)
    k.C[:] = YEL
    if k.part == "Head":
        f, cx = k.front, 0.0                           # 부리가 튀어나온 곳 = 한가운데 (예전 그림은 0.1 옆에 그려져 입이 어긋났음)
        brim = 2.70 - 0.275 * (k.y + 0.87)                              # 앞이 높고 뒤가 낮은 챙
        for ex in (cx - 0.265, cx + 0.265):
            k.put(f & k.arc(ex, 2.265, 0.082, 0.085, 15, 165, 0.036), INK)    # 웃는 눈
        k.soft(k.ell(cx - 0.45, 2.12, 0.135, 0.105), rgb(250, 146, 96), 0.85)
        k.soft(k.ell(cx + 0.44, 2.12, 0.135, 0.105), rgb(250, 146, 96), 0.85)
        # 벌린 부리: 아랫부리(주황 테) → 입속(빨강·혀) → 윗부리
        g = k.y < -0.45
        low = (k.ell(cx, 2.075, 0.205, 0.235) < 1) & (k.z < 2.10)
        k.put(g & low, rgb(236, 128, 36))
        ins = (k.ell(cx, 2.075, 0.155, 0.175) < 1) & (k.z < 2.09)
        k.put(g & ins, rgb(164, 44, 44))
        k.put(g & ins & (k.ell(cx, 1.925, 0.105, 0.085) < 1), rgb(240, 124, 120))
        u = np.abs(k.x - cx) / 0.275
        up = (u < 1) & (k.z > 2.075 + 0.045 * u ** 2 - 0.02) & (k.z < 2.075 + 0.195 * (1 - u ** 1.6) + 0.035)
        k.put(g & up, ORA)
        k.put(g & up & (k.z < 2.085 + 0.045 * u ** 2), rgb(214, 108, 26))
        for s in (-1, 1):
            k.put(g & (k.ell(cx + s * 0.045, 2.205, 0.016, 0.010) < 1), rgb(190, 92, 22))
        # 모자
        hat = k.z > brim - 0.03 + 0.10 * np.clip(k.ax - 0.55, 0, 1)
        head_in = np.hypot(k.x / 0.755, (k.y - 0.06) / 0.755) < 1
        und = (k.nz < -0.1) & (k.z > 2.16 - 0.06 * k.y) & ~((k.z < brim - 0.06) & head_in)
        k.put(und | (~head_in & (k.z > brim - 0.22)), HATD)                # 챙 안쪽 (부리는 챙보다 훨씬 아래라 안 걸림)
        k.put(hat & (k.nz >= -0.1), HAT)
        h = k.z - brim
        k.put(hat & (np.abs(h - 0.17) < 0.012) & (k.nz >= -0.1), HATD)
        k.put(hat & (np.abs(h - 0.05) < 0.008) & (((np.arctan2(k.x, -k.y) * 12) % 1) < 0.6) & (k.nz >= -0.1), HATD)
        return
    if k.part == "Body" and not plain:
        hem = 0.80 + 0.045 * np.cos(np.arctan2(k.x, -k.y) * 2)
        dr = k.z > hem
        k.put(dr, DRESS)
        k.put(dr & (k.z < hem + 0.035), HATD)
        for s in (-1, 1):                                               # 흰 둥근 옷깃
            k.put((k.y < 0) & (k.ell(s * 0.19, 1.60, 0.20, 0.135) < 1), rgb(252, 250, 246))
            k.put((k.y < 0) & (np.abs(k.ell(s * 0.19, 1.60, 0.20, 0.135) - 1) < 0.07) & (k.z < 1.62), HATD)
        k.put(dr & (k.z > np.where(k.y >= -0.05, 1.58, 1.62)), rgb(252, 250, 246))
        for z in (1.32, 1.10):
            k.put(dr & k.front & (k.ell(0, z, 0.042, 0.042) < 1), rgb(252, 250, 246))
            k.put(dr & k.front & (np.abs(k.ell(0, z, 0.042, 0.042) - 1) < 0.22), HATD)
        st = k.line([(-0.42, 1.66), (0.50, 0.98), (0.80, 0.86)], 0.06)   # 노란 가방끈
        k.put(st & ((k.y < 0) | (k.ax < 0.80)) & (k.z > 0.80), DEEP)
    if k.part.startswith("Arm"):
        t = k.arm((0.45, 1.60), (1.06, 1.10))
        for a in (0.70, 0.83):
            k.put((np.abs(t - a) < 0.013) & (np.abs(k.ny) > 0.3), DEEP, 0.7)
    if k.part.startswith("Leg"):
        k.C[:] = ORA
        k.put(k.z > 0.42, YEL)
        c = 0.29 if k.part == "LegL" else -0.29
        for a in (-0.05, 0.05):
            k.put((k.y < 0.02) & (k.z < 0.16) & (np.abs(k.x - c - a) < 0.010) & (k.nz > 0), rgb(206, 104, 24))


PAINT = dict(Ppogeuli=Ppogeuli, Kkuldanji=Kkuldanji, Mochi=Mochi, Godeungeo=Godeungeo, Dotori=Dotori, Owl=Owl, Pongpong=Pongpong)
FURRY = dict(Ppogeuli=0.0, Kkuldanji=0.05, Mochi=0.022, Godeungeo=0.06, Dotori=0.06, Owl=0.05, Pongpong=0.045)


# ───────────── 소품 (몸통 조각에 합침): 색은 면 번호로 ─────────────
PROP = {}                                              # 색 번호 → 색


def prop_color(c):
    for i, v in PROP.items():
        if np.allclose(v, c):
            return i
    i = len(PROP) + 1
    PROP[i] = c
    return i


def ball(bm, lay, c, r, col, seg=(14, 9), R=Matrix.Identity(4)):
    n0 = set(bm.faces)
    bmesh.ops.create_uvsphere(bm, u_segments=seg[0], v_segments=seg[1], radius=1, matrix=Matrix.Translation(c) @ R @ Matrix.Diagonal((*r, 1)))
    for f in set(bm.faces) - n0:
        f[lay] = prop_color(col)


def box(bm, lay, c, size, col, bev, R=Matrix.Identity(4)):
    n0 = set(bm.faces)
    vs = bmesh.ops.create_cube(bm, size=1, matrix=Matrix.Translation(c) @ R @ Matrix.Diagonal((*size, 1)))["verts"]
    es = list({e for v in vs for e in v.link_edges})
    bmesh.ops.bevel(bm, geom=vs + es, offset=bev, segments=2, profile=0.5, affect="EDGES", clamp_overlap=True)
    for f in set(bm.faces) - n0:
        f[lay] = prop_color(col)


def add_props(cid, bms, plain):
    if cid == "Pongpong" and not plain:
        bm, lay = bms["Body"], bms["Body"].faces.layers.int.get("prop")
        c = Vector((0.50, -0.50, 0.90))                 # 병아리 얼굴 가방
        ball(bm, lay, c, (0.185, 0.115, 0.170), rgb(252, 204, 60), (16, 10))
        ball(bm, lay, c + Vector((0.02, -0.115, -0.01)), (0.052, 0.045, 0.030), rgb(244, 140, 44), (8, 6))
        for s in (-1, 1):
            ball(bm, lay, c + Vector((s * 0.075 + 0.01, -0.098, 0.045)), (0.020, 0.016, 0.024), INK, (8, 6))
        ball(bm, lay, c + Vector((0.0, 0.0, 0.175)), (0.03, 0.03, 0.045), rgb(238, 178, 56), (8, 6))
    if cid == "Dotori":
        bm, lay = bms["Body"], bms["Body"].faces.layers.int.get("prop")
        R = Matrix.Rotation(math.radians(38), 4, "Z") @ Matrix.Rotation(math.radians(-6), 4, "Y")
        c = Vector((0.54, -0.42, 0.94))                 # 우편 가방 + 편지
        box(bm, lay, c, (0.46, 0.19, 0.34), rgb(136, 78, 44), 0.05, R)
        box(bm, lay, c + R @ Vector((0, -0.055, 0.075)), (0.48, 0.12, 0.17), rgb(112, 60, 34), 0.035, R)
        box(bm, lay, c + R @ Vector((0, -0.125, 0.01)), (0.07, 0.03, 0.06), rgb(240, 190, 74), 0.01, R)
        for dx, a, col in ((-0.11, 10, rgb(252, 248, 238)), (0.05, -8, rgb(244, 236, 220)), (0.14, 14, rgb(252, 248, 238))):
            box(bm, lay, c + R @ Vector((dx, 0.03, 0.20)), (0.17, 0.02, 0.17), col, 0.004, R @ Matrix.Rotation(math.radians(a), 4, "Y"))
    if cid == "Owl":
        # 달: 뒷면에 구멍이 나 있던 것을 지우고 새 초승달 (앞에서 본 자리·크기는 같음)
        bm, lay = bms["Head"], bms["Head"].faces.layers.int.get("prop")
        old = [f for f in bm.faces if (lambda q: q.z > 3.09 and abs(q.x) < 0.44 and q.y < -0.02)(f.calc_center_median())]
        bmesh.ops.delete(bm, geom=old, context="FACES")
        bnd = [e for e in bm.edges if e.is_boundary]
        cap = bmesh.ops.holes_fill(bm, edges=bnd, sides=0)["faces"]
        bmesh.ops.triangulate(bm, faces=cap)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        n0 = set(bm.faces)
        C0, Ro, n = Vector((0.0, -0.26, 3.45)), 0.335, 22
        rings = []
        for i in range(n + 1):
            t = math.radians(62 + (332 - 62) * i / n)
            s = math.sin(math.pi * i / n)
            w = 0.012 + 0.105 * s ** 0.85                # 가운데가 통통, 끝은 뾰족
            mid = Ro - w
            ring = []
            for j in range(8):
                a = 2 * math.pi * j / 8
                rr = mid + w * math.cos(a)
                ring.append(bm.verts.new(C0 + Vector((rr * math.cos(t), w * 0.85 * math.sin(a), rr * math.sin(t)))))
            rings.append(ring)
        for A, B in zip(rings, rings[1:]):
            for j in range(8):
                bm.faces.new((A[j], A[(j + 1) % 8], B[(j + 1) % 8], B[j]))
        bm.faces.new(rings[0])
        bm.faces.new(rings[-1])
        new = list(set(bm.faces) - n0)
        bmesh.ops.recalc_face_normals(bm, faces=new)
        for f in new:
            f[lay] = prop_color(rgb(214, 214, 236))


# ───────────── 한 마리 만들기 ─────────────
def build(cid, plain=False):
    PROP.clear()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    bpy.ops.import_scene.gltf(filepath=os.path.join(NPC, SRC[cid]))
    bms = {}
    for n in PARTS:
        o = next(x for x in bpy.data.objects if x.type == "MESH" and x.name.startswith(f"{cid}_{n}"))
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.transform(bm, matrix=o.matrix_world, verts=bm.verts)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)         # UV 이음새로 갈라진 점 붙이기
        for uv in list(bm.loops.layers.uv.values()):
            bm.loops.layers.uv.remove(uv)
        # 일부만 뒤집힌 면 바로잡기 (자동 계산이 통째로 뒤집으면 = 부피가 줄면 안 씀)
        nm, v0 = [f.normal.copy() for f in bm.faces], bm.calc_volume(signed=True)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        bm.normal_update()
        if bm.calc_volume(signed=True) < v0 - 1e-4:
            bmesh.ops.reverse_faces(bm, faces=[f for f, q in zip(bm.faces[:], nm) if f.normal.dot(q) < 0])
            bm.normal_update()
        bm.faces.layers.int.new("prop")
        bms[n] = bm
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    if cid == "Pongpong":                                              # 오른발 면이 꼬여 구멍이 보임 → 왼다리를 거울로
        bms["LegR"].free()
        bms["LegR"] = bms["LegL"].copy()
        bmesh.ops.transform(bms["LegR"], matrix=Matrix.Scale(-1, 4, Vector((1, 0, 0))), verts=bms["LegR"].verts)
        bmesh.ops.reverse_faces(bms["LegR"], faces=bms["LegR"].faces[:])
    add_props(cid, bms, plain)
    root = bpy.data.objects.new("Customer_" + cid, None)
    sc.collection.objects.link(root)
    objs, boxes = {}, {}
    for group in (("Head",), PARTS[1:]):
        jb = bmesh.new()
        pl, pr = jb.faces.layers.int.new("part"), jb.faces.layers.int.new("prop")
        for n in group:
            t = bpy.data.meshes.new("t")
            bms[n].to_mesh(t)
            k0 = len(jb.faces)
            jb.from_mesh(t)
            jb.faces.ensure_lookup_table()
            pl = jb.faces.layers.int.get("part")
            for f in jb.faces[k0:]:
                f[pl] = PARTS.index(n)
        me = bpy.data.meshes.new(cid + group[0])
        jb.to_mesh(me)
        jb.free()
        for p in me.polygons:
            p.use_smooth = True
        o = bpy.data.objects.new(cid + group[0], me)
        sc.collection.objects.link(o)
        me.uv_layers.new(name="UVMap")
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(70), island_margin=0.004)
        sc.tool_settings.use_uv_select_sync = True
        bpy.ops.uv.select_all(action="SELECT")
        bpy.ops.uv.pack_islands(margin=0.004, rotate=True, scale=True, shape_method="CONCAVE")
        bpy.ops.object.mode_set(mode="OBJECT")
        img = paint(cid, me, "head" if group[0] == "Head" else "body", plain)
        mat = bpy.data.materials.new(f"{cid}_{'Head' if group[0] == 'Head' else 'Body'}")
        mat.use_nodes = True
        nt = mat.node_tree
        tx = nt.nodes.new("ShaderNodeTexImage")
        tx.image = img
        bs = nt.nodes["Principled BSDF"]
        bs.inputs["Roughness"].default_value = 0.85
        nt.links.new(tx.outputs["Color"], bs.inputs["Base Color"])
        # 다시 조각으로
        sb = bmesh.new()
        sb.from_mesh(me)
        pl = sb.faces.layers.int["part"]
        uvl = sb.loops.layers.uv.active
        for n in group:
            sub = bmesh.new()
            uv2 = sub.loops.layers.uv.new("UVMap")
            vm = {}
            for f in sb.faces:
                if f[pl] != PARTS.index(n):
                    continue
                vs = []
                for v in f.verts:
                    if v not in vm:
                        vm[v] = sub.verts.new(v.co)
                    vs.append(vm[v])
                try:
                    nf = sub.faces.new(vs)
                except ValueError:
                    continue
                for a, b in zip(f.loops, nf.loops):
                    b[uv2].uv = a[uvl].uv
            ps = [v.co for v in sub.verts]
            lo = Vector([min(p[i] for p in ps) for i in range(3)])
            hi = Vector([max(p[i] for p in ps) for i in range(3)])
            c = (lo + hi) / 2
            bmesh.ops.translate(sub, verts=sub.verts, vec=-c)
            m2 = bpy.data.meshes.new(f"{cid}_{n}")
            sub.to_mesh(m2)
            sub.free()
            for p in m2.polygons:
                p.use_smooth = True
            m2.materials.append(mat)
            q = bpy.data.objects.new(f"{cid}_{n}", m2)
            sc.collection.objects.link(q)
            q.parent = root
            q.location = c
            objs[n], boxes[n] = q, (c, hi - lo)
        sb.free()
        bpy.data.objects.remove(o, do_unlink=True)
    for o in sc.objects:
        o.select_set(True)
    name = f"dalgona_customer_{cid}{'_yellow' if plain else ''}.glb"
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name), export_format="GLB", use_selection=True, export_image_format="JPEG", export_jpeg_quality=94)
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs.values())
    print(f"[tidy] {cid}{' (노란 몸)' if plain else ''} 삼각형 {tris}")
    return boxes


def paint(cid, me, tag, plain):
    """UV 칸마다 3D 자리·면 방향을 구해 그 손님의 칠하기 함수로 색을 정함"""
    me.calc_loop_triangles()
    nt = len(me.loop_triangles)
    vi = np.empty(nt * 3, dtype=np.int32)
    li = np.empty(nt * 3, dtype=np.int32)
    pi = np.empty(nt, dtype=np.int32)
    me.loop_triangles.foreach_get("vertices", vi)
    me.loop_triangles.foreach_get("loops", li)
    me.loop_triangles.foreach_get("polygon_index", pi)
    co = np.empty(len(me.vertices) * 3, dtype=np.float64)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    vn = np.array([v.normal[:] for v in me.vertices])
    uv = np.empty(len(me.loops) * 2, dtype=np.float64)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2) * SS - 0.5
    vi, li = vi.reshape(-1, 3), li.reshape(-1, 3)
    part = np.array([d.value for d in me.attributes["part"].data])
    prop = np.array([d.value for d in me.attributes["prop"].data])
    tri = np.full((SS, SS), -1, dtype=np.int32)
    bw = np.zeros((SS, SS, 3), dtype=np.float32)
    hard = np.zeros((SS, SS), dtype=bool)
    for t in range(nt):
        q = uv[li[t]]
        x0, y0 = np.maximum(np.floor(q.min(0)).astype(int) - 2, 0)
        x1, y1 = np.minimum(np.ceil(q.max(0)).astype(int) + 2, SS - 1)
        a, b, c = q
        d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if x1 < x0 or y1 < y0 or abs(d) < 1e-9:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        w0 = ((b[1] - c[1]) * (gx - c[0]) + (c[0] - b[0]) * (gy - c[1])) / d
        w1 = ((c[1] - a[1]) * (gx - c[0]) + (a[0] - c[0]) * (gy - c[1])) / d
        w2 = 1 - w0 - w1
        L = [np.hypot(*(b - c)), np.hypot(*(c - a)), np.hypot(*(a - b))]
        hgt = [abs(d) / max(v, 1e-9) for v in L]
        near = np.minimum(np.minimum(w0 * hgt[0], w1 * hgt[1]), w2 * hgt[2])      # 변까지 거리(텍셀)
        ins = near >= -1e-6
        sl = (slice(y0, y1 + 1), slice(x0, x1 + 1))
        use = ins | ((near > -1.6) & (tri[sl] < 0))
        use &= ~(hard[sl] & ~ins)
        tri[sl][use] = t
        W = np.stack([w0, w1, w2], -1)
        bw[sl][use] = W[use]
        hard[sl] |= ins
    m = tri >= 0
    T, B = tri[m], bw[m].astype(np.float64)
    P = np.einsum("ij,ijk->ik", B, co[vi[T]])
    N = np.einsum("ij,ijk->ik", np.clip(B, 0, 1), vn[vi[T]])
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
    col = np.zeros((len(T), 3), dtype=np.float32)
    pa, pr = part[pi[T]], prop[pi[T]]
    for i, n in enumerate(PARTS):
        s = (pa == i) & (pr == 0)
        if not s.any():
            continue
        k = Canvas(P[s], N[s], n)
        PAINT[cid](k, plain) if cid == "Pongpong" else PAINT[cid](k)
        if FURRY[cid]:
            k.fur(np.ones(len(k.x), dtype=bool), FURRY[cid])
        k.shade()
        col[s] = k.C
    for i, c in PROP.items():
        s = pr == i
        if s.any():
            k = Canvas(P[s], N[s], "prop")
            k.C[:] = c
            if cid == "Owl":                            # 달: 은빛 + 무지개빛 살짝
                h = k.z * 3.2 + k.x * 2.0
                k.C[:] = c + 0.06 * np.stack([np.sin(h * 2), np.sin(h * 2 + 2.1), np.sin(h * 2 + 4.2)], 1)
                k.put(noise(k.P, 26, 4) > 0.80, WHITE, 0.8)
            k.shade()
            col[s] = k.C
    a = np.zeros((SS, SS, 3), dtype=np.float32)
    a[m] = col
    for _ in range(14):                                # 섬 바깥으로 색 번지게 (밉맵 이음새)
        s = np.zeros_like(a)
        n = np.zeros((SS, SS), dtype=np.float32)
        for ax, d in ((0, 1), (0, -1), (1, 1), (1, -1)):
            mm = np.roll(m, d, ax)
            s += np.roll(a, d, ax) * mm[..., None]
            n += mm
        g = ~m & (n > 0)
        a[g] = s[g] / n[g][:, None]
        m = m | g
    f = SS // TEX
    w = m.reshape(TEX, f, TEX, f).sum((1, 3)).astype(np.float32)
    a = (a * m[..., None]).reshape(TEX, f, TEX, f, 3).sum((1, 3)) / np.maximum(w, 1)[..., None]
    a[w == 0] = col.mean(0)
    img = bpy.data.images.new(f"{cid}_{tag}", TEX, TEX, alpha=False)
    px = np.ones((TEX, TEX, 4), dtype=np.float32)
    px[..., :3] = a
    img.pixels.foreach_set(px.ravel())
    img.filepath_raw = os.path.join(OUT, f"{cid}{'_yellow' if plain else ''}_{tag}.png")
    img.file_format = "PNG"
    img.save()
    img.pack()
    return img


def write_rig(cid, boxes):
    """상자(가운데·크기)가 달라진 조각만 CustomerRig.lua에 다시 씀. 관절·손·입은 그대로"""
    p = os.path.join(REPO, "src", "shared", "CustomerRig.lua")
    s = open(p, encoding="utf-8", newline="").read()
    i = re.search(r"\t\t" + cid + r" = \{", s).start()
    j = s.find("\n\t\t},", i)
    seg = s[i:j]
    for n, (c, d) in boxes.items():
        pat = re.compile(r"(\t" + n + r" = \{ center = Vector3\.new\()([^)]*)(\), size = Vector3\.new\()([^)]*)(\))")
        g = pat.search(seg)
        old = [float(v) for v in (g.group(2) + "," + g.group(4)).split(",")]
        new = [-c.x, c.z, c.y, d.x, d.z, d.y]
        if max(abs(a - b) for a, b in zip(old, new)) > 0.004:
            f = ["%.3f, %.3f, %.3f" % tuple(new[:3]), "%.3f, %.3f, %.3f" % tuple(new[3:])]
            seg = seg[:g.start()] + g.group(1) + f[0] + g.group(3) + f[1] + g.group(5) + seg[g.end():]
            print(f"[tidy] 리그 {cid}.{n}: {old} → {[round(v, 3) for v in new]}")
    open(p, "w", encoding="utf-8", newline="").write(s[:i] + seg + s[j:])


for cid in IDS:
    plain = cid.endswith("_yellow")
    cid = cid.replace("_yellow", "")
    bx = build(cid, plain)
    if REPO and not plain:
        write_rig(cid, bx)
print("[tidy] done")
