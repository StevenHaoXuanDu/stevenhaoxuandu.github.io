"""Opening, metric explainer, chapters 1-4."""
import math
import numpy as np
from timeline import *  # noqa
from maps import *  # noqa

CX, CY = 960, 470

# ====================================================================== OPENING 0:00-0:35
GRID_POS = [(300 + 440 * i, 250) for i in range(4)] + [(300 + 440 * i, 560) for i in range(4)]


@cache
def thumb_world(i):
    cx, cy = GRID_POS[i]
    return xf(thumb_unit(i), cx, cy, 100)


def thumb_cell(ctx, i, p, alpha=1.0, lab=1.0):
    cx, cy = GRID_POS[i]
    panel(ctx, cx - 175, cy - 120, 350, 240, clamp(p * 2.5), C["ink"], alpha, 0.35)
    ctx.save()
    ctx.rectangle(cx - 173, cy - 118, 346, 236)
    ctx.clip()
    draw_elems(ctx, thumb_world(i), p, alpha)
    ctx.restore()
    num, cn, en, _ = THUMBS[i]
    text(ctx, f"{num}  {cn}", cx - 175, cy + 158, 26, C["white"], alpha, bold=True, prog=lab)
    text(ctx, en, cx + 175, cy + 156, 15, C["main"], alpha * 0.9, align="r", prog=lab)


def north_arrow(ctx, x, y, p):
    if p <= 0:
        return
    circle(ctx, x, y, 34, C["ink"], 0.8 * p, fill=False, width=1.5)
    ctx.new_path()
    ctx.move_to(x, y - 30)
    ctx.line_to(x + 10, y + 14)
    ctx.line_to(x, y + 6)
    ctx.close_path()
    ctx.set_source_rgba(*rgba(C["ink"], p))
    ctx.fill()
    ctx.new_path()
    ctx.move_to(x, y - 30)
    ctx.line_to(x - 10, y + 14)
    ctx.line_to(x, y + 6)
    ctx.close_path()
    ctx.set_line_width(1.2)
    ctx.stroke()
    text(ctx, "N", x, y - 44, 22, C["ink"], p, bold=True, align="c")


def title_block(ctx, u, x=1480, y=760, w=380, h=116):
    p = seg(u, 0.4, 2.5)
    panel(ctx, x, y, w, h, p, C["ink"], 1.0, 0.6)
    rows = [("图名", "城市路网形式图集"), ("绘制", "TristeVen"), ("比例", "示意"), ("图号", "00")]
    rh = h / 4
    for i, (k, v) in enumerate(rows):
        if i:
            stroke(ctx, [(x, y + i * rh), (x + w, y + i * rh)], seg(u, 1.0 + 0.2 * i, 1.8 + 0.2 * i), 1,
                   C["ink"], 0.6)
        label(ctx, k, x + 12, y + i * rh + 21, u, 1.6 + 0.2 * i, 17, C["ink"])
        label(ctx, v, x + 84, y + i * rh + 21, u, 1.8 + 0.2 * i, 17, C["white"])
    stroke(ctx, [(x + 72, y), (x + 72, y + h)], seg(u, 1.0, 1.8), 1, C["ink"], 0.6)


def scale_bar(ctx, x, y, p):
    if p <= 0:
        return
    for i in range(4):
        ctx.rectangle(x + i * 60, y, 60 * p, 8)
        ctx.set_source_rgba(*rgba(C["ink"], (0.8 if i % 2 == 0 else 0.25) * p))
        ctx.fill()
    ctx.rectangle(x, y, 240, 8)
    ctx.set_source_rgba(*rgba(C["ink"], 0.8 * p))
    ctx.set_line_width(1)
    ctx.stroke()
    text(ctx, "比例尺 · 示意", x, y + 32, 16, C["ink"], 0.8 * p)


@beat(0, 35, schem=False, fin=0.8, fout=0.5)
def opening(ctx, u):
    a_out = 1 - seg(u, 18.6, 20.0)
    north_arrow(ctx, 110, 150, seg(u, 0.3, 1.5) * a_out)
    scale_bar(ctx, 70, 820, seg(u, 0.8, 2.0) * a_out)
    ctx.save()
    ctx.push_group()
    title_block(ctx, u)
    ctx.pop_group_to_source()
    ctx.paint_with_alpha(a_out)
    ctx.restore()
    cam = Cam([(0, 960, 405, 1.0), (19, 960, 405, 1.0), (27, 960, 405, 1.1)])
    ctx.save()
    cam.apply(ctx, u)
    dim = 1 - 0.7 * seg(u, 19, 20.5)
    sc = eio(lin(u, 32.4, 34.6))
    for i, (cx, cy) in enumerate(GRID_POS):
        st = 4.0 + 1.6 * i if i < 4 else 11.0 + 1.7 * (i - 4)
        p = lin(u, st, st + 1.6)
        if p <= 0:
            continue
        ctx.save()
        ctx.translate((cx - 960) * sc * 1.6, (cy - 405) * sc * 1.6)
        thumb_cell(ctx, i, p, dim * (1 - sc), lin(u, st + 0.8, st + 1.6))
        ctx.restore()
    ctx.restore()
    ta = seg(u, 19.5, 20.3) * (1 - seg(u, 33.0, 34.6))
    if ta > 0:
        ctx.rectangle(0, 340, W, 240)
        ctx.set_source_rgba(*rgba(C["dark"], 0.82 * ta))
        ctx.fill()
        for yy in (340, 580):
            stroke(ctx, [(0, yy), (W, yy)], 1, 1.2, C["ink"], 0.5 * ta)
        text(ctx, "城市的骨架——世界路网的 8 种形式", 960, 462, 84, C["white"], ta, bold=True, align="c",
             prog=lin(u, 20.0, 22.6))
        stroke(ctx, [(440, 494), (1480, 494)], seg(u, 23.0, 24.5), 3, C["main"], ta, glow=5)
        text(ctx, "TristeVen", 960, 552, 42, C["ink"], ta, bold=True, align="c", prog=lin(u, 24.0, 25.0))


