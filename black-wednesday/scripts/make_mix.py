"""Build the 4-minute soundtrack around SLOW MOTION (CASTLE. Remix) + per-frame audio features.

Usage:  python3 scripts/make_mix.py <song file> [public/soundtrack.wav]

Song analysis (see README): 104 BPM, downbeats at 0.033 + n * 2.3077 s.
  0.03  intro          18.50  beat in        55.42  breakdown (no bass)
  73.88 groove         110.80 break 2        129.26 one silent bar
  131.57 MAIN DROP     168.50 outro          186.98 end
Arrangement (video time V):
  V = s + 13.429 for s in [0, 168.495)  -> main drop lands at V = 145.000
  repeat s in [131.571, 150.033) at V = 181.924  (8 more bars of drop)
  outro s in [168.495, end) at V = 200.386, low-passed into rain + clock.
Writes public/soundtrack.wav and src/audio-features.ts (bass/kick/high + 32-band spectrum per frame).
"""
import base64
import os
import subprocess
import sys

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt, fftconvolve

SR = 44100
DUR = 240.0
N = int(SR * DUR)
FPS = 30
rng = np.random.default_rng(1992)

BPM = 104.0
BEAT = 60.0 / BPM
OFFSET = 145.0 - 131.571  # song time -> video time
BAR0 = 0.033 + OFFSET  # first downbeat in video time (13.462)


def bar(n):
    return BAR0 + n * 4 * BEAT


ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
song_path = sys.argv[1]
out_path = sys.argv[2] if len(sys.argv) > 2 else os.path.join(ROOT, "public/soundtrack.wav")

# ---------------- load song ----------------
raw = subprocess.run(
    ["ffmpeg", "-v", "error", "-i", song_path, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"],
    check=True,
    capture_output=True,
).stdout
song = np.frombuffer(raw, np.float32).reshape(-1, 2).copy()
SONG_LEN = len(song) / SR


def bp(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo, hi], "band", fs=SR, output="sos"), x, axis=0)


def lp(x, fc, order=2):
    return sosfilt(butter(order, fc, "low", fs=SR, output="sos"), x, axis=0)


def hp(x, fc, order=2):
    return sosfilt(butter(order, fc, "high", fs=SR, output="sos"), x, axis=0)


def tt(d):
    return np.arange(int(d * SR)) / SR


def noise(d):
    return rng.standard_normal(int(d * SR))


# ---------------- arrange the song ----------------
music = np.zeros((N, 2), np.float32)
XF = int(0.012 * SR)


def place(s0, s1, v0):
    a, b = int(s0 * SR), int(min(s1, SONG_LEN) * SR)
    seg = song[a:b].copy()
    seg[:XF] *= np.linspace(0, 1, XF)[:, None]
    seg[-XF:] *= np.linspace(1, 0, XF)[:, None]
    i = int(v0 * SR)
    seg = seg[: N - i]
    music[i : i + len(seg)] += seg


place(0.0, 168.495, OFFSET)
place(131.571, 150.033, 168.495 + OFFSET)
OUTRO_V = 168.495 + OFFSET + (150.033 - 131.571)
place(168.495, SONG_LEN, OUTRO_V)

ts = np.arange(N) / SR


def db(x):
    return 10 ** (x / 20)


# fade the intro in under the cold open: -28 dB -> -12 dB (18 s) -> 0 dB (25 s)
g = np.ones(N, np.float32)
g[ts < 25] = np.interp(ts[ts < 25], [OFFSET, 18.0, 25.0], [db(-28), db(-12), 1.0])
music *= g[:, None]


def mute(v0, v1, fade=0.01):
    m = np.ones(N, np.float32)
    a, b = int(v0 * SR), int(v1 * SR)
    f = int(fade * SR)
    m[a:b] = 0
    m[a - f : a] = np.linspace(1, 0, f)
    m[b : b + f] = np.linspace(0, 1, f)
    music[:] *= m[:, None]


