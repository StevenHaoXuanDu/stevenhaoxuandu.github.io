"""Chapters 5-9, solutions, outro."""
import math
import random
import numpy as np
from timeline import *  # noqa
from maps import *  # noqa

CX, CY = 960, 470


def wpt(p, cx, cy, sx, sy=None):
    sy = sx if sy is None else sy
    return (cx + p[0] * sx, cy + p[1] * sy)


def offset_path(pts, d):
    p = np.asarray(pts, float)
    t = np.gradient(p, axis=0)
    t /= np.maximum(np.hypot(t[:, 0], t[:, 1]), 1e-9)[:, None]
    n = np.c_[-t[:, 1], t[:, 0]]
    return p + n * d


def tri_icon(ctx, x, y, s, a=1.0):
    ctx.new_path()
    ctx.move_to(x, y - s)
    ctx.line_to(x + s * 0.95, y + s * 0.7)
    ctx.line_to(x - s * 0.95, y + s * 0.7)
    ctx.close_path()
    ctx.set_source_rgba(*rgba(C["jam"], a))
    ctx.fill()
    text(ctx, "!", x, y + s * 0.55, s * 1.1, C["white"], a, bold=True, align="c")


# ====================================================================== CH5 LINEAR 4:30-5:20
S5 = "图 05 · 带状 / 鱼骨式"
chapter("05", "带状 / 鱼骨式", "LINEAR / FISHBONE", "4:30", sheet=S5)

PROFILE = smooth([(120, 200), (300, 190), (430, 330), (560, 560), (650, 640), (890, 640), (905, 690), (1015, 690),
                  (1030, 640), (1270, 640), (1360, 560), (1490, 330), (1620, 220), (1800, 210)], 6)


@cache
def buildings():
    rng = random.Random(4)
    out = []
    for x0, x1 in ((665, 880), (1040, 1255)):
        x = x0
        while x < x1 - 20:
            w = rng.randint(22, 38)
            h = rng.randint(30, 110)
            out.append(E([(x, 640), (x + w, 640), (x + w, 640 - h), (x, 640 - h)], "block", closed=True, fill=True))
            x += w + 6
    return out


@beat("4:33", "4:39", sheet=S5)
def section_b(ctx, u):
    p = seg(u, 0.1, 1.6)
    if p > 0:
        poly = np.vstack([PROFILE, [(1800, 880), (120, 880)]])
        fill_poly(ctx, poly, C["ink"], 0.07 * p)
    stroke(ctx, PROFILE, p, 2.6, C["ink"], 0.95)
    ctx.rectangle(906, 650, 108, 38)
    ctx.set_source_rgba(*rgba(C["water"], 0.45 * seg(u, 1.2, 1.8)))
    ctx.fill()
    draw_elems(ctx, buildings(), lin(u, 1.4, 3.0))
    for s, x, y, t0 in (("山", 340, 380, 2.0), ("城", 770, 500, 2.3), ("河", 960, 676, 2.6), ("城", 1150, 500, 2.9),
                        ("山", 1590, 380, 3.2)):
        label(ctx, s, x, y, u, t0, 44 if s != "河" else 30, C["white"], "c", bold=True)
    dimline(ctx, 650, 1270, 790, "城市宽度受限", u, 3.6, C["yellow"], 26)
    heading(ctx, u, "河谷城市 · 横剖面（示意）")


@cache
def W_valley():
    els, rv = valley_strip()
    return xf(els, CX, CY, 1, sx=720, sy=420)


@beat("4:39", "4:44", sheet=S5)
def valley_b(ctx, u):
    draw_elems(ctx, W_valley(), lin(u, 0.0, 1.0))
    hw = 900 * seg(u, 0.6, 3.6)
    if hw > 1:
        ctx.rectangle(CX - hw, CY - 100, 2 * hw, 200)
        ctx.set_source_rgba(*rgba(C["ink"], 0.1))
        ctx.fill()
        for x in np.arange(CX - hw, CX + hw, 22):
            for yy in (CY - 90, CY + 40):
                stroke(ctx, [(x, yy), (x, yy + 50)], 1, 1, C["ink"], 0.45)
        stroke(ctx, [(CX - hw, CY - 100), (CX + hw, CY - 100)], 1, 1.4, C["white"], 0.8)
        stroke(ctx, [(CX - hw, CY + 100), (CX + hw, CY + 100)], 1, 1.4, C["white"], 0.8)
    if u > 1.5:
        for sgn in (-1, 1):
            arrow(ctx, [(CX + sgn * hw * 0.55, 270), (CX + sgn * (hw * 0.55 + 220), 270)], seg(u, 1.6, 2.6), 3,
                  C["yellow"], head=14)
        label(ctx, "沿河谷越拉越长", CX, 250, u, 2.0, 28, C["yellow"], "c", bold=True)
    leader(ctx, CX + 300, CY + 30, 1500, 760, "黄河", u, 2.4, size=26, color=C["water"])
    heading(ctx, u, "兰州 · 黄河河谷（示意）")


SPX = list(range(200, 1760, 120))


@cache
def W_linear():
    els = [E([(110, CY), (1810, CY)], "main")]
    for i, x in enumerate(SPX):
        for sgn in (-1, 1):
            els.append(E([(x, CY), (x, CY + sgn * 170)], "minor"))
            els.append(E([(x, CY + sgn * 90), (x + 44, CY + sgn * 130)], "fine"))
            els.append(E([(x, CY + sgn * 130), (x - 40, CY + sgn * 165)], "fine"))
    return els


@beat("4:44", "4:50.5", sheet=S5)
def linear_b(ctx, u):
    draw_elems(ctx, W_linear(), lin(u, 0.2, 3.6))
    heading(ctx, u, "1882 · 索里亚·伊·马塔 · 线性城市（示意）")
    leader(ctx, 500, CY, 560, 720, "主轴", u, 3.2, size=28, color=C["main"])
    leader(ctx, 920, CY - 120, 1060, 210, "鱼骨支路", u, 3.6, size=28)


@cache
def W_spine():
    els = [E([(60, CY), (1860, CY)], "main")]
    for x in SPX:
        for sgn in (-1, 1):
            els.append(E([(x, CY), (x, CY + sgn * 120)], "minor"))
    for i in range(4):
        y = 180 + i * 36
        els.append(E(smooth([(40, y + 20), (500, y - 10), (1000, y + 15), (1500, y - 5), (1880, y + 10)], 8), "contour",
                     alpha=0.45))
    els.append(E(smooth([(40, 710), (500, 690), (1000, 720), (1500, 700), (1880, 715)], 8), "water", width=10, alpha=0.6))
    return els


INC_X = 1250


@cache
def sim_spine():
    return Sim([Lane([(60, CY + 8), (1860, CY + 8)], n=34, v=160, blocks=[(INC_X - 60 - 14, 1.0, 99)], seed=3),
                Lane([(1860, CY - 8), (60, CY - 8)], n=12, v=160, seed=4)], 10.0)


@beat("4:50.5", "5:00", sheet=S5)
def spine_b(ctx, u):
    draw_elems(ctx, W_spine(), lin(u, 0, 0.8))
    sim = sim_spine()
    if u > 1.0:
        pos, ratio, s = sim.positions(0, u)
        slow = (ratio < 0.3) & (s < INC_X - 60)
        if slow.any():
            ss = np.sort(s[slow])[::-1]
            tail = ss[0]
            for v in ss[1:]:
                if tail - v > 60:
                    break
                tail = v
            stroke(ctx, [(60 + tail, CY + 8), (INC_X, CY + 8)], 1, 16, C["jam"], 0.35)
    sim.draw(ctx, u, seg(u, 0.1, 0.5))
    if u > 1.0:
        tri_icon(ctx, INC_X + 6, CY - 46, 22, seg(u, 1.0, 1.3))
        jam(ctx, INC_X, CY + 8, u, 1.8 * seg(u, 1.2, 2.2), 22)
        label(ctx, "事故", INC_X + 40, CY - 42, u, 1.4, 26, C["jam"], bold=True)
    if u > 4.6:
        arrow(ctx, [(900, CY - 10), (900, 300), (930, 214)], seg(u, 4.6, 5.6), 3, C["white"], 0.9, dash=[10, 8])
        cross(ctx, 935, 205, 18, u, 5.6)
        arrow(ctx, [(700, CY + 20), (700, 640), (690, 690)], seg(u, 4.9, 5.9), 3, C["white"], 0.9, dash=[10, 8])
        cross(ctx, 690, 700, 18, u, 5.9)
        label(ctx, "山", 990, 220, u, 5.6, 26, C["ink"])
        label(ctx, "河", 740, 740, u, 5.9, 26, C["water"])
        label(ctx, "无路可绕", 1450, 330, u, 6.2, 52, C["con"], "c", bold=True)
    heading(ctx, u, "带状城市 · 主轴事故（示意）")