# ====================================================================== METRIC 0:35-1:05
@beat("0:35", "1:05", schem=(0, 14), src=(14, 30), sheet="图 00 · 怎么衡量“堵”")
def metric(ctx, u):
    aA = 1 - seg(u, 13.4, 14.0)
    if aA > 0:
        ctx.save()
        ctx.push_group()
        x0, x1, y = 380, 1540, 250
        for dy in (-22, 22):
            stroke(ctx, [(x0, y + dy), (x1, y + dy)], seg(u, 0.1, 0.9), 2, C["white"])
        stroke(ctx, [(x0, y), (x1, y)], seg(u, 0.3, 1.1), 1.5, C["main"], 0.8, dash=[14, 10])
        for xx, s in ((x0, "起点 A"), (x1, "终点 B")):
            circle(ctx, xx, y, 10, C["ink"], seg(u, 0.6, 1.0))
            label(ctx, s, xx, y + 62, u, 0.8, 24, C["ink"], "c")
        q = lin(u, 0.9, 5.6)
        if u > 0.9:
            cx = lerp(x0 + 10, x1 - 10, q)
            stroke(ctx, [(x0, y), (cx, y)], 1, 6, C["flow"], 0.35)
            circle(ctx, cx, y, 18, C["flow"], 0.25)
            circle(ctx, cx, y, 8, C["flow"])
        label(ctx, "完全畅通：10 分钟", 960, 190, u, 1.0, 30, C["flow"], "c", bold=True)
        # bars
        bx, unit = 560, 64.0
        text(ctx, "畅通", bx - 24, 400, 30, C["white"], seg(u, 6.0, 6.4), align="r", bold=True)
        text(ctx, "实际", bx - 24, 490, 30, C["white"], seg(u, 7.8, 8.2), align="r", bold=True)
        w1 = 10 * unit * seg(u, 6.2, 7.6)
        if w1 > 0:
            ctx.rectangle(bx, 368, w1, 44)
            ctx.set_source_rgba(*C["flow"])
            ctx.fill()
        label(ctx, "10 分钟", bx + 10 * unit + 16, 400, u, 7.6, 28, C["flow"], bold=True)
        w2 = 10 * unit * seg(u, 8.0, 9.3)
        w3 = 4 * unit * seg(u, 9.3, 10.3)
        if w2 > 0:
            ctx.rectangle(bx, 458, w2, 44)
            ctx.set_source_rgba(*C["flow"])
            ctx.fill()
        if w3 > 0:
            ctx.rectangle(bx + 10 * unit, 458, w3, 44)
            ctx.set_source_rgba(*C["jam"])
            ctx.fill()
        label(ctx, "14 分钟", bx + 14 * unit + 16, 490, u, 10.3, 28, C["jam"], bold=True)
        stroke(ctx, [(bx + 10 * unit, 350), (bx + 10 * unit, 520)], seg(u, 10.0, 10.5), 1.2, C["ink"], 0.8,
               dash=[6, 5])
        dimline(ctx, bx + 10 * unit, bx + 14 * unit, 556, "+4 分钟", u, 10.5, C["jam"], 24)
        label(ctx, "拥堵水平 = 多花的时间 ÷ 畅通时间", 960, 660, u, 11.2, 32, C["ink"], "c")
        if u > 12.2:
            a = seg(u, 12.2, 12.6)
            s1 = "= 4 ÷ 10 = "
            w_1 = twidth(ctx, s1, 60, True)
            w_2 = twidth(ctx, "40%", 60, True)
            xs = 960 - (w_1 + w_2) / 2
            text(ctx, s1, xs, 750, 60, C["white"], a, bold=True)
            text(ctx, "40%", xs + w_1, 750, 60, C["jam"], seg(u, 12.6, 13.0), bold=True)
        ctx.pop_group_to_source()
        ctx.paint_with_alpha(aA)
        ctx.restore()
    if u < 13.8:
        return
    v = u
    text(ctx, "平均拥堵水平 · 2025", 960, 150, 36, C["white"], seg(v, 14.0, 14.5), bold=True, align="c")
    bx, sc = 560, 10.0
    stroke(ctx, [(bx, 220), (bx, 700)], seg(v, 14.0, 14.6), 1.5, C["ink"], 0.8)
    rows = [("全球平均", 25.0, "25%", 270, 14.6, C["ink"]),
            ("墨西哥城", 75.9, "75.9%", 430, 17.4, C["jam"]),
            ("班加罗尔", 74.4, "74.4%", 540, 22.2, C["jam"]),
            ("都柏林", 72.9, "72.9%", 640, 23.0, C["jam"])]
    for i, (name, val, s, y, t0, col) in enumerate(rows):
        if v < t0:
            continue
        text(ctx, name, bx - 22, y + 12, 32, C["white"], seg(v, t0, t0 + 0.3), bold=True, align="r")
        w = val * sc * seg(v, t0 + 0.1, t0 + 1.3)
        ctx.rectangle(bx, y - 22, w, 44)
        g = cairo.LinearGradient(bx, 0, bx + val * sc, 0)
        g.add_color_stop_rgba(0, *rgba(col, 0.55))
        g.add_color_stop_rgba(1, *col)
        ctx.set_source(g)
        ctx.fill()
        if v > t0 + 1.3:
            a = seg(v, t0 + 1.3, t0 + 1.6)
            text(ctx, s, bx + val * sc + 16, y + 14, 38, col if i else C["white"], a, bold=True)
            if i:
                tag(ctx, f"全球第 {i}", bx + val * sc + 210, y, v, t0 + 1.5, 20, C["yellow"], align="l")
    label(ctx, "约 500 个城市 · 比上年上升 5 个百分点", bx, 326, v, 16.0, 22, C["ink"])
    if v > 16.0:
        stroke(ctx, [(bx + 250, 300), (bx + 250, 700)], seg(v, 16.0, 16.8), 1.2, C["ink"], 0.6, dash=[6, 6])
    label(ctx, "高峰车速约 13.5 km/h · 高峰期每年损失 184 小时", bx, 486, v, 19.2, 22, C["white"])


