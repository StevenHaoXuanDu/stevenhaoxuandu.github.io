"""Blueprint-style drawing engine: primitives, text, traffic simulation, cards, overlays."""
import math
import cairo
import numpy as np

W, H, FPS = 1920, 1080, 30
FONT = "Noto Sans CJK SC"


def hx(s, a=1.0):
    s = s.lstrip("#")
    return (int(s[0:2], 16) / 255, int(s[2:4], 16) / 255, int(s[4:6], 16) / 255, a)


C = dict(
    bg=hx("0B2A4A"), grid=hx("1E4A73"), ink=hx("CFE6FF"), white=hx("FFFFFF"),
    main=hx("FF8A3D"), jam=hx("FF3B3B"), flow=hx("5CE1E6"), pro=hx("4CD08A"),
    con=hx("FF6B6B"), water=hx("6FB7FF"), metro=hx("B48CFF"), yellow=hx("FFD166"),
    dark=hx("04182C"), grey=hx("8FA9C4"),
)


def rgba(c, a=1.0):
    return (c[0], c[1], c[2], c[3] * a)


def clamp(x, a=0.0, b=1.0):
    return a if x < a else b if x > b else x


def ease(x):
    x = clamp(x)
    return x * x * (3 - 2 * x)


def eio(x):
    x = clamp(x)
    return 4 * x ** 3 if x < 0.5 else 1 - (-2 * x + 2) ** 3 / 2


def eout(x):
    x = clamp(x)
    return 1 - (1 - x) ** 3


def seg(u, a, b):
    if b <= a:
        return 1.0 if u >= a else 0.0
    return ease((u - a) / (b - a))


def lin(u, a, b):
    if b <= a:
        return 1.0 if u >= a else 0.0
    return clamp((u - a) / (b - a))


def lerp(a, b, t):
    return a + (b - a) * t


def lerpc(c1, c2, t):
    return tuple(lerp(c1[i], c2[i], t) for i in range(4))


# ---------------------------------------------------------------- paths
class P:
    """Polyline with arc-length parametrisation."""

    def __init__(self, pts, closed=False):
        pts = np.asarray(pts, float)
        if closed and len(pts) > 1 and not np.allclose(pts[0], pts[-1]):
            pts = np.vstack([pts, pts[:1]])
        self.pts = pts
        d = np.hypot(*np.diff(pts, axis=0).T) if len(pts) > 1 else np.zeros(0)
        self.cum = np.concatenate([[0.0], np.cumsum(d)])
        self.L = float(self.cum[-1])

    def at(self, s):
        s = np.clip(np.asarray(s, float), 0, self.L)
        i = np.clip(np.searchsorted(self.cum, s, side="right") - 1, 0, len(self.pts) - 2)
        sl = self.cum[i + 1] - self.cum[i]
        f = np.where(sl > 0, (s - self.cum[i]) / np.maximum(sl, 1e-9), 0.0)
        return self.pts[i] + (self.pts[i + 1] - self.pts[i]) * f[..., None]

    def upto(self, s0, s1=None):
        if s1 is None:
            s0, s1 = 0.0, s0
        s0, s1 = max(0.0, s0), min(self.L, s1)
        if s1 <= s0:
            return self.pts[:0]
        inner = self.pts[(self.cum > s0) & (self.cum < s1)]
        a = self.at(s0)
        b = self.at(s1)
        return np.vstack([a[None], inner, b[None]])


def path_lines(ctx, pts):
    ctx.new_path()
    ctx.move_to(*pts[0])
    for x, y in pts[1:]:
        ctx.line_to(x, y)


def stroke(ctx, pts, prog=1.0, width=2.0, color=C["white"], alpha=1.0, dash=None,
           glow=0.0, closed=False, cap=cairo.LINE_CAP_ROUND, rev=False):
    if prog <= 0 or alpha <= 0:
        return
    p = pts if isinstance(pts, P) else P(pts, closed)
    if len(p.pts) < 2:
        return
    if prog >= 1:
        q = p.pts
    elif rev:
        q = p.upto(p.L * (1 - prog), p.L)
    else:
        q = p.upto(p.L * prog)
    if len(q) < 2:
        return
    ctx.set_line_cap(cap)
    ctx.set_line_join(cairo.LINE_JOIN_ROUND)
    path_lines(ctx, q)
    if dash:
        ctx.set_dash(dash)
    if glow > 0:
        ctx.set_source_rgba(*rgba(color, alpha * 0.16))
        ctx.set_line_width(width + glow)
        ctx.stroke_preserve()
    ctx.set_source_rgba(*rgba(color, alpha))
    ctx.set_line_width(width)
    ctx.stroke()
    if dash:
        ctx.set_dash([])


