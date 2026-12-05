"""Generate the original soundtrack + SFX for the Black Wednesday video.

120 BPM (beat = 0.5 s, bar = 2 s). The drop lands exactly at 145.0 s.
Output: public/soundtrack.wav (44.1 kHz, stereo, 16-bit).
"""
import sys
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt, fftconvolve

SR = 44100
DUR = 240.0
N = int(SR * DUR)
rng = np.random.default_rng(1992)

music = np.zeros((N, 2), np.float32)
sfx = np.zeros((N, 2), np.float32)


def add(bus, start, sig, gain=1.0, pan=0.0):
    i = int(start * SR)
    if i >= N or len(sig) == 0:
        return
    sig = sig[: N - i] * gain
    l = np.cos((pan + 1) * np.pi / 4)
    r = np.sin((pan + 1) * np.pi / 4)
    bus[i : i + len(sig), 0] += sig * l * 1.414
    bus[i : i + len(sig), 1] += sig * r * 1.414


def tt(d):
    return np.arange(int(d * SR)) / SR


def bp(x, lo, hi, order=2):
    return sosfilt(butter(order, [lo, hi], "band", fs=SR, output="sos"), x)


def lp(x, fc, order=2):
    return sosfilt(butter(order, fc, "low", fs=SR, output="sos"), x)


def hp(x, fc, order=2):
    return sosfilt(butter(order, fc, "high", fs=SR, output="sos"), x)


def noise(d):
    return rng.standard_normal(int(d * SR))


def env_ad(n, a, d_total):
    t = np.arange(n) / SR
    e = np.minimum(t / max(a, 1e-4), 1.0)
    e *= np.clip(1 - (t - (d_total - 0.05)) / 0.05, 0, 1)
    return e


# ---------- instruments ----------
def kick(heavy=1.0):
    t = tt(0.45)
    f = 45 + 110 * np.exp(-t * 28)
    ph = 2 * np.pi * np.cumsum(f) / SR
    s = np.sin(ph) * np.exp(-t * (7 / heavy))
    s += 0.3 * noise(0.45) * np.exp(-t * 120)
    return np.tanh(s * (1.5 + heavy))


def snare():
    t = tt(0.25)
    n = hp(noise(0.25), 1200) * np.exp(-t * 18)
    b = np.sin(2 * np.pi * 190 * t) * np.exp(-t * 30)
    return 0.7 * n + 0.5 * b


def hat(d=0.05):
    t = tt(d)
    return hp(noise(d), 7000) * np.exp(-t * 90)


def saw(f, t, harm=8, detune=0.0):
    s = np.zeros_like(t)
    for k in range(1, harm + 1):
        s += np.sin(2 * np.pi * f * (1 + detune) * k * t) / k
    return s


def pad(freqs, d, cutoff=1400, attack=0.8):
    t = tt(d)
    s = np.zeros_like(t)
    for f in freqs:
        s += saw(f, t, 6, -0.004) + saw(f, t, 6, 0.004)
    s = lp(s, cutoff) / (len(freqs) * 3)
    e = np.minimum(t / attack, 1) * np.minimum((d - t) / 0.6, 1)
    return s * e


def bass_note(f, d, cutoff=300, drive=1.5):
    t = tt(d)
    s = np.sin(2 * np.pi * f * t) + 0.5 * lp(saw(f, t, 10), cutoff)
    e = np.minimum(t / 0.005, 1) * np.exp(-t * 2.5) * np.minimum((d - t) / 0.02, 1)
    return np.tanh(s * drive) * e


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
    t2 = np.maximum(t - 0.24, 0)
    dub = np.sin(2 * np.pi * 42 * t2) * np.exp(-t2 * 22) * (t > 0.24) * 0.75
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