# ====================================================================== CH1 GRID 1:05-1:55
S1 = "图 01 · 方格网式"
chapter("01", "方格网式", "GRID", "1:05", sheet=S1)


@cache
def W_miletus():
    return xf(miletus(), 900, 480, 360)


@beat("1:08", "1:14", sheet=S1)
def miletus_b(ctx, u):
    draw_elems(ctx, W_miletus(), lin(u, 0.2, 3.4))
    heading(ctx, u, "约公元前 5 世纪", "希波丹姆 · 米利都（示意）")
    leader(ctx, 900, 300, 1300, 250, "北区：小方格", u, 2.6)
    leader(ctx, 940, 660, 1300, 700, "南区：大方格", u, 3.0)
    leader(ctx, 900, 505, 1300, 470, "公共广场", u, 3.4)


@cache
def W_changan():
    return xf(changan(), 760, 470, 380)


@beat("1:14", "1:20", sheet=S1)
def changan_b(ctx, u):
    draw_elems(ctx, W_changan(), lin(u, 0.2, 3.6))
    heading(ctx, u, "唐长安（示意）", "“棋盘城”")
    vtext(ctx, "匠人营国，方九里", 1590, 200, 38, C["white"], 1.0, lin(u, 1.0, 2.4))
    vtext(ctx, "……国中九经九纬", 1520, 200, 38, C["main"], 1.0, lin(u, 2.0, 3.4))
    label(ctx, "——《周礼·考工记》", 1555, 610, u, 3.4, 24, C["ink"], "c")
    leader(ctx, 760, 690, 1180, 780, "朱雀大街（中轴）", u, 3.2)
    leader(ctx, 760, 190, 1180, 150, "宫城 · 皇城", u, 3.6)


MROT = 0.506


@cache
def W_manh():
    return xf(manhattan(), 700, 470, 400, rot=MROT)


@beat("1:20", "1:27", sheet=S1)
def manh_b(ctx, u):
    draw_elems(ctx, W_manh(), lin(u, 0.2, 3.0))
    heading(ctx, u, "1811 · 纽约《专员规划》", "曼哈顿（示意）")
    for i, s in enumerate(["好测量", "好分地", "好卖地", "好管理"]):
        t0 = 2.4 + 0.5 * i
        if u < t0:
            continue
        p = eout(lin(u, t0, t0 + 0.35))
        y = 270 + 120 * i
        panel(ctx, 1380 + (1 - p) * 40, y, 360, 84, p, C["pro"], 1.0, 0.6, ticks=False)
        check_icon(ctx, 1430 + (1 - p) * 40, y + 42, 18, C["pro"], p)
        text(ctx, s, 1470 + (1 - p) * 40, y + 55, 36, C["white"], p, bold=True)


AVE_X = [420, 640, 860, 1080, 1300, 1520]
ST_Y = [170 + 90 * k for k in range(8)]


@cache
def sim_grid():
    lanes = []
    for i, x in enumerate(AVE_X):
        down = i % 2 == 0
        pts = [(x, 40), (x, 900)] if down else [(x, 900), (x, 40)]
        stops = []
        for j, y in enumerate(ST_Y):
            off = i * 1.3 + j * 0.9
            s = (y - 40 - 16) if down else (900 - y - 16)
            stops.append((s, signal(8, 4.2, off)))
        blocks = [(900 - 530 - 16, 4.5, 99)] if i == 3 else []
        lanes.append(Lane(pts, n=16, v=150, stops=stops, blocks=blocks, seed=i))
    for j, y in enumerate(ST_Y):
        east = j % 2 == 0
        pts = [(300, y), (1640, y)] if east else [(1640, y), (300, y)]
        stops = []
        for i, x in enumerate(AVE_X):
            off = i * 1.3 + j * 0.9
            s = (x - 300 - 16) if east else (1640 - x - 16)
            stops.append((s, (lambda o: (lambda t: not (4.6 <= (t + o) % 8 < 7.6)))(off)))
        lanes.append(Lane(pts, n=9, v=120, stops=stops, seed=20 + j))
    return Sim(lanes, 10.5)


@beat("1:27", "1:37", sheet=S1)
def grid_jam(ctx, u):
    cam = Cam([(0, 960, 470, 1.0), (5.0, 960, 470, 1.0), (7.0, 1080, 520, 1.9)])
    ctx.save()
    cam.apply(ctx, u)
    for y in ST_Y:
        stroke(ctx, [(300, y), (1640, y)], seg(u, 0, 0.6), 2.0, C["white"], 0.85)
    for x in AVE_X:
        stroke(ctx, [(x, 40), (x, 900)], seg(u, 0, 0.6), 5, C["main"], glow=6)
    sim = sim_grid()
    sim.draw(ctx, u, seg(u, 0.3, 0.8))
    for x in AVE_X:
        for y in ST_Y:
            cnt = sim.queue(u, (x, y), 75, 0.25)
            k = clamp((cnt - 1) / 4.0, 0, 2.0)
            if x == 1080 and y == 530:
                k = max(k, 1.6 * seg(u, 5.0, 6.0))
            jam(ctx, x, y, u, k * seg(u, 1.0, 2.0), 15)
    if u > 4.5:
        a = seg(u, 4.5, 5.0)
        rrect(ctx, 1072, 548, 16, 26, 4)
        ctx.set_source_rgba(*rgba(C["white"], a))
        ctx.fill()
        if (u * 2.5) % 1 < 0.6:
            circle(ctx, 1073, 550, 3.5, C["yellow"], a)
        arrow(ctx, [(1080, 546), (1080, 530), (1070, 518), (1040, 512)], seg(u, 5.2, 6.0), 3, C["yellow"], a,
              head=9)
        leader(ctx, 1088, 572, 1170, 640, "左转车在等待，挡住了后面的直行车", u, 6.6, size=15)
    ctx.restore()
    heading(ctx, u, "曼哈顿式方格 · 堵点（示意）")