def fill_poly(ctx, pts, color, alpha=1.0):
    if alpha <= 0:
        return
    path_lines(ctx, pts)
    ctx.close_path()
    ctx.set_source_rgba(*rgba(color, alpha))
    ctx.fill()


STY = {
    "main": dict(color=C["main"], width=5.0, glow=7.0),
    "main2": dict(color=C["main"], width=3.2, glow=4.0),
    "minor": dict(color=C["white"], width=1.7, alpha=0.88),
    "minor2": dict(color=C["white"], width=2.6, alpha=0.95),
    "fine": dict(color=C["ink"], width=1.0, alpha=0.55),
    "contour": dict(color=C["ink"], width=1.0, alpha=0.22),
    "water": dict(color=C["water"], width=3.0, alpha=0.85),
    "wall": dict(color=C["ink"], width=2.6, alpha=0.95),
    "green": dict(color=C["pro"], width=1.6, alpha=0.85),
    "dash": dict(color=C["white"], width=2.0, alpha=0.9, dash=[9, 7]),
    "metro": dict(color=C["metro"], width=4.0, alpha=0.95, glow=5.0),
    "block": dict(color=C["ink"], width=1.2, alpha=0.7),
}
FILLS = {"water": (C["water"], 0.16), "green": (C["pro"], 0.12), "block": (C["ink"], 0.05)}
PRI = {"water": 0, "contour": 0, "wall": 1, "main": 2, "main2": 3, "green": 4,
       "minor2": 4, "minor": 5, "block": 5, "fine": 6, "dash": 7, "metro": 7}


def E(pts, kind="minor", closed=False, fill=False, **style):
    return dict(pts=np.asarray(pts, float), kind=kind, closed=closed, fill=fill, style=style)


def draw_elem(ctx, e, prog=1.0, alpha=1.0, **over):
    st = dict(STY[e["kind"]])
    st.update(e.get("style", {}))
    st.update(over)
    a = st.pop("alpha", 1.0) * alpha
    if e.get("fill") and prog > 0:
        col, fa = FILLS.get(e["kind"], (st["color"], 0.1))
        if isinstance(e["fill"], tuple):
            col, fa = e["fill"]
        fill_poly(ctx, e["pts"], col, fa * a * ease(prog))
    stroke(ctx, e["pts"], prog, closed=e["closed"], alpha=a, **st)


def draw_elems(ctx, elems, p=1.0, alpha=1.0, w=0.35, **over):
    """Draw element list with an overall stroke-on progress p (mains first, details later)."""
    if alpha <= 0:
        return
    n = len(elems)
    if n == 0:
        return
    if p >= 1:
        for e in sorted(elems, key=lambda e: -PRI.get(e["kind"], 5)):
            draw_elem(ctx, e, 1.0, alpha, **over)
        return
    order = sorted(range(n), key=lambda i: (PRI.get(elems[i]["kind"], 5), i))
    rank = {i: r for r, i in enumerate(order)}
    for i in sorted(range(n), key=lambda i: -PRI.get(elems[i]["kind"], 5)):
        a0 = rank[i] / max(1, n - 1) * (1 - w)
        pr = clamp((p - a0) / w)
        if pr > 0:
            draw_elem(ctx, elems[i], pr, alpha, **over)


def xf(elems, cx=0.0, cy=0.0, s=1.0, rot=0.0, sx=None, sy=None):
    """Transform element list from unit coords into world coords."""
    sx = s if sx is None else sx
    sy = s if sy is None else sy
    c, si = math.cos(rot), math.sin(rot)
    M = np.array([[c, -si], [si, c]])
    out = []
    for e in elems:
        q = dict(e)
        p = e["pts"] * np.array([sx, sy])
        q["pts"] = p @ M.T + np.array([cx, cy])
        out.append(q)
    return out


def xp(pts, cx=0.0, cy=0.0, s=1.0, rot=0.0):
    c, si = math.cos(rot), math.sin(rot)
    M = np.array([[c, -si], [si, c]])
    return (np.asarray(pts, float) * s) @ M.T + np.array([cx, cy])


