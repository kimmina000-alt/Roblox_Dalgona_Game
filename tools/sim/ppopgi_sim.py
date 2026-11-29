# 뽑기 판정(src/shared/PpopgiRules.lua)을 그대로 옮겨, 도안마다 "조심스럽게 긁는 사람"을 흉내 내 본다 (2026-12-04, 새 도안 6종 확인용).
# 실행: python -I tools/sim/ppopgi_sim.py            → 모든 도안 표
#       python -I tools/sim/ppopgi_sim.py Moon Cat   → 고른 도안만
# 보는 것:
#   gap   = 외곽선에서 서로 먼 부분(선 따라 1 stud 넘게 떨어진 곳)끼리의 가장 가까운 거리 (stud). 허용 폭(tol)의 2배보다 작으면
#           바늘이 반대쪽 선에 붙어 금이 갈 수 있음
#   ok%   = 성공 비율, perf% = 완벽 뽑기 비율, cracks = 평균 금 수, time = 평균 걸린 초 (목표 10~20초)
# 흉내: 선을 따라 안전 속도의 speed배로 움직이고, 손 떨림(무작위 + 느린 흔들림)을 더함. 표본 20개/초.
import math
import os
import random
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, "tools", "blender"))

SCALE = 0.65
OFF_FAR, BIN, JUMP = 0.5, 0.06, 0.35
FAST_K, OFF_K, RELAX, WIN = 2.0, 1.4, 0.12, 0.35
BREAK, DONE, RATE, MAX_TIME, PERFECT_ACC = 3, 0.96, 20, 75, 0.9
DIFF = {  # DalgonaConfig.Difficulty (ppTol, ppSafe)
    "Common": (0.13, 0.50), "Uncommon": (0.11, 0.45), "Rare": (0.10, 0.42), "Epic": (0.09, 0.39),
    "Legendary": (0.08, 0.36), "Mythic": (0.07, 0.33), "Master": (0.065, 0.30),
}
GRADE_OVERRIDE = {"Bone": "Common", "Octopus": "Mythic"}


def load_lua_shapes():
    """src/shared/CutterShapes.lua에서 id·등급·외곽선·구멍."""
    txt = open(os.path.join(ROOT, "src", "shared", "CutterShapes.lua"), encoding="utf-8").read()
    out = {}
    for line in txt.splitlines():
        m = re.match(r'\s*\{ id = "(\w+)", name = "[^"]*", grade = "(\w+)"', line)
        if not m:
            continue
        sid, grade = m.group(1), m.group(2)
        def pts_of(s):
            return [(float(a), float(b)) for a, b in re.findall(r"\{(-?[\d.]+), (-?[\d.]+)\}", s)]
        o = line.index("outline = {")
        h = line.find("holes = {")
        l = line.find("lines = {")
        end = min([x for x in (h, l) if x > 0] or [len(line)])
        loops = [pts_of(line[o:end])]
        if h > 0:
            hs = line[h:(l if l > h else len(line))]
            for part in re.split(r"\}, \{\{", hs):
                p = pts_of(part)
                if len(p) >= 3:
                    loops.append(p)
        out[sid] = (GRADE_OVERRIDE.get(sid, grade), loops)
    return out


def load_new_shapes(ids):
    import shapes
    out = {}
    for sid, _, grade, _ in shapes.SHAPES:
        if sid in ids:
            holes, _ = shapes.details(sid)  # 같이 뚫는 구멍도 긁을 선 (PpopgiRules.path와 같게)
            out[sid] = (GRADE_OVERRIDE.get(sid, grade), [shapes.outline(sid)] + [list(h) for h in holes])
    return out