pc("1:37", "1:49", "方格网式 · 优缺点",
   ["方向清晰不迷路", "车流可以分散到很多平行道路", "地块方正，开发效率高"],
   ["斜向出行要绕“直角弯”", "路口密集，信号灯多", "过境车容易穿进住宅街区"], S1)


@cache
def W_mid():
    return xf(manhattan_mid(), 350, 430, 300, rot=MROT)


@cache
def W_xian():
    return xf(xian(), 960, 430, 245)


@beat("1:49", "1:55", sheet=S1, src=True)
def ex1(ctx, u):
    mini_panel(ctx, u, 70, 130, 560, 600, "曼哈顿中城（示意）", W_mid(), 0.0, 1.4)
    mini_panel(ctx, u, 680, 130, 560, 600, "西安古城（示意）", W_xian(), 0.3, 1.4)
    datacard(ctx, u, 1300, 230, "纽约", "48.8%", "美国平均车速最慢的城市", t0=1.0, w=540)


# ====================================================================== CH2 RADIAL 1:55-2:45
S2 = "图 02 · 放射式"
chapter("02", "放射式", "RADIAL", "1:55", sheet=S2)


@cache
def W_baroque():
    els = []
    for i in range(16):
        a = i * TAU / 16 + 0.1
        els.append(E([(CX + 80 * math.cos(a), CY + 80 * math.sin(a)), (CX + 900 * math.cos(a), CY + 900 * math.sin(a))],
                     "main" if i % 2 == 0 else "minor"))
    els.append(E(arc(80, cx=CX, cy=CY), "minor2", closed=True))
    els.append(E(arc(260, cx=CX, cy=CY), "fine", closed=True))
    els += xf(palace_sym(), CX, CY, 360)
    return els


@beat("1:58", "2:04", sheet=S2)
def baroque_b(ctx, u):
    draw_elems(ctx, W_baroque(), lin(u, 0.2, 2.8))
    heading(ctx, u, "巴洛克时代 · 权力美学")
    for k, a in enumerate((0.35, 1.95, 3.55, 5.15)):
        p = seg(u, 3.0 + 0.2 * k, 3.9 + 0.2 * k)
        arrow(ctx, [(CX + 400 * math.cos(a), CY + 400 * math.sin(a)), (CX + 110 * math.cos(a), CY + 110 * math.sin(a))],
              p, 3, C["white"], 0.9, dash=[10, 8])
    leader(ctx, CX + 20, CY - 30, 1250, 220, "宫殿 / 广场", u, 2.6, size=26)


@cache
def W_karls():
    return xf(karlsruhe(), CX, 300, 560)


@beat("2:04", "2:10", sheet=S2)
def karls_b(ctx, u):
    draw_elems(ctx, W_karls(), lin(u, 0.2, 3.2))
    heading(ctx, u, "1715 · 卡尔斯鲁厄（示意）")
    leader(ctx, CX, 300, 1250, 160, "宫殿", u, 2.4, size=26)
    a = math.pi / 2 + 0.55
    leader(ctx, CX + 380 * math.cos(a), 300 + 380 * math.sin(a), 560, 720, "32 条街，扇形射出", u, 3.0, size=26)


@cache
def W_palma():
    return xf(palmanova(), 820, 470, 370)


@beat("2:10", "2:17", sheet=S2)
def palma_b(ctx, u):
    draw_elems(ctx, W_palma(), lin(u, 0.2, 3.2))
    heading(ctx, u, "1593 · 帕尔马诺瓦（示意）")
    leader(ctx, 820, 100, 1280, 150, "星形城墙（要塞）", u, 2.6)
    leader(ctx, 820 + 40, 470 - 30, 1280, 400, "中央六边形广场", u, 3.0)
    for k, a in enumerate((0.0, TAU / 3, 2 * TAU / 3)):
        arrow(ctx, [(820 + 70 * math.cos(a), 470 + 70 * math.sin(a)), (820 + 280 * math.cos(a), 470 + 280 * math.sin(a))],
              seg(u, 4.0 + 0.15 * k, 4.8 + 0.15 * k), 3.5, C["yellow"], 0.95, head=14)
    label(ctx, "军队可以快速到达城墙各处", 1290, 650, u, 4.6, 26, C["yellow"])


RAYS12 = [k * TAU / 12 + 0.13 for k in range(12)]


@cache
def W_radial():
    els = []
    for k, a in enumerate(RAYS12):
        els.append(E([(CX + 28 * math.cos(a), CY + 28 * math.sin(a)), (CX + 700 * math.cos(a), CY + 700 * math.sin(a))],
                      "main" if k % 3 == 0 else "minor2"))
    els.append(E(arc(28, cx=CX, cy=CY), "minor2", closed=True))
    els.append(E(arc(380, 0.6, 1.9, cx=CX, cy=CY), "fine"))
    els.append(E(arc(300, 3.6, 4.6, cx=CX, cy=CY), "fine"))
    return els


@cache
def sim_radial():
    lanes = []
    for k, a in enumerate(RAYS12):
        pts = [(CX + 560 * math.cos(a), CY + 560 * math.sin(a)), (CX + 24 * math.cos(a), CY + 24 * math.sin(a))]
        f = lambda s: 0.08 + 0.92 * clamp((560 - s - 50) / 320.0) ** 0.9
        lanes.append(Lane(pts, n=14, v=150, f=f, seed=k))
    return Sim(lanes, 10.5)