def circle(ctx, x, y, r, color, alpha=1.0, fill=True, width=2.0):
    ctx.new_path()
    ctx.arc(x, y, max(r, 0.01), 0, 2 * math.pi)
    ctx.set_source_rgba(*rgba(color, alpha))
    if fill:
        ctx.fill()
    else:
        ctx.set_line_width(width)
        ctx.stroke()


# ---------------------------------------------------------------- text
def font(ctx, size, bold=False):
    ctx.select_font_face(FONT, cairo.FONT_SLANT_NORMAL,
                         cairo.FONT_WEIGHT_BOLD if bold else cairo.FONT_WEIGHT_NORMAL)
    ctx.set_font_size(size)


def twidth(ctx, s, size, bold=False):
    font(ctx, size, bold)
    return ctx.text_extents(s).x_advance


def text(ctx, s, x, y, size=28, color=C["white"], alpha=1.0, bold=False, align="l",
         prog=1.0, outline=0.0, ocolor=C["dark"]):
    """Draw text with baseline at y. prog<1 gives a typewriter effect."""
    if alpha <= 0 or prog <= 0 or not s:
        return 0
    font(ctx, size, bold)
    w = ctx.text_extents(s).x_advance
    x0 = x - w * {"l": 0, "c": 0.5, "r": 1}[align]
    n = len(s) if prog >= 1 else int(math.floor(len(s) * clamp(prog) + 0.999))
    sub = s[:n]
    ctx.move_to(x0, y)
    if outline > 0:
        ctx.text_path(sub)
        ctx.set_line_join(cairo.LINE_JOIN_ROUND)
        ctx.set_source_rgba(*rgba(ocolor, alpha * 0.85))
        ctx.set_line_width(outline)
        ctx.stroke_preserve()
        ctx.set_source_rgba(*rgba(color, alpha))
        ctx.fill()
    else:
        ctx.set_source_rgba(*rgba(color, alpha))
        ctx.show_text(sub)
    if prog < 1 and n < len(s):  # caret
        ex = ctx.text_extents(sub).x_advance
        ctx.rectangle(x0 + ex + 2, y - size * 0.8, 2, size * 0.9)
        ctx.set_source_rgba(*rgba(color, alpha * 0.8))
        ctx.fill()
    return w


def vtext(ctx, s, x, y, size=34, color=C["white"], alpha=1.0, prog=1.0, gap=1.12):
    """Vertical (top-to-bottom) text column centred on x."""
    n = len(s) if prog >= 1 else int(len(s) * clamp(prog))
    for i, ch in enumerate(s[:n]):
        text(ctx, ch, x, y + i * size * gap, size, color, alpha, align="c")


def label(ctx, s, x, y, u, t0=0.0, size=24, color=C["ink"], align="l", dur=None, alpha=1.0,
          bold=False, outline=3.0):
    """Typewriter annotation starting at local time t0."""
    if u < t0:
        return
    dur = dur if dur is not None else max(0.4, len(s) * 0.05)
    text(ctx, s, x, y, size, color, alpha, bold, align, prog=lin(u, t0, t0 + dur), outline=outline,
         ocolor=C["bg"])


def leader(ctx, x0, y0, x1, y1, s, u, t0=0.0, size=22, color=C["ink"], alpha=1.0, align=None):
    """Annotation leader line from point (x0,y0) to text anchor (x1,y1)."""
    if u < t0:
        return
    p = seg(u, t0, t0 + 0.35)
    circle(ctx, x0, y0, 3.5, color, alpha * p)
    stroke(ctx, [(x0, y0), (x1, y1)], p, 1.2, color, alpha * 0.8)
    if align is None:
        align = "l" if x1 >= x0 else "r"
    dx = 8 if align == "l" else -8
    label(ctx, s, x1 + dx, y1 + size * 0.35, u, t0 + 0.3, size, color, align, alpha=alpha)


def rrect(ctx, x, y, w, h, r):
    ctx.new_path()
    ctx.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    ctx.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    ctx.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    ctx.arc(x + r, y + r, r, math.pi, 1.5 * math.pi)
    ctx.close_path()