class Path:
    def __init__(self, loops):
        self.loops = []
        self.total = 0
        for pts in loops:
            x = [p[0] * SCALE for p in pts]
            y = [p[1] * SCALE for p in pts]
            n = len(pts)
            s, L = [], 0.0
            for i in range(n):
                j = (i + 1) % n
                s.append(L)
                L += math.hypot(x[j] - x[i], y[j] - y[i])
            nb = max(4, math.ceil(L / BIN))
            self.loops.append({"x": x, "y": y, "s": s, "len": L, "n": n, "nb": nb, "binLen": L / nb})
            self.total += nb

    def nearest(self, px, py):
        best = (1e18, 0, 0.0, px, py)
        for li, L in enumerate(self.loops):
            x, y, n = L["x"], L["y"], L["n"]
            for i in range(n):
                j = (i + 1) % n
                ax, ay = x[i], y[i]
                dx, dy = x[j] - ax, y[j] - ay
                ll = dx * dx + dy * dy
                t = min(max(((px - ax) * dx + (py - ay) * dy) / ll, 0), 1) if ll > 1e-9 else 0
                qx, qy = ax + dx * t, ay + dy * t
                d = (px - qx) ** 2 + (py - qy) ** 2
                if d < best[0]:
                    best = (d, li, L["s"][i] + t * math.sqrt(ll), qx, qy)
        return best[1], best[2], math.sqrt(best[0])

    def point_at(self, li, s):
        L = self.loops[li]
        s %= L["len"]
        x, y, n = L["x"], L["y"], L["n"]
        for i in range(n):
            j = (i + 1) % n
            seg = (L["s"][j] if i < n - 1 else L["len"]) - L["s"][i]
            if s <= L["s"][i] + seg or i == n - 1:
                t = (s - L["s"][i]) / seg if seg > 1e-9 else 0
                return x[i] + (x[j] - x[i]) * t, y[i] + (y[j] - y[i]) * t
        return x[0], y[0]


class Run:
    def __init__(self, path, grade):
        self.p = path
        self.hit = [set() for _ in path.loops]
        self.covered = 0
        self.prog = 0.0
        self.stress = 0.0
        self.cracks = 0
        self.offT = 0.0
        self.downT = 0.0
        self.hist = []
        self.last = None
        self.t = 0.0
        self.tol, self.safe = DIFF.get(grade, DIFF["Uncommon"])

    def mark(self, li, b):
        b %= self.p.loops[li]["nb"]
        if b not in self.hit[li]:
            self.hit[li].add(b)
            self.covered += 1

    def mark_range(self, li, s1, s2):
        L = self.p.loops[li]
        d = (s2 - s1) % L["len"]
        if d > L["len"] / 2:
            s1, s2 = s2, s1
            d = L["len"] - d
        if d > JUMP:
            self.mark(li, math.floor(s2 / L["binLen"]))
            return
        b1 = math.floor(s1 / L["binLen"])
        steps = math.floor((s1 % L["binLen"] + d) / L["binLen"])
        for k in range(steps + 1):
            self.mark(li, b1 + k)

    def feed(self, t, x, y):
        self.t = t
        li, s, d = self.p.nearest(x, y)
        last = self.last
        on = d <= self.tol
        far = d > OFF_FAR
        if on:
            if last and last["on"] and last["li"] == li:
                self.mark_range(li, last["s"], s)
            else:
                self.mark(li, math.floor(s / self.p.loops[li]["binLen"]))
        if last:
            step = math.hypot(x - last["x"], y - last["y"])
            if last["li"] == li:
                ln = self.p.loops[li]["len"]
                ds = (s - last["s"]) % ln
                if ds > ln / 2:
                    ds -= ln
                self.prog += min(max(ds, -step), step)  # 바늘이 실제로 움직인 거리보다 많이는 안 셈
            else:
                self.prog += step
        h = self.hist
        h.append((t, x, y, li, s, on, self.prog))
        while len(h) > 1 and h[1][0] <= t - WIN:
            h.pop(0)
        if last and not far:
            dt = min(max(t - last["t"], 0), 0.25)
            if dt > 0:
                ref = h[0]
                span = t - ref[0]
                speed = 0.0
                if span >= 0.1:
                    dd = math.hypot(x - ref[1], y - ref[2])
                    if on and ref[5] and ref[3] == li:  # PpopgiRules: 표본마다 더한 선 따라 간 길이 (묶음 1212)
                        dd = abs(self.prog - ref[6])
                    speed = dd / span
                self.downT += dt
                add = 0.0
                if speed > self.safe:
                    add += (speed / self.safe - 1) * FAST_K * dt
                if not on:
                    add += OFF_K * dt
                    self.offT += dt
                if add > 0:
                    self.stress += add
                else:
                    self.stress = max(0.0, self.stress - RELAX * dt)
                if self.stress >= 1 and self.cracks < BREAK:
                    self.stress = 0
                    self.cracks += 1
        self.last = {"t": t, "x": x, "y": y, "on": on, "li": li, "s": s}

    def result(self):
        cov = self.covered / max(self.p.total, 1)
        broken = self.cracks >= BREAK
        done = cov >= DONE and not broken
        acc = 0.0
        if done:
            off = self.offT / max(self.downT, 0.5)
            acc = min(max(1 - 0.2 * self.cracks - 0.6 * off, 0), 1)
        return done, broken, self.cracks, done and self.cracks == 0 and acc >= PERFECT_ACC, self.t


