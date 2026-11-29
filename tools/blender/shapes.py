# 달고나 도안 18종의 외곽선 (기획서 SYSTEMS_SPECIFICATION 6장 / ART_AND_ASSET_GUIDE 5장)
# 좌표: 단위 크기(대략 -1~1), y가 위. build()에서 게임 크기로 줄인다 (별 바깥 반지름 0.8 = 1.0 * 0.8).
# 모든 외곽선은 자기 자신과 교차하지 않는 닫힌 다각형(반시계 방향)이다.
# 일부 도안(물고기·새·나비·궁궐·호랑이·용 등)은 게임 오리지널 디자인이다.

import math

SCALE = 0.8


def _arc(cx, cy, r, a0, a1, n):
    return [(cx + math.cos(a0 + (a1 - a0) * i / n) * r, cy + math.sin(a0 + (a1 - a0) * i / n) * r) for i in range(n + 1)]


def _bezier(p0, p1, p2, p3, n):
    pts = []
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        pts.append((
            u ** 3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t ** 3 * p3[0],
            u ** 3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t ** 3 * p3[1],
        ))
    return pts


def _mirror(right_half):
    """x>=0 쪽 반을 (아래 가운데 → 위 가운데 순서로) 주면 좌우 대칭 외곽선을 만든다."""
    left = [(-x, y) for (x, y) in reversed(right_half[1:-1])]
    return right_half + left


def _dedupe(pts, eps=1e-4):
    out = []
    for p in pts:
        if not out or (abs(p[0] - out[-1][0]) > eps or abs(p[1] - out[-1][1]) > eps):
            out.append(p)
    if len(out) > 2 and abs(out[0][0] - out[-1][0]) < eps and abs(out[0][1] - out[-1][1]) < eps:
        out.pop()
    return out


def _polar(fn, n=120):
    return [(math.cos(2 * math.pi * i / n) * fn(2 * math.pi * i / n), math.sin(2 * math.pi * i / n) * fn(2 * math.pi * i / n)) for i in range(n)]


def circle():
    return _arc(0, 0, 0.92, 0, 2 * math.pi, 64)[:-1]


def square():
    h, r = 0.74, 0.08
    pts = []
    for cx, cy, a in ((h - r, -h + r, -math.pi / 2), (h - r, h - r, 0), (-h + r, h - r, math.pi / 2), (-h + r, -h + r, math.pi)):
        pts += _arc(cx, cy, r, a, a + math.pi / 2, 4)
    return pts


def triangle():
    pts = []
    R, r = 1.0, 0.07
    for k in range(3):
        a = math.radians(90 + 120 * k)  # 위 꼭짓점이 +y
        cx, cy = math.cos(a) * (R - 2 * r), math.sin(a) * (R - 2 * r) - 0.2
        pts += _arc(cx, cy, r, a - math.radians(60), a + math.radians(60), 4)
    return pts


def heart():
    pts = []
    for i in range(96):
        t = 2 * math.pi * i / 96
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((x / 17.0, (y + 2.5) / 17.0))
    return list(reversed(pts))


def star():
    pts = []
    for k in range(10):
        a = math.radians(90 + k * 36)
        r = 1.0 if k % 2 == 0 else 0.45
        pts.append((math.cos(a) * r, math.sin(a) * r))
    return pts


def umbrella():
    pts = []
    pts += _arc(0, 0, 0.95, 0, math.pi, 40)  # 우산 지붕 (오른쪽 → 위 → 왼쪽)
    # 왼쪽 아래 물결 2개 (-0.95 → -0.07)
    for k in range(2):
        x0 = -0.95 + k * 0.44
        for i in range(1, 9):
            f = i / 8
            pts.append((x0 + 0.44 * f, 0.12 * math.sin(math.pi * f)))
    # 손잡이 대 (왼쪽 면 아래로) + J 고리
    pts.append((-0.07, -0.66))
    pts += _arc(-0.21, -0.66, 0.14, 0, -math.pi, 10)[1:]
    pts.append((-0.47, -0.66))
    pts += _arc(-0.21, -0.66, 0.26, -math.pi, 0, 14)[1:]
    pts.append((0.05, 0.0))
    # 오른쪽 아래 물결 2개 (0.05 → 0.95)
    for k in range(2):
        x0 = 0.05 + k * 0.45
        for i in range(1, 9):
            f = i / 8
            pts.append((x0 + 0.45 * f, 0.12 * math.sin(math.pi * f)))
    return pts[:-1]


