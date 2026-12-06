"""Procedurally generated ambient / lo-fi background music + soft transition chimes.
Everything is synthesised here, so the track is original and copyright-free."""
import os
import numpy as np
from scipy.signal import butter, sosfilt
from scipy.io import wavfile
import timeline

SR = 44100
DUR = timeline.DURATION
N = int(DUR * SR)
BPM = 72.0
BEAT = 60.0 / BPM
BAR = 4 * BEAT
CHORD_LEN = 2 * BAR
rng = np.random.default_rng(7)
t = np.arange(N) / SR


def midi(m):
    return 440.0 * 2 ** ((m - 69) / 12)


# Am9 - Fmaj7 - Cmaj7 - G(add9)
CHORDS = [[45, 52, 55, 59, 60], [41, 48, 52, 57, 64], [48, 55, 59, 64, 67], [43, 50, 57, 59, 62]]
ROOTS = [33, 29, 36, 31]
PENTA = [57, 60, 62, 64, 67, 69, 72, 74, 76]


def lp(x, fc, order=2):
    return sosfilt(butter(order, fc, "low", fs=SR, output="sos"), x)


def hp(x, fc, order=2):
    return sosfilt(butter(order, fc, "high", fs=SR, output="sos"), x)


def bp(x, f1, f2):
    return sosfilt(butter(2, [f1, f2], "band", fs=SR, output="sos"), x)


def pad():
    L = np.zeros(N, np.float64)
    R = np.zeros(N, np.float64)
    nch = int(np.ceil(DUR / CHORD_LEN)) + 1
    for k in range(nch):
        c = CHORDS[k % 4]
        t0 = k * CHORD_LEN - 1.0
        t1 = t0 + CHORD_LEN + 2.0
        i0, i1 = max(0, int(t0 * SR)), min(N, int(t1 * SR))
        if i1 <= i0:
            continue
        tt = t[i0:i1] - t0
        env = np.sin(np.pi * np.clip(tt / (t1 - t0), 0, 1)) ** 1.5
        for j, m in enumerate(c):
            f = midi(m + 12)
            for det, side in ((-0.12, 0), (0.12, 1)):
                ff = f * 2 ** (det / 12 / 10)
                ph = rng.uniform(0, 2 * np.pi)
                w = (np.sin(2 * np.pi * ff * tt + ph) + 0.25 * np.sin(4 * np.pi * ff * tt + ph)
                     + 0.08 * np.sin(6 * np.pi * ff * tt + ph))
                w *= env * (0.6 + 0.4 * np.sin(2 * np.pi * 0.11 * tt + j))
                (L if side == 0 else R)[i0:i1] += w * 0.05
    return lp(L, 2200), lp(R, 2200)


def pluck_note(f, dur, bright=1.0):
    n = int(dur * SR)
    tt = np.arange(n) / SR
    env = np.exp(-tt * 3.2) * np.minimum(1, tt / 0.004)
    w = (np.sin(2 * np.pi * f * tt) + 0.35 * bright * np.sin(4 * np.pi * f * tt) * np.exp(-tt * 6)
         + 0.12 * bright * np.sin(6 * np.pi * f * tt) * np.exp(-tt * 9))
    return w * env


def add(buf, i, x, g=1.0):
    if i >= N:
        return
    j = min(N, i + len(x))
    buf[i:j] += x[: j - i] * g