@beat("2:17", "2:27", sheet=S2)
def radial_jam(ctx, u):
    draw_elems(ctx, W_radial(), lin(u, 0, 0.8))
    sim_radial().draw(ctx, u, seg(u, 0.2, 0.7))
    jam(ctx, CX, CY, u, 0.8 + 1.6 * seg(u, 0.5, 3.5), 28)
    if u > 5.0:
        A = (CX + 360 * math.cos(RAYS12[5]), CY + 360 * math.sin(RAYS12[5]))
        B = (CX + 360 * math.cos(RAYS12[9]), CY + 360 * math.sin(RAYS12[9]))
        for P_, s in ((A, "A"), (B, "B")):
            circle(ctx, P_[0], P_[1], 16, C["white"], seg(u, 5.0, 5.3))
            text(ctx, s, P_[0], P_[1] + 8, 22, C["bg"], seg(u, 5.0, 5.3), bold=True, align="c")
        stroke(ctx, [A, B], seg(u, 5.2, 5.8), 2, C["ink"], 0.9, dash=[6, 6])
        arrow(ctx, [A, (CX, CY), B], seg(u, 5.6, 7.4), 4, C["con"], 1.0, dash=[14, 8], head=16)
        label(ctx, "直线很近", (A[0] + B[0]) / 2 - 30, (A[1] + B[1]) / 2 - 20, u, 5.8, 24, C["ink"], "r")
        label(ctx, "实际：先进城，再出城", 1150, 720, u, 7.2, 28, C["con"], bold=True)
    heading(ctx, u, "放射式 · 堵点（示意）")


pc("2:27", "2:39", "放射式 · 优缺点",
   ["去中心最快", "视觉轴线壮观，标志性强", "适合有一个强中心的小城"],
   ["中心严重拥堵", "外围之间缺少横向联系", "城市变大后几乎无法扩展"], S2)


@cache
def W_ex2():
    return (xf(karlsruhe(), 350, 300, 330), xf(palmanova(), 960, 420, 250), xf(etoile(), 1570, 420, 270))


@beat("2:39", "2:45", sheet=S2)
def ex2(ctx, u):
    k, p, e = W_ex2()
    mini_panel(ctx, u, 70, 140, 560, 560, "卡尔斯鲁厄（示意）", k, 0.0, 1.2)
    mini_panel(ctx, u, 680, 140, 560, 560, "帕尔马诺瓦（示意）", p, 0.25, 1.2)
    mini_panel(ctx, u, 1290, 140, 560, 560, "巴黎 · 星形广场（示意）", e, 0.5, 1.2, sub="12 条放射大道")
    for x in (350, 960, 1570):
        nodata(ctx, x, 812, u, 1.6)


# ====================================================================== CH3 RING-RADIAL 2:45-3:40
S3 = "图 03 · 环形放射式"
chapter("03", "环形放射式", "RING-RADIAL", "2:45", sheet=S3)
RAYS8 = [k * TAU / 8 + 0.39 for k in range(8)]


@cache
def W_grow():
    els = [E([(CX + 30 * math.cos(a), CY + 30 * math.sin(a)), (CX + 520 * math.cos(a), CY + 520 * math.sin(a))],
             "minor2") for a in RAYS8]
    els += xf(organic(5, 26, (-1, -1, 1, 1), "fine", 0.6, 5, step=0.15), CX, CY, 420)
    return els


@cache
def sim_ring1():
    return Sim([Lane(arc(290, 0, -TAU, cx=CX, cy=CY), n=12, v=140, closed=True)], 5.5)


@beat("2:48", "2:53", sheet=S3)
def grow_b(ctx, u):
    draw_elems(ctx, W_grow(), lin(u, 0, 1.4))
    stroke(ctx, arc(290, cx=CX, cy=CY), seg(u, 1.4, 2.8), 5, C["main"], glow=7)
    sim_ring1().draw(ctx, u, seg(u, 3.0, 3.5))
    leader(ctx, CX + 290 * math.cos(-0.5), CY + 290 * math.sin(-0.5), 1400, 200, "加一圈环路：过境车不必穿城", u, 2.9,
           size=26)
    heading(ctx, u, "放射 + 环路（示意）")


@cache
def W_paris():
    return xf(paris(), CX, CY, 470)


@beat("2:53", "3:00", sheet=S3)
def paris_b(ctx, u):
    els = W_paris()
    base = [e for e in els if e["kind"] != "main"]
    peri = [e for e in els if e["kind"] == "main"]
    draw_elems(ctx, base, lin(u, 0.2, 3.2))
    draw_elems(ctx, peri, lin(u, 3.4, 5.0))
    heading(ctx, u, "1853—1870 · 奥斯曼改造巴黎（示意）")
    leader(ctx, CX - 0.6 * 470 * 0.0 + 0.0, CY - 0.15 * 470, 1420, 250, "林荫大道", u, 2.4)
    leader(ctx, CX + 0.95 * 470 * math.cos(-0.3), CY + 0.72 * 470 * math.sin(-0.3), 1480, 380, "环城快速路", u, 4.8)
    leader(ctx, CX + 0.55 * 470, CY + 0.3 * 470, 1480, 720, "塞纳河", u, 3.2)


@cache
def W_moscow():
    els = moscow()
    base = [e for e in els if e["kind"] not in ("main", "main2") and not (e["kind"] == "minor2")]
    rings = [e for e in els if e["kind"] in ("main", "main2", "minor2")]
    return xf(base, CX, 480, 400), xf(rings, CX, 480, 400)


@beat("3:00", "3:06", sheet=S3)
def moscow_b(ctx, u):
    base, rings = W_moscow()
    draw_elems(ctx, base, lin(u, 0.2, 1.4))
    for i, e in enumerate(rings):
        draw_elem(ctx, e, lin(u, 1.4 + 0.85 * i, 2.2 + 0.85 * i))
    for i, (nm, r) in enumerate(MOSCOW_RINGS):
        a = -0.5
        ry = {0: 1.0, 1: 1.0, 2: 0.6 / 0.62, 3: 0.88}[i]
        px, py = CX + r * 400 * math.cos(a), 480 + r * 400 * ry * math.sin(a)
        if i == 0:
            px, py = CX + 0.2 * 400 * math.cos(-0.9), 480 + 0.2 * 400 * math.sin(-0.9)
        leader(ctx, px, py, 1480, 210 + 110 * i, nm, u, 1.9 + 0.85 * i, size=28)
    heading(ctx, u, "莫斯科（示意）")
    leader(ctx, CX + 4, 480 + 30, 700, 760, "克里姆林宫", u, 0.9)