pc("5:00", "5:14", "带状 / 鱼骨式 · 优缺点",
   ["顺应地形，节约用地", "沿主轴容易布置地铁和公交", "城市可以沿轴线不断延伸"],
   ["主轴压力极大，缺少备用路线", "两端距离很远，通勤时间长", "容易出现单向潮汐交通"], S5)


@cache
def W_lanzhou():
    els, rv = valley_strip(roads=True)
    return xf(els, CX, CY, 1, sx=820, sy=440)


@beat("5:14", "5:20", sheet=S5)
def lanzhou_b(ctx, u):
    cam = Cam([(0, 760, CY, 1.0), (6, 1160, CY, 1.0)])
    ctx.save()
    cam.apply(ctx, u)
    draw_elems(ctx, W_lanzhou(), lin(u, 0, 2.2))
    leader(ctx, 1300, CY + 10, 1400, 760, "黄河", u, 1.4, size=26, color=C["water"])
    ctx.restore()
    heading(ctx, u, "兰州（示意）", "城区沿黄河河谷东西向延伸")
    nodata(ctx, 1600, 160, u, 1.6, "兰州")


# ====================================================================== CH6 ORGANIC 5:20-6:10
S6 = "图 06 · 自由式"
chapter("06", "自由式", "ORGANIC", "5:20", sheet=S6)


@cache
def W_org():
    s = 420
    hills = contours(3, -0.45, -0.3, 0.55, 0.42, 6, "contour") + contours(4, 0.6, -0.15, 0.5, 0.5, 5, "contour")
    for h in hills:
        h["style"] = dict(alpha=0.45)
    stream = [E(smooth([(-1.3, 0.62), (-0.6, 0.45), (0, 0.62), (0.6, 0.42), (1.3, 0.55)], 8), "water")]
    old = [E(smooth([(-1.2, -0.95), (-0.9, -0.2), (-0.2, 0.12), (0.4, 0.5), (0.9, 0.95)], 8), "dash", color=C["yellow"],
             alpha=0.8)]
    h1 = contours(3, -0.45, -0.3, 0.55, 0.42, 6, "contour")
    h2 = contours(4, 0.6, -0.15, 0.5, 0.5, 5, "contour")
    roads = [E(h1[1]["pts"][5:55], "minor2"), E(h1[3]["pts"][30:85], "minor2"), E(h2[2]["pts"][40:88], "minor2"),
             E(h2[0]["pts"][0:35], "minor2")]
    roads.append(E(smooth([(-1.3, 0.25), (-0.5, 0.2), (0.05, 0.3), (0.6, 0.2), (1.3, 0.3)], 8), "main"))
    roads += organic(13, 16, (-1.1, -0.6, 1.1, 0.8), "fine", 0.8, 5, step=0.13)
    parcels = []
    for (x, y) in ((-0.95, 0.7), (-0.75, 0.75), (0.85, 0.75), (1.05, 0.7)):
        parcels.append(E([(x, y), (x + 0.17, y - 0.03), (x + 0.2, y + 0.15), (x + 0.02, y + 0.18)], "dash",
                         color=C["ink"], alpha=0.6, width=1.2, closed=True))
    W_ = lambda els: xf(els, CX, CY, s)
    return W_(hills), W_(stream), W_(old), W_(roads), W_(parcels)


@beat("5:23", "5:29", sheet=S6)
def org_b(ctx, u):
    hills, stream, old, roads, parcels = W_org()
    draw_elems(ctx, hills, lin(u, 0.1, 1.4))
    draw_elems(ctx, stream, lin(u, 0.6, 1.6))
    draw_elems(ctx, old, lin(u, 0.9, 2.0))
    draw_elems(ctx, parcels, lin(u, 1.2, 2.2))
    draw_elems(ctx, roads, lin(u, 1.8, 5.2))
    s = 420
    leader(ctx, *wpt((-0.45, -0.3), CX, CY, s), 380, 150, "山势", u, 2.0, size=28)
    leader(ctx, *wpt((0.6, 0.42), CX, CY, s), 1500, 800, "水系", u, 2.4, size=28, color=C["water"])
    leader(ctx, *wpt((-0.2, 0.12), CX, CY, s), 560, 640, "古道", u, 2.8, size=28, color=C["yellow"])
    leader(ctx, *wpt((0.95, 0.78), CX, CY, s), 1620, 650, "地块边界", u, 3.2, size=28)


@cache
def W_sf():
    return xf(siena(), 500, 450, 300), xf(fes(), 1420, 450, 330)


@beat("5:29", "5:35.5", sheet=S6)
def sf_b(ctx, u):
    s, f = W_sf()
    mini_panel(ctx, u, 120, 120, 760, 660, "锡耶纳（示意）", s, 0.0, 2.6, sub="中世纪")
    mini_panel(ctx, u, 1040, 120, 760, 660, "菲斯古城（示意）", f, 0.4, 2.6, sub="北非")
    tag(ctx, "防御", 1730, 170, u, 3.4, 24, C["yellow"])
    tag(ctx, "遮阳", 1730, 225, u, 3.8, 24, C["yellow"])
    leader(ctx, 515, 430, 700, 180, "扇形广场", u, 3.0, size=22)


CQ = dict(cx=900, cy=470, sx=600, sy=500)


@cache
def W_cq():
    els, bridges, tunnel = chongqing()
    w = xf(els, CQ["cx"], CQ["cy"], 1, sx=CQ["sx"], sy=CQ["sy"])
    f = lambda p: wpt(p, CQ["cx"], CQ["cy"], CQ["sx"], CQ["sy"])
    return w, [(f(a), f(b)) for a, b in bridges], [f(p) for p in tunnel]


@beat("5:35.5", "5:41.5", sheet=S6)
def cq_b(ctx, u):
    els, bridges, tunnel = W_cq()
    draw_elems(ctx, els, lin(u, 0.1, 3.6))
    f = lambda p: wpt(p, CQ["cx"], CQ["cy"], CQ["sx"], CQ["sy"])
    heading(ctx, u, "重庆 · 渝中半岛（示意）")
    leader(ctx, *f((0.2, -0.36)), 1300, 150, "嘉陵江", u, 2.6, size=26, color=C["water"])
    leader(ctx, *f((-0.2, 0.47)), 560, 820, "长江", u, 2.8, size=26, color=C["water"])
    a, b = bridges[1]
    leader(ctx, (a[0] + b[0]) / 2, (a[1] + b[1]) / 2, 1100, 120, "桥", u, 3.2, size=26)
    leader(ctx, *tunnel[0], 200, 300, "隧道", u, 3.4, size=26)
    leader(ctx, *f((0.3, -0.18)), 1500, 380, "沿等高线盘旋的道路", u, 3.8, size=26, color=C["main"])


WIND = smooth([(40, 520), (300, 420), (520, 560), (760, 380), (1000, 520), (1240, 360), (1480, 520), (1700, 420),
               (1890, 480)], 10)


@cache
def W_wind():
    rng = random.Random(9)
    els = [E(offset_path(WIND, 18), "minor"), E(offset_path(WIND, -18), "minor")]
    for i in range(0, len(WIND) - 1, 3):
        for sgn in (-1, 1):
            p = offset_path(WIND, sgn * (52 + rng.randint(0, 16)))[i]
            w = rng.randint(10, 18)
            els.append(E(rrect_pts(w, w * 0.8, 0.5, 2, p[0], p[1]), "block", closed=True, fill=True))
    return els


@cache
def sim_org():
    lanes = [Lane(offset_path(WIND, 7), n=40, v=110, f=lambda s: 0.22 + 0.2 * math.sin(s / 90.0) ** 2, seed=1),
             Lane(offset_path(WIND, -7)[::-1], n=34, v=110, f=lambda s: 0.25 + 0.2 * math.cos(s / 80.0) ** 2, seed=2)]
    _, bridges, tunnel = W_cq()
    for k, (a, b) in enumerate(bridges):
        a, b = np.array(a), np.array(b)
        d = (b - a) / np.linalg.norm(b - a)
        pts = [a - d * 230, a, b, b + d * 120]
        lanes.append(Lane(pts, n=12, v=130, f=lambda s: 0.12 if 170 < s < 300 else 1.0, seed=10 + k))
    t0, t1 = np.array(tunnel[0]), np.array(tunnel[1])
    lanes.append(Lane([t0 - (0, 200), t0, t1, t1 + (0, 120)], n=11, v=130,
                      f=lambda s: 0.12 if 150 < s < 260 else 1.0, seed=30))
    return Sim(lanes, 10.0)


