"""Geometry generators. Unless noted, coordinates are unit-ish (about -1..1), y down.
City plans are simplified schematics of the real street pattern, not traced maps."""
import math
import random
import numpy as np
from engine import E

TAU = 2 * math.pi


# ---------------------------------------------------------------- helpers
def arc(r, a0=0.0, a1=TAU, n=None, cx=0.0, cy=0.0, rx=None, ry=None):
    rx = r if rx is None else rx
    ry = r if ry is None else ry
    n = n or max(12, int(abs(a1 - a0) / TAU * 120))
    a = np.linspace(a0, a1, n)
    return np.c_[cx + rx * np.cos(a), cy + ry * np.sin(a)]


def smooth(pts, k=10, closed=False):
    """Catmull-Rom spline through pts."""
    p = np.asarray(pts, float)
    if closed:
        p = np.vstack([p[-1:], p, p[:2]])
    else:
        p = np.vstack([p[:1], p, p[-1:]])
    out = []
    for i in range(1, len(p) - 2):
        p0, p1, p2, p3 = p[i - 1], p[i], p[i + 1], p[i + 2]
        for t in np.linspace(0, 1, k, endpoint=False):
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    out.append(p[-2])
    return np.array(out)


def rrect_pts(hw, hh, r, n=10, cx=0.0, cy=0.0):
    pts = []
    for (x, y, a0) in [(hw - r, hh - r, 0), (-hw + r, hh - r, math.pi / 2),
                       (-hw + r, -hh + r, math.pi), (hw - r, -hh + r, 1.5 * math.pi)]:
        for a in np.linspace(a0, a0 + math.pi / 2, n):
            pts.append((cx + x + r * math.cos(a), cy + y + r * math.sin(a)))
    pts.append(pts[0])
    return np.array(pts)


def inside(pt, poly):
    x, y = pt
    c = False
    n = len(poly)
    for i in range(n):
        x1, y1 = poly[i]
        x2, y2 = poly[(i + 1) % n]
        if (y1 > y) != (y2 > y):
            xi = x1 + (y - y1) * (x2 - x1) / (y2 - y1)
            if x < xi:
                c = not c
    return c


def clip_line(p0, p1, poly):
    """Segments of line p0-p1 inside polygon."""
    p0, p1 = np.asarray(p0, float), np.asarray(p1, float)
    d = p1 - p0
    ts = [0.0, 1.0]
    n = len(poly)
    for i in range(n):
        a = np.asarray(poly[i], float)
        b = np.asarray(poly[(i + 1) % n], float)
        e = b - a
        den = d[0] * e[1] - d[1] * e[0]
        if abs(den) < 1e-12:
            continue
        w = a - p0
        t = (w[0] * e[1] - w[1] * e[0]) / den
        s = (w[0] * d[1] - w[1] * d[0]) / den
        if 0 <= t <= 1 and 0 <= s <= 1:
            ts.append(t)
    ts = sorted(ts)
    segs = []
    for t0, t1 in zip(ts, ts[1:]):
        if t1 - t0 < 1e-6:
            continue
        m = p0 + d * (t0 + t1) / 2
        if inside(m, poly):
            segs.append(np.array([p0 + d * t0, p0 + d * t1]))
    return segs


def grid_in(poly, step_u, step_v=None, ang=0.0, kind="minor", main_every=0, main_kind="main2",
            ext=3.0, kinds=None):
    """Grid lines (rotated by ang) clipped to polygon."""
    step_v = step_v or step_u
    c, s = math.cos(ang), math.sin(ang)
    u = np.array([c, s])
    v = np.array([-s, c])
    out = []
    for fam, (dirv, offv, st) in enumerate([(u, v, step_v), (v, u, step_u)]):
        k = int(ext / st)
        for i in range(-k, k + 1):
            base = offv * i * st
            segs = clip_line(base - dirv * ext, base + dirv * ext, poly)
            kd = kind
            if main_every and i % main_every == 0:
                kd = main_kind
            if kinds:
                kd = kinds(fam, i) or kd
            for sg in segs:
                out.append(E(sg, kd))
    return out


def organic(seed, n=14, box=(-1, -1, 1, 1), kind="fine", wander=0.5, steps=7, mask=None, step=0.2):
    """Random meandering lanes (smooth random walks)."""
    rng = random.Random(seed)
    x0, y0, x1, y1 = box
    out = []
    for _ in range(n):
        x, y = rng.uniform(x0, x1), rng.uniform(y0, y1)
        a = rng.uniform(0, TAU)
        pts = [(x, y)]
        for _ in range(steps):
            a += rng.uniform(-wander, wander)
            x += math.cos(a) * step
            y += math.sin(a) * step
            pts.append((x, y))
        sm = smooth(pts, 6)
        if mask is not None:
            keep = [inside(p, mask) for p in sm]
            runs, cur = [], []
            for p, kp in zip(sm, keep):
                if kp:
                    cur.append(p)
                elif cur:
                    runs.append(cur)
                    cur = []
            if cur:
                runs.append(cur)
            for r in runs:
                if len(r) > 3:
                    out.append(E(r, kind))
        else:
            out.append(E(sm, kind))
    return out