def panel(ctx, x, y, w, h, prog=1.0, color=C["ink"], alpha=1.0, fill_a=0.6, ticks=True, width=1.6):
    """Blueprint panel: translucent fill, outline drawn on, corner ticks."""
    if prog <= 0:
        return
    ctx.rectangle(x, y, w, h)
    ctx.set_source_rgba(*rgba(C["dark"], fill_a * alpha * ease(prog)))
    ctx.fill()
    pts = [(x, y), (x + w, y), (x + w, y + h), (x, y + h), (x, y)]
    stroke(ctx, pts, prog, width, color, alpha * 0.9, cap=cairo.LINE_CAP_SQUARE)
    if ticks and prog >= 1:
        k = 10
        for (cx, cy, dx, dy) in [(x, y, -1, -1), (x + w, y, 1, -1), (x, y + h, -1, 1), (x + w, y + h, 1, 1)]:
            stroke(ctx, [(cx, cy), (cx + dx * k, cy)], 1, 1, color, alpha * 0.7)
            stroke(ctx, [(cx, cy), (cx, cy + dy * k)], 1, 1, color, alpha * 0.7)


def tag(ctx, s, x, y, u, t0=0.0, size=20, color=C["grey"], alpha=1.0, align="c"):
    """Small boxed tag, e.g. '拥堵数据：暂无同口径数据'."""
    if u < t0:
        return
    a = seg(u, t0, t0 + 0.4) * alpha
    w = twidth(ctx, s, size) + 24
    h = size + 16
    x0 = x - w / 2 if align == "c" else (x if align == "l" else x - w)
    ctx.rectangle(x0, y - h / 2, w, h)
    ctx.set_source_rgba(*rgba(C["dark"], 0.7 * a))
    ctx.fill_preserve()
    ctx.set_dash([5, 4])
    ctx.set_line_width(1.2)
    ctx.set_source_rgba(*rgba(color, a))
    ctx.stroke()
    ctx.set_dash([])
    text(ctx, s, x0 + w / 2, y + size * 0.36, size, color, a, align="c")


def nodata(ctx, x, y, u, t0=0.0, city=None, size=19):
    s = (city + " · " if city else "") + "拥堵数据：暂无同口径数据"
    tag(ctx, s, x, y, u, t0, size)


def dimline(ctx, x0, x1, y, s, u, t0=0.0, color=C["ink"], size=22, alpha=1.0):
    """Horizontal dimension line with end ticks and a centred label."""
    if u < t0:
        return
    p = seg(u, t0, t0 + 0.5)
    xm = (x0 + x1) / 2
    stroke(ctx, [(xm, y), (x0, y)], p, 1.4, color, alpha)
    stroke(ctx, [(xm, y), (x1, y)], p, 1.4, color, alpha)
    for xx in (x0, x1):
        stroke(ctx, [(xx, y - 10), (xx, y + 10)], p, 1.4, color, alpha)
    label(ctx, s, xm, y - 12, u, t0 + 0.3, size, color, "c", alpha=alpha)


def arrowhead(ctx, x, y, ang, size=12, color=C["white"], alpha=1.0):
    ctx.new_path()
    ctx.move_to(x, y)
    ctx.line_to(x - size * math.cos(ang - 0.45), y - size * math.sin(ang - 0.45))
    ctx.line_to(x - size * math.cos(ang + 0.45), y - size * math.sin(ang + 0.45))
    ctx.close_path()
    ctx.set_source_rgba(*rgba(color, alpha))
    ctx.fill()


def arrow(ctx, pts, prog=1.0, width=2.5, color=C["white"], alpha=1.0, dash=None, head=13):
    p = P(pts)
    stroke(ctx, p, prog, width, color, alpha, dash=dash)
    if prog > 0.05:
        s = p.L * clamp(prog)
        a = p.at(max(0, s - 6))
        b = p.at(s)
        arrowhead(ctx, b[0], b[1], math.atan2(b[1] - a[1], b[0] - a[0]), head, color, alpha)


def cross(ctx, x, y, r, u, t0, color=C["jam"], width=5):
    if u < t0:
        return
    p1 = seg(u, t0, t0 + 0.2)
    p2 = seg(u, t0 + 0.15, t0 + 0.35)
    stroke(ctx, [(x - r, y - r), (x + r, y + r)], p1, width, color)
    stroke(ctx, [(x + r, y - r), (x - r, y + r)], p2, width, color)


def check_icon(ctx, x, y, r, color, alpha=1.0):
    circle(ctx, x, y, r, color, alpha * 0.18)
    circle(ctx, x, y, r, color, alpha, fill=False, width=2)
    stroke(ctx, [(x - r * 0.45, y + r * 0.02), (x - r * 0.1, y + r * 0.38), (x + r * 0.5, y - r * 0.35)],
           1, 3, color, alpha)