# ---------- harmony ----------
CHORDS = [  # D minor: i - VI - III - VII
    ([146.83, 174.61, 220.00], 73.42),
    ([116.54, 146.83, 174.61], 58.27),
    ([174.61, 220.00, 261.63], 87.31),
    ([130.81, 164.81, 196.00], 65.41),
]

# ===== A) Cold open 0-25 =====
t = tt(25)
drone = (np.sin(2 * np.pi * 36.71 * t) + 0.6 * np.sin(2 * np.pi * 55 * t) + 0.3 * np.sin(2 * np.pi * 73.42 * t))
drone *= (0.7 + 0.3 * np.sin(2 * np.pi * 0.13 * t)) * np.clip(t / 15, 0.15, 1) * np.clip((25 - t) / 4, 0, 1)
add(sfx, 0, drone, 0.22)
static = bp(noise(15), 900, 4200) * (0.5 + 0.5 * (lp(noise(15), 3) > 0))
static *= np.clip((15 - tt(15)) / 3, 0, 1)
add(sfx, 0, static, 0.035, -0.3)
crowd = lp(np.cumsum(noise(17)) * 0.02, 700)
crowd = crowd / (np.abs(crowd).max() + 1e-9) * np.clip(tt(17) / 1.5, 0, 1) * np.clip((17 - tt(17)) / 3, 0, 1)
add(sfx, 0, crowd, 0.12, 0.2)
for st, pan in [(0.6, -0.6), (2.1, 0.5), (3.4, -0.2), (5.2, 0.7), (7.9, -0.7), (10.3, 0.4), (12.6, -0.4)]:
    add(sfx, st, phone_ring(), 0.035, pan)
for i in range(10):  # typewriter for the date
    add(sfx, 0.5 + i * 0.16, click(0.02, 2500), 0.35)
hb_t = 6.0
while hb_t < 17.0:
    add(sfx, hb_t, heartbeat(), 0.5)
    hb_t += 1.0 if hb_t < 12 else 0.75
add(sfx, 12.9, shutter(), 0.3)
add(sfx, 13.05, shutter(), 0.25)
add(sfx, 13.2, shutter(), 0.3)
for i in range(16):  # money counter in S04
    add(sfx, 18.3 + i * 0.05, click(0.01, 4000), 0.25)
add(sfx, 21.5, boom(4.0), 0.55)
add(music, 18, pad(CHORDS[0][0], 7.5, 1000, 4.0), 0.35)
air = bp(noise(7), 2000, 6000) * np.clip(tt(7) / 5, 0, 1) * np.clip((7 - tt(7)) / 1, 0, 1)
add(music, 18, air, 0.02)

# ===== B) Verse + instrumental loop 25-125 =====
for k in range(25):
    st = 25 + k * 4
    if st >= 125:
        break
    freqs, root = CHORDS[k % 4]
    add(music, st, pad(freqs, 4.4, 1100 if st < 75 else 1500, 0.6), 0.32)
def clap():
    t = tt(0.3)
    s = np.zeros_like(t)
    for d in (0.0, 0.012, 0.024):
        td = np.maximum(t - d, 0)
        s += bp(noise(0.3), 900, 5000) * np.exp(-td * 40) * (t >= d)
    return s * 0.6 + bp(noise(0.3), 900, 4000) * np.exp(-t * 9) * 0.3


def crash(d=2.2):
    t = tt(d)
    return hp(noise(d), 4000) * np.exp(-t * 2.2)


def reverse_swell(d=1.0):
    return crash(d)[::-1] * np.linspace(0, 1, int(d * SR)) ** 2


for b in range(0, 200):
    st = 25 + b * 0.5
    if st >= 125:
        break
    if st >= 123:  # drop the kick out for the last bar into the build
        continue
    if b % 2 == 0 or st >= 53:
        add(music, st, kick(0.7), 0.26 if st < 53 else (0.32 if st < 75 else 0.38))
    if st >= 53 and b % 2 == 1:
        add(music, st, clap(), 0.16 if st < 75 else 0.22)
    if st >= 35:
        add(music, st + 0.25, hat(), 0.06)
    if st >= 75:
        add(music, st + 0.125, hat(0.03), 0.03)
        add(music, st + 0.375, hat(0.03), 0.03)
    if 75 <= st < 115 and b % 2 == 1:
        add(music, st + 0.25, hat(0.18), 0.05)