def maze(seed, poly, n=90, step=0.07, kind="fine"):
    """Dense branching alley tree inside polygon (medina-like)."""
    rng = random.Random(seed)
    out = []
    xs = [p[0] for p in poly]
    ys = [p[1] for p in poly]
    roots = []
    while len(roots) < 6:
        p = (rng.uniform(min(xs), max(xs)), rng.uniform(min(ys), max(ys)))
        if inside(p, poly):
            roots.append(p)
    stack = [(p, rng.uniform(0, TAU), 0) for p in roots]
    cnt = 0
    while stack and cnt < n:
        (x, y), a, depth = stack.pop(rng.randrange(len(stack)))
        pts = [(x, y)]
        for _ in range(rng.randint(3, 7)):
            a += rng.uniform(-0.9, 0.9)
            nx, ny = x + math.cos(a) * step, y + math.sin(a) * step
            if not inside((nx, ny), poly):
                break
            x, y = nx, ny
            pts.append((x, y))
            if rng.random() < 0.35 and depth < 6:
                stack.append(((x, y), a + rng.choice([-1, 1]) * rng.uniform(1.0, 1.9), depth + 1))
        if len(pts) > 1:
            out.append(E(pts, kind))
            cnt += 1
    return out


def contours(seed, cx, cy, rx, ry, n=5, kind="contour", wob=0.12, rot=0.0):
    rng = random.Random(seed)
    out = []
    ph = [rng.uniform(0, TAU) for _ in range(3)]
    for i in range(n):
        k = 1 - i / n
        a = np.linspace(0, TAU, 90)
        r = 1 + wob * (np.sin(3 * a + ph[0]) + 0.6 * np.sin(5 * a + ph[1]) + 0.4 * np.sin(2 * a + ph[2])) * 0.5
        x = rx * k * r * np.cos(a)
        y = ry * k * r * np.sin(a)
        c, s = math.cos(rot), math.sin(rot)
        pts = np.c_[cx + x * c - y * s, cy + x * s + y * c]
        out.append(E(pts, kind, closed=True))
    return out


def culdesac(p0, ang, length, bulb=0.03, kind="fine", bend=0.0):
    x0, y0 = p0
    pts = [(x0 + math.cos(ang + bend * t * t) * length * t, y0 + math.sin(ang + bend * t * t) * length * t)
           for t in np.linspace(0, 1, 8)]
    ex, ey = pts[-1]
    return [E(pts, kind), E(arc(bulb, cx=ex, cy=ey, n=24), kind, closed=True)]


# ---------------------------------------------------------------- 8 thumbnails
def th_grid():
    out = []
    for i in range(-4, 5):
        k = i * 0.22
        kd = "main" if i == 0 else "minor"
        out.append(E([(k, -0.95), (k, 0.95)], kd))
        out.append(E([(-0.95, k), (0.95, k)], kd))
    return out


def th_radial():
    out = [E(arc(0.1), "minor", closed=True)]
    for i in range(12):
        a = i * TAU / 12
        out.append(E([(0.1 * math.cos(a), 0.1 * math.sin(a)), (0.97 * math.cos(a), 0.97 * math.sin(a))],
                     "main" if i % 3 == 0 else "minor"))
    return out


def th_ring():
    out = [E(arc(0.28), "minor", closed=True), E(arc(0.58), "main", closed=True),
           E(arc(0.88), "main", closed=True)]
    for i in range(8):
        a = i * TAU / 8 + 0.2
        out.append(E([(0.06 * math.cos(a), 0.06 * math.sin(a)), (0.98 * math.cos(a), 0.98 * math.sin(a))],
                     "main2" if i % 2 == 0 else "minor"))
    return out


def th_diag():
    out = []
    for i in range(-4, 5):
        k = i * 0.22
        out.append(E([(k, -0.95), (k, 0.95)], "minor"))
        out.append(E([(-0.95, k), (0.95, k)], "minor"))
    out.append(E([(-0.95, -0.95), (0.95, 0.95)], "main"))
    out.append(E([(-0.95, 0.95), (0.95, -0.95)], "main"))
    out.append(E(arc(0.09), "main2", closed=True))
    return out


def th_linear():
    out = [E(smooth([(-1, 0.62), (-0.5, 0.52), (0, 0.66), (0.5, 0.55), (1, 0.62)], 8), "water"),
           E([(-0.98, 0.0), (0.98, 0.0)], "main")]
    for i, x in enumerate(np.arange(-0.85, 0.9, 0.17)):
        d = -1 if i % 2 == 0 else 1
        out.append(E([(x, 0), (x, d * 0.42)], "minor"))
        out.append(E([(x, d * 0.22), (x + 0.08, d * 0.3)], "fine"))
    out += [E(smooth([(-1, -0.75), (-0.4, -0.62), (0.2, -0.78), (1, -0.66)], 8), "contour", width=1.4, alpha=0.5)]
    return out


def th_organic():
    out = organic(7, 9, (-0.8, -0.8, 0.8, 0.8), "minor", 0.6, 8, step=0.22)
    out += contours(3, 0.25, -0.2, 0.75, 0.55, 4)
    out.append(E(smooth([(-1, 0.7), (-0.3, 0.55), (0.3, 0.82), (1, 0.6)], 8), "water"))
    out.append(E(smooth([(-0.9, -0.5), (-0.3, -0.1), (0.2, 0.05), (0.9, -0.3)], 8), "main"))
    return out