def x_icon(ctx, x, y, r, color, alpha=1.0):
    circle(ctx, x, y, r, color, alpha * 0.18)
    circle(ctx, x, y, r, color, alpha, fill=False, width=2)
    k = r * 0.4
    stroke(ctx, [(x - k, y - k), (x + k, y + k)], 1, 3, color, alpha)
    stroke(ctx, [(x + k, y - k), (x - k, y + k)], 1, 3, color, alpha)


# ---------------------------------------------------------------- jams
def jam(ctx, x, y, t, k=1.0, r=16.0, alpha=1.0):
    """Red pulsing congestion marker with heat halo. k scales intensity/size."""
    if k <= 0.02 or alpha <= 0:
        return
    k = min(k, 3.0)
    R = r * (2.2 + 0.25 * math.sin(t * 5.0)) * (0.6 + 0.6 * k)
    g = cairo.RadialGradient(x, y, 0, x, y, R)
    g.add_color_stop_rgba(0, 1, 0.23, 0.23, 0.55 * alpha * min(1, k))
    g.add_color_stop_rgba(0.45, 1, 0.23, 0.23, 0.22 * alpha * min(1, k))
    g.add_color_stop_rgba(1, 1, 0.23, 0.23, 0)
    ctx.new_path()
    ctx.arc(x, y, R, 0, 2 * math.pi)
    ctx.set_source(g)
    ctx.fill()
    rr = r * (0.75 + 0.25 * min(k, 2))
    for ph0 in (0.0, 0.5):
        ph = (t * 0.9 + ph0) % 1.0
        circle(ctx, x, y, rr * (1 + 1.4 * ph), C["jam"], alpha * (1 - ph) * 0.8, fill=False, width=2.2)
    circle(ctx, x, y, rr, C["jam"], alpha, fill=False, width=3.2)


# ---------------------------------------------------------------- traffic
class Lane:
    def __init__(self, pts, n=10, v=120.0, f=None, stops=(), blocks=(), closed=False,
                 start=0.0, fade_ends=True, carlen=13.0, seed=0, on=None):
        self.p = P(pts, closed)
        self.n = n
        self.vmax = v
        self.f = f
        self.stops = list(stops)    # (s, red_fn(t))
        self.blocks = list(blocks)  # (s, t_on, t_off)
        self.closed = closed
        self.fade_ends = fade_ends and not closed
        self.carlen = carlen
        self.seed = seed
        self.on = on                # optional (t0,t1) visibility window


def simulate(lanes, T, warm=14.0, fps=FPS):
    dt = 1.0 / fps
    nrec = int(math.ceil(T * fps)) + 2
    nwarm = int(warm * fps)
    out = []
    for li, ln in enumerate(lanes):
        rng = np.random.default_rng(ln.seed + li * 7)
        L = ln.p.L
        n = ln.n
        s = np.sort((np.linspace(0, L, n, endpoint=False) + rng.uniform(0, L / max(n, 1) * 0.6, n)) % L)
        v = np.zeros(n)
        rec_s = np.zeros((nrec, n))
        rec_v = np.zeros((nrec, n))
        fac = None
        if ln.f is not None:
            grid = np.linspace(0, L, 400)
            fac = (grid, np.array([ln.f(x) for x in grid]))
        for step in range(nwarm + nrec):
            t = step * dt - warm
            order = np.argsort(s)
            ss = s[order]
            lead = np.roll(ss, -1)
            lead[-1] += L
            gap = np.empty(n)
            gap[order] = lead - ss - ln.carlen
            if n == 1:
                gap[:] = 1e9
            vd = np.full(n, ln.vmax)
            if fac is not None:
                vd = ln.vmax * np.interp(s, fac[0], fac[1])
            vg = np.maximum(0.0, gap - 4.0) / 0.55
            lim = np.minimum(vd, vg)
            for (sp, red) in ln.stops:
                if red(t):
                    d = sp - s
                    m = (d > 2.0) & (d < 260)
                    lim = np.where(m, np.minimum(lim, np.maximum(0.0, d - 3.0) / 0.5), lim)
            for (sp, t0, t1) in ln.blocks:
                if t0 <= t < t1:
                    d = sp - s
                    m = (d > -1.0) & (d < 2000)
                    lim = np.where(m, np.minimum(lim, np.maximum(0.0, d - 2.0) / 0.5), lim)
            vnew = np.minimum(lim, v + ln.vmax * 1.1 * dt)
            v = np.maximum(vnew, 0.0)
            s = s + v * dt
            s = np.where(s >= L, s - L, s)
            if step >= nwarm:
                rec_s[step - nwarm] = s
                rec_v[step - nwarm] = v
        out.append((rec_s, rec_v))
    return out