JUGULAR = bar(39)  # 103.46
FIFTEEN = bar(71)  # 177.31
mute(JUGULAR - BEAT, JUGULAR)
mute(FIFTEEN - BEAT, FIFTEEN)

# tape stop over the last two beats of the drop
a0, a1 = int((OUTRO_V - 2 * BEAT) * SR), int(OUTRO_V * SR)
speed = np.linspace(1, 0, a1 - a0) ** 1.4
pos = a0 + np.cumsum(speed)
for ch in range(2):
    music[a0:a1, ch] = np.interp(pos, np.arange(N), music[:, ch])

# outro: low-pass sweep + long reverb + fade
o0 = int(OUTRO_V * SR)
seg = music[o0:].copy()
lp1 = lp(seg, 1800, 4)
lp2 = lp(seg, 380, 4)
tseg = ts[o0:]
m1 = np.clip((tseg - OUTRO_V) / 3, 0, 1)[:, None]
m2 = np.clip((tseg - OUTRO_V - 3) / 3, 0, 1)[:, None]
seg = seg * (1 - m1) + lp1 * m1
seg = seg * (1 - m2) + lp2 * m2
music[o0:] = seg * np.clip((226 - tseg) / 9, 0, 1)[:, None]
ir_t = tt(4.0)
ir = rng.standard_normal(len(ir_t)) * np.exp(-ir_t * 1.3)
ir = lp(ir, 4000)
ir /= np.sqrt((ir**2).sum())
wet = np.stack([fftconvolve(music[:, c], ir)[:N] for c in range(2)], 1).astype(np.float32)
wmix = np.full(N, 0.06, np.float32)
wmix[o0:] = np.clip((ts[o0:] - OUTRO_V) / 4, 0, 1) * 0.7
music = music + wet * wmix[:, None]

# ---------------- SFX ----------------
sfx = np.zeros((N, 2), np.float32)


def add(start, sig, gain=1.0, pan=0.0):
    i = int(start * SR)
    if i >= N or len(sig) == 0:
        return
    sig = sig[: N - i] * gain
    l = np.cos((pan + 1) * np.pi / 4) * 1.414
    r = np.sin((pan + 1) * np.pi / 4) * 1.414
    sfx[i : i + len(sig), 0] += sig * l
    sfx[i : i + len(sig), 1] += sig * r


def kick(heavy=1.0):
    t = tt(0.45)
    f = 45 + 110 * np.exp(-t * 28)
    s = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * (7 / heavy))
    return np.tanh(s * (1.5 + heavy))


def snare():
    t = tt(0.25)
    return 0.7 * hp(noise(0.25), 1200) * np.exp(-t * 18) + 0.5 * np.sin(2 * np.pi * 190 * t) * np.exp(-t * 30)


def boom(d=3.0, f0=60):
    t = tt(d)
    f = f0 * (0.6 + 0.4 * np.exp(-t * 3))
    s = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 1.6)
    s += lp(noise(d), 200) * np.exp(-t * 3) * 0.6
    return np.tanh(s * 2)


def glass(d=1.6):
    t = tt(d)
    s = hp(noise(d), 2500) * np.exp(-t * 4)
    for _ in range(18):
        f = rng.uniform(2500, 9000)
        st = rng.uniform(0, 0.4)
        s += np.sin(2 * np.pi * f * t) * np.exp(-np.maximum(t - st, 0) * rng.uniform(6, 14)) * (t > st) * 0.25
    return s * 0.8


def click(d=0.012, fc=3000):
    t = tt(d)
    return bp(noise(d), fc * 0.6, min(fc * 1.6, 20000)) * np.exp(-t * 400)


def beep(f=1800, d=0.09):
    t = tt(d)
    return np.sin(2 * np.pi * f * t) * np.minimum(t / 0.003, 1) * np.minimum((d - t) / 0.01, 1)