@beat("5:41.5", "5:51", sheet=S6)
def org_jam(ctx, u):
    a1 = 1 - seg(u, 3.7, 4.1)
    a2 = seg(u, 3.9, 4.4)
    sim = sim_org()
    if a1 > 0:
        ctx.save()
        ctx.push_group()
        draw_elems(ctx, W_wind(), lin(u, 0, 0.8))
        sim.draw(ctx, u, seg(u, 0.2, 0.6), only=[0, 1])
        leader(ctx, 1000, 520, 1100, 760, "路窄、弯多：车流缓慢挤压", u, 1.0, size=28, color=C["white"])
        heading(ctx, u, "狭窄弯曲的道路（示意）")
        ctx.pop_group_to_source()
        ctx.paint_with_alpha(a1)
        ctx.restore()
    if a2 > 0:
        ctx.save()
        ctx.push_group()
        els, bridges, tunnel = W_cq()
        draw_elems(ctx, els, 1.0, 0.55)
        sim.draw(ctx, u, 1.0, only=list(range(2, len(sim.lanes))))
        for li, (a, b) in enumerate(bridges):
            k = clamp(0.5 + sim.queue(u, a, 80, 0.3, lanes=[2 + li]) / 4.0, 0, 2.0)
            jam(ctx, a[0], a[1], u, k, 18)
        jam(ctx, tunnel[0][0], tunnel[0][1], u, 1.4, 18)
        leader(ctx, *bridges[0][0], 300, 220, "咽喉：桥头", u, 4.8, size=28, color=C["jam"])
        leader(ctx, *tunnel[0], 180, 520, "隧道口", u, 5.2, size=28, color=C["jam"])
        heading(ctx, u, "重庆 · 桥和隧道（示意）")
        ctx.pop_group_to_source()
        ctx.paint_with_alpha(a2)
        ctx.restore()


pc("5:51", "6:04", "自由式 · 优缺点",
   ["保护地形和历史风貌", "街景丰富，步行体验有趣", "城市特色鲜明"],
   ["容易迷路，导航困难", "道路窄，通行能力低", "瓶颈（桥、隧道）集中且难扩建"], S6)


@cache
def W_ex6():
    els, _, _ = chongqing()
    return xf(els, 330, 420, 1, sx=230, sy=210), xf(fes(), 960, 420, 250), xf(siena(), 1590, 420, 260)


@beat("6:04", "6:10", sheet=S6)
def ex6(ctx, u):
    c, f, s = W_ex6()
    mini_panel(ctx, u, 70, 140, 560, 560, "重庆渝中半岛（示意）", c, 0.0, 1.4)
    mini_panel(ctx, u, 680, 140, 560, 560, "菲斯古城（示意）", f, 0.25, 1.4)
    mini_panel(ctx, u, 1290, 140, 560, 560, "锡耶纳（示意）", s, 0.5, 1.4)
    for x, cty in ((350, "重庆"), (960, "菲斯"), (1570, "锡耶纳")):
        nodata(ctx, x, 812, u, 1.6, cty, 18)


# ====================================================================== CH7 CUL-DE-SAC 6:10-7:00
S7 = "图 07 · 尽端路 / 树枝式"
chapter("07", "尽端路 / 树枝式", "CUL-DE-SAC", "6:10", sheet=S7)
RB = dict(cx=960, cy=500, sx=560, sy=480)


@cache
def W_radburn():
    return xf(radburn(), RB["cx"], RB["cy"], 1, sx=RB["sx"], sy=RB["sy"])


@cache
def sim_perim():
    x0, x1 = RB["cx"] - RB["sx"], RB["cx"] + RB["sx"]
    y0, y1 = RB["cy"] - 0.7 * RB["sy"], RB["cy"] + 0.7 * RB["sy"]
    return Sim([Lane([(x0, y0), (x1, y0), (x1, y1), (x0, y1), (x0, y0)], n=18, v=160, closed=True)], 11.5)


CHILD_PATH = P(xp(smooth([(-0.9, 0.0), (-0.5, 0.0), (0.0, -0.05), (0.5, 0.0), (0.9, 0.0)], 6), 0, 0, 1) *
               np.array([RB["sx"], RB["sy"]]) + np.array([RB["cx"], RB["cy"]]))


def child(ctx, x, y, a=1.0):
    circle(ctx, x, y - 22, 7, C["pro"], a)
    stroke(ctx, [(x, y - 14), (x, y + 4)], 1, 3, C["pro"], a)
    stroke(ctx, [(x - 8, y - 6), (x + 8, y - 6)], 1, 3, C["pro"], a)
    stroke(ctx, [(x, y + 4), (x - 6, y + 16)], 1, 3, C["pro"], a)
    stroke(ctx, [(x, y + 4), (x + 6, y + 16)], 1, 3, C["pro"], a)


@beat("6:13", "6:24", sheet=S7)
def radburn_b(ctx, u):
    draw_elems(ctx, W_radburn(), lin(u, 0.2, 3.6))
    heading(ctx, u, "1929 · 美国新泽西州 · 雷德朋（示意）")
    bx, by = wpt((-0.8 + 0.0, -0.7 + 0.32), RB["cx"], RB["cy"], RB["sx"], RB["sy"])
    leader(ctx, bx, by, 330, 300, "尽端路 + 回车圆盘", u, 2.8, size=24)
    leader(ctx, 960, 420, 1640, 250, "内部绿地", u, 3.2, size=24, color=C["pro"])
    if u > 6.0:
        sim_perim().draw(ctx, u, seg(u, 6.0, 6.5))
        arrow(ctx, [(60, 500), (440, 500)], seg(u, 6.4, 7.4), 4, C["con"], 0.95, dash=[12, 8], head=16)
        cross(ctx, 462, 500, 18, u, 7.4)
        label(ctx, "过境车进不来", 70, 570, u, 7.6, 26, C["con"], bold=True)
        q = lin(u, 7.0, 11.0)
        x, y = CHILD_PATH.at(q * CHILD_PATH.L)
        child(ctx, x, y - 6, seg(u, 7.0, 7.4))
        label(ctx, "孩子走绿道，不和车相遇", 1180, 590, u, 8.0, 26, C["pro"], bold=True)


TREE = dict(cx=960, cy=450, s=400)


@cache
def W_tree():
    el, col, feeders = suburb_tree()
    f = lambda e: xf(e, TREE["cx"], TREE["cy"], TREE["s"])
    mains = f([e for e in el if e["kind"] == "main"])
    colw = f([el[2]])
    rest = f(el[3:])
    colpts = xp(col, TREE["cx"], TREE["cy"], TREE["s"])
    fw = [(xp(p, TREE["cx"], TREE["cy"], TREE["s"]), idx) for p, idx in feeders]
    return mains, colw, rest, colpts, fw


@cache
def sim_tree():
    mains, colw, rest, colpts, fw = W_tree()
    path = np.vstack([colpts, [(1480, colpts[-1][1])]])
    sexit = P(colpts).L - 14
    lanes = [Lane(path, n=24, v=120, stops=[(sexit, signal(7.0, 2.0, 0.0))], seed=1, on=(6.5, 18.5)),
             Lane([(600, 40), (600, 900)], n=8, v=170, seed=2, on=(6.5, 18.5)),
             Lane([(220, 818), (1700, 818)], n=8, v=170, seed=3, on=(6.5, 18.5))]
    for k, (p, idx) in enumerate(fw):
        lanes.append(Lane(p, n=2, v=70, seed=10 + k, on=(6.5, 18.5)))
    return Sim(lanes, 18.5)


