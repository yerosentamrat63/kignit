"""Turn lifted plucks (cut_plucks.py) into the app's begena sound, assets/sounds/begena_plucks.wav.

Every overtone of a real pluck is followed through time, so the swell after the finger,
the beating and the buzz are the player's. Four things are changed:
  * a tail, from the moment the next string was plucked: each overtone goes on fading as
    it was;
  * notes between and beyond the five strings: the overtones of the nearest string are
    moved and re-weighted so the sound box keeps its tone (moving the recording itself
    would sound like a toy);
  * equal loudness, and slightly less buzz (--softer_buzz), as the user asked by ear.

The file holds equal slots, one per pitch in --pitches; the app plays the nearest one.

    python build_begena_sound.py --plucks runs/real_plucks --pick alemu1:0:1,alemu2:1:1,aga1:4:1,alemu1:3:0,alemu1:4:2 --out ../../assets/sounds/begena_plucks.wav
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import resample_poly

from cut_plucks import LO, SR, smooth_basis

OUT_SR = 22050
SLOT = 1.9  # seconds
LEAD = 0.01  # the lifted plucks start this long before the finger
# The begena's overtone levels (Hz, dB), from measure_pluck.py: the shape of its sound box.
BOX = np.array([(50, -14), (100, -7), (150, -3), (250, 0), (350, -9), (500, -17), (700, -23), (950, -28), (1300, -35), (1750, -40), (2500, -43), (9000, -47)], float)


def box(hz):
    return np.interp(np.log(np.maximum(hz, 50)), np.log(BOX[:, 0]), BOX[:, 1])


def overtones(tone, f0):
    """Complex level of every overtone, at LO rate."""
    lo = resample_poly(tone, LO, SR)
    n = len(lo)
    B = smooth_basis(n, int(0.045 * LO))
    t = np.arange(n) / LO
    K = int(3000 / f0)
    M = np.hstack([np.hstack([B * np.cos(2 * np.pi * k * f0 * t)[:, None], B * np.sin(2 * np.pi * k * f0 * t)[:, None]]) for k in range(1, K + 1)])
    G = M.T @ M
    G[np.diag_indices_from(G)] += 1e-4 * np.trace(G) / len(G)
    w = np.linalg.solve(G, M.T @ lo).reshape(K, 2, -1)
    return (w[:, 0] @ B.T) - 1j * (w[:, 1] @ B.T)  # K x n


def extend(A, free, total):
    """Overtone levels for the whole slot: real until [free] seconds, then fading on."""
    n, m = int(free * LO), int(total * LO)
    look = max(1, n - int(0.22 * LO))
    t = np.arange(m) / LO
    amp, ang = np.zeros((len(A), m)), np.zeros((len(A), m))
    a, p = np.abs(A[:, :n]) + 1e-9, np.unwrap(np.angle(A[:, :n]), axis=1)
    for k in range(len(A)):
        x = np.arange(look, n) / LO
        slope = np.clip(np.polyfit(x, np.log(a[k, look:]), 1)[0], -5.5, -1.6)  # 48 to 14 dB a second
        level = np.exp(np.mean(np.log(a[k, look:]) - slope * x))
        fade = level * np.exp(slope * t)
        turn = np.polyfit(x, p[k, look:], 1)[0]
        mix = np.clip((t - (free - 0.16)) / 0.16, 0, 1)
        real = np.r_[a[k], np.full(m - n, a[k, -1])]
        amp[k] = real ** (1 - mix) * fade ** mix
        ang[k] = np.r_[p[k], p[k, -1] + turn * (np.arange(1, m - n + 1) / LO)]
    return amp, ang


def centre_pitch(amp, ang, window=0.15):
    """Takes out the string's slow drift off its tuning: ear training needs exact notes.
    The quick wobble, and everything that happens to the loudness, stays."""
    k = np.arange(1, len(ang) + 1)[:, None]
    hz = np.diff(ang, axis=1, append=ang[:, -1:]) * LO / (2 * np.pi) / k
    hz[:, -1] = hz[:, -2]
    w = amp ** 2 * (k * k) * (np.abs(hz) < 1.5)  # high overtones show the pitch more finely
    n = int(window * LO)
    smooth = lambda v: np.convolve(np.pad(v, n // 2, "edge"), np.ones(n) / n, "same")[n // 2:n // 2 + len(v)]
    drift = smooth((hz * w).sum(0)) / (smooth(w.sum(0)) + 1e-12)
    return ang - k * 2 * np.pi * np.cumsum(drift) / LO


def buzziness(hz):
    """0 for the body of the note, 1 for its buzz."""
    return np.clip(np.log(np.maximum(hz, 1) / 650) / np.log(1500 / 650), 0, 1)


def voice(src, pitch, total, softer=0.0):
    """One slot at [pitch], from the lifted pluck [src], with the buzz [softer] dB down."""
    f0, f1 = src["f0"], 440 * 2 ** ((pitch - 69) / 12)
    amp, ang = src["amp"], src["ang"]
    N = int(total * OUT_SR)
    t = np.arange(N) / OUT_SR
    tl = np.arange(amp.shape[1]) / LO
    y = np.zeros(N)
    low = [k for k in range(1, len(amp) + 1) if k * f1 < 650]
    body = np.sqrt(np.sum(amp[np.array(low) - 1] ** 2, axis=0))
    after = np.maximum.accumulate(body[::-1])[::-1]  # the loudest still to come: falls, never rises
    fading = np.interp(t, tl, after / after[0])
    for k in range(1, len(amp) + 1):
        if k * f1 > 0.45 * OUT_SR:
            break
        z = buzziness(k * f1)
        # Extended tails kept their buzz while the note faded, which sounded fake: it now
        # dies away with the note, and a little faster.
        g = 10 ** ((box(k * f1) - box(k * f0) - softer * z) / 20)
        if softer:
            g = g * np.clip(fading / 0.6, 0, 1) ** (0.4 * z)
        turn = ang[k - 1][0] + (ang[k - 1] - ang[k - 1][0]) * f1 / f0
        y += g * np.interp(t, tl, amp[k - 1]) * np.cos(2 * np.pi * k * f1 * t + np.interp(t, tl, turn))
    # The finger and the rest of the recording, fading out quickly as it is mostly noise.
    left = resample_poly(src["left"], OUT_SR, SR)[:N]
    F = np.fft.rfft(left)
    hiss = np.clip(np.fft.rfftfreq(len(left), 1 / OUT_SR) / 3000, 0, 1)
    left = np.fft.irfft(F * 10 ** (-1.2 * softer * hiss / 20), len(left))
    tt = np.arange(len(left)) / OUT_SR - LEAD
    y[:len(left)] += left * np.where(tt < 0.05, 1, np.exp(-(tt - 0.05) / 0.06))
    fade = int(0.35 * OUT_SR)
    y[-fade:] *= 0.5 + 0.5 * np.cos(np.pi * np.arange(fade) / fade)
    y[:int(0.006 * OUT_SR)] *= np.linspace(0, 1, int(0.006 * OUT_SR))
    # Loudness of the first half second, where small speakers can play it.
    S = np.abs(np.fft.rfft(y[:N // 4], 1 << 15)) ** 2
    f = np.fft.rfftfreq(1 << 15, 1 / OUT_SR)
    return y / np.sqrt(np.sum(S[(f > 120) & (f < 4000)]))


def load(plucks, picks, total):
    out = []
    for p in picks.split(","):
        file, s, r, *late = p.split(":")
        s, r, cut = int(s), int(r), int(float(late[0]) * SR) if late else 0
        Z, R = np.load(f"{plucks}/{file}.npz"), json.loads(Path(f"{plucks}/{file}.json").read_text())
        m = next(q for q in R if q["string"] == s and q["rank"] == r)
        tone, left = Z[f"tone_{s}_{r}"].astype(float), Z[f"left_{s}_{r}"].astype(float)
        tone, left = tone[cut:], left[cut:]
        free = min(m["gap"] - cut / SR - 0.03, len(tone) / SR - 0.05)
        amp, ang = extend(overtones(tone, m["f0"]), free, total)
        ang = centre_pitch(amp, ang)
        out.append(dict(f0=m["f0"], midi=69 + 12 * np.log2(m["f0"] / 440), amp=amp, ang=ang, left=left, at=m["at"]))
    return sorted(out, key=lambda q: q["midi"])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--plucks", required=True, help="folder with the lifted plucks")
    ap.add_argument("--pick", required=True, help="file:string:rank of each pluck to use, and :seconds to cut when it was marked too early")
    ap.add_argument("--pitches", default="31,33,35,37,39,41,43,45,47,49,51,53,55,57,59,61,63", help="one slot each")
    ap.add_argument("--softer_buzz", type=float, default=4, help="dB; 0 leaves the buzz as recorded")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    src = load(a.plucks, a.pick, SLOT)
    pitches = [int(v) for v in a.pitches.split(",")]
    near = [min(src, key=lambda q: abs(q["midi"] - p)) for p in pitches]
    slots = [voice(q, p, SLOT, a.softer_buzz) for q, p in zip(near, pitches)]
    y = np.concatenate(slots)
    y *= 0.89 / np.abs(y).max()
    sf.write(a.out, y, OUT_SR, subtype="PCM_16")
    print("pitches", pitches, "slot", len(slots[0]), "samples;", round(Path(a.out).stat().st_size / 1024), "KiB")


if __name__ == "__main__":
    main()