def th_culdesac():
    out = [E([(-0.85, -1), (-0.85, 1)], "main"), E([(-1, 0.85), (1, 0.85)], "main")]
    col = smooth([(-0.85, -0.3), (-0.3, -0.45), (0.25, -0.2), (0.55, 0.3), (0.5, 0.85)], 8)
    out.append(E(col, "minor2"))
    for t, side in [(0.15, 1), (0.3, -1), (0.45, 1), (0.6, -1), (0.75, 1), (0.88, -1)]:
        idx = int(t * (len(col) - 1))
        p = col[idx]
        q = col[min(idx + 1, len(col) - 1)]
        ang = math.atan2(q[1] - p[1], q[0] - p[0]) + side * math.pi / 2
        out += culdesac(p, ang, 0.3, 0.045, "minor", bend=0.3 * side)
    return out


def th_hybrid():
    out = organic(11, 7, (-0.35, -0.35, 0.35, 0.35), "fine", 0.7, 6, step=0.12)
    for i in range(0, 5):
        x = 0.25 + i * 0.16
        out.append(E([(x, -0.9), (x, 0.9)], "minor"))
    for j in range(-5, 6):
        out.append(E([(0.25, j * 0.16), (0.95, j * 0.16)], "minor"))
    out.append(E(arc(0.6), "main", closed=True))
    for a in (0.6, 2.2, 3.6, 5.0):
        out.append(E([(0.35 * math.cos(a), 0.35 * math.sin(a)), (0.98 * math.cos(a), 0.98 * math.sin(a))], "main2"))
    return out


THUMBS = [("01", "方格网式", "GRID", th_grid), ("02", "放射式", "RADIAL", th_radial),
          ("03", "环形放射式", "RING-RADIAL", th_ring), ("04", "方格 + 对角线式", "GRID + DIAGONAL", th_diag),
          ("05", "带状 / 鱼骨式", "LINEAR / FISHBONE", th_linear), ("06", "自由式", "ORGANIC", th_organic),
          ("07", "尽端路 / 树枝式", "CUL-DE-SAC", th_culdesac), ("08", "混合式", "HYBRID", th_hybrid)]


# ---------------------------------------------------------------- city schematics
def miletus():
    poly = [(-0.30, -1.0), (0.05, -0.95), (0.25, -0.7), (0.2, -0.45), (0.45, -0.3), (0.55, 0.0),
            (0.5, 0.35), (0.62, 0.6), (0.5, 0.95), (0.1, 1.0), (-0.3, 0.85), (-0.45, 0.5),
            (-0.6, 0.2), (-0.5, -0.1), (-0.62, -0.4), (-0.45, -0.75)]
    north = [p for p in poly]
    out = [E(poly, "wall", closed=True)]
    n_poly = [(x, y) for (x, y) in [(-0.7, -1.1), (0.7, -1.1), (0.7, -0.15), (-0.7, -0.15)]]
    s_poly = [(-0.7, -0.15), (0.7, -0.15), (0.7, 1.1), (-0.7, 1.1)]
    import itertools  # noqa
    def inter(a, b):
        # crude intersection: clip lines to poly by testing both
        return a
    for sub, stp in ((n_poly, 0.085), (s_poly, 0.13)):
        for e in grid_in(poly, stp, stp, ang=0.03):
            for sg in clip_line(e["pts"][0], e["pts"][1], sub):
                out.append(E(sg, "minor"))
    out.append(E([(-0.62, -0.15), (0.6, -0.15)], "main2"))
    out.append(E(np.array([(-0.2, -0.05), (0.2, -0.05), (0.2, 0.2), (-0.2, 0.2)]), "block", closed=True, fill=True))
    sea = smooth([(-1.2, -1.2), (-0.75, -0.6), (-0.85, 0.0), (-0.7, 0.6), (-0.6, 1.15)], 8)
    out.append(E(sea, "water", alpha=0.5))
    sea2 = smooth([(0.9, -1.2), (0.7, -0.4), (0.85, 0.3), (0.85, 1.15)], 8)
    out.append(E(sea2, "water", alpha=0.5))
    return out


def changan():
    hw, hh = 1.0, 0.89
    out = [E(rrect_pts(hw, hh, 0.001, 2), "wall", closed=True)]
    xs = np.linspace(-hw, hw, 13)[1:-1]   # 11 north-south streets
    ys = np.linspace(-hh, hh, 16)[1:-1]   # 14 east-west streets
    for x in xs:
        kd = "main" if abs(x) < 1e-6 else "minor"
        y0 = -hh if abs(x) > 0.25 else -0.28
        out.append(E([(x, y0 if kd == "minor" else -0.28), (x, hh)], kd))
    for y in ys:
        if y < -0.28:
            out.append(E([(-hw, y), (-0.27, y)], "minor"))
            out.append(E([(0.27, y), (hw, y)], "minor"))
        else:
            out.append(E([(-hw, y), (hw, y)], "minor"))
    out.append(E(rrect_pts(0.27, (hh - 0.28) / 2, 0.001, 2, 0, -hh + (hh - 0.28) / 2), "wall", closed=True,
                 fill=True))
    for cx in (-0.5, 0.5):
        out.append(E(rrect_pts(0.09, 0.08, 0.001, 2, cx, 0.05), "block", closed=True, fill=True))
    return out