@cache
def W_tidal():
    els = [E(arc(170, cx=CX, cy=CY), "main", closed=True), E(arc(360, cx=CX, cy=CY), "main", closed=True)]
    for a in RAYS8:
        els.append(E([(CX + 40 * math.cos(a), CY + 40 * math.sin(a)), (CX + 620 * math.cos(a), CY + 620 * math.sin(a))],
                     "main2"))
    els += xf(organic(9, 24, (-1, -1, 1, 1), "fine", 0.6, 5, step=0.14), CX, CY, 460)
    return els


@cache
def sim_tidal():
    lanes = []
    for k, a in enumerate(RAYS8):
        d = np.array([math.cos(a), math.sin(a)])
        n = np.array([-d[1], d[0]])
        c = np.array([CX, CY])
        lanes.append(Lane([c + 600 * d + 9 * n, c + 40 * d + 9 * n], n=17, v=150,
                          f=lambda s: 0.07 + 0.93 * clamp((600 - s - 190) / 300.0) ** 1.2, seed=k))
        lanes.append(Lane([c + 40 * d - 9 * n, c + 600 * d - 9 * n], n=4, v=150, seed=50 + k))
    return Sim(lanes, 7.0)


@beat("3:06", "3:12.5", sheet=S3)
def tidal_b(ctx, u):
    draw_elems(ctx, W_tidal(), lin(u, 0, 0.8))
    sim_tidal().draw(ctx, u, seg(u, 0.2, 0.6))
    jam(ctx, CX, CY, u, 0.9 * seg(u, 0.5, 2), 24)
    a = RAYS8[0]
    d = np.array([math.cos(a), math.sin(a)])
    n = np.array([-d[1], d[0]])
    p_in = np.array([CX, CY]) + 430 * d + 9 * n
    p_out = np.array([CX, CY]) + 430 * d - 9 * n
    leader(ctx, *p_out, 1520, 520, "出城方向：畅通", u, 1.6, size=26, color=C["flow"])
    leader(ctx, *p_in, 1520, 760, "进城方向：全红", u, 1.2, size=26, color=C["jam"])
    heading(ctx, u, "潮汐交通 · 早高峰（示意）")


RY_E, RY_W = 452, 412
ON_RAMP = smooth([(690, 760), (770, 610), (850, 500), (940, RY_E)], 8)
OFF_RAMP = smooth([(1080, RY_E), (1160, 500), (1240, 610), (1320, 760)], 8)


@cache
def sim_weave():
    ring = [(150, RY_E), (1770, RY_E)]
    f_ring = lambda s: 0.22 if 760 < s + 150 < 1110 else 1.0
    on_path = np.vstack([ON_RAMP, [(1770, RY_E)]])
    f_on = lambda s: 0.25 if s > 180 else 1.0
    off_path = np.vstack([[(150, RY_E)], OFF_RAMP])
    f_off = lambda s: 0.25 if 650 < s < 960 else 1.0
    lanes = [Lane(ring, n=24, v=170, f=f_ring, seed=1),
             Lane(on_path, n=9, v=120, f=f_on, seed=2),
             Lane(off_path, n=9, v=150, f=f_off, seed=3),
             Lane([(1770, RY_W), (150, RY_W)], n=9, v=170, seed=4),
             Lane([(1000, 900), (1000, 40)], n=7, v=170, seed=5),
             Lane([(1022, 40), (1022, 900)], n=7, v=170, seed=6)]
    return Sim(lanes, 6.5)


@beat("3:12.5", "3:18.5", sheet=S3)
def weave_b(ctx, u):
    p = seg(u, 0, 0.8)
    stroke(ctx, [(150, RY_E), (1770, RY_E)], p, 5, C["main"], glow=7)
    stroke(ctx, [(150, RY_W), (1770, RY_W)], p, 5, C["main"], glow=7)
    stroke(ctx, ON_RAMP, p, 2.6, C["white"])
    stroke(ctx, OFF_RAMP, p, 2.6, C["white"])
    sim = sim_weave()
    sim.draw(ctx, u, seg(u, 0.2, 0.6), only=[0, 1, 2, 3])
    ctx.rectangle(978, 40, 66, 860)
    ctx.set_source_rgba(*rgba(C["bg"], 0.92 * p))
    ctx.fill()
    for x in (980, 1042):
        stroke(ctx, [(x, 40), (x, 900)], p, 1.6, C["ink"], 0.9)
    stroke(ctx, [(1000, 40), (1000, 900)], p, 4, C["main"], glow=5)
    stroke(ctx, [(1022, 40), (1022, 900)], p, 4, C["main"], glow=5)
    sim.draw(ctx, u, seg(u, 0.2, 0.6), only=[4, 5])
    cnt = sim.queue(u, (1010, RY_E), 160, 0.3)
    jam(ctx, 1010, RY_E, u, clamp(0.6 + cnt / 6.0, 0, 2.2) * seg(u, 0.8, 1.6), 26)
    leader(ctx, 1010, RY_E + 30, 1300, 300, "交织区：进出车流互相抢道", u, 1.5, size=28, color=C["white"])
    label(ctx, "放射路（上跨）", 1060, 860, u, 1.0, 22, C["ink"])
    label(ctx, "环路", 170, RY_W - 20, u, 1.0, 22, C["ink"])
    heading(ctx, u, "环路 × 放射路 · 立交（示意）")


