"""Lift single begena plucks out of a solo recording.

Begena strings ring on, so a pluck is never alone. Each one is fitted together with the
overtones of the other strings; those are then subtracted. What is left
is the recording itself: the finger, the swell, the beating and the buzz are all real.

Give the strings at the octave they really sound. A string listed an octave too low shows
no odd overtones, and bits of other strings are then taken for them.

    python cut_plucks.py --audio x.wav --strings 62.4,69.6,105,166.4,188 --start 24 --end 112 --out runs/real_plucks/aga1
"""
from __future__ import annotations

import argparse
import builtins
import json
from functools import partial
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import butter, resample_poly, sosfiltfilt

SR = 44100
LO = 8820  # the fit runs at this rate; above 3.5 kHz little but the finger is left
PRE = 0.15


def tune(x, guess):
    """Exact string pitches: sharpest overtone sum over the whole stretch."""
    n = 1 << 18
    S = sum(np.abs(np.fft.rfft(x[i:i + n] * np.hanning(n))) ** 2 for i in range(0, len(x) - n, n))
    out = []
    for g in guess:
        c = g * 2 ** (np.linspace(-0.35, 0.35, 281) / 12)
        ks = np.arange(1, 13)
        score = [np.log(np.array([S[int(f * k * n / SR) - 1:int(f * k * n / SR) + 3].max() for k in ks])).sum() for f in c]
        out.append(float(c[int(np.argmax(score))]))
    return out