def flower():
    return _polar(lambda a: 0.5 + 0.45 * (0.5 + 0.5 * math.cos(5 * (a - math.pi / 2))) ** 0.7, 150)


def fish():
    upper = _bezier((0.95, 0.0), (0.75, 0.55), (-0.15, 0.6), (-0.5, 0.06), 24)
    tail = [(-0.95, 0.5), (-0.78, 0.0), (-0.95, -0.5)]
    lower = _bezier((-0.5, -0.06), (-0.15, -0.6), (0.75, -0.55), (0.95, 0.0), 24)
    return _dedupe(upper + tail + lower[:-1])


def bird():
    # 옆에서 본 작은 새: 머리(오른쪽 위) · 부리 · 둥근 몸 · 꼬리(왼쪽)
    pts = []
    pts += _bezier((0.95, 0.38), (0.78, 0.3), (0.7, 0.26), (0.62, 0.22), 4)  # 부리 아래
    pts += _bezier((0.62, 0.22), (0.75, -0.2), (0.5, -0.6), (0.0, -0.62), 12)  # 가슴 · 배
    pts += _bezier((0.0, -0.62), (-0.35, -0.62), (-0.55, -0.45), (-0.72, -0.3), 8)
    pts += [(-0.98, -0.42), (-0.9, -0.12)]  # 꼬리
    pts += _bezier((-0.9, -0.12), (-0.55, 0.05), (-0.2, 0.25), (0.1, 0.32), 10)  # 등
    pts += _bezier((0.1, 0.32), (0.2, 0.75), (0.65, 0.78), (0.72, 0.5), 12)  # 머리
    pts += _bezier((0.72, 0.5), (0.8, 0.46), (0.88, 0.42), (0.95, 0.38), 3)  # 부리 위
    return _dedupe(pts)


def butterfly():
    def r(a):
        upper = math.sin(a) > 0
        w = 1.0 if upper else 0.78
        return 0.2 + 0.78 * w * abs(math.sin(2 * a)) ** 0.65

    return _polar(r, 160)


def airplane():
    right = [(0.0, -0.78), (0.36, -0.92), (0.36, -0.8), (0.08, -0.6), (0.08, -0.1), (0.95, -0.28), (0.95, -0.12), (0.08, 0.32), (0.08, 0.72)]
    right += _arc(0.0, 0.72, 0.08, 0, math.pi / 2, 4)[1:]
    return _dedupe(_mirror(right))


def cross():
    w, arm_y0, arm_y1, arm = 0.17, 0.12, 0.44, 0.64
    right = [(0.0, -0.95), (w, -0.95), (w, arm_y0), (arm, arm_y0), (arm, arm_y1), (w, arm_y1), (w, 0.95), (0.0, 0.95)]
    return _dedupe(_mirror(right))


def sword():
    right = [(0.0, -0.98), (0.1, -0.9), (0.06, -0.8), (0.06, -0.45), (0.42, -0.42), (0.42, -0.32), (0.13, -0.3), (0.13, 0.72), (0.0, 0.98)]
    return _dedupe(_mirror(right))


def _chaikin(pts, sharp=(), it=2):
    """닫힌 다각형 모서리를 둥글게 (쿠키 틀 같은 부드러운 실루엣). sharp에 든 꼭짓점 번호는 뾰족하게 둔다."""
    keep = [i in sharp for i in range(len(pts))]
    for _ in range(it):
        out, ok = [], []
        n = len(pts)
        for i in range(n):
            p, q = pts[i], pts[(i + 1) % n]
            if keep[i]:
                out.append(p); ok.append(True)
            else:
                out.append((0.75 * p[0] + 0.25 * q[0], 0.75 * p[1] + 0.25 * q[1])); ok.append(False)
            if not keep[(i + 1) % n]:
                out.append((0.25 * p[0] + 0.75 * q[0], 0.25 * p[1] + 0.75 * q[1])); ok.append(False)
        pts, keep = out, ok
    return pts


# 범선은 실제 달고나 틀 사진처럼 단순한 실루엣으로 그린다.
def sailboat():
    # 배 몸통 + 큰 돛(오른쪽) + 작은 돛(왼쪽) + 돛대 끝 깃발
    return [
        (-0.62, -0.86), (0.62, -0.86), (0.92, -0.46), (0.06, -0.46), (0.06, -0.33), (0.72, -0.33), (0.06, 0.86),
        (0.06, 1.0), (-0.3, 0.92), (-0.04, 0.84), (-0.04, 0.6), (-0.62, -0.31), (-0.04, -0.31), (-0.04, -0.46), (-0.92, -0.46),
    ]