MANHATTAN = [(0.02, -1.0), (0.12, -0.93), (0.15, -0.7), (0.17, -0.4), (0.2, 0.0), (0.22, 0.3),
             (0.2, 0.6), (0.17, 0.8), (0.12, 0.93), (0.0, 1.0), (-0.1, 0.95), (-0.14, 0.75),
             (-0.17, 0.4), (-0.2, 0.0), (-0.22, -0.4), (-0.17, -0.7), (-0.08, -0.92)]


def manhattan(full=True):
    """Island long axis vertical in local frame (north = -y). Rotate ~29deg when placing."""
    poly = MANHATTAN
    out = [E(poly, "water", closed=True, alpha=0.9)]
    grid_poly = [(x, y) for (x, y) in poly if True]
    band = [(-0.5, -1.1), (0.5, -1.1), (0.5, 0.62), (-0.5, 0.62)]
    for x in np.linspace(-0.19, 0.19, 11):
        for sg in clip_line((x, -1.1), (x, 0.62), poly):
            out.append(E(sg, "main2"))
    for y in np.arange(-1.0, 0.62, 0.028):
        for sg in clip_line((-0.4, y), (0.4, y), poly):
            out.append(E(sg, "minor", width=1.1, alpha=0.75))
    out.append(E(rrect_pts(0.06, 0.2, 0.001, 2, 0.0, -0.38), "green", closed=True, fill=True))
    # lower Manhattan: irregular old streets
    sp = [(x, y) for (x, y) in poly if y > 0.55] + [(-0.2, 0.6), (0.2, 0.6)]
    org = organic(21, 14, (-0.18, 0.62, 0.18, 0.98), "fine", 0.9, 5, mask=poly, step=0.05)
    out += org
    out.append(E(smooth([(0.02, 0.95), (-0.04, 0.6), (-0.02, 0.2), (0.05, -0.25), (0.1, -0.6), (0.1, -1.0)], 6),
                 "minor2"))
    return out


def manhattan_mid():
    """Midtown close-up: avenues (orange) x streets, Broadway diagonal, park edge."""
    out = []
    for i, x in enumerate(np.linspace(-1, 1, 9)):
        out.append(E([(x, -1.2), (x, 1.2)], "main2"))
    for y in np.arange(-1.2, 1.21, 0.1):
        out.append(E([(-1.2, y), (1.2, y)], "minor", width=1.2))
    out.append(E([(0.4, 1.2), (-0.6, -1.2)], "minor2"))
    out.append(E(rrect_pts(0.6, 0.3, 0.001, 2, 0.12, -0.95), "green", closed=True, fill=True))
    return out


def xian():
    hw, hh = 1.0, 0.7
    out = [E(rrect_pts(hw + 0.06, hh + 0.06, 0.04, 4), "water", closed=True, alpha=0.6),
           E(rrect_pts(hw, hh, 0.001, 2), "wall", closed=True)]
    for x in np.linspace(-hw, hw, 13)[1:-1]:
        if abs(x) > 1e-6:
            out.append(E([(x, -hh), (x, hh)], "minor", width=1.2))
    for y in np.linspace(-hh, hh, 10)[1:-1]:
        out.append(E([(-hw, y), (hw, y)], "minor", width=1.2))
    out.append(E([(-hw - 0.15, 0.0), (hw + 0.15, 0.0)], "main"))
    out.append(E([(0.0, -hh - 0.15), (0.0, hh + 0.15)], "main"))
    out.append(E(rrect_pts(0.05, 0.05, 0.001, 2), "block", closed=True, fill=True))
    return out


def palace_sym(cx=0, cy=0, s=0.12):
    pts = [(-1, 0.4), (-1, -0.2), (-0.4, -0.2), (-0.4, -0.5), (0, -0.9), (0.4, -0.5), (0.4, -0.2), (1, -0.2),
           (1, 0.4)]
    return [E(np.array(pts) * s + (cx, cy), "wall", closed=True, fill=(None, 0) if False else True)]


def karlsruhe():
    """Palace at origin; 32 rays; southern fan (+y) is the town."""
    out = []
    for i in range(32):
        a = -math.pi / 2 + i * TAU / 32
        south = math.sin(a) > 0.15
        r1 = 1.0 if south else 0.8
        kd = "main2" if south else "fine"
        out.append(E([(0.12 * math.cos(a), 0.12 * math.sin(a)), (r1 * math.cos(a), r1 * math.sin(a))], kd))
    out.append(E(arc(0.12), "wall", closed=True))
    out.append(E(arc(0.42, 0.18, math.pi - 0.18), "minor2"))
    out.append(E(arc(0.42, math.pi + 0.05, TAU - 0.05), "green", alpha=0.6))
    out.append(E(arc(0.8, math.pi, TAU), "green", alpha=0.5))
    out.append(E([(-1.0, 0.72), (1.0, 0.72)], "main"))
    for x in np.linspace(-0.9, 0.9, 9):
        out.append(E([(x, 0.72), (x, 0.98)], "minor", width=1.1))
    return out