class Sim:
    """Lazily simulated set of lanes for one beat (deterministic, cached)."""

    def __init__(self, lanes, T, warm=14.0):
        self.lanes = lanes
        self.T = T
        self.warm = warm
        self._d = None

    def data(self):
        if self._d is None:
            self._d = simulate(self.lanes, self.T, self.warm)
        return self._d

    def frame(self, u):
        return int(clamp(round(u * FPS), 0, int(self.T * FPS)))

    def positions(self, li, u):
        S, V = self.data()[li]
        fi = self.frame(u)
        ln = self.lanes[li]
        return ln.p.at(S[fi]), V[fi] / ln.vmax, S[fi]

    def draw(self, ctx, u, alpha=1.0, r=4.2, only=None):
        if alpha <= 0:
            return
        for li, ln in enumerate(self.lanes):
            if only is not None and li not in only:
                continue
            a = alpha
            if ln.on is not None:
                a *= seg(u, ln.on[0], ln.on[0] + 0.5) * (1 - seg(u, ln.on[1] - 0.5, ln.on[1]))
                if a <= 0:
                    continue
            pos, ratio, s = self.positions(li, u)
            for j in range(len(s)):
                x, y = pos[j]
                q = ease((ratio[j] - 0.22) / 0.3)
                col = lerpc(C["jam"], C["flow"], q)
                aa = a
                if ln.fade_ends:
                    aa *= clamp(s[j] / 25.0) * clamp((ln.p.L - s[j]) / 25.0)
                if aa <= 0.01:
                    continue
                circle(ctx, x, y, r * 2.3, col, 0.2 * aa)
                circle(ctx, x, y, r, col, aa)

    def queue(self, u, pts_xy, radius=60.0, slow=0.25, lanes=None):
        """Number of slow cars near a point (drives jam marker intensity)."""
        cnt = 0
        for li, ln in enumerate(self.lanes):
            if lanes is not None and li not in lanes:
                continue
            pos, ratio, _ = self.positions(li, u)
            d = np.hypot(pos[:, 0] - pts_xy[0], pos[:, 1] - pts_xy[1])
            cnt += int(np.sum((d < radius) & (ratio < slow)))
        return cnt


def signal(cycle, green, offset=0.0):
    """Return red_fn: red when not in green window."""
    return lambda t: ((t + offset) % cycle) >= green


# ---------------------------------------------------------------- camera
class Cam:
    def __init__(self, keys):
        self.keys = keys  # (t, cx, cy, zoom)

    def get(self, u):
        k = self.keys
        if u <= k[0][0]:
            return k[0][1:]
        for a, b in zip(k, k[1:]):
            if u <= b[0]:
                f = eio((u - a[0]) / max(1e-6, b[0] - a[0]))
                return tuple(lerp(a[i], b[i], f) for i in (1, 2, 3))
        return k[-1][1:]

    def apply(self, ctx, u):
        cx, cy, z = self.get(u)
        ctx.translate(W / 2, H / 2)
        ctx.scale(z, z)
        ctx.translate(-cx, -cy)


# ---------------------------------------------------------------- background & overlays
_BG = None


def background():
    global _BG
    if _BG is None:
        s = cairo.ImageSurface(cairo.FORMAT_RGB24, W, H)
        c = cairo.Context(s)
        c.set_source_rgba(*C["bg"])
        c.paint()
        for x in range(0, W + 1, 40):
            major = x % 200 == 0
            c.set_source_rgba(*rgba(C["grid"], 0.95 if major else 0.5))
            c.set_line_width(1.6 if major else 1.0)
            c.move_to(x + 0.5, 0)
            c.line_to(x + 0.5, H)
            c.stroke()
        for y in range(0, H + 1, 40):
            major = y % 200 == 0
            c.set_source_rgba(*rgba(C["grid"], 0.95 if major else 0.5))
            c.set_line_width(1.6 if major else 1.0)
            c.move_to(0, y + 0.5)
            c.line_to(W, y + 0.5)
            c.stroke()
        g = cairo.RadialGradient(W / 2, H / 2, H * 0.35, W / 2, H / 2, W * 0.72)
        g.add_color_stop_rgba(0, 0, 0, 0, 0)
        g.add_color_stop_rgba(1, 0.0, 0.03, 0.08, 0.55)
        c.set_source(g)
        c.paint()
        # sun-print paper grain
        rng = np.random.default_rng(3)
        noise = (rng.random((H, W)) * 10).astype(np.uint8)
        buf = np.ndarray((H, W, 4), np.uint8, s.get_data())
        for ch in range(3):
            buf[:, :, ch] = np.clip(buf[:, :, ch].astype(np.int16) + noise - 5, 0, 255).astype(np.uint8)
        s.mark_dirty()
        _BG = s
    return _BG