# ── 새 도안 첫 묶음 6종 (GDD 24장 D72, 2026-12-04: 외곽선 하나로 끝나는 "쉬움") ──
# 뽑기 판정(PpopgiRules)은 가장 가까운 선 위 점을 쓰므로, 외곽선의 서로 먼 부분끼리 너무 가까우면(얇은 끝·잘록한 목)
# 바늘이 반대쪽 선으로 넘어가 금이 갈 수 있다 → 가장 좁은 곳도 게임 크기 0.3 stud 이상 (tools/sim/ppopgi_sim.py로 확인).

def _circle_hits(c1, r1, c2, r2):
    """두 원의 교점 두 개 (c1에서 c2 방향 기준 왼쪽·오른쪽)."""
    dx, dy = c2[0] - c1[0], c2[1] - c1[1]
    d = math.hypot(dx, dy)
    a = (r1 * r1 - r2 * r2 + d * d) / (2 * d)
    h = math.sqrt(max(r1 * r1 - a * a, 0))
    mx, my = c1[0] + a * dx / d, c1[1] + a * dy / d
    return (mx - h * dy / d, my + h * dx / d), (mx + h * dy / d, my - h * dx / d)


def moon():
    # 초승달: 큰 원(가운데)에서 오른쪽 위로 옮긴 원을 뺀 모양. 끝은 살짝 둥글게 (뽑기 바늘이 넘어가지 않게)
    c1, r1 = (0.0, 0.0), 0.92
    c2, r2 = (0.52, 0.2), 0.7
    p, q = _circle_hits(c1, r1, c2, r2)  # p = 위 끝, q = 아래 끝
    a_p = math.atan2(p[1] - c1[1], p[0] - c1[0])
    a_q = math.atan2(q[1] - c1[1], q[0] - c1[0])
    if a_q < a_p:
        a_q += 2 * math.pi
    outer = _arc(c1[0], c1[1], r1, a_p, a_q, 56)  # 위 끝 → 왼쪽 → 아래 끝 (바깥 큰 호)
    b_q = math.atan2(q[1] - c2[1], q[0] - c2[0])
    b_p = math.atan2(p[1] - c2[1], p[0] - c2[0])
    if b_p > b_q:
        b_p -= 2 * math.pi
    inner = _arc(c2[0], c2[1], r2, b_q, b_p, 40)  # 아래 끝 → 작은 원의 왼쪽(큰 원 안) → 위 끝 (시계 방향)
    pts = outer + inner[1:-1]
    return _chaikin(_dedupe(pts), it=2)


def drop():
    # 물방울: 위가 뾰족, 아래가 둥긂
    pts = []
    n = 96
    for i in range(n):
        t = 2 * math.pi * i / n
        x = 0.78 * math.sin(t) * abs(math.sin(t / 2)) ** 1.15
        y = 0.95 * math.cos(t) - 0.1 * (1 - math.cos(t)) * 0.5
        pts.append((x, y))
    return pts


def _union_polar(circles, inside_extra=None, n=180, rmax=1.6):
    """원 여러 개(와 추가 영역)를 합친 모양의 외곽선: 가운데에서 바깥으로 쏜 선이 마지막으로 나가는 자리 (별 모양 영역만)."""
    def inside(x, y):
        for (cx, cy, r) in circles:
            if (x - cx) ** 2 + (y - cy) ** 2 <= r * r:
                return True
        return inside_extra(x, y) if inside_extra else False

    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n
        c, s = math.cos(a), math.sin(a)
        r = rmax
        while r > 0 and not inside(c * r, s * r):
            r -= 0.01
        lo, hi = r, r + 0.01  # 이분 탐색으로 다듬기
        for _ in range(12):
            mid = (lo + hi) / 2
            if inside(c * mid, s * mid):
                lo = mid
            else:
                hi = mid
        pts.append((c * lo, s * lo))
    return pts


def cloud():
    # 구름: 위쪽 볼록볼록 4개 + 납작한 바닥 (둥근 모서리)
    bumps = [(-0.6, -0.08, 0.34), (-0.22, 0.24, 0.44), (0.28, 0.28, 0.42), (0.64, -0.04, 0.33)]

    def base(x, y):
        # 바닥 직사각형 (y -0.4 ~ 0), 양 끝은 반원으로 둥글게
        if -0.4 <= y <= 0.0 and -0.62 <= x <= 0.62:
            return True
        for cx in (-0.62, 0.62):
            if (x - cx) ** 2 + (y + 0.2) ** 2 <= 0.2 ** 2:
                return True
        return False

    return _chaikin(_union_polar(bumps, base, n=120), it=1)