def heartbeat():
    t = tt(0.5)
    lub = np.sin(2 * np.pi * 48 * t) * np.exp(-t * 18)
    t2 = np.maximum(t - 0.22, 0)
    dub = np.sin(2 * np.pi * 42 * t2) * np.exp(-t2 * 22) * (t > 0.22) * 0.75
    return lp(lub + dub, 150) * 3


def phone_ring():
    t = tt(1.0)
    gate = ((t < 0.4) | ((t > 0.6) & (t < 1.0))).astype(float)
    s = (np.sin(2 * np.pi * 400 * t) + np.sin(2 * np.pi * 450 * t)) * gate
    s *= 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 20 * t))
    return bp(s, 300, 3000)


def shutter():
    t = tt(0.09)
    a = bp(noise(0.09), 1500, 9000) * np.exp(-t * 120)
    t2 = np.maximum(t - 0.045, 0)
    b = bp(noise(0.09), 1000, 6000) * np.exp(-t2 * 150) * (t > 0.045)
    return a + 0.8 * b


def tick(f=2600):
    t = tt(0.03)
    return (np.sin(2 * np.pi * f * t) + 0.5 * bp(noise(0.03), 2000, 8000)) * np.exp(-t * 250)


def reverse_swell(d=1.0):
    t = tt(d)
    c = hp(noise(d), 4000) * np.exp(-t * 2.2)
    return c[::-1] * np.linspace(0, 1, len(t)) ** 2


def whoosh(d=0.6):
    t = tt(d)
    n = noise(d)
    out = np.zeros_like(n)
    for i in range(8):
        a, b = int(i * len(n) / 8), int((i + 1) * len(n) / 8)
        lo = 400 * (1.6**i)
        out[a:b] = bp(n[a:b], lo, min(lo * 2.5, 19000))
    return out * np.sin(np.pi * t / d) ** 2


# cold open 0-25
t25 = tt(25)
drone = np.sin(2 * np.pi * 36.71 * t25) + 0.6 * np.sin(2 * np.pi * 55 * t25)
drone *= (0.7 + 0.3 * np.sin(2 * np.pi * 0.13 * t25)) * np.clip(t25 / 10, 0.15, 1) * np.clip((25 - t25) / 8, 0, 1)
add(0, drone, 0.2)
st15 = tt(15)
static = bp(noise(15), 900, 4200) * (0.5 + 0.5 * (lp(noise(15), 3) > 0)) * np.clip((15 - st15) / 3, 0, 1)
add(0, static, 0.03, -0.3)
crowd = lp(np.cumsum(noise(17)) * 0.02, 700)
crowd = crowd / (np.abs(crowd).max() + 1e-9) * np.clip(tt(17) / 1.5, 0, 1) * np.clip((17 - tt(17)) / 4, 0, 1)
add(0, crowd, 0.1, 0.2)
for st, pan in [(0.6, -0.6), (2.1, 0.5), (3.4, -0.2), (5.2, 0.7), (7.9, -0.7), (10.3, 0.4)]:
    add(st, phone_ring(), 0.03, pan)
for i in range(10):
    add(0.55 + i * 0.174, click(0.02, 2500), 0.35)
hb = bar(-3)
while hb < bar(3) - 0.01:
    add(hb, heartbeat(), 0.55)
    hb += 2 * BEAT if hb < bar(0) - 0.01 else BEAT
for d in (0.0, 0.15, 0.3):
    add(bar(1) + d, shutter(), 0.3)
for i in range(16):
    add(18.27 + i * 0.04, click(0.01, 4000), 0.22)
add(bar(3), boom(4.0), 0.6)
add(bar(3) - 1.0, reverse_swell(1.0), 0.12)

# act changes: reverse swell + whoosh into the big section boundaries
for b in [8, 24, 32, 48]:
    add(bar(b) - 1.0, reverse_swell(1.0), 0.09)
    add(bar(b) - 0.3, whoosh(0.6), 0.08)
# whoosh on every other cut
for b in [5, 6, 12, 16, 20, 28, 37, 52, 55, 61, 65, 68, 73, 77]:
    add(bar(b) - 0.25, whoosh(0.5), 0.05)