def onsets(x, strings):
    """(string, time, seconds until the next pluck, rise in dB, share of the energy)."""
    hop, n = 441, 8192
    f = np.fft.rfftfreq(n, 1 / SR)
    f = f[f < 2300]
    W = []
    for g in strings:
        w = np.zeros(len(f), np.float32)
        for k in range(1, int(2200 / g) + 1):
            if min(abs(k * g / h - round(k * g / h)) * h for h in strings if h != g) > 5:
                w[np.abs(f - k * g) < 4] = 1
        W.append(w)
    W = np.array(W)
    frames = np.lib.stride_tricks.sliding_window_view(np.pad(x, n // 2), n)[::hop]
    t = np.arange(len(frames)) * hop / SR
    win = np.hanning(n).astype(np.float32)
    E = np.hstack([W @ (np.abs(np.fft.rfft(frames[i:i + 400] * win)[:, :len(f)]) ** 2).T for i in range(0, len(frames), 400)])
    E = E.astype(np.float64) + 1e-9 * E.max()
    D = 10 * np.log10(E)
    R = np.zeros_like(D)
    R[:, 12:] = D[:, 12:] - D[:, :-12]
    any_rise = R.max(0)
    out = []
    for s in range(len(strings)):
        for i in range(40, D.shape[1] - 60):
            if R[s, i] > 7 and R[s, i] == R[s, i - 25:i + 25].max():
                nxt = next((k for k in range(i + 18, min(D.shape[1], i + 200)) if any_rise[k] > 6), i + 200)
                share = E[s, i + 5:i + 30].mean() / E[:, i + 5:i + 30].sum(0).mean()
                out.append((s, t[i] - 0.06, (nxt - i) * hop / SR, float(R[s, i]), float(share)))
    return out


def smooth_basis(n, step):
    """Overlapping raised-cosine bumps every [step] samples."""
    c = np.arange(0, n + step, step)
    d = np.abs(np.arange(n)[:, None] - c[None]) / step
    return np.where(d < 1, 0.5 + 0.5 * np.cos(np.pi * np.minimum(d, 1)), 0.0)


def lift(x, at, length, s, strings):
    """Returns (pluck alone, start index of the pluck, tone / leftover energy, tone amplitudes)."""
    a = int((at - PRE) * SR)
    seg = x[a:a + int((PRE + length) * SR)]
    lo = resample_poly(seg, LO, SR)
    n = len(lo)
    t = np.arange(n) / LO
    own, rest = [], []
    fine, coarse = smooth_basis(n, int(0.045 * LO)), smooth_basis(n, int(0.14 * LO))
    f0 = strings[s]
    for j, g in enumerate(strings):
        for k in range(1, int(3000 / g) + 1):
            if j != s and abs(k * g / f0 - round(k * g / f0)) * f0 < 4.5:
                continue  # the same frequency as one of our overtones: cannot be told apart
            B = fine if j == s else coarse
            c, d = np.cos(2 * np.pi * k * g * t)[:, None], np.sin(2 * np.pi * k * g * t)[:, None]
            (own if j == s else rest).extend([B * c, B * d])
    own, rest = np.hstack(own), np.hstack(rest)
    M = np.hstack([own, rest]).astype(np.float32)
    G = M.T @ M
    G[np.diag_indices_from(G)] += 0.02 * np.trace(G) / len(G)
    w = np.linalg.solve(G, M.T @ lo.astype(np.float32))
    tone, others = own @ w[:own.shape[1]], rest @ w[own.shape[1]:]
    left = lo - tone - others
    i0, i1 = int((PRE + 0.05) * LO), n
    quality = 10 * np.log10(np.sum(tone[i0:i1] ** 2) / np.sum(left[i0:i1] ** 2))
    up = lambda y: resample_poly(y, SR, LO)[:len(seg)]
    tone, others = up(tone), up(others)
    return tone, seg - tone - others, quality, others


def pluck_start(seg):
    """The finger's click: steepest rise above 800 Hz near the expected time."""
    h = sosfiltfilt(butter(4, 800, "high", fs=SR, output="sos"), seg) ** 2
    e = np.sqrt(np.convolve(h, np.ones(220) / 220, "same"))
    a, b = int((PRE - 0.09) * SR), int((PRE + 0.09) * SR)
    k = 330
    return a + int(np.argmax([np.log((e[i + k] + 1e-5) / (e[i - k] + 1e-5)) for i in range(a, b, 22)])) * 22


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--audio", required=True)
    ap.add_argument("--strings", required=True)
    ap.add_argument("--start", type=float, default=0)
    ap.add_argument("--end", type=float, default=1e9)
    ap.add_argument("--best", type=int, default=4, help="plucks to keep per string")
    ap.add_argument("--tries", type=int, default=8, help="plucks to try per string")
    ap.add_argument("--min_gap", type=float, default=0.4)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    print = partial(builtins.print, flush=True)
    x, sr = sf.read(a.audio, dtype="float32", start=int(a.start * SR), stop=int(min(a.end, 1e6) * SR))
    assert sr == SR
    strings = tune(x, [float(v) for v in a.strings.split(",")])
    print("strings (Hz)", np.round(strings, 2), "MIDI", np.round(69 + 12 * np.log2(np.array(strings) / 440), 2))
    found = onsets(x, strings)
    rows, sounds = [], {}
    for s in range(len(strings)):
        mine = [o for o in found if o[0] == s and o[2] >= a.min_gap and o[1] > PRE + 0.1]
        mine.sort(key=lambda o: -(2 * o[4] + 1.5 * min(o[2], 1.2) + min(o[3], 20) / 30))
        got = []
        for _, at, gap, rise, share in mine[:a.tries]:
            L = min(gap + 0.06, 1.3)
            if int((at + L) * SR) > len(x):
                continue
            tone, left, q, others = lift(x, at, L, s, strings)
            o = pluck_start(tone + left)
            before = 20 * np.log10(np.std(tone[o:o + 11025]) / (np.std(tone[max(0, o - 4000):max(1, o - 400)]) + 1e-9))
            clean = 20 * np.log10(np.std(tone[o:]) / (np.std(others[o:]) + 1e-9))
            got.append((q + min(before, 15) * 0.5 + min(gap, 1.0) * 8 + min(clean, 10) * 0.3, at, gap, q, before, clean, tone[o - 441:], left[o - 441:]))
        got.sort(key=lambda g: -g[0])
        for r, g in enumerate(got[:a.best]):
            rows.append(dict(string=s, f0=strings[s], rank=r, at=round(a.start + g[1], 2), gap=round(g[2], 2), score=round(g[0], 1), tone_to_left=round(g[3], 1), over_before=round(g[4], 1), over_others=round(g[5], 1)))
            sounds[f"tone_{s}_{r}"], sounds[f"left_{s}_{r}"] = g[6].astype(np.float32), g[7].astype(np.float32)
            print(rows[-1])
    Path(a.out).parent.mkdir(parents=True, exist_ok=True)
    np.savez_compressed(a.out + ".npz", **sounds)
    Path(a.out + ".json").write_text(json.dumps(rows, indent=1))


if __name__ == "__main__":
    main()