def trial(path, grade, rng, speed_mul, noise):
    run = Run(path, grade)
    safe = run.safe
    t = 0.0
    phase = rng.random() * 6.28
    for li, L in enumerate(path.loops):
        s0 = rng.random() * L["len"]
        dist = 0.0
        while dist < L["len"] * 1.04 and t < MAX_TIME:
            # 사람 속도: 안전 속도 × speed_mul, 조금씩 빨라졌다 느려졌다
            v = safe * speed_mul * (1 + 0.15 * math.sin(t * 1.7 + phase))
            dist += v / RATE
            t += 1 / RATE
            px, py = path.point_at(li, s0 + dist)
            # 손 떨림: 매 표본 무작위 + 느린 흔들림
            px += rng.gauss(0, noise) + noise * 0.8 * math.sin(t * 2.3 + phase)
            py += rng.gauss(0, noise) + noise * 0.8 * math.cos(t * 1.9 + phase)
            run.feed(t, px, py)
            if run.cracks >= BREAK:
                return run.result()
        # 고리를 바꿀 때 손을 뗌
        run.last = None
        run.hist = []
        t += 0.5
    return run.result()


def min_gap(path, sep=1.0):
    """선 따라 sep(stud) 넘게 떨어진 두 점 사이의 가장 가까운 거리 (같은 고리 / 다른 고리 모두)."""
    pts = []
    for li, L in enumerate(path.loops):
        k = max(8, int(L["len"] / 0.03))
        for i in range(k):
            s = L["len"] * i / k
            x, y = path.point_at(li, s)
            pts.append((li, s, x, y, L["len"]))
    best = 1e9
    for a in range(len(pts)):
        la, sa, xa, ya, lena = pts[a]
        for b in range(a + 1, len(pts)):
            lb, sb, xb, yb, _ = pts[b]
            if la == lb:
                d = abs(sa - sb)
                if min(d, lena - d) < sep:
                    continue
            g = math.hypot(xa - xb, ya - yb)
            if g < best:
                best = g
    return best


# 흉내 내는 사람: (안전 속도 배수, 손 떨림 stud). 기본 = 조심 / 보통 / 떨림. PP_WALK="0.6,0.02;0.8,0.03"처럼 바꿀 수 있음
WALKERS = [tuple(float(v) for v in w.split(",")) for w in os.environ.get("PP_WALK", "0.8,0.03;0.95,0.05;0.9,0.08").split(";")]


def main():
    want = sys.argv[1:]
    shapes_lua = load_lua_shapes()
    # 게임이 쓰는 건 CutterShapes.lua. shapes.py에서는 아직 Lua에 없는 도안만 (새 도안 손볼 때)
    new = load_new_shapes((set(want) if want else set()) - set(shapes_lua))
    allshapes = dict(shapes_lua)
    allshapes.update(new)
    ids = want or list(allshapes.keys())
    print(f"{'id':11s} {'grade':9s} {'tol':>5s} {'gap':>5s} {'gap/tol':>7s} | " + " | ".join(f"{f'{m}x n{n}':^26s}" for m, n in WALKERS))
    for sid in ids:
        if sid not in allshapes:
            continue
        grade, loops = allshapes[sid]
        path = Path(loops)
        tol = DIFF.get(grade, DIFF["Uncommon"])[0]
        gap = min_gap(path)
        cols = []
        for mul, noise in WALKERS:
            rng = random.Random(hash(sid) & 0xFFFF)
            N = int(os.environ.get("PP_N", "24"))
            ok = perf = cr = 0
            tt = 0.0
            for _ in range(N):
                done, broken, cracks, perfect, t = trial(path, grade, rng, mul, noise)
                ok += done
                perf += perfect
                cr += cracks
                tt += t
            cols.append(f"ok{100 * ok // N:3d}% pf{100 * perf // N:3d}% cr{cr / N:4.1f} {tt / N:4.1f}s")
        mark = " *new" if sid in new else ""
        print(f"{sid:11s} {grade:9s} {tol:5.3f} {gap:5.2f} {gap / tol:7.1f} | " + " | ".join(cols) + mark)


if __name__ == "__main__":
    main()