@beat("6:24", "6:42", sheet=S7)
def tree_b(ctx, u):
    mains, colw, rest, colpts, fw = W_tree()
    dim = 1 - 0.4 * seg(u, 12.0, 12.6)
    draw_elems(ctx, mains, lin(u, 0.2, 1.2), dim)
    draw_elems(ctx, colw, lin(u, 1.2, 2.4), dim)
    draw_elems(ctx, rest, lin(u, 2.4, 4.4), dim)
    leader(ctx, 600, 560, 430, 620, "主干路", u, 0.9, size=26, color=C["main"])
    mid = colpts[len(colpts) // 2]
    leader(ctx, mid[0], mid[1], 1350, 300, "集散路", u, 2.1, size=26)
    tip = fw[2][0][0]
    leader(ctx, tip[0], tip[1], 1450, 200, "尽端路 + 回车圆盘", u, 3.4, size=26)
    sim = sim_tree()
    sim.draw(ctx, u, dim)
    ex = colpts[-1]
    if u > 6.5:
        k = clamp(0.6 + sim.queue(u, ex, 120, 0.25, lanes=[0]) / 5.0, 0, 2.3)
        jam(ctx, ex[0], ex[1], u, k * seg(u, 6.8, 7.8), 30)
        leader(ctx, ex[0] + 20, ex[1] - 20, 1500, 640, "唯一出口", u, 7.5, size=28, color=C["jam"])
    if u > 12.0:
        H = min((p[0] for p, _ in fw), key=lambda q: q[0])
        Sx, Sy = 470, 400
        hp = seg(u, 12.0, 12.4)
        circle(ctx, H[0], H[1], 13, C["white"], hp)
        text(ctx, "家", H[0], H[1] - 22, 24, C["white"], hp, bold=True, align="c")
        ctx.rectangle(Sx - 34, Sy - 22, 68, 44)
        ctx.set_source_rgba(*rgba(C["yellow"], 0.9 * hp))
        ctx.fill()
        text(ctx, "超市", Sx, Sy + 9, 22, C["bg"], hp, bold=True, align="c")
        stroke(ctx, [H, (Sx + 34, Sy)], seg(u, 12.3, 13.0), 3, C["pro"], dash=[8, 6])
        label(ctx, "直线 300 米（示意）", (H[0] + Sx) / 2 - 10, min(H[1], Sy) - 40, u, 13.0, 24, C["pro"], "c", bold=True)
        fpath = [p for p, _ in fw if np.allclose(p[0], H)][0]
        join_idx = [i for p, i in fw if np.allclose(p[0], H)][0]
        route = np.vstack([fpath, colpts[join_idx:], [(600, colpts[-1][1]), (600, Sy), (Sx + 34, Sy)]])
        rp = P(route)
        q = lin(u, 13.2, 17.0)
        stroke(ctx, rp, q, 5, C["con"], 0.95, glow=4)
        if q > 0:
            x, y = rp.at(q * rp.L)
            circle(ctx, x, y, 9, C["white"])
        label(ctx, "开车绕行 3 公里（示意）", 280, 640, u, 16.0, 26, C["con"], bold=True)
    heading(ctx, u, "树枝式路网（示意）")


pc("6:42", "6:54", "尽端路 / 树枝式 · 优缺点",
   ["住宅区安静安全，没有过境车", "私密性强", "地块形状灵活"],
   ["绕路严重，步行和公交很不方便", "车流集中到少数主干路口", "几乎只能开车出行"], S7)


@cache
def W_la():
    el, _, _ = suburb_tree()
    out = []
    for (cx, cy) in ((390, 300), (830, 300), (390, 660), (830, 660)):
        out += xf(el, cx, cy, 200)
    return out


@beat("6:54", "7:00", sheet=S7, src=True)
def ex7(ctx, u):
    mini_panel(ctx, u, 70, 130, 1140, 640, "北美郊区住宅区（示意）", W_la(), 0.0, 1.6)
    datacard(ctx, u, 1290, 240, "洛杉矶", "59.8%", "美国拥堵最严重的城市", t0=1.0, w=560)


# ====================================================================== CH8 HYBRID 7:00-7:50
S8 = "图 08 · 混合式"
chapter("08", "混合式", "HYBRID", "7:00", sheet=S8)


def iso(elems, cx, y0, s=1.0):
    out = []
    for e in elems:
        q = dict(e)
        x, y = e["pts"][:, 0], e["pts"][:, 1]
        q["pts"] = np.c_[cx + (x - y) * 210 * s, y0 + (x + y) * 75 * s]
        out.append(q)
    return out


@cache
def sheets_src():
    ring = [e for e in thumb_unit(2) if e["kind"] in ("main", "main2")]
    return [thumb_unit(5), thumb_unit(0), ring]


@beat("7:03", "7:09", sheet=S8)
def layers_b(ctx, u):
    names = ["老城 · 自由式", "新区 · 方格", "快速路 · 环 + 放射"]
    src = sheets_src()
    merge = eio(lin(u, 4.3, 5.8))
    for i in range(3):
        t0 = 0.3 + 1.0 * i
        if u < t0:
            continue
        p = eout(lin(u, t0, t0 + 0.8))
        y0 = lerp(640 - 170 * i, 470, merge) - (1 - p) * 300
        a = p
        dia = [(CX - 440, y0), (CX, y0 - 157), (CX + 440, y0), (CX, y0 + 157)]
        fill_poly(ctx, dia, C["dark"], 0.55 * a)
        stroke(ctx, dia, 1, 1.5, C["ink"], 0.9 * a, closed=True)
        draw_elems(ctx, iso(src[i], CX, y0), 1.0, a * (0.9 if i == 2 or merge < 0.5 else 0.9))
        stroke(ctx, [(CX + 440, y0), (CX + 560, y0)], p * (1 - merge), 1.2, C["ink"], 0.8)
        text(ctx, names[i], CX + 575, y0 + 9, 28, C["white"], a * (1 - merge), bold=True)
    heading(ctx, u, "一层层叠加的城市（示意）")


OT = (900, 470)
OT_R = 175


@cache
def W_hyb():
    circ = arc(1, n=60)[:-1]
    old = xf(organic(17, 40, (-1, -1, 1, 1), "fine", 0.9, 6, mask=circ, step=0.14), *OT, OT_R)
    old += xf(organic(19, 8, (-1, -1, 1, 1), "minor", 0.8, 6, mask=circ, step=0.18), *OT, OT_R)
    old.append(E(arc(OT_R, cx=OT[0], cy=OT[1]), "wall", closed=True))
    east = grid_in([(1110, 90), (1840, 90), (1840, 860), (1110, 860)], 64, 64, kind="minor", ext=3000)
    west = grid_in([(60, 90), (620, 90), (620, 860), (60, 860)], 72, 72, ang=0.25, kind="minor", ext=3000)
    ring = [E(arc(1, rx=430, ry=340, cx=CX, cy=CY), "main", closed=True)]
    rad = []
    for a in (0.0, math.pi / 2 + 0.3, -math.pi / 2 - 0.2, 2.5, -2.4, 0.8):
        p0 = (CX + 430 * math.cos(a), CY + 340 * math.sin(a))
        rad.append(E([p0, (CX + 1100 * math.cos(a), CY + 900 * math.sin(a))], "main2"))
    seam = [E([(60, CY), (OT[0] - OT_R, CY)], "main2")]
    return old, east + west, ring, rad + seam


SEAM_NARROW = smooth([(OT[0] - OT_R, CY), (790, 440), (850, 485), (930, 450)], 8)


@cache
def sim_hyb():
    old, grid, ring, rad = W_hyb()
    lanes = []
    org_paths = [e["pts"] for e in old if e["kind"] == "minor" and P(e["pts"]).L > 120][:6]
    for k, p in enumerate(org_paths):
        lanes.append(Lane(p, n=4, v=110, f=lambda s: 0.3, seed=k, on=(10, 21.5)))
    for j, y in enumerate((218, 346, 538, 666)):
        stops = [((x - 1110) - 14, signal(5.0, 2.4, 0.3 * i + j)) for i, x in enumerate(range(1174, 1840, 128))]
        lanes.append(Lane([(1110, y + 6), (1840, y + 6)], n=8, v=130, stops=stops, seed=20 + j, on=(10, 21.5)))
    lanes.append(Lane(arc(1, 0, -TAU, rx=430, ry=340, cx=CX, cy=CY), n=22, v=170, closed=True, seed=40, on=(10, 21.5)))
    seam_path = np.vstack([[(60, CY + 6)], SEAM_NARROW + (0, 6)])
    s_edge = (OT[0] - OT_R) - 60
    lanes.append(Lane(seam_path, n=26, v=170, f=lambda s: 1.0 if s < s_edge - 10 else 0.1, seed=50, on=(10, 21.5)))
    return Sim(lanes, 21.5)


@beat("7:09", "7:30", sheet=S8, fout=0.4)
def hyb_b(ctx, u):
    old, grid, ring, rad = W_hyb()
    cam = Cam([(0, CX, CY, 1.0), (14.0, CX, CY, 1.0), (16.5, 680, CY, 2.0)])
    ctx.save()
    cam.apply(ctx, u)
    draw_elems(ctx, old, lin(u, 0.2, 2.5))
    draw_elems(ctx, grid, lin(u, 1.8, 4.6))
    stroke(ctx, SEAM_NARROW, seg(u, 2.0, 2.6), 2.2, C["white"], 0.9)
    draw_elems(ctx, ring, lin(u, 5.2, 6.8))
    draw_elems(ctx, rad, lin(u, 6.4, 8.6))
    sim = sim_hyb()
    sim.draw(ctx, u, 1.0)
    if u > 12:
        k = clamp(0.6 + sim.queue(u, (OT[0] - OT_R, CY), 160, 0.25, lanes=[len(sim.lanes) - 1]) / 5.0, 0, 2.3)
        jam(ctx, OT[0] - OT_R, CY + 4, u, k * seg(u, 12.0, 13.0), 20)
        leader(ctx, OT[0] - OT_R, CY + 20, 640, 600, "接缝：快速路下匝道 → 老城窄路", u, 16.6, size=15,
               color=C["white"])
    ctx.restore()
    la = 1 - seg(u, 13.4, 14.0)
    leader(ctx, OT[0], OT[1] - 60, 700, 150, "老城：自由式（路窄）", u, 1.4, size=26, alpha=la)
    leader(ctx, 1400, 300, 1450, 140, "新区：方格（路口多）", u, 3.4, size=26, alpha=la)
    leader(ctx, CX + 430 * math.cos(0.5), CY + 340 * math.sin(0.5), 1500, 780, "快速环路 + 放射路", u, 6.6, size=26,
           color=C["main"], alpha=la)
    heading(ctx, u, "混合式城市（示意）")


pc("7:30", "7:40", "混合式 · 优缺点",
   ["可以因地制宜", "保留历史又满足现代交通", "功能多样"],
   ["系统之间衔接困难", "路网等级混乱", "导航和管理复杂"], S8)


@cache
def W_tokyo():
    return xf(tokyo(), 760, CY, 430)


@beat("7:40", "7:50", sheet=S8, src=(4.5, 10))
def tokyo_b(ctx, u):
    draw_elems(ctx, W_tokyo(), lin(u, 0.1, 3.0))
    heading(ctx, u, "东京（示意）")
    leader(ctx, 760 + 0.7 * 430 * math.cos(-0.6) - 20, CY - 20 + 0.62 * 430 * math.sin(-0.6), 1180, 150, "环状快速路",
           u, 2.4, size=26, color=C["main"])
    leader(ctx, 760 + 2, CY, 520, 800, "皇居", u, 2.8, size=24, color=C["pro"])
    leader(ctx, 760 - 0.5 * 430, CY + 0.35 * 430, 330, 770, "自由生长的街区", u, 3.2, size=24)
    datacard(ctx, u, 1300, 250, "东京", "44.1%", "高峰期每年损失 100 小时", t0=4.5, w=550)


# ====================================================================== CH9 SHANGHAI vs SHENZHEN 7:50-8:55
S9 = "图 09 · 上海 vs 深圳"


def th_vs():
    return xf(thumb_unit(2), -0.5, 0, 0.45) + xf(thumb_unit(4), 0.5, 0, 0.45)


chapter("09", "上海 vs 深圳", "SHANGHAI vs SHENZHEN", "7:50", thumb=th_vs, sheet=S9)

SH = dict(cx=480, cy=480, s=360)
SZ = dict(cx=1440, cy=470, s=440)


def fsh(p):
    return wpt(p, SH["cx"], SH["cy"], SH["s"])


def fsz(p):
    return wpt(p, SZ["cx"], SZ["cy"], SZ["s"])


@cache
def W_sh():
    d = shanghai()
    return {k: xf(v, SH["cx"], SH["cy"], SH["s"]) for k, v in d.items()}


@cache
def W_sz():
    d, axis = shenzhen()
    out = {k: xf(v, SZ["cx"], SZ["cy"], SZ["s"]) for k, v in d.items() if k != "clusters"}
    out["clusters"] = {k: (xf(els, SZ["cx"], SZ["cy"], SZ["s"]), fsz(c)) for k, (els, c) in d["clusters"].items()}
    out["axis_pts"] = xp(axis, SZ["cx"], SZ["cy"], SZ["s"])
    return out


SH_JAMS = [((-0.55, 0.0), "高架匝道"), ((-0.05, -0.55), "高架匝道"), ((0.12, 0.27), "越江桥隧"),
           ((0.33, -0.45), "越江桥隧"), ((-0.28, -0.09), "内环交织段")]
SZ_JAMS = [((-0.53, 0.02), "关内外通道"), ((0.06, 0.06), "关内外通道"), ((0.53, 0.11), "组团连接路"),
           ((-0.2, 0.19), "主轴潮汐")]


@cache
def sim_vs():
    lanes = []
    jp = [np.array(fsh(p)) for p, _ in SH_JAMS]

    def dipf(path):
        pp = P(path)
        ss = np.linspace(0, pp.L, 300)
        xy = pp.at(ss)
        dmin = np.min([np.hypot(xy[:, 0] - j[0], xy[:, 1] - j[1]) for j in jp], axis=0)
        fac = np.where(dmin < 45, 0.12, 1.0)
        return lambda s: float(np.interp(s, ss, fac))

    rings = [arc(1, 0, -TAU, rx=0.3 * SH["s"], ry=0.26 * SH["s"], cx=SH["cx"], cy=SH["cy"]),
             arc(1, 0, TAU, rx=0.52 * SH["s"], ry=0.48 * SH["s"], cx=SH["cx"], cy=SH["cy"])]
    for k, r in enumerate(rings):
        lanes.append(Lane(r, n=22, v=140, f=dipf(r), closed=True, seed=k))
    for k, pts in enumerate([[fsh((-1.0, 0.0)), fsh((0.3, 0.0))], [fsh((-0.05, -0.85)), fsh((-0.05, 0.85))]]):
        pts = np.array(pts) + (0, 6) if k == 0 else np.array(pts) + (6, 0)
        lanes.append(Lane(pts, n=18, v=150, f=dipf(pts), seed=10 + k))
    for k, (p, _) in enumerate(SH_JAMS[2:4]):
        c = np.array(fsh(p))
        pts = [c - (110, 30), c + (110, 30)]
        lanes.append(Lane(pts, n=6, v=120, f=lambda s: 0.15 if 80 < s < 140 else 1.0, seed=20 + k))
    nsh = len(lanes)
    sz = W_sz()
    ax = sz["axis_pts"]
    lanes.append(Lane(ax + (0, 7), n=30, v=150, f=lambda s: 0.14, seed=30))
    lanes.append(Lane((ax - (0, 7))[::-1], n=8, v=150, seed=31))
    for k, e in enumerate(sz["links"]):
        lanes.append(Lane(e["pts"], n=5, v=110, f=lambda s: 0.25, seed=40 + k))
    return Sim(lanes, 43.0), nsh


@beat("7:53", "8:36", sheet=S9, fout=0.4)
def vs_b(ctx, u):
    sh = W_sh()
    sz = W_sz()
    a_sh = 1 - 0.75 * seg(u, 24.5, 25.3)
    a_sz = 1 - 0.75 * seg(u, 6.0, 6.8) + 0.75 * seg(u, 24.5, 25.3)
    sim, nsh = sim_vs()
    # ---------------- left: Shanghai
    ctx.save()
    ctx.rectangle(32, 32, 928, 852)
    ctx.clip()
    ctx.push_group()
    gs = 0.55 + 0.45 * seg(u, 0.5, 4.0)
    out_a = 1 - 0.7 * seg(u, 5.5, 6.5)
    blob = smooth([(0.95 * math.cos(a) * (1 + 0.08 * math.sin(3 * a)), 0.9 * math.sin(a) * (1 + 0.06 * math.cos(2 * a)))
                   for a in np.linspace(0, TAU, 12, endpoint=False)], 8, closed=True) * gs
    stroke(ctx, xp(blob, SH["cx"], SH["cy"], SH["s"]), seg(u, 0.2, 1.4), 2, C["ink"], out_a * 0.9, dash=[10, 7])
    if u < 6.5:
        for a in (0.3, 1.9, 3.5, 5.1):
            r0 = 0.6 * gs * SH["s"]
            arrow(ctx, [(SH["cx"] + r0 * math.cos(a), SH["cy"] + r0 * math.sin(a)),
                        (SH["cx"] + (r0 + 90) * math.cos(a), SH["cy"] + (r0 + 90) * math.sin(a))],
                  seg(u, 1.5, 2.5), 3, C["yellow"], out_a, head=13)
    draw_elems(ctx, sh["river"], lin(u, 6.2, 7.2))
    draw_elems(ctx, sh["puxi"], lin(u, 6.6, 9.4))
    draw_elems(ctx, sh["pudong"], lin(u, 7.2, 10.0))
    for i, e in enumerate(sh["rings"]):
        t0 = 12.2 + 0.8 * i
        draw_elem(ctx, e, lin(u, t0, t0 + 0.8))
    draw_elems(ctx, sh["shen"], lin(u, 15.4, 17.0), glow=12)
    sim.draw(ctx, u, seg(u, 19.0, 19.6), only=list(range(nsh)))
    for i, (p, s) in enumerate(SH_JAMS):
        t0 = 19.4 + 0.6 * i
        if u > t0:
            x, y = fsh(p)
            jam(ctx, x, y, u, 1.2 * seg(u, t0, t0 + 0.5), 16)
    ctx.pop_group_to_source()
    ctx.paint_with_alpha(a_sh)
    ctx.restore()
    # labels (left)
    al = a_sh
    text(ctx, "上海", 80, 150, 48, C["white"], al * seg(u, 0.1, 0.5), bold=True)
    label(ctx, "一圈圈向外长", 82, 196, u, 1.2, 26, C["yellow"], alpha=al * (1 - seg(u, 11.5, 12)))
    if u > 8.0:
        aa = al * (1 - seg(u, 11.6, 12.0))
        leader(ctx, *fsh((-0.55, -0.35)), 160, 300, "浦西：不规则路网", u, 8.0, size=24, alpha=aa)
        leader(ctx, *fsh((0.6, 0.35)), 760, 820, "浦东：大尺度方格", u, 8.6, size=24, alpha=aa)
        leader(ctx, *fsh((0.16, -0.2)), 700, 250, "黄浦江", u, 9.4, size=24, color=C["water"], alpha=aa)
    if 12.0 < u < 19.2:
        aa = al * (1 - seg(u, 18.6, 19.2))
        for i, nm in enumerate(SH_RING_NAMES):
            ry = [0.26, 0.48, 0.72, 1.02][i]
            rx = [0.3, 0.52, 0.78, 1.12][i]
            px, py = fsh((rx * math.cos(-2.3), ry * math.sin(-2.3)))
            label(ctx, nm, px - 6, py - 6, u, 12.6 + 0.8 * i, 22, C["main"], "r", bold=True, alpha=aa)
        leader(ctx, *fsh((-0.05, -0.7)), 800, 170, "“申”字形高架", u, 16.6, size=26, color=C["main"], alpha=aa)
    if u > 19.4:
        aa = al
        for i, (p, s) in enumerate(SH_JAMS):
            if i in (1, 3):
                continue
            x, y = fsh(p)
            tx = {0: 170, 2: 720, 4: 200}[i]
            ty = {0: 640, 2: 760, 4: 300}[i]
            leader(ctx, x, y, tx, ty, s, u, 19.6 + 0.6 * i, size=22, color=C["jam"], alpha=aa)
    # divider
    stroke(ctx, [(960, 100), (960, 860)], seg(u, 0, 0.6), 1.5, C["ink"], 0.7, dash=[8, 8])
    # ---------------- right: Shenzhen
    ctx.save()
    ctx.rectangle(962, 32, 926, 852)
    ctx.clip()
    ctx.push_group()
    hw = 0.95 * (0.3 + 0.7 * seg(u, 0.5, 4.0))
    rect = rrect_pts(hw, 0.3, 0.25, 8, 0.0, 0.12)
    stroke(ctx, xp(rect, SZ["cx"], SZ["cy"], SZ["s"]), seg(u, 0.2, 1.4), 2, C["ink"], out_a * 0.9, dash=[10, 7])
    if u < 6.5:
        for sgn in (-1, 1):
            x0 = SZ["cx"] + sgn * hw * SZ["s"]
            arrow(ctx, [(x0, SZ["cy"] + 52), (x0 + sgn * 90, SZ["cy"] + 52)], seg(u, 1.5, 2.5), 3, C["yellow"],
                  out_a, head=13)
    draw_elems(ctx, sz["coast"], lin(u, 25.2, 26.4))
    draw_elems(ctx, sz["hills"], lin(u, 25.6, 27.4))
    draw_elems(ctx, sz["axis"], lin(u, 26.4, 28.0))
    for i, nm in enumerate(["南山", "福田", "罗湖", "宝安", "龙岗"]):
        els, c = sz["clusters"][nm]
        t0 = 31.2 + 0.9 * i
        draw_elems(ctx, els, lin(u, t0, t0 + 0.9))
        label(ctx, nm, c[0], c[1] + 84 if i < 3 else c[1] + 8, u, t0 + 0.3, 24, C["white"], "c", bold=True)
    draw_elems(ctx, sz["links"], lin(u, 34.6, 35.6))
    draw_elems(ctx, sz["guan"], lin(u, 37.2, 38.4))
    sim.draw(ctx, u, seg(u, 37.0, 37.6), only=list(range(nsh, len(sim.lanes))))
    for i, (p, s) in enumerate(SZ_JAMS):
        t0 = 37.8 + 0.6 * i
        if u > t0:
            x, y = fsz(p)
            jam(ctx, x, y, u, 1.2 * seg(u, t0, t0 + 0.5), 15)
    ctx.pop_group_to_source()
    ctx.paint_with_alpha(a_sz)
    ctx.restore()
    al = a_sz
    text(ctx, "深圳", 1000, 150, 48, C["white"], al * seg(u, 0.1, 0.5), bold=True)
    label(ctx, "一节节向两边长", 1002, 196, u, 1.2, 26, C["yellow"], alpha=al * (1 - seg(u, 11.5, 12)))
    if u > 26.0:
        aa = al * (1 - seg(u, 36.4, 37.0))
        ax = sz["axis_pts"]
        p = ax[len(ax) // 3]
        leader(ctx, p[0], p[1], 1180, 790, "深南大道（东西主轴）", u, 27.6, size=24, color=C["main"], alpha=aa)
        leader(ctx, *fsz((0.15, 0.36)), 1560, 820, "海岸线", u, 26.4, size=22, color=C["water"], alpha=aa)
        leader(ctx, *fsz((0.38, -0.08)), 1600, 260, "山体 / 绿地隔开组团", u, 34.8, size=22, color=C["pro"], alpha=aa)
    if u > 37.2:
        leader(ctx, *fsz((0.6, 0.0)), 1640, 300, "原关内外分界（示意）", u, 38.0, size=20, color=C["ink"], alpha=al)
        for i, (p, s) in enumerate(SZ_JAMS):
            x, y = fsz(p)
            tx = {0: 1240, 1: 1530, 2: 1700, 3: 1180}[i]
            ty = {0: 250, 1: 220, 2: 760, 3: 720}[i]
            leader(ctx, x, y, tx, ty, s, u, 38.0 + 0.6 * i, size=20, color=C["jam"], alpha=al)


PLACE = "[待补充：高德地图/《中国主要城市交通分析报告》最新一期]"
ROWS = [("项目", "上海", "深圳"), ("路网类型", "混合式 + 环形放射", "带状组团式"),
        ("城市形态", "以外滩/人民广场为核心向外扩", "沿海岸东西向拉长"),
        ("骨架", "多层环线 + “申”字形高架", "深南大道等东西向主轴"),
        ("典型堵点", "高架匝道、越江通道", "东西主轴潮汐、组团连接处"), ("拥堵数据", PLACE, PLACE)]


@beat("8:36", "8:51", schem=False, sheet=S9)
def table_b(ctx, u):
    xs = [200, 480, 1100, 1720]
    y = 140
    heights = [80, 92, 92, 92, 92, 128]
    text(ctx, "上海 vs 深圳 · 对比", 960, 112, 32, C["white"], seg(u, 0, 0.4), bold=True, align="c")
    for i, (row, h) in enumerate(zip(ROWS, heights)):
        t0 = 0.3 + 0.8 * i
        p = eout(lin(u, t0, t0 + 0.45))
        if p <= 0:
            y += h
            continue
        ctx.rectangle(xs[0], y, xs[-1] - xs[0], h)
        ctx.set_source_rgba(*rgba(C["dark"], (0.8 if i == 0 else 0.55) * p))
        ctx.fill()
        stroke(ctx, [(xs[0], y + h), (xs[-1], y + h)], p, 1.2, C["ink"], 0.7)
        if i == 0:
            stroke(ctx, [(xs[0], y), (xs[-1], y)], p, 1.6, C["ink"], 0.9)
        for c in range(3):
            s = row[c]
            cx = (xs[c] + xs[c + 1]) / 2
            if "待补充" in s:
                bx0, bx1 = xs[c] + 20, xs[c + 1] - 20
                ctx.rectangle(bx0, y + 12, bx1 - bx0, h - 24)
                ctx.set_dash([7, 5])
                ctx.set_line_width(1.6)
                ctx.set_source_rgba(*rgba(C["yellow"], p))
                ctx.stroke()
                ctx.set_dash([])
                l1, l2 = s.split("/")
                text(ctx, l1, cx, y + h / 2 - 6, 24, C["yellow"], p, align="c")
                text(ctx, l2, cx, y + h / 2 + 26, 24, C["yellow"], p, align="c")
            else:
                col = C["ink"] if c == 0 else C["white"]
                if i == 0:
                    col = C["main"] if c else C["ink"]
                text(ctx, s, cx, y + h / 2 + 11, 30 if i else 32, col, p, bold=(i == 0 or c == 0), align="c")
        y += h
    for x in xs:
        stroke(ctx, [(x, 140), (x, y)], seg(u, 0.3, 1.2), 1.2, C["ink"], 0.7)


@cache
def W_final9():
    sh = shanghai()
    a = xf(sh["river"] + sh["rings"] + sh["shen"], 520, 460, 260)
    d, axis = shenzhen()
    b = xf(d["coast"] + d["axis"] + d["links"], 1400, 420, 420)
    for nm, (els, c) in d["clusters"].items():
        b += xf(els[:1], 1400, 420, 420)
    return a, b


@beat("8:51", "8:55", sheet=S9)
def final9(ctx, u):
    a, b = W_final9()
    draw_elems(ctx, a, lin(u, 0, 1.0))
    draw_elems(ctx, b, lin(u, 0.2, 1.2))
    label(ctx, "上海：一圈圈向外长", 520, 790, u, 0.8, 32, C["white"], "c", bold=True)
    label(ctx, "深圳：一节节向两边长", 1400, 790, u, 1.0, 32, C["white"], "c", bold=True)
    stroke(ctx, [(960, 140), (960, 820)], 1, 1.5, C["ink"], 0.6, dash=[8, 8])


# ====================================================================== SOLUTIONS 8:55-9:35
S10 = "图 10 · 解决办法与新趋势"


def th_super():
    out = []
    for i in range(-1, 3):
        x = -0.75 + i * 0.5
        if 0 <= i <= 1:
            out.append(E([(x, -0.75), (x, 0.75)], "green", width=5, alpha=0.8))
            out.append(E([(-0.75, x), (0.75, x)], "green", width=5, alpha=0.8))
            out.append(E([(x, -0.95), (x, -0.75)], "minor"))
            out.append(E([(x, 0.75), (x, 0.95)], "minor"))
            out.append(E([(-0.95, x), (-0.75, x)], "minor"))
            out.append(E([(0.75, x), (0.95, x)], "minor"))
        else:
            out.append(E([(x, -0.95), (x, 0.95)], "main"))
            out.append(E([(-0.95, x), (0.95, x)], "main"))
    return out


chapter("10", "解决办法与新趋势", "SOLUTIONS", "8:55", thumb=th_super, sheet=S10)

SB = 200  # block step
SB_LINES = [CX - 300, CX - 100, CX + 100, CX + 300]
SB_LINES_Y = [CY - 300, CY - 100, CY + 100, CY + 300]


@cache
def sim_super():
    lanes = []
    for k, x in enumerate(SB_LINES[1:3]):
        lanes.append(Lane([(x + 7, 40), (x + 7, 900)], n=10, v=150, seed=k, on=(0, 6.0)))
        lanes.append(Lane([(x - 7, 900), (x - 7, 40)], n=10, v=150, seed=10 + k, on=(0, 6.0)))
    for k, y in enumerate(SB_LINES_Y[1:3]):
        lanes.append(Lane([(300, y + 7), (1620, y + 7)], n=10, v=150, seed=20 + k, on=(0, 6.0)))
    x0, x1, y0, y1 = CX - 300, CX + 300, CY - 300, CY + 300
    lanes.append(Lane([(x0, y0), (x1, y0), (x1, y1), (x0, y1), (x0, y0)], n=22, v=150, closed=True, seed=30,
                      on=(5.5, 12.5)))
    for k, x in enumerate(SB_LINES[1:3]):
        lanes.append(Lane([(x, y0 + 10), (x, y1 - 10)], n=2, v=32, seed=40 + k, on=(6.5, 12.5)))
    return Sim(lanes, 12.5)


@beat("8:58", "9:10", sheet=S10)
def super_b(ctx, u):
    m = seg(u, 1.0, 3.0)
    for xs in SB_LINES:
        outer = xs in (SB_LINES[0], SB_LINES[-1])
        for (p0, p1) in (((xs, 40), (xs, 900)), ((300, xs - CX + CY), (1620, xs - CX + CY))):
            stroke(ctx, [p0, p1], seg(u, 0, 0.7), 2.2, C["white"], 0.9)
    for k in range(3):
        for j in range(3):
            cx = CX - 200 + 200 * k
            cy = CY - 200 + 200 * j
            pts = octa(cx, cy, 150, 22)
            fill_poly(ctx, pts, C["ink"], 0.07)
            stroke(ctx, pts, seg(u, 0.2, 0.9), 1.2, C["ink"], 0.8, closed=True)
    x0, x1, y0, y1 = CX - 300, CX + 300, CY - 300, CY + 300
    stroke(ctx, [(x0, y0), (x1, y0), (x1, y1), (x0, y1), (x0, y0)], m, 6, C["main"], glow=8)
    for x in SB_LINES[1:3]:
        stroke(ctx, [(x, y0), (x, y1)], m, 10, C["pro"], 0.75)
    for y in SB_LINES_Y[1:3]:
        stroke(ctx, [(x0, y), (x1, y)], m, 10, C["pro"], 0.75)
    if m > 0:
        for x in SB_LINES[1:3]:
            for y in SB_LINES_Y[1:3]:
                circle(ctx, x, y, 30 * m, C["pro"], 0.25)
                circle(ctx, x, y, 30 * m, C["pro"], 0.9, fill=False, width=1.6)
        rng = random.Random(2)
        for i in range(36):
            if rng.random() < 0.5:
                x = rng.choice(SB_LINES[1:3]) + rng.choice((-14, 14))
                y = rng.uniform(y0 + 20, y1 - 20)
            else:
                y = rng.choice(SB_LINES_Y[1:3]) + rng.choice((-14, 14))
                x = rng.uniform(x0 + 20, x1 - 20)
            circle(ctx, x, y, 5 * seg(u, 2.0 + i * 0.03, 2.6 + i * 0.03), C["pro"], 0.9)
    sim_super().draw(ctx, u, 1.0)
    heading(ctx, u, "巴塞罗那 · 超级街区（示意）")
    leader(ctx, x1, CY - 150, 1450, 220, "过境车走外圈", u, 6.4, size=28, color=C["main"])
    leader(ctx, SB_LINES[2], CY, 1450, 700, "内部低速 · 广场和绿地", u, 7.0, size=28, color=C["pro"])


@cache
def sim_comp():
    lanes = []
    gate = (CX, 740)
    for k, sx in enumerate((760, 900, 1040, 1160)):
        pts = [(sx, 260), (sx, 640), (CX, 700), gate, (CX, 780), (1700, 780)]
        lanes.append(Lane(pts, n=6, v=110, stops=[(P(pts[:4]).L - 6, signal(4.0, 1.0, 0.0))], seed=k, on=(0, 6.0)))
    for k, (pts) in enumerate([[(CX + 6, 180), (CX + 6, 760)], [(CX - 6, 760), (CX - 6, 180)],
                               [(620, CY + 6), (1300, CY + 6)], [(1300, CY - 6), (620, CY - 6)],
                               [(800, 180), (800, 760)], [(1120, 760), (1120, 180)],
                               [(620, 330), (1300, 330)], [(1300, 610), (620, 610)]]):
        lanes.append(Lane(pts, n=4, v=110, seed=20 + k, on=(6.8, 11.5)))
    lanes.append(Lane([(260, 780), (1700, 780)], n=8, v=150, seed=50))
    lanes.append(Lane([(1320, 900), (1320, 40)], n=8, v=150, seed=51))
    return Sim(lanes, 11.5)


@beat("9:10", "9:21", sheet=S10)
def comp_b(ctx, u):
    p = seg(u, 0, 0.7)
    for pts in ([(260, 160), (1700, 160)], [(260, 780), (1700, 780)], [(600, 40), (600, 900)], [(1320, 40), (1320, 900)]):
        stroke(ctx, pts, p, 5, C["main"], glow=6)
    wall_a = 1 - seg(u, 5.4, 6.4)
    box = [(640, 200), (1280, 200), (1280, 740), (CX + 28, 740)]
    box2 = [(CX - 28, 740), (640, 740), (640, 200)]
    stroke(ctx, box, p, 5, C["ink"], wall_a)
    stroke(ctx, box2, p, 5, C["ink"], wall_a)
    rng = random.Random(5)
    for k in range(4):
        for j in range(5):
            x = 700 + k * 150 + (40 if k >= 2 else 0)
            y = 240 + j * 95
            if abs(x + 40 - CX) < 30 or abs(y + 20 - CY) < 30:
                continue
            ctx.rectangle(x, y, 80, 40)
            ctx.set_source_rgba(*rgba(C["ink"], 0.12 * p))
            ctx.fill()
    for xx, yy in (((CX, 200), (CX, 740)), ((640, CY), (1280, CY)), ((800, 200), (800, 740)), ((1120, 200), (1120, 740)),
                   ((640, 330), (1280, 330)), ((640, 610), (1280, 610))):
        stroke(ctx, [xx, yy], seg(u, 5.8, 6.8), 2.2, C["white"], 0.9)
    sim = sim_comp()
    sim.draw(ctx, u, 1.0)
    k = clamp(0.6 + sim.queue(u, (CX, 720), 140, 0.25) / 5.0, 0, 2.2) * (1 - seg(u, 6.0, 7.5))
    jam(ctx, CX, 740, u, k * seg(u, 1.0, 2.0), 22)
    label(ctx, "封闭大院：只有一个出口", 1360, 230, u, 0.8, 28, C["white"], bold=True, alpha=1 - seg(u, 5.6, 6.0))
    label(ctx, "打开大院：窄马路、密路网", 1360, 230, u, 6.2, 28, C["pro"], bold=True)
    label(ctx, "车流分散到更多道路上", 1360, 280, u, 7.6, 24, C["white"])
    heading(ctx, u, "街区制（示意）")


@cache
def sim_transit():
    lanes = [Lane([(60, CY - 8), (1860, CY - 8)], n=44, v=150, f=lambda s: 0.18, seed=1, on=(0, 4.4)),
             Lane([(1860, CY + 8), (60, CY + 8)], n=40, v=150, f=lambda s: 0.2, seed=2, on=(0, 4.4)),
             Lane([(60, CY - 8), (1860, CY - 8)], n=12, v=150, seed=3, on=(3.8, 7.2)),
             Lane([(1860, CY + 8), (60, CY + 8)], n=11, v=150, seed=4, on=(3.8, 7.2))]
    return Sim(lanes, 7.2)


@beat("9:21", "9:28", sheet=S10)
def transit_b(ctx, u):
    stroke(ctx, [(60, CY), (1860, CY)], seg(u, 0, 0.6), 5, C["main"], glow=7)
    for x in range(160, 1800, 160):
        stroke(ctx, [(x, CY - 140), (x, CY + 140)], seg(u, 0.1, 0.6), 1.5, C["white"], 0.7)
    sim_transit().draw(ctx, u, 1.0)
    my = CY + 120
    stroke(ctx, [(60, my), (1860, my)], seg(u, 0.8, 2.0), 5, C["metro"], glow=6)
    for x in range(240, 1800, 300):
        if u > 0.8 + (x - 60) / 1800 * 1.2:
            circle(ctx, x, my, 11, C["bg"])
            circle(ctx, x, my, 11, C["metro"], 1, fill=False, width=3)
    for k in range(2):
        q = (u - 2.2 - k * 1.6) / 4.0
        if 0 < q < 1.1:
            x = 60 + q * 1800
            rrect(ctx, x - 70, my - 11, 140, 22, 10)
            ctx.set_source_rgba(*rgba(C["metro"], 0.95))
            ctx.fill()
    leader(ctx, 700, my, 760, 790, "地铁 / 快速公交（沿主轴）", u, 2.2, size=28, color=C["metro"])
    label(ctx, "车流转移到轨道上", 1440, 300, u, 4.4, 30, C["flow"], "c", bold=True)
    heading(ctx, u, "公交优先（示意）")


@cache
def W_sum():
    a = xf(th_super(), 350, 440, 220)
    g = []
    for i in range(-6, 7):
        g.append(E([(i / 6, -1), (i / 6, 1)], "minor", width=1.2))
        g.append(E([(-1, i / 6), (1, i / 6)], "minor", width=1.2))
    b = xf(g, 960, 440, 220)
    c = xf([E([(-1, 0), (1, 0)], "main"), E([(-1, 0.25), (1, 0.25)], "metro")] +
           [E([(x, -0.6), (x, 0.6)], "minor") for x in np.linspace(-0.9, 0.9, 7)], 1570, 440, 230)
    return a, b, c


@beat("9:28", "9:35", sheet=S10)
def sum_b(ctx, u):
    cam = Cam([(0, CX, 450, 1.12), (7, CX, 450, 1.0)])
    ctx.save()
    cam.apply(ctx, u)
    a, b, c = W_sum()
    mini_panel(ctx, u, 90, 180, 520, 520, "超级街区", a, 0.0, 1.0)
    mini_panel(ctx, u, 700, 180, 520, 520, "窄马路 · 密路网", b, 0.2, 1.0)
    mini_panel(ctx, u, 1310, 180, 520, 520, "公交优先", c, 0.4, 1.0)
    ctx.restore()


# ====================================================================== OUTRO 9:35-9:55
GRID_POS = [(300 + 440 * i, 250) for i in range(4)] + [(300 + 440 * i, 560) for i in range(4)]


@cache
def thumb_world_b(i):
    cx, cy = GRID_POS[i]
    return xf(thumb_unit(i), cx, cy, 100)


@cache
def W_city():
    out = xf(th_hybrid(), 960, 405, 1200)
    out += xf(organic(77, 60, (-1.6, -1, 1.6, 1), "fine", 0.6, 6, step=0.12), 960, 405, 900)
    out += xf(th_ring(), 960, 405, 1500)
    return out


@beat("9:35", "9:55", schem=False, fin=0.5, fout=1.5)
def outro(ctx, u):
    cam = Cam([(0, 960, 405, 1.0), (7.0, 960, 405, 1.0), (12.0, 960, 405, 0.55), (20, 960, 405, 0.5)])
    ctx.save()
    cam.apply(ctx, u)
    ca = seg(u, 7.5, 10.5) * (1 - 0.6 * seg(u, 12.0, 13.0))
    if ca > 0:
        draw_elems(ctx, W_city(), lin(u, 7.5, 11.5), ca)
    ta = 1 - seg(u, 9.5, 12.0)
    rng = random.Random(1)
    for i, (cx, cy) in enumerate(GRID_POS):
        ang = rng.uniform(0, TAU)
        t0 = 0.2 + 0.18 * i
        p = eout(lin(u, t0, t0 + 1.4))
        if p <= 0 or ta <= 0:
            continue
        ctx.save()
        ctx.translate(math.cos(ang) * 1500 * (1 - p), math.sin(ang) * 1000 * (1 - p))
        panel(ctx, cx - 175, cy - 120, 350, 240, 1.0, C["ink"], ta * p, 0.35)
        ctx.save()
        ctx.rectangle(cx - 173, cy - 118, 346, 236)
        ctx.clip()
        draw_elems(ctx, thumb_world_b(i), 1.0, ta * p)
        ctx.restore()
        num, cn, en, _ = THUMBS[i]
        text(ctx, f"{num}  {cn}", cx - 175, cy + 158, 26, C["white"], ta * p, bold=True)
        ctx.restore()
    ctx.restore()
    if u > 12.0:
        a = seg(u, 12.2, 13.0)
        x, y, w, h = 560, 260, 800, 360
        panel(ctx, x, y, w, h, a, C["ink"], 1.0, 0.85)
        text(ctx, "TristeVen", 960, y + 130, 84, C["white"], a, bold=True, align="c")
        stroke(ctx, [(x + 120, y + 168), (x + w - 120, y + 168)], seg(u, 12.8, 13.8), 3, C["main"], glow=4)
        text(ctx, "数据来源：TomTom Traffic Index 2025", 960, y + 236, 30, C["ink"], seg(u, 13.2, 13.8), align="c")
        text(ctx, "部分画面为示意图", 960, y + 290, 30, C["ink"], seg(u, 13.6, 14.2), align="c")