def frame_border(ctx, alpha=1.0):
    ctx.set_source_rgba(*rgba(C["ink"], 0.55 * alpha))
    ctx.set_line_width(2.0)
    ctx.rectangle(22, 22, W - 44, H - 44)
    ctx.stroke()
    ctx.set_line_width(1.0)
    ctx.set_source_rgba(*rgba(C["ink"], 0.35 * alpha))
    ctx.rectangle(30, 30, W - 60, H - 60)
    ctx.stroke()


def watermark(ctx):
    text(ctx, "TristeVen", W - 52, H - 44, 26, C["white"], 0.35, bold=True, align="r")


def corner_label(ctx, s, alpha=1.0):
    if alpha <= 0:
        return
    w = twidth(ctx, s, 20) + 22
    ctx.rectangle(44, 42, w, 32)
    ctx.set_source_rgba(*rgba(C["dark"], 0.6 * alpha))
    ctx.fill_preserve()
    ctx.set_source_rgba(*rgba(C["ink"], 0.8 * alpha))
    ctx.set_line_width(1.2)
    ctx.stroke()
    text(ctx, s, 44 + w / 2, 65, 20, C["ink"], alpha, align="c")


def sheet_label(ctx, s, alpha=1.0):
    """Top-right drawing sheet tag (图签 mini)."""
    if alpha <= 0 or not s:
        return
    w = twidth(ctx, s, 18) + 22
    x = W - 44 - w
    ctx.rectangle(x, 42, w, 30)
    ctx.set_source_rgba(*rgba(C["dark"], 0.5 * alpha))
    ctx.fill_preserve()
    ctx.set_source_rgba(*rgba(C["ink"], 0.5 * alpha))
    ctx.set_line_width(1.0)
    ctx.stroke()
    text(ctx, s, x + w / 2, 63, 18, C["ink"], 0.85 * alpha, align="c")


def source_label(ctx, alpha=1.0):
    if alpha > 0:
        text(ctx, "数据来源：TomTom Traffic Index 2025", 52, H - 44, 20, C["ink"], 0.85 * alpha)


SUB_SIZE = 46


def subtitle(ctx, s, alpha=1.0):
    lines = s.split("/")
    lh = 64
    cy = H * 11 / 12 - 2  # centre of bottom sixth
    top = cy - lh * (len(lines) - 1) / 2
    for i, ln in enumerate(lines):
        text(ctx, ln.strip(), W / 2, top + i * lh + SUB_SIZE * 0.36, SUB_SIZE, C["white"], alpha,
             bold=True, align="c", outline=5.0, ocolor=hx("03101E"))


# ---------------------------------------------------------------- cards
def proscons(ctx, u, pros, cons, title=None, t0=0.35, step=0.55):
    a = seg(u, 0, 0.4)
    if title:
        text(ctx, title, W / 2, 128, 30, C["ink"], a, align="c")
    for side, (items, col, head) in enumerate([(pros, C["pro"], "优点"), (cons, C["con"], "缺点")]):
        x = 140 + side * 840
        panel(ctx, x, 160, 800, 660, seg(u, 0.0, 0.5), col, 1.0, 0.55)
        if side == 0:
            check_icon(ctx, x + 60, 222, 22, col, seg(u, 0.2, 0.5))
        else:
            x_icon(ctx, x + 60, 222, 22, col, seg(u, 0.2, 0.5))
        text(ctx, head, x + 100, 237, 44, col, seg(u, 0.2, 0.5), bold=True)
        stroke(ctx, [(x + 30, 275), (x + 770, 275)], seg(u, 0.3, 0.8), 1.5, col, 0.7)
        for i, it in enumerate(items):
            ti = t0 + step * (2 * i + side)
            p = eout(lin(u, ti, ti + 0.35))
            if p <= 0:
                continue
            y = 370 + i * 150
            ctx.save()
            ctx.translate(x + 40 + (1 - p) * 30, y)
            ctx.rectangle(0, -55, 720, 110)
            ctx.set_source_rgba(*rgba(col, 0.08 * p))
            ctx.fill()
            ctx.rectangle(0, -55, 6, 110)
            ctx.set_source_rgba(*rgba(col, p))
            ctx.fill()
            text(ctx, str(i + 1), 40, 14, 40, col, p, bold=True, align="c")
            size = 36 if twidth(ctx, it, 36) < 620 else 32
            text(ctx, it, 84, 13, size, C["white"], p)
            ctx.restore()