pc("3:18.5", "3:33.5", "环形放射式 · 优缺点",
   ["环路分流过境车，减轻中心压力", "层级清楚，便于分区管理", "适合超大城市"],
   ["容易“摊大饼”，一圈圈向外蔓延", "立交交织区和进城方向潮汐拥堵", "越往外，环路越长，绕行越远"], S3)

BJ_C = (720, 470)


@cache
def W_beijing():
    rings, rs = beijing_rings()
    return xf(beijing_base(), *BJ_C, 400), xf(rings, *BJ_C, 400), rs


@cache
def W_insets3():
    return xf(moscow(), 1430, 260, 115), xf(etoile(), 1720, 260, 115)


@beat("3:33.5", "3:40", sheet=S3)
def beijing_b(ctx, u):
    base, rings, rs = W_beijing()
    draw_elems(ctx, base, lin(u, 0.1, 1.0), 0.8)
    names = ["二环", "三环", "四环", "五环", "六环"]
    for i, e in enumerate(rings):
        t0 = 0.4 + 0.75 * i
        draw_elem(ctx, e, lin(u, t0, t0 + 0.7), 1.0, color=C["main"], width=4.0, glow=6)
        hw, hh = rs[i]
        label(ctx, names[i], BJ_C[0] + 16, BJ_C[1] - hh * 400 - 8, u, t0 + 0.3, 22, C["white"], bold=True)
    heading(ctx, u, "北京（示意）")
    m, e = W_insets3()
    mini_panel(ctx, u, 1300, 130, 260, 260, "莫斯科", m, 0.6, 1.0)
    mini_panel(ctx, u, 1590, 130, 260, 260, "巴黎", e, 0.8, 1.0)
    for i, c in enumerate(["北京", "莫斯科", "巴黎"]):
        nodata(ctx, 1575, 560 + 60 * i, u, 1.4 + 0.2 * i, c, 18)


# ====================================================================== CH4 GRID+DIAGONAL 3:40-4:30
S4 = "图 04 · 方格 + 对角线式"
chapter("04", "方格 + 对角线式", "GRID + DIAGONAL", "3:40", sheet=S4)


@beat("3:43", "3:48", sheet=S4)
def diag_intro(ctx, u):
    x0, x1, y0, y1 = 560, 1360, 150, 790
    for x in np.arange(x0, x1 + 1, 100):
        stroke(ctx, [(x, y0), (x, y1)], seg(u, 0, 0.8), 1.7, C["white"], 0.85)
    for y in np.arange(y0 + 40, y1, 100):
        stroke(ctx, [(x0, y), (x1, y)], seg(u, 0.1, 0.9), 1.7, C["white"], 0.85)
    A = (660, 740)
    B = (1260, 190)
    stroke(ctx, [A, (A[0], B[1] + 0), B], seg(u, 1.0, 2.0), 3, C["ink"], 0.9, dash=[10, 8])
    stroke(ctx, [A, B], seg(u, 1.8, 2.8), 6, C["main"], glow=8)
    for P_, s in ((A, "A"), (B, "B")):
        circle(ctx, *P_, 16, C["white"], seg(u, 0.6, 0.9))
        text(ctx, s, P_[0], P_[1] + 8, 22, C["bg"], seg(u, 0.6, 0.9), bold=True, align="c")
    label(ctx, "方格：绕“直角弯”", 420, 460, u, 1.6, 26, C["ink"], "r")
    leader(ctx, 960, 465, 1460, 380, "斜向捷径", u, 2.8, size=28, color=C["main"])
    heading(ctx, u, "方格 + 斜线（示意）")


@cache
def W_wash():
    el, cap, wh = washington()
    return xf(el, CX, CY, 380), xp([cap], CX, CY, 380)[0], xp([wh], CX, CY, 380)[0]


@beat("3:48", "3:55", sheet=S4)
def wash_b(ctx, u):
    el, cap, wh = W_wash()
    draw_elems(ctx, el, lin(u, 0.2, 3.4))
    for P_, s, tx, ty, t0 in ((cap, "国会山", 1400, 760, 3.0), (wh, "白宫", 480, 180, 3.3)):
        circle(ctx, *P_, 12, C["yellow"], seg(u, t0, t0 + 0.3))
        leader(ctx, *P_, tx, ty, s, u, t0, size=28, color=C["yellow"])
    heading(ctx, u, "1791 · 朗方规划华盛顿（示意）")


@cache
def W_bcn(chq):
    return xf(barcelona(chq / 1000.0), CX, CY, 380, rot=-0.75)


@beat("3:55", "4:02.5", sheet=S4)
def bcn_b(ctx, u):
    ch = 35 * seg(u, 1.6, 3.0)
    draw_elems(ctx, W_bcn(int(round(ch))), lin(u, 0.2, 1.6) if u < 1.6 else 1.0)
    heading(ctx, u, "1859 · 塞尔达 · 巴塞罗那扩展区（示意）")
    # inset: square -> octagon
    x, y, s = 1470, 150, 380
    panel(ctx, x, y, s, s, seg(u, 1.0, 1.4), C["ink"], 1.0, 0.75)
    if u > 1.2:
        cx, cy, h = x + s / 2, y + s / 2 - 10, 120
        c = 0.23 * 2 * h * seg(u, 1.6, 3.0)
        pts = octa(cx, cy, 2 * h, c)
        fill_poly(ctx, pts, C["ink"], 0.08)
        stroke(ctx, pts, 1, 2.2, C["white"], closed=True)
        for (sx, sy) in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            tri = [(cx + sx * h, cy + sy * h), (cx + sx * h - sx * c, cy + sy * h), (cx + sx * h, cy + sy * h - sy * c)]
            fill_poly(ctx, tri, C["main"], 0.6 * seg(u, 1.6, 2.2))
        label(ctx, "切去四角 → 八角街区", cx, y + s - 26, u, 2.2, 24, C["white"], "c")
    leader(ctx, CX - 120, CY + 80, 520, 820, "对角线大道（Diagonal）", u, 3.6, size=26, color=C["main"])


