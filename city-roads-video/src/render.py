"""Render keyframes or the full film.

python render.py frames 25 46 ...      -> keyframes/kf_XXX.png
python render.py video [--workers 4]   -> out/segments + out/video_noaudio.mp4
"""
import os
import sys
import subprocess
import time
import cairo
from engine import (W, H, FPS, background, frame_border, watermark, corner_label, sheet_label,
                    source_label, subtitle, seg, clamp)
import timeline
import scenes_a  # noqa: F401  (registers beats)
try:
    import scenes_b  # noqa: F401
except ImportError as e:  # pragma: no cover
    if "scenes_b" not in str(e):
        raise

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BEATS = sorted(timeline.BEATS, key=lambda b: b["t0"])


def _flag(v, u):
    if isinstance(v, tuple):
        return seg(u, v[0], v[0] + 0.3) * (1 - seg(u, v[1] - 0.3, v[1]))
    return 1.0 if v else 0.0


def render_frame(t):
    surf = cairo.ImageSurface(cairo.FORMAT_RGB24, W, H)
    ctx = cairo.Context(surf)
    ctx.set_source_surface(background(), 0, 0)
    ctx.paint()
    schem = src = 0.0
    sheet = None
    sheet_a = 0.0
    for b in BEATS:
        if not (b["t0"] <= t < b["t1"]):
            continue
        u = t - b["t0"]
        d = b["t1"] - b["t0"]
        a = seg(u, 0, b["fin"]) * (1 - seg(u, d - b["fout"], d))
        if a <= 0:
            continue
        ctx.save()
        if b["clip"]:
            ctx.rectangle(32, 32, W - 64, 884 - 32)
            ctx.clip()
        ctx.push_group()
        b["fn"](ctx, u)
        ctx.pop_group_to_source()
        ctx.paint_with_alpha(a)
        ctx.restore()
        schem = max(schem, _flag(b["schem"], u) * a)
        src = max(src, _flag(b["src"], u) * a)
        if b["sheet"]:
            sheet, sheet_a = b["sheet"], a
    frame_border(ctx)
    corner_label(ctx, "示意图", schem)
    sheet_label(ctx, sheet, sheet_a)
    source_label(ctx, src)
    for (a0, a1, s) in timeline.SUBS:
        if a0 <= t < a1:
            al = clamp((t - a0) / 0.18) * clamp((a1 - t) / 0.18)
            subtitle(ctx, s, al)
    watermark(ctx)
    end = timeline.DURATION
    if t > end - 1.5:  # global fade to paper at the very end
        ctx.set_source_surface(background(), 0, 0)
        ctx.paint_with_alpha(seg(t, end - 1.5, end))
    return surf


def frames(times):
    os.makedirs(os.path.join(ROOT, "keyframes"), exist_ok=True)
    for t in times:
        t = float(t)
        s = render_frame(t)
        p = os.path.join(ROOT, "keyframes", f"kf_{int(t // 60)}m{t % 60:05.2f}s.png")
        s.write_to_png(p)
        print(p)


def worker(idx, f0, f1, out):
    cmd = ["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "bgra", "-s", f"{W}x{H}",
           "-r", str(FPS), "-i", "-", "-c:v", "libx264", "-preset", "medium", "-crf", "18",
           "-pix_fmt", "yuv420p", "-g", "60", out]
    p = subprocess.Popen(cmd, stdin=subprocess.PIPE)
    t_start = time.time()
    for fi in range(f0, f1):
        s = render_frame(fi / FPS)
        p.stdin.write(bytes(s.get_data()))
        if (fi - f0) % 300 == 0:
            el = time.time() - t_start
            print(f"[w{idx}] {fi - f0}/{f1 - f0} frames  {el:.0f}s", flush=True)
    p.stdin.close()
    p.wait()


def video(workers=4, t0=0.0, t1=None):
    from multiprocessing import Process
    t1 = timeline.DURATION if t1 is None else t1
    segdir = os.path.join(ROOT, "out", "segments")
    os.makedirs(segdir, exist_ok=True)
    F0, F1 = int(round(t0 * FPS)), int(round(t1 * FPS))
    nseg = workers * 6
    bounds = [F0 + (F1 - F0) * i // nseg for i in range(nseg + 1)]
    jobs = [(i, bounds[i], bounds[i + 1], os.path.join(segdir, f"seg_{i:03d}.mp4")) for i in range(nseg)]
    running = []
    while jobs or running:
        while jobs and len(running) < workers:
            j = jobs.pop(0)
            pr = Process(target=worker, args=j)
            pr.start()
            running.append(pr)
        for pr in running[:]:
            if not pr.is_alive():
                running.remove(pr)
        time.sleep(0.5)
    lst = os.path.join(segdir, "list.txt")
    with open(lst, "w") as f:
        for i in range(nseg):
            f.write(f"file 'seg_{i:03d}.mp4'\n")
    out = os.path.join(ROOT, "out", "video_noaudio.mp4")
    subprocess.check_call(["ffmpeg", "-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", lst,
                           "-c", "copy", out])
    print(out)


if __name__ == "__main__":
    if sys.argv[1] == "frames":
        frames(sys.argv[2:])
    elif sys.argv[1] == "video":
        w = int(sys.argv[sys.argv.index("--workers") + 1]) if "--workers" in sys.argv else 4
        a = float(sys.argv[sys.argv.index("--from") + 1]) if "--from" in sys.argv else 0.0
        b = float(sys.argv[sys.argv.index("--to") + 1]) if "--to" in sys.argv else None
        video(w, a, b)