def star(n, r_out, r_in, rot=0.0):
    pts = []
    for i in range(2 * n):
        r = r_out if i % 2 == 0 else r_in
        a = rot + i * math.pi / n
        pts.append((r * math.cos(a), r * math.sin(a)))
    return np.array(pts)


def palmanova():
    out = [E(star(9, 1.0, 0.8, -math.pi / 2), "wall", closed=True),
           E(star(9, 1.08, 0.88, -math.pi / 2), "water", closed=True, alpha=0.5)]
    hexp = [(0.14 * math.cos(a), 0.14 * math.sin(a)) for a in np.arange(6) * TAU / 6]
    out.append(E(hexp, "wall", closed=True, fill=True))
    for i, (x, y) in enumerate(hexp):
        a = math.atan2(y, x)
        out.append(E([(x, y), (0.82 * math.cos(a), 0.82 * math.sin(a))], "main" if i % 2 == 0 else "minor2"))
    for r in (0.38, 0.62):
        out.append(E(arc(r), "minor", closed=True))
    for i in range(18):
        a = i * TAU / 18 + 0.17
        out.append(E([(0.38 * math.cos(a), 0.38 * math.sin(a)), (0.62 * math.cos(a), 0.62 * math.sin(a))], "fine"))
    return out


def etoile(n=12, r=1.0):
    out = [E(arc(0.18), "main", closed=True)]
    for i in range(n):
        a = i * TAU / n + 0.1
        out.append(E([(0.18 * math.cos(a), 0.18 * math.sin(a)), (r * math.cos(a), r * math.sin(a))],
                     "main" if i % 2 == 0 else "main2"))
    out.append(E(rrect_pts(0.04, 0.04, 0.001, 2), "block", closed=True, fill=True))
    out += organic(31, 18, (-1, -1, 1, 1), "fine", 0.5, 5, step=0.18)
    return out


def paris():
    out = organic(41, 40, (-0.9, -0.75, 0.9, 0.75), "fine", 0.6, 6, step=0.14)
    seine = smooth([(-1.1, 0.45), (-0.75, 0.25), (-0.5, -0.12), (-0.15, 0.0), (0.2, 0.12), (0.55, 0.3),
                    (1.1, 0.5)], 8)
    out.append(E(seine, "water"))
    out.append(E(arc(1, rx=0.95, ry=0.72), "main", closed=True))  # boulevard périphérique
    blvd = [[(-0.6, -0.35), (0.6, 0.05)], [(-0.1, -0.7), (0.05, 0.7)], [(-0.55, 0.4), (0.4, -0.55)],
            [(0.15, -0.6), (0.7, -0.1)], [(-0.8, 0.0), (-0.2, -0.6)]]
    for b in blvd:
        out.append(E(b, "minor2"))
    for i in range(8):
        a = i * TAU / 8 + 0.3
        out.append(E([(-0.62 + 0.08 * math.cos(a), -0.3 + 0.08 * math.sin(a)),
                      (-0.62 + 0.3 * math.cos(a), -0.3 + 0.3 * math.sin(a))], "minor2"))
    out.append(E(arc(0.08, cx=-0.62, cy=-0.3), "main2", closed=True))
    return out


def moscow():
    out = []
    river = smooth([(-1.1, -0.2), (-0.6, 0.15), (-0.3, -0.05), (0.0, 0.12), (0.2, 0.35), (0.5, 0.2),
                    (0.8, 0.5), (1.1, 0.6)], 8)
    out.append(E(river, "water"))
    out.append(E([(-0.06, 0.07), (0.08, 0.02), (0.0, 0.13)], "wall", closed=True, fill=True))
    for i in range(10):
        a = i * TAU / 10 + 0.15
        out.append(E([(0.06 * math.cos(a), 0.06 * math.sin(a)), (1.05 * math.cos(a), 0.92 * math.sin(a))], "minor"))
    out.append(E(arc(0.2, -0.1 * math.pi + math.pi / 2 + 0.4, math.pi / 2 + TAU - 0.4), "minor2"))
    out.append(E(arc(0.36), "main2", closed=True))
    out.append(E(arc(0.62, rx=0.64, ry=0.6), "main2", closed=True))
    out.append(E(arc(1.0, rx=1.0, ry=0.88), "main", closed=True))
    return out


MOSCOW_RINGS = [("林荫环", 0.2), ("花园环", 0.36), ("第三环", 0.62), ("MKAD", 1.0)]


def beijing_rings():
    rs = [(0.11, 0.1), (0.2, 0.19), (0.31, 0.3), (0.52, 0.5), (1.0, 0.92)]
    out = []
    for i, (hw, hh) in enumerate(rs):
        out.append(E(rrect_pts(hw, hh, hw * 0.25, 8), "minor2", closed=True))
    return out, rs


def beijing_base():
    out = organic(51, 30, (-0.9, -0.85, 0.9, 0.85), "fine", 0.4, 6, step=0.16)
    out.append(E(rrect_pts(0.03, 0.04, 0.001, 2), "block", closed=True, fill=True))
    out.append(E([(0, -0.95), (0, 0.95)], "minor2", alpha=0.6))
    for a in np.arange(8) * TAU / 8 + 0.39:
        out.append(E([(0.11 * math.cos(a), 0.1 * math.sin(a)), (1.0 * math.cos(a), 0.92 * math.sin(a))], "minor"))
    return out