SIX_ANG = [0.0, math.pi / 2, -0.62]


@cache
def sim_six():
    lanes = []
    c = np.array([CX, CY])
    R = 600
    for k, a in enumerate(SIX_ANG):
        for sgn in (1, -1):
            d = sgn * np.array([math.cos(a), math.sin(a)])
            n = np.array([-d[1], d[0]])
            pts = [c - R * d + 9 * n, c + R * d + 9 * n]
            red = (lambda kk: (lambda t: not (2.5 * kk <= (t % 7.5) < 2.5 * kk + 2.0)))(k)
            lanes.append(Lane(pts, n=12, v=150, stops=[(R - 48, red)], seed=k * 2 + (sgn > 0)))
    return Sim(lanes, 6.5)


@beat("4:02.5", "4:08.5", sheet=S4)
def six_b(ctx, u):
    for k, a in enumerate(SIX_ANG):
        d = np.array([math.cos(a), math.sin(a)])
        stroke(ctx, [(CX - 700 * d[0], CY - 700 * d[1]), (CX + 700 * d[0], CY + 700 * d[1])], seg(u, 0, 0.8), 5,
               C["main"], glow=6)
    sim = sim_six()
    sim.draw(ctx, u, seg(u, 0.2, 0.6))
    jam(ctx, CX, CY, u, clamp(0.5 + sim.queue(u, (CX, CY), 150, 0.25) / 6.0, 0, 2.2) * seg(u, 0.6, 1.4), 30)
    # phase wheel
    px, py, r = 1660, 250, 64
    a = seg(u, 0.5, 1.0)
    cur = int((u % 7.5) // 2.5)
    for k in range(3):
        ctx.new_path()
        ctx.move_to(px, py)
        ctx.arc(px, py, r, -math.pi / 2 + k * TAU / 3, -math.pi / 2 + (k + 1) * TAU / 3)
        ctx.close_path()
        ctx.set_source_rgba(*rgba(C["main"] if k == cur else C["dark"], a * (0.85 if k == cur else 0.6)))
        ctx.fill_preserve()
        ctx.set_source_rgba(*rgba(C["ink"], a))
        ctx.set_line_width(1.5)
        ctx.stroke()
        tx = px + 0.55 * r * math.cos(-math.pi / 2 + (k + 0.5) * TAU / 3)
        ty = py + 0.55 * r * math.sin(-math.pi / 2 + (k + 0.5) * TAU / 3)
        text(ctx, str(k + 1), tx, ty + 9, 24, C["white"], a, bold=True, align="c")
    label(ctx, "信号相位：3 个", px, py + r + 40, u, 0.8, 24, C["white"], "c")
    label(ctx, "4 个方向 → 6 个方向", 72, 200, u, 0.8, 28, C["yellow"], bold=True)
    heading(ctx, u, "六岔路口 · 堵点（示意）")


RB_SP = [k * TAU / 5 + 0.3 for k in range(5)]


@cache
def sim_rb():
    lanes = [Lane(arc(140, 0, -TAU, cx=CX, cy=CY), n=18, v=95, closed=True,
                  f=lambda s: 0.35 + 0.65 * abs(math.sin(s / 140 * 2.5)), seed=1)]
    for k, a in enumerate(RB_SP):
        d = np.array([math.cos(a), math.sin(a)])
        n = np.array([-d[1], d[0]])
        c = np.array([CX, CY])
        lanes.append(Lane([c + 620 * d - 9 * n, c + 150 * d - 9 * n], n=10, v=140,
                          stops=[(470 - 8, signal(3.2, 1.0, k * 0.7))], seed=10 + k))
    return Sim(lanes, 4.5)


@beat("4:08.5", "4:12.5", sheet=S4)
def rb_b(ctx, u):
    for a in RB_SP:
        stroke(ctx, [(CX + 140 * math.cos(a), CY + 140 * math.sin(a)), (CX + 700 * math.cos(a), CY + 700 * math.sin(a))],
               seg(u, 0, 0.6), 5, C["main"], glow=6)
    stroke(ctx, arc(140, cx=CX, cy=CY), seg(u, 0, 0.6), 6, C["main"], glow=7)
    circle(ctx, CX, CY, 100, C["pro"], 0.12 * seg(u, 0.3, 0.8))
    circle(ctx, CX, CY, 100, C["pro"], 0.7 * seg(u, 0.3, 0.8), fill=False, width=1.5)
    sim = sim_rb()
    sim.draw(ctx, u, seg(u, 0.1, 0.5))
    jam(ctx, CX, CY, u, 1.7 * seg(u, 0.4, 1.2), 40)
    leader(ctx, CX + 140, CY - 20, 1400, 240, "车流绕圈交织", u, 1.0, size=28, color=C["white"])
    heading(ctx, u, "杜邦环岛（示意）")


pc("4:12.5", "4:24", "方格 + 对角线式 · 优缺点",
   ["斜向出行可以走捷径", "保留方格的规整", "纪念性轴线和景观好"],
   ["多岔路口复杂危险", "产生很多三角形“边角地”", "信号控制效率低"], S4)


@cache
def W_ex4():
    el, cap, wh = washington()
    return xf(el, 530, 430, 330), xf(barcelona(0.035), 1390, 430, 300, rot=-0.75)


@beat("4:24", "4:30", sheet=S4)
def ex4(ctx, u):
    w, b = W_ex4()
    mini_panel(ctx, u, 140, 130, 780, 600, "华盛顿 · 国会山周边（示意）", w, 0.0, 1.4)
    mini_panel(ctx, u, 1000, 130, 780, 600, "巴塞罗那 · 扩展区（示意）", b, 0.3, 1.4)
    nodata(ctx, 530, 820, u, 1.6, "华盛顿")
    nodata(ctx, 1390, 820, u, 1.8, "巴塞罗那")