def mushroom():
    # 버섯: 둥근 갓 + 잘록한 기둥 (좌우 대칭)
    right = [(0.0, -0.9)]
    right += _bezier((0.24, -0.9), (0.34, -0.88), (0.34, -0.62), (0.25, -0.4), 10)  # 기둥 아래 둥근 발
    right += _bezier((0.25, -0.4), (0.24, -0.26), (0.25, -0.16), (0.32, -0.1), 6)  # 잘록한 목 → 갓 밑
    right += _bezier((0.3, -0.1), (0.55, -0.12), (0.78, -0.12), (0.88, -0.02), 8)  # 갓 밑면
    right += _bezier((0.88, -0.02), (1.0, 0.1), (0.92, 0.45), (0.7, 0.66), 10)  # 갓 가장자리
    right += _bezier((0.7, 0.66), (0.5, 0.86), (0.25, 0.92), (0.0, 0.92), 10)  # 갓 위
    return _chaikin(_dedupe(_mirror(_dedupe(right))), it=2)  # 갓 밑·목 꺾이는 곳을 둥글게


def cat():
    # 고양이 얼굴: 둥근 얼굴 + 뾰족한 귀 두 개 (좌우 대칭). 귀 끝은 0.04만 둥글게
    right = [(0.0, -0.72)]
    right += _bezier((0.0, -0.72), (0.5, -0.72), (0.9, -0.45), (0.9, -0.02), 14)  # 턱 → 볼
    right += _bezier((0.9, -0.02), (0.9, 0.22), (0.84, 0.38), (0.76, 0.48), 8)  # 볼 → 귀 바깥 아래
    right += [(0.8, 0.7), (0.8, 0.9), (0.74, 0.94)]  # 귀 바깥 → 귀 끝
    right += [(0.62, 0.84), (0.38, 0.64)]  # 귀 안쪽 → 정수리
    right += _bezier((0.38, 0.64), (0.26, 0.68), (0.12, 0.7), (0.0, 0.7), 6)
    return _dedupe(_mirror(_dedupe(right)))