def washington():
    out = []
    for x in np.arange(-1.2, 1.21, 0.1):
        out.append(E([(x, -0.9), (x, 0.9)], "minor", width=1.1, alpha=0.7))
    for y in np.arange(-0.9, 0.91, 0.1):
        out.append(E([(-1.2, y), (1.2, y)], "minor", width=1.1, alpha=0.7))
    cap = (0.55, 0.15)
    wh = (-0.45, -0.25)
    out.append(E([wh, cap], "main"))  # Pennsylvania Ave
    for ang in (-2.4, -1.2, -0.5, 0.45, 1.2, 2.3, 2.9):
        out.append(E([cap, (cap[0] + 1.4 * math.cos(ang), cap[1] + 1.4 * math.sin(ang))], "main2"))
    for ang in (-2.6, -1.9, -0.7, 0.9, 2.6):
        out.append(E([wh, (wh[0] + 1.2 * math.cos(ang), wh[1] + 1.2 * math.sin(ang))], "main2"))
    out.append(E(rrect_pts(0.55, 0.05, 0.001, 2, 0.0, 0.15), "green", closed=True, fill=True))
    out.append(E(smooth([(-1.3, -0.4), (-0.9, 0.2), (-0.6, 0.75), (-0.2, 1.0)], 8), "water"))
    return out, cap, wh


def octa(cx, cy, s, ch):
    h = s / 2
    return [(cx - h + ch, cy - h), (cx + h - ch, cy - h), (cx + h, cy - h + ch), (cx + h, cy + h - ch),
            (cx + h - ch, cy + h), (cx - h + ch, cy + h), (cx - h, cy + h - ch), (cx - h, cy - h + ch)]


def barcelona(ch=0.035, nx=12, ny=8, s=0.15, gap=0.03):
    out = []
    step = s + gap
    for i in range(nx):
        for j in range(ny):
            cx = (i - (nx - 1) / 2) * step
            cy = (j - (ny - 1) / 2) * step
            out.append(E(octa(cx, cy, s, ch), "block", closed=True, fill=True))
    W2 = nx * step / 2
    H2 = ny * step / 2
    out.append(E([(-W2, H2 * 0.75), (W2, -H2 * 0.35)], "main"))      # Diagonal
    out.append(E([(-W2, step * 0.5), (W2, step * 0.5)], "main2"))     # Gran Via
    out.append(E([(step * 0.5, -H2), (step * 0.5, H2)], "main2"))     # Pg de Gràcia
    return out


def valley_strip(river=True, roads=False, seed=5):
    out = []
    rv = smooth([(-1.3, 0.05), (-0.9, -0.05), (-0.5, 0.08), (-0.1, -0.02), (0.3, 0.1), (0.7, -0.03),
                 (1.3, 0.06)], 10)
    if river:
        out.append(E(rv, "water", width=6))
    for k, side in enumerate((-1, 1)):
        for i in range(5):
            off = side * (0.32 + i * 0.12)
            pts = smooth([(-1.3, off + 0.05 * math.sin(i)), (-0.6, off - side * 0.06), (0.0, off + side * 0.04),
                          (0.6, off - side * 0.05), (1.3, off)], 10)
            out.append(E(pts, "contour", alpha=0.35))
    if roads:
        for side in (-1, 1):
            out.append(E(rv + np.array([0, side * 0.11]), "main2"))
        out.append(E(rv + np.array([0, -0.2]), "minor"))
        out.append(E(rv + np.array([0, 0.2]), "minor"))
        for x in np.arange(-1.2, 1.25, 0.08):
            out.append(E([(x, -0.27), (x, -0.07)], "fine"))
            out.append(E([(x + 0.04, 0.27), (x + 0.04, 0.12)], "fine"))
        for x in (-0.9, -0.45, 0.05, 0.5, 0.95):
            out.append(E([(x, -0.12), (x, 0.14)], "minor2"))
    return out, rv


def siena():
    out = []
    wall = smooth([(-0.9, -0.2), (-0.6, -0.8), (-0.1, -0.95), (0.2, -0.4), (0.7, -0.6), (0.95, 0.1),
                   (0.6, 0.6), (0.2, 0.9), (-0.3, 0.75), (-0.7, 0.4)], 8, closed=True)
    out.append(E(wall, "wall", closed=True))
    campo = arc(0.13, math.pi, TAU, cx=0.05, cy=0.08)
    campo = np.vstack([campo, campo[:1]])
    out.append(E(campo, "block", closed=True, fill=True))
    for a in np.linspace(math.pi, TAU, 10)[1:-1]:
        out.append(E([(0.05, 0.08), (0.05 + 0.13 * math.cos(a), 0.08 + 0.13 * math.sin(a))], "fine"))
    for tgt in [(-0.6, -0.75), (0.85, -0.3), (0.2, 0.85)]:
        out.append(E(smooth([(0.05, -0.05), ((0.05 + tgt[0]) / 2 + 0.08, (tgt[1] - 0.05) / 2), tgt], 8), "minor2"))
    out += organic(61, 30, (-0.8, -0.8, 0.85, 0.8), "fine", 0.9, 6, mask=wall, step=0.12)
    return out