# beat-locked data cutaways (src/data.ts INSERT_BARS): whoosh in, terminal click + blip on entry
INSERT_BARS = [2, 5, 7, 10, 13, 16, 18, 20, 22, 26, 28, 30, 32, 34, 38, 42, 44, 46, 49, 52, 54, 64, 67, 74, 80, 85, 87, 93]
for n in INSERT_BARS:
    s0 = bar(n) - 2 * BEAT
    add(s0 - 0.2, whoosh(0.4), 0.06)
    add(s0, click(0.02, 3200), 0.32)
    add(s0, beep(2400, 0.04), 0.05)
    add(s0 + BEAT, click(0.015, 2200), 0.2)

add(bar(6), click(0.03, 1500), 0.6)  # lock closes
for i, b in enumerate([8, 9, 10]):
    add(bar(b), beep(1600 + i * 200), 0.14)
add(bar(11), beep(2400, 0.2), 0.18)
add(bar(11), boom(2.5, 45), 0.25)
add(bar(14), boom(2.0, 70), 0.15)
for i in range(8):
    add(bar(22) + i * BEAT, tick(), 0.25)
for i in range(6):
    add(bar(25) + i * 0.08, click(0.015, 3000), 0.22)
    add(bar(26) + i * 0.08, click(0.015, 3000), 0.22)
add(bar(32), boom(1.8, 70), 0.35)
coin = np.sin(2 * np.pi * 2600 * tt(5)) * (0.6 + 0.4 * np.sin(2 * np.pi * 6 * tt(5))) * np.exp(-tt(5) * 0.6)
add(bar(34), coin, 0.04)
add(bar(37), hp(noise(0.25), 3000) * np.exp(-tt(0.25) * 12), 0.25)
add(JUGULAR, kick(1.6), 0.8)
add(JUGULAR, snare(), 0.35)
add(JUGULAR, boom(2.0, 50), 0.4)
for i in range(30):
    add(bar(40) + 0.35 + i * 0.06, click(0.01, 4000), 0.18)
fuse = bp(noise(4.6), 3000, 9000) * (0.6 + 0.4 * lp(noise(4.6), 20)) * np.clip(tt(4.6) / 0.3, 0, 1)
add(bar(46), fuse, 0.07, 0.3)

# act III
bt = bar(55)
while bt < bar(57) - 0.25:
    add(bt, beep(3000, 0.06), 0.12)
    bt += max(0.07, 0.45 * (bar(57) - 0.25 - bt) / 4.6)
for i in range(4):  # heartbeat in the silent bar
    add(bar(56) + i * BEAT, heartbeat(), 0.5)
add(145.0, boom(3.5, 55), 0.75)
add(145.0, glass(1.8), 0.45)
for k in [2, 4, 7, 10]:
    add(145.0 + k * BEAT, click(0.06, 600) * 4, 0.22)
add(bar(62), boom(1.5, 70), 0.55)
add(bar(63), boom(2.0, 55), 0.7)
add(bar(63), glass(0.8), 0.25)
for i in range(8):
    add(bar(65) + i * BEAT, hp(noise(0.3), 1500) * np.exp(-tt(0.3) * 10), 0.1, rng.uniform(-0.6, 0.6))
add(FIFTEEN, boom(3.0, 45), 0.9)
st4 = tt(4)
siren = np.sin(2 * np.pi * np.cumsum(700 + 250 * np.sin(2 * np.pi * 0.8 * st4)) / SR) * np.clip((4 - st4) / 1, 0, 1)
add(FIFTEEN + 0.2, siren, 0.04)
for i in range(4):
    add(bar(74) + i * BEAT, click(0.02, 1800), 0.5)
SHATTER = bar(78)
add(SHATTER, glass(2.5), 0.7)
add(SHATTER, boom(3.0, 50), 0.6)
glitch = bp(noise(2), 200, 8000) * (lp(noise(2), 30) > 0.5)
add(SHATTER + 0.3, glitch, 0.08)