def datacard(ctx, u, x, y, city, value, note=None, extra=None, t0=0.0, w=520, h=300):
    if u < t0:
        return
    p = seg(u, t0, t0 + 0.5)
    ctx.save()
    ctx.translate((1 - eout(lin(u, t0, t0 + 0.5))) * 60, 0)
    panel(ctx, x, y, w, h, p, C["ink"], 1.0, 0.8)
    a = seg(u, t0 + 0.2, t0 + 0.6)
    text(ctx, "数据卡 · " + city, x + 28, y + 50, 30, C["white"], a, bold=True)
    stroke(ctx, [(x + 28, y + 68), (x + w - 28, y + 68)], a, 1, C["ink"], 0.5)
    text(ctx, "平均拥堵水平", x + 28, y + 106, 22, C["ink"], a)
    text(ctx, value, x + 28, y + 180, 76, C["jam"], seg(u, t0 + 0.4, t0 + 0.8), bold=True)
    yy = y + 220
    if note:
        text(ctx, note, x + 28, yy, 24, C["white"], seg(u, t0 + 0.6, t0 + 1.0))
        yy += 34
    if extra:
        text(ctx, extra, x + 28, yy, 24, C["white"], seg(u, t0 + 0.7, t0 + 1.1))
    text(ctx, "数据来源：TomTom Traffic Index 2025", x + w - 16, y + h - 14, 16, C["ink"],
         0.8 * a, align="r")
    ctx.restore()


def mini_panel(ctx, u, x, y, w, h, title, elems, t0=0.0, dur=1.6, sub=None):
    """Framed small map with a caption; elems already in world coords."""
    p = seg(u, t0, t0 + 0.4)
    panel(ctx, x, y, w, h, p, C["ink"], 1.0, 0.45)
    ctx.save()
    ctx.rectangle(x + 2, y + 2, w - 4, h - 4)
    ctx.clip()
    draw_elems(ctx, elems, lin(u, t0 + 0.2, t0 + 0.2 + dur))
    ctx.restore()
    text(ctx, title, x + 16, y + h + 38, 28, C["white"], seg(u, t0 + 0.3, t0 + 0.7), bold=True)
    if sub:
        text(ctx, sub, x + w - 12, y + h + 36, 18, C["ink"], seg(u, t0 + 0.3, t0 + 0.7) * 0.8, align="r")


def chapter_card(ctx, u, num, cn, en, thumb, d=3.0):
    a = seg(u, 0, 0.3)
    # big outlined number
    font(ctx, 210, True)
    ctx.move_to(200, 480)
    ctx.text_path(num)
    ctx.set_source_rgba(*rgba(C["ink"], 0.9 * a))
    ctx.set_line_width(2.0)
    ctx.stroke()
    text(ctx, "CHAPTER", 206, 270, 24, C["ink"], 0.7 * a)
    text(ctx, cn, 206, 600, 76, C["white"], 1.0, bold=True, prog=lin(u, 0.2, 0.9))
    text(ctx, en, 210, 654, 28, C["main"], 0.95, prog=lin(u, 0.6, 1.2))
    stroke(ctx, [(206, 690), (760, 690)], seg(u, 0.4, 1.2), 3, C["main"], 1, glow=4)
    # thumbnail block
    bx, by, bs = 1050, 160, 620
    panel(ctx, bx, by, bs, bs, seg(u, 0.0, 0.6), C["ink"], 1.0, 0.35)
    ctx.save()
    ctx.rectangle(bx + 2, by + 2, bs - 4, bs - 4)
    ctx.clip()
    draw_elems(ctx, xf(thumb, bx + bs / 2, by + bs / 2, bs * 0.42), lin(u, 0.2, 2.2))
    ctx.restore()
    dimline(ctx, bx, bx + bs, by + bs + 34, "示意", u, 1.0, size=18, alpha=0.8)
