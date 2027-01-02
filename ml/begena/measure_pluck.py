"""How a real begena pluck sounds: strength of each overtone over time.

Takes clean single plucks (no singing, nothing plucked just before or after) from the
openings of the real recordings and prints the median level of every overtone at a few
moments after the pluck. build_begena_sound.py takes the tone of the sound box from
these numbers when it moves a real pluck to another pitch.

    python measure_pluck.py --real real_audio/manifest.json --notes runs/app_path2/notes.json --out runs/pluck.json
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

import numpy as np
import soundfile as sf

SR = 22050
TIMES = [0.0, 0.03, 0.08, 0.15, 0.25, 0.4, 0.6, 0.9]  # start of each window after the pluck
WIN = int(0.1 * SR)
NFFT = 1 << 15
MAX_K = 48


def spectrum(x):
    return np.abs(np.fft.rfft(x * np.hanning(len(x)), NFFT))


def harmonics(S, f0, n):
    """Peak level near each multiple of f0."""
    out = np.zeros(n)
    for k in range(1, n + 1):
        lo, hi = (k * f0 * 0.985 - 0.12 * f0), (k * f0 * 1.015 + 0.12 * f0)
        a, b = int(lo * NFFT / SR), int(hi * NFFT / SR) + 1
        out[k - 1] = S[a:b].max() if b < len(S) else 0.0
    return out


def refine(S, midi):
    """Exact pitch near the transcribed note, by overtone sum."""
    c = 440 * 2 ** ((midi - 69 + np.linspace(-0.6, 0.6, 61)) / 12)
    ks = np.arange(1, 16)
    score = [np.log(S[np.round(f * ks * NFFT / SR).astype(int)] + 1e-9).sum() for f in c]
    return c[int(np.argmax(score))]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--real", required=True)
    ap.add_argument("--notes", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--opening", type=float, default=40.0, help="seconds from the start to search")
    a = ap.parse_args()
    notes = json.loads(Path(a.notes).read_text())
    rows = []
    for m in json.loads(Path(a.real).read_text(encoding="utf-8")):
        if m["song_id"] not in notes:
            continue
        x, _ = sf.read(m["file"], dtype="float32", frames=int((a.opening + 3) * SR))
        ev = sorted(n[:3] for n in notes[m["song_id"]][0]["full"] if n[0] < a.opening)
        for i, (on, _, midi) in enumerate(ev):
            gap = (ev[i + 1][0] if i + 1 < len(ev) else 99) - on
            before = on - (ev[i - 1][0] if i else -9)
            if gap < 0.55 or before < 0.2 or not 38 <= midi <= 62:
                continue
            s = int(on * SR)
            env = [np.sqrt(np.mean(x[s + int(t * SR) : s + int(t * SR) + WIN] ** 2) + 1e-12) for t in (0.03, 0.2, 0.4)]
            if not env[0] > 1.25 * env[1] > 1.25 * 1.1 * env[2]:  # a pluck fades; singing does not
                continue
            f0 = refine(spectrum(x[s + int(0.05 * SR) : s + int(0.25 * SR)]), midi)
            H = np.full((len(TIMES), MAX_K), np.nan)
            n = min(MAX_K, int(9500 / f0))
            for j, t in enumerate(TIMES):
                if t + 0.1 <= gap:
                    b = s + int(t * SR)
                    if b + WIN <= len(x):
                        H[j, :n] = harmonics(spectrum(x[b : b + WIN]), f0, n)
            ref = np.nanmax(H[1])
            rows.append({"song": m["song_id"], "f0": float(f0), "midi": midi, "H": (20 * np.log10(H / ref + 1e-6)).tolist()})
    Path(a.out).write_text(json.dumps({"times": TIMES, "rows": rows}))
    songs = sorted({r["song"] for r in rows})
    print(f"{len(rows)} plucks from {len(songs)} recordings; pitch quartiles (midi)", np.quantile([r["midi"] for r in rows], [0, 0.25, 0.5, 0.75, 1]))
    # median per recording first, so no recording dominates
    H = np.nanmedian(np.stack([np.nanmedian(np.array([r["H"] for r in rows if r["song"] == s]), 0) for s in songs]), 0)
    np.set_printoptions(linewidth=250, precision=0, suppress=True)
    print("overtone   ", np.arange(1, MAX_K + 1))
    for t, h in zip(TIMES, H):
        print(f"{t:5.2f} s", h)


if __name__ == "__main__":
    main()