def fes():
    poly = smooth([(-1, 0), (-0.6, -0.65), (0, -0.8), (0.65, -0.6), (1, 0), (0.6, 0.65), (0, 0.8),
                   (-0.65, 0.6)], 6, closed=True)
    out = [E(poly, "wall", closed=True)]
    out += maze(71, poly[:-1], 140, 0.07, "fine")
    out.append(E(smooth([(-0.9, -0.1), (-0.4, 0.05), (0.1, -0.05), (0.6, 0.1), (0.95, 0.0)], 8), "minor2"))
    return out


def chongqing():
    """Yuzhong peninsula: Jialing river (north) and Yangtze (south) meet at east tip."""
    jialing = smooth([(-1.3, -0.65), (-0.8, -0.45), (-0.3, -0.5), (0.2, -0.35), (0.7, -0.2), (1.0, -0.02)], 10)
    yangtze = smooth([(-1.3, 0.75), (-0.8, 0.55), (-0.3, 0.5), (0.2, 0.42), (0.7, 0.2), (1.0, -0.02)], 10)
    down = smooth([(1.0, -0.02), (1.2, 0.1), (1.4, 0.35)], 8)
    out = [E(jialing, "water", width=10, alpha=0.6), E(yangtze, "water", width=14, alpha=0.6),
           E(down, "water", width=16, alpha=0.6)]
    for i in range(4):
        k = 0.85 - i * 0.2
        top = smooth([(-1.1, -0.35 * k - 0.05), (-0.4, -0.38 * k), (0.3, -0.28 * k), (0.85 * k + 0.05, 0.0)], 8)
        bot = smooth([(0.85 * k + 0.05, 0.0), (0.3, 0.3 * k), (-0.4, 0.38 * k), (-1.1, 0.4 * k + 0.05)], 8)
        out.append(E(np.vstack([top, bot]), "contour", alpha=0.4))
    main1 = smooth([(-1.1, -0.22), (-0.5, -0.27), (0.1, -0.2), (0.6, -0.1), (0.92, 0.0)], 8)
    main2 = smooth([(-1.1, 0.28), (-0.5, 0.3), (0.1, 0.24), (0.6, 0.1)], 8)
    out += [E(main1, "main2"), E(main2, "main2")]
    out += organic(81, 26, (-1.05, -0.3, 0.8, 0.3), "fine", 1.0, 6, step=0.08)
    bridges = [((-0.6, -0.45), (-0.62, -0.75)), ((0.1, -0.36), (0.12, -0.7)), ((-0.4, 0.45), (-0.38, 0.85)),
               ((0.25, 0.38), (0.3, 0.75))]
    for a, b in bridges:
        out.append(E([a, b], "minor2"))
    tunnel = [(-0.85, -0.24), (-0.85, 0.32)]
    out.append(E(tunnel, "dash", alpha=0.7))
    return out, bridges, tunnel


def radburn():
    out = [E(rrect_pts(1.0, 0.7, 0.001, 2), "minor2", closed=True)]
    park = smooth([(-0.5, -0.2), (0.0, -0.35), (0.5, -0.2), (0.55, 0.15), (0.0, 0.3), (-0.55, 0.15)], 8, closed=True)
    out.append(E(park, "green", closed=True, fill=True))
    for x in np.linspace(-0.8, 0.8, 7):
        out += culdesac((x, -0.7), math.pi / 2, 0.32, 0.04, "minor")
        out += culdesac((x + 0.1, 0.7), -math.pi / 2, 0.3, 0.04, "minor")
    for x in np.linspace(-0.8, 0.8, 7):
        for side, y0 in ((1, -0.7), (-1, 0.7)):
            for k in (0.1, 0.2):
                yy = y0 + side * k
                xx = x + (0.1 if side < 0 else 0)
                for dx in (-0.06, 0.06):
                    out.append(E(rrect_pts(0.025, 0.025, 0.001, 2, xx + dx, yy), "block", closed=True, fill=True))
    out.append(E(smooth([(-0.9, 0.0), (-0.5, 0.0), (0.0, -0.05), (0.5, 0.0), (0.9, 0.0)], 6), "green",
                 dash=[6, 6]))
    return out


def suburb_tree():
    """Arterial (x=-0.9 vertical, y=0.9 horizontal), collector, cul-de-sacs. Returns elems + key paths."""
    out = [E([(-0.9, -1.1), (-0.9, 1.1)], "main"), E([(-1.1, 0.9), (1.3, 0.9)], "main")]
    col = smooth([(-0.55, -0.6), (-0.3, -0.45), (0.05, -0.3), (0.35, 0.05), (0.5, 0.45), (0.55, 0.9)], 10)
    out.append(E(col, "minor2"))
    tips = []
    feeders = []
    spots = [(0.12, 1), (0.25, -1), (0.36, 1), (0.48, -1), (0.6, 1), (0.72, -1), (0.84, 1)]
    for t, side in spots:
        idx = int(t * (len(col) - 1))
        p = col[idx]
        q = col[min(idx + 1, len(col) - 1)]
        ang = math.atan2(q[1] - p[1], q[0] - p[0]) + side * math.pi / 2
        els = culdesac(p, ang, 0.36, 0.05, "minor", bend=0.25 * side)
        out += els
        feeders.append((els[0]["pts"][::-1], idx))
    return out, col, feeders