def tree():
    # 크리스마스 트리: 3단 + 줄기 + 꼭대기 (좌우 대칭)
    right = [
        (0.0, -0.95), (0.16, -0.95), (0.16, -0.66),  # 줄기
        (0.84, -0.66), (0.38, -0.18),  # 1단
        (0.66, -0.18), (0.26, 0.3),  # 2단
        (0.48, 0.3), (0.0, 0.95),  # 3단 → 꼭대기
    ]
    # 모서리를 살짝 둥글게 (뽑기 바늘이 뾰족한 모서리에서 선을 덜 벗어나게), 꼭대기·줄기 밑은 그대로
    pts = _dedupe(_mirror(right))
    return _chaikin(pts, sharp=(0, len(pts) // 2), it=1)


# 안쪽 선이 있는 도안(문어·호랑이·공룡·궁전·Master 4종)은 design_shapes.py가 OpenCV로 그려 shape_data.json에 저장한다.
# outline = 바깥 외곽선, holes = 같이 뚫어야 하는 안쪽 구멍, lines = 각인만 되는 장식선.
import json as _json
import os as _os

with open(_os.path.join(_os.path.dirname(_os.path.abspath(__file__)), "shape_data.json"), encoding="utf-8") as _f:
    DATA = _json.load(_f)


def _data(sid):
    return lambda: [tuple(p) for p in DATA[sid]["outline"]]


# 기획서 순서: (id, 한국어 이름, 등급, 함수)
SHAPES = [
    ("Circle", "동그라미", "Common", circle),
    ("Square", "네모", "Common", square),
    ("Triangle", "세모", "Common", triangle),
    ("Heart", "하트", "Uncommon", heart),
    ("Star", "별", "Uncommon", star),
    ("Umbrella", "우산", "Uncommon", umbrella),
    ("Flower", "꽃", "Rare", flower),
    ("Fish", "물고기", "Rare", fish),
    ("Bird", "새", "Rare", bird),
    ("Butterfly", "나비", "Epic", butterfly),
    ("Airplane", "비행기", "Epic", airplane),
    ("Cross", "십자가", "Epic", cross),
    ("Sword", "검", "Legendary", sword),
    ("Sailboat", "범선", "Legendary", sailboat),
    ("Octopus", "문어", "Legendary", _data("Octopus")),
    ("Palace", "궁전", "Mythic", _data("Palace")),
    ("Tiger", "호랑이", "Mythic", _data("Tiger")),
    ("Dinosaur", "공룡", "Mythic", _data("Dinosaur")),  # 기획서의 용 → 사용자 요청으로 공룡(티라노)
    # Master: 기획서 위 최고 등급 (사용자 요청). 안쪽 구멍·가는 선이 많아 가장 어렵다
    ("Spider", "거미", "Master", _data("Spider")),
    ("Sierpinski", "삼각형 속 삼각형", "Master", _data("Sierpinski")),
    ("Snowflake", "눈꽃", "Master", _data("Snowflake")),
    ("Lotus", "연꽃 문양", "Master", _data("Lotus")),
    # 새 도안 첫 묶음 (GDD 24장 D72, 2026-12-04). 맨 뒤에 붙여 기존 도안 순서는 그대로 (도감·목록은 등급 → 이 순서)
    ("Moon", "초승달", "Common", moon),
    ("Drop", "물방울", "Common", drop),
    ("Cloud", "구름", "Uncommon", cloud),
    ("Mushroom", "버섯", "Uncommon", mushroom),
    ("Cat", "고양이 얼굴", "Rare", cat),
    ("Tree", "크리스마스 트리", "Rare", tree),
    # 둘째 묶음 (묶음 1207): 구멍·각인선이 있어 design_shapes.py로 그림 → shape_data.json
    ("Key", "열쇠", "Rare", _data("Key")),
    ("Snowman", "눈사람", "Epic", _data("Snowman")),
    ("Kite", "방패연", "Epic", _data("Kite")),
    ("Pouch", "복주머니", "Legendary", _data("Pouch")),
    ("Hanok", "한옥 기와집", "Legendary", _data("Hanok")),
    ("Mugunghwa", "무궁화", "Mythic", _data("Mugunghwa")),
]


def outline(shape_id):
    for sid, _, _, fn in SHAPES:
        if sid == shape_id:
            pts = _dedupe(fn())
            # 반시계 방향으로 통일
            area = sum(pts[i][0] * pts[(i + 1) % len(pts)][1] - pts[(i + 1) % len(pts)][0] * pts[i][1] for i in range(len(pts)))
            if area < 0:
                pts.reverse()
            return [(x * SCALE, y * SCALE) for (x, y) in pts]
    raise KeyError(shape_id)


def _ccw(pts):
    area = sum(pts[i][0] * pts[(i + 1) % len(pts)][1] - pts[(i + 1) % len(pts)][0] * pts[i][1] for i in range(len(pts)))
    return pts if area >= 0 else pts[::-1]


def details(shape_id):
    """(holes, lines): 구멍 = 닫힌 외곽선 목록(반시계), lines = [(점들, 닫힘 여부)]. 게임 크기."""
    d = DATA.get(shape_id)
    if not d:
        return [], []
    holes = [_ccw([(x * SCALE, y * SCALE) for (x, y) in h]) for h in d["holes"]]
    lines = []
    for ln in d["lines"]:
        pts = [(x * SCALE, y * SCALE) for (x, y) in ln["pts"]]
        lines.append((_ccw(pts) if ln["closed"] else pts, ln["closed"]))
    return holes, lines


def self_intersects(pts):
    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    n = len(pts)
    for i in range(n):
        a, b = pts[i], pts[(i + 1) % n]
        for j in range(i + 2, n):
            if i == 0 and j == n - 1:
                continue
            c, d = pts[j], pts[(j + 1) % n]
            d1, d2, d3, d4 = cross(c, d, a), cross(c, d, b), cross(a, b, c), cross(a, b, d)
            if ((d1 > 0) != (d2 > 0)) and ((d3 > 0) != (d4 > 0)):
                return (i, j)
    return None


if __name__ == "__main__":
    for sid, name, grade, _ in SHAPES:
        pts = outline(sid)
        xs, ys = [p[0] for p in pts], [p[1] for p in pts]
        print(f"{sid:10s} {name:4s} pts={len(pts):3d} x[{min(xs):.2f},{max(xs):.2f}] y[{min(ys):.2f},{max(ys):.2f}] selfX={self_intersects(pts)}")