# epilogue
for i in range(14):
    add(OUTRO_V + 0.4 + rng.uniform(0, 4.5), shutter(), 0.25, rng.uniform(-0.7, 0.7))
add(bar(84), click(0.05, 1200) * 3, 0.5)
add(bar(84), glass(0.5), 0.15)
bt5 = tt(5)
bell = sum(np.sin(2 * np.pi * f0 * bt5) * np.exp(-bt5 * d0) for f0, d0 in [(196, 0.8), (392.5, 1.2), (589, 1.8), (790, 2.4)])
add(bar(86), bell, 0.08)
for i in range(16):
    add(bar(89) + 1.85 + i * 0.04, click(0.01, 4000), 0.15)
rain = hp(noise(15), 800) * 0.5 + lp(noise(15), 1500) * 0.5
drops = (rng.random(len(rain)) > 0.9995).astype(float)
rain += hp(drops, 2000) * 6
rain *= np.clip(tt(15) / 4, 0, 1) * np.clip((15 - tt(15)) / 1.2, 0, 1)
add(225, rain, 0.06)
k = 0
tk = bar(93)
while tk < 239.3:
    add(tk, tick(2200 if k % 2 == 0 else 1700), 0.2)
    tk += 2 * BEAT
    k += 1

# ---------------- master ----------------
mix = music * 0.92 + sfx * 0.8
mix = np.tanh(mix * 1.05)
mix /= np.abs(mix).max() / 0.92
mix[-int(0.3 * SR) :] *= np.linspace(1, 0, int(0.3 * SR))[:, None]
wavfile.write(out_path, SR, (mix * 32767).astype(np.int16))
print("wrote", out_path)

# ---------------- per-frame features ----------------
mono = mix.mean(1)
hop = SR // FPS
nfr = int(DUR * FPS)
win = 4096
pad = np.concatenate([np.zeros(win // 2), mono, np.zeros(win)])
freqs = np.fft.rfftfreq(win, 1 / SR)
edges = np.geomspace(40, 16000, 33)
window = np.hanning(win)
bass = np.zeros(nfr)
high = np.zeros(nfr)
spec = np.zeros((nfr, 32))
for i in range(nfr):
    fr = pad[i * hop : i * hop + win] * window
    mag = np.abs(np.fft.rfft(fr))
    bass[i] = mag[(freqs > 30) & (freqs < 140)].sum()
    high[i] = mag[freqs > 4000].sum()
    for b in range(32):
        m = (freqs >= edges[b]) & (freqs < edges[b + 1])
        spec[i, b] = mag[m].mean() if m.any() else 0


def norm(x, pct=98):
    return np.clip(x / (np.percentile(x, pct) + 1e-9), 0, 1)


bass_n = norm(bass)
high_n = norm(high)
kick = np.clip(np.diff(bass_n, prepend=0) * 3, 0, 1)
# fast-attack / medium-release envelope for visuals
env = np.zeros(nfr)
for i in range(nfr):
    prev = env[i - 1] if i else 0
    env[i] = max(bass_n[i], prev * 0.82)
sdb = 20 * np.log10(spec + 1e-6)
sdb = np.clip((sdb - np.percentile(sdb, 20)) / (np.percentile(sdb, 99.5) - np.percentile(sdb, 20)), 0, 1)
packed = np.concatenate(
    [np.stack([env, kick, high_n], 1), sdb], 1
)  # 35 values per frame
b64 = base64.b64encode((packed * 255).round().astype(np.uint8).tobytes()).decode()
with open(os.path.join(ROOT, "src/audio-features.ts"), "w") as f:
    f.write("// Generated by scripts/make_mix.py: per frame [bass env, kick, high, 32 spectrum bands], uint8\n")
    f.write(f"export const FEATURE_STRIDE = 35;\nexport const FEATURES_B64 =\n  \"{b64}\";\n")
print("features", packed.shape)