def music():
    L, R = pad()
    bass = np.zeros(N)
    drums = np.zeros(N)
    hats = np.zeros(N)
    keys_l = np.zeros(N)
    keys_r = np.zeros(N)
    nbeats = int(DUR / BEAT) + 1
    kick_n = int(0.35 * SR)
    kt = np.arange(kick_n) / SR
    kick = np.sin(2 * np.pi * (45 * kt + (120 - 45) * (1 - np.exp(-kt * 30)) / 30)) * np.exp(-kt * 9)
    sn_n = int(0.25 * SR)
    snare = bp(rng.standard_normal(sn_n), 900, 4000) * np.exp(-np.arange(sn_n) / SR * 18)
    hat_n = int(0.06 * SR)
    hat = hp(rng.standard_normal(hat_n), 6000) * np.exp(-np.arange(hat_n) / SR * 70)
    start_beat = 4.0  # seconds before the beat enters
    for b in range(nbeats):
        tb = b * BEAT
        if tb < start_beat or tb > DUR - 3:
            continue
        i = int(tb * SR)
        pos = b % 4
        chord = int(tb // CHORD_LEN) % 4
        if pos in (0, 2):
            add(drums, i, kick, 0.55 if pos == 0 else 0.42)
            add(bass, i, pluck_note(midi(ROOTS[chord] + 12), 1.4, 0.3), 0.33)
        if pos in (1, 3):
            add(drums, i, snare, 0.10)
        for sub, g in ((0, 0.05), (0.56, 0.035)):  # swung 8ths
            add(hats, i + int(sub * BEAT * SR), hat, g * (0.8 + 0.4 * rng.random()))
    # sparse keys melody
    nsteps = int(DUR / (BEAT / 2))
    for s in range(nsteps):
        ts = s * BEAT / 2
        if ts < 8 or ts > DUR - 6:
            continue
        if rng.random() < 0.16:
            m = PENTA[rng.integers(len(PENTA))]
            g = 0.06 + 0.03 * rng.random()
            note = pluck_note(midi(m), 2.0, 0.8)
            i = int(ts * SR)
            pan = rng.uniform(0.3, 0.7)
            add(keys_l, i, note, g * (1 - pan) * 2)
            add(keys_r, i, note, g * pan * 2)
    # simple echo on keys
    d = int(BEAT * 0.75 * SR)
    for arr in (keys_l, keys_r):
        arr[d:] += 0.35 * arr[:-d].copy()
    keys_l, keys_r = lp(keys_l, 3500), lp(keys_r, 3500)
    drums = lp(drums, 5000)
    bass = lp(bass, 400)
    crackle = np.zeros(N)
    idx = rng.integers(0, N, int(DUR * 6))
    crackle[idx] = rng.uniform(-1, 1, len(idx)) * 0.04
    crackle = bp(crackle, 1500, 7000) + hp(rng.standard_normal(N), 4000) * 0.0025
    mixL = L + bass + drums + hats * 0.9 + keys_l + crackle
    mixR = R + bass + drums + hats * 1.1 + keys_r + crackle
    # fade in / fade out
    fin = np.clip(t / 3.0, 0, 1)
    fout = np.clip((DUR - t) / 5.5, 0, 1) ** 1.5
    mixL *= fin * fout
    mixR *= fin * fout
    return mixL, mixR


def chimes():
    out = np.zeros(N)
    n = int(1.6 * SR)
    tt = np.arange(n) / SR
    bell = (np.sin(2 * np.pi * 1318.5 * tt) + 0.45 * np.sin(2 * np.pi * 1975.5 * tt) * np.exp(-tt * 2)
            + 0.2 * np.sin(2 * np.pi * 2637 * tt) * np.exp(-tt * 4))
    bell *= np.exp(-tt * 3.0) * np.minimum(1, tt / 0.003)
    for c in timeline.CHIMES:
        add(out, int(c * SR), bell, 0.045)
    return out


def main(path):
    L, R = music()
    ch = chimes()
    L += ch
    R += ch
    peak = max(np.max(np.abs(L)), np.max(np.abs(R)))
    L, R = L / peak * 0.8, R / peak * 0.8
    data = np.stack([L, R], 1)
    wavfile.write(path, SR, (data * 32767).astype(np.int16))
    print(path)


if __name__ == "__main__":
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    os.makedirs(os.path.join(root, "out"), exist_ok=True)
    main(os.path.join(root, "out", "music_raw.wav"))