def tokyo():
    out = organic(91, 70, (-1.1, -0.8, 1.1, 0.8), "fine", 0.9, 6, step=0.12)
    palace = smooth([(-0.12, -0.12), (0.05, -0.15), (0.12, 0.0), (0.05, 0.12), (-0.1, 0.1)], 6, closed=True)
    out.append(E(palace, "green", closed=True, fill=True))
    out.append(E(arc(1, rx=0.28, ry=0.24, cx=0.02), "main", closed=True))   # C1 inner loop
    out.append(E(arc(1, rx=0.7, ry=0.62, cx=-0.05, cy=-0.05), "main", closed=True))  # Central Circular
    for a in (-2.6, -1.8, -1.0, -0.2, 0.5, 2.0, 2.8):
        out.append(E([(0.27 * math.cos(a), 0.24 * math.sin(a)), (1.2 * math.cos(a), 1.0 * math.sin(a))], "main2"))
    bay = smooth([(0.35, 1.0), (0.45, 0.6), (0.8, 0.45), (1.3, 0.5)], 8)
    out.append(E(bay, "water"))
    return out


def shanghai():
    river = smooth([(-0.2, 1.0), (-0.1, 0.55), (0.12, 0.25), (0.08, 0.0), (0.18, -0.25), (0.35, -0.5),
                    (0.55, -0.85), (0.62, -1.0)], 10)
    out = {"river": [E(river, "water", width=8, alpha=0.8)]}
    puxi = [(-1.0, -1.0), (0.5, -1.0), (0.3, -0.5), (0.12, -0.2), (0.07, 0.05), (0.08, 0.3), (-0.12, 0.6),
            (-0.22, 1.0), (-1.0, 1.0)]
    out["puxi"] = organic(101, 45, (-0.95, -0.9, 0.1, 0.9), "fine", 0.9, 6, mask=puxi, step=0.11)
    pudong = [(0.62, -1.0), (1.0, -1.0), (1.0, 1.0), (-0.12, 1.0), (-0.05, 0.55), (0.18, 0.25), (0.14, 0.0),
              (0.25, -0.25), (0.42, -0.5)]
    out["pudong"] = grid_in(pudong, 0.16, 0.16, ang=0.1, kind="minor")
    rings = []
    for (rx, ry) in [(0.3, 0.26), (0.52, 0.48), (0.78, 0.72), (1.12, 1.02)]:
        rings.append(E(arc(1, rx=rx, ry=ry, cx=0.0, cy=0.0), "main2", closed=True))
    out["rings"] = rings
    shen = [E([(-1.0, 0.0), (0.3, 0.0)], "main"),          # Yan'an elevated (E-W)
            E([(-0.05, -0.85), (-0.05, 0.85)], "main")]    # North-South elevated
    out["shen"] = shen
    return out


SH_RING_NAMES = ["内环", "中环", "外环", "郊环"]


def shenzhen():
    coast = smooth([(-1.0, 0.25), (-0.75, 0.45), (-0.55, 0.32), (-0.35, 0.42), (-0.1, 0.38), (0.15, 0.36),
                    (0.4, 0.4), (0.65, 0.48), (0.85, 0.55), (1.0, 0.45)], 10)
    out = {"coast": [E(coast, "water", width=4)]}
    hills = []
    hills += contours(5, -0.25, -0.05, 0.1, 0.08, 3, "green", rot=0.2)
    hills += contours(6, 0.38, 0.0, 0.14, 0.09, 3, "green", rot=-0.2)
    hills += contours(7, -0.62, -0.05, 0.1, 0.1, 3, "green")
    for h in hills:
        h["style"] = dict(alpha=0.5, width=1.2)
    out["hills"] = hills
    axis = smooth([(-0.95, 0.12), (-0.5, 0.16), (-0.1, 0.2), (0.25, 0.22), (0.6, 0.27)], 10)
    out["axis"] = [E(axis, "main")]
    clusters = {}
    for name, (cx, cy, rx, ry) in {"南山": (-0.42, 0.22, 0.13, 0.12), "福田": (0.05, 0.22, 0.14, 0.1),
                                   "罗湖": (0.5, 0.27, 0.1, 0.1), "宝安": (-0.75, -0.25, 0.14, 0.14),
                                   "龙岗": (0.75, -0.2, 0.16, 0.13)}.items():
        poly = arc(1, rx=rx, ry=ry, cx=cx, cy=cy, n=40)
        els = [E(poly, "block", closed=True, fill=True)]
        els += grid_in(poly[:-1], 0.045, 0.045, ang=0.1, kind="fine")
        clusters[name] = (els, (cx, cy))
    out["clusters"] = clusters
    out["links"] = [E(smooth([(-0.7, -0.15), (-0.55, 0.0), (-0.45, 0.12)], 6), "minor2"),
                    E(smooth([(0.62, -0.12), (0.55, 0.05), (0.5, 0.18)], 6), "minor2"),
                    E(smooth([(0.05, 0.12), (0.08, -0.1), (0.1, -0.45)], 6), "minor2")]
    out["guan"] = [E(smooth([(-0.95, 0.0), (-0.5, 0.02), (0.0, 0.06), (0.4, 0.08), (0.9, 0.18)], 10), "dash",
                     color=(0.8, 0.9, 1.0, 1.0), alpha=0.55)]
    return out, axis