# crash + sub on every cut that lands on the grid, reverse swell into act changes
for c in [25, 35, 45, 53, 63, 75, 85, 95, 105, 113, 125, 133, 139, 153, 161, 169, 177, 189, 201, 211, 221, 231]:
    add(sfx, c, crash(), 0.07 if c < 201 else 0.04)
    add(sfx, c, boom(0.8, 60), 0.12)
for c in [25, 53, 75, 113, 201]:
    add(sfx, c - 1.0, reverse_swell(1.0), 0.1)
# synth pulse (8ths), more present in the loop section 75-115
for b in range(0, 400):
    st = 25 + b * 0.25
    if st >= 125:
        break
    root = CHORDS[int((st - 25) // 4) % 4][1]
    g = 0.06 if st < 75 else (0.13 if st < 115 else 0.1)
    add(music, st, bass_note(root * 2, 0.22, 600 if st >= 75 else 350, 1.2), g)
# SFX in acts 1-2
add(sfx, 28.0, click(0.03, 1500), 0.6)  # lock closes
add(sfx, 28.03, beep(900, 0.05), 0.1)
for i, st in enumerate([35.5, 38.0, 39.0]):
    add(sfx, st, beep(1600 + i * 200), 0.15)
add(sfx, 41.0, beep(2400, 0.2), 0.2)
add(sfx, 41.0, boom(2.5, 45), 0.25)
add(sfx, 50.0, boom(2.0, 70), 0.15)  # reunification
for i in range(12):  # countdown ticks S09
    add(sfx, 69.0 + i * 0.5, tick(), 0.25)
add(sfx, 75.0, boom(2.5, 50), 0.3)
for i in range(6):  # keyboard on name cards S10
    add(sfx, 78.0 + i * 0.08, click(0.015, 3000), 0.25)
    add(sfx, 80.5 + i * 0.08, click(0.015, 3000), 0.25)
add(sfx, 96.0, boom(1.8, 70), 0.35)  # scale slams
coin = np.sin(2 * np.pi * 2600 * tt(5)) * (0.6 + 0.4 * np.sin(2 * np.pi * 6 * tt(5))) * np.exp(-tt(5) * 0.6)
add(sfx, 99.0, coin, 0.05)
add(sfx, 107.0, hp(noise(0.25), 3000) * np.exp(-tt(0.25) * 12), 0.25)  # scratch through $1.5B
# silence then dry hit on "GO FOR THE JUGULAR" at 110.5
gap = (int(110.4 * SR), int(111.0 * SR))
music[gap[0] : gap[1]] *= 0.0
add(sfx, 111.0, kick(1.6), 0.8)
add(sfx, 111.0, snare(), 0.4)
for i in range(20):
    add(sfx, 114.0 + i * 0.04, click(0.01, 4000), 0.2)
fuse = bp(noise(4), 3000, 9000) * (0.6 + 0.4 * lp(noise(4), 20)) * np.clip(tt(4) / 0.3, 0, 1)
add(sfx, 121.0, fuse, 0.08, 0.3)

# ===== C) Build-up 125-145 =====
for k in range(5):
    st = 125 + k * 4
    add(music, st, pad(CHORDS[k % 4][0], 4.2, 1500 + k * 600, 0.3), 0.3)
sub_t = 125.0
while sub_t < 144.5:
    if sub_t < 133:
        step = 0.25
    elif sub_t < 139:
        step = 0.125
    elif sub_t < 142.5:
        step = 0.0625
    else:
        step = 0.03125
    g = 0.12 + 0.35 * (sub_t - 125) / 19.5
    add(music, sub_t, snare(), g)
    sub_t += step
for b in range(int((144.5 - 125) / 0.5)):
    add(music, 125 + b * 0.5, kick(0.8), 0.3)
rd = 19.5
rt = tt(rd)
f = 110 * (16 ** (rt / rd))
riser = np.sin(2 * np.pi * np.cumsum(f) / SR) * (rt / rd) ** 2
nz = noise(rd)
riser_noise = np.zeros_like(nz)
for i in range(10):  # stepped sweeping band-pass
    a, b_ = int(i * len(nz) / 10), int((i + 1) * len(nz) / 10)
    lo = 300 * (1.5 ** i)
    riser_noise[a:b_] = bp(nz[a:b_], lo, min(lo * 3, 19000))
riser_noise *= (rt / rd) ** 2
add(music, 125, riser, 0.18)
add(music, 125, riser_noise, 0.12)
bt = 139.0
while bt < 144.5:  # alarm beeps accelerating near 2.778
    add(sfx, bt, beep(3000, 0.06), 0.12)
    bt += max(0.06, 0.4 * (144.5 - bt) / 5.5)
for i in range(3):  # digits snapping
    add(sfx, 141.0 + i * 1.2, click(0.02, 2500), 0.4)
music[int(144.5 * SR) : int(145.0 * SR)] = 0
sfx[int(144.5 * SR) : int(145.0 * SR)] *= 0.05

# ===== D) Drop 145-200 =====
DROP_END = 199.5
for b in range(int((DROP_END - 145) / 0.5)):
    st = 145 + b * 0.5
    bar = int((st - 145) // 2)
    freqs, root = CHORDS[bar % 4]
    if 172.5 <= st < 173.0:
        continue  # one-beat silence before 15%
    add(music, st, kick(1.4), 0.75)
    if b % 2 == 1:
        add(music, st, snare(), 0.45)
    for h in range(2):
        add(music, st + 0.125 + h * 0.25, hat(0.04), 0.07)
    add(music, st, bass_note(root, 0.48, 500, 2.5), 0.45)
    add(music, st + 0.25, pad(freqs, 0.22, 3000, 0.005) * 2.0, 0.22)
music[int(172.5 * SR) : int(173.0 * SR)] *= 0.0
# impacts aligned with visuals
add(sfx, 145.0, boom(3.5, 55), 0.8)
add(sfx, 145.0, glass(1.8), 0.5)
for st in [146.0, 147.0, 148.5, 150.0]:
    add(sfx, st, click(0.06, 600) * 4, 0.25)  # phone slams
add(sfx, 155.0, boom(1.5, 70), 0.6)  # 10%
add(sfx, 157.0, boom(2.0, 55), 0.75)  # 12%
add(sfx, 157.0, glass(0.8), 0.25)
for i in range(8):  # ripping paper / SELL flood
    add(sfx, 161.5 + i * 0.5, hp(noise(0.3), 1500) * np.exp(-tt(0.3) * 10), 0.12, rng.uniform(-0.6, 0.6))
add(sfx, 173.0, boom(3.0, 45), 0.9)  # 15%
siren_t = tt(4)
siren = np.sin(2 * np.pi * np.cumsum(700 + 250 * np.sin(2 * np.pi * 0.8 * siren_t)) / SR) * np.clip((4 - siren_t) / 1, 0, 1)
add(sfx, 173.2, siren, 0.05)
for i in range(4):  # empty-gun clicks S22
    add(sfx, 184.0 + i * 0.5, click(0.02, 1800), 0.5)
add(sfx, 197.0, glass(2.5), 0.7)
add(sfx, 197.0, boom(3.0, 50), 0.6)
glitch = bp(noise(2), 200, 8000) * (lp(noise(2), 30) > 0.5)
add(sfx, 197.3, glitch, 0.1)

# tape stop on music 198.5-200
a0, a1 = int(199.5 * SR), int(201.0 * SR)
seg_len = a1 - a0
speed = np.linspace(1, 0, seg_len) ** 1.5
pos = a0 + np.cumsum(speed)
for ch in range(2):
    music[a0:a1, ch] = np.interp(pos, np.arange(N), music[:, ch])

# ===== E) Outro 200-230 (low-pass + reverb) =====
for k in range(7):
    st = 201 + k * 4
    freqs, root = CHORDS[k % 4]
    add(music, st, pad(freqs, 4.4, 2500, 0.4), 0.33)
    for b in range(8):
        add(music, st + b * 0.5, bass_note(root, 0.45, 400, 1.5), 0.25)
        if b % 2 == 0:
            add(music, st + b * 0.5, kick(0.8), 0.3)
for i in range(14):
    add(sfx, 201.4 + rng.uniform(0, 4.5), shutter(), 0.25, rng.uniform(-0.7, 0.7))
add(sfx, 208.0, click(0.05, 1200) * 3, 0.5)  # lock snaps
add(sfx, 208.0, glass(0.5), 0.15)
bell_t = tt(5)
bell = sum(np.sin(2 * np.pi * f0 * bell_t) * np.exp(-bell_t * d0) for f0, d0 in [(196, 0.8), (392.5, 1.2), (589, 1.8), (790, 2.4)])
add(sfx, 214.0, bell, 0.08)
for i in range(16):
    add(sfx, 223.0 + i * 0.04, click(0.01, 4000), 0.15)

# low-pass crossfade for the outro region of the music bus
o0 = int(201.0 * SR)
seg = music[o0:].copy()
lp1 = np.stack([lp(seg[:, c], 1800, 4) for c in range(2)], 1)
lp2 = np.stack([lp(seg[:, c], 380, 4) for c in range(2)], 1)
ts = np.arange(len(seg)) / SR + 201.0
m1 = np.clip((ts - 201) / 3, 0, 1)[:, None]
m2 = np.clip((ts - 204) / 3, 0, 1)[:, None]
filtered = seg * (1 - m1) + lp1 * m1
filtered = filtered * (1 - m2) + lp2 * m2
fade = np.clip((229 - ts) / 10, 0, 1)[:, None]
music[o0:] = filtered * fade

# reverb (synthetic IR), heavier on the outro
ir_t = tt(3.5)
ir = rng.standard_normal(len(ir_t)) * np.exp(-ir_t * 1.6)
ir = lp(ir, 5000)
ir /= np.sqrt((ir ** 2).sum())
wet = np.stack([fftconvolve(music[:, c], ir)[:N] for c in range(2)], 1).astype(np.float32)
wmix = np.full(N, 0.18, np.float32)
wmix[int(201 * SR) :] = 0.55
music = music + wet * wmix[:, None]

# ===== F) Rain + clock 226-240 =====
rain = hp(noise(13), 800) * 0.5 + lp(noise(13), 1500) * 0.5
drops = (rng.random(len(rain)) > 0.9995).astype(float)
rain += hp(drops, 2000) * 6
rain *= np.clip(tt(13) / 4, 0, 1) * np.clip((13 - tt(13)) / 1.2, 0, 1)
add(sfx, 227, rain, 0.06)
for i in range(8):
    add(sfx, 231.5 + i, tick(2200 if i % 2 == 0 else 1700), 0.2)

# ===== master =====
mix = music * 0.85 + sfx
mix = np.tanh(mix * 1.1)
mix /= np.abs(mix).max() / 0.89
mix[-int(0.3 * SR) :] *= np.linspace(1, 0, int(0.3 * SR))[:, None]
out = sys.argv[1] if len(sys.argv) > 1 else "public/soundtrack.wav"
wavfile.write(out, SR, (mix * 32767).astype(np.int16))
print("wrote", out, mix.shape[0] / SR, "s")
