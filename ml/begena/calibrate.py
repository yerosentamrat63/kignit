"""Compare synthetic clips with real recordings: spectrum, loudness of the lows, tempo.

Used to set synth.PROFILES["v3"]. Only recordings of train-split hymns are
measured, so the held-out recordings stay untouched for evaluation.

    python calibrate.py --real real_audio/manifest.json --synth runs/sample_v3 [runs/sample_v2 ...]
"""
from __future__ import annotations

import argparse
import glob
import json
from multiprocessing import Pool
from pathlib import Path

import numpy as np
import soundfile as sf

from make_dataset import split_of

SR, N, HOP = 22050, 4096, 2048
EDGES = [40, 80, 120, 160, 240, 320, 480, 640, 960, 1400, 2000, 3000, 5000, 9000]


def measure(path):
    """Band levels (dB re total) over the clip and over its quarter with least mid-range energy."""
    x = np.load(path)["audio"].astype(np.float32) / 32767 if path.endswith(".npz") else sf.read(path, dtype="float32")[0]
    x = x[: SR * 240]
    f = np.fft.rfftfreq(N, 1 / SR)
    P = np.stack([np.abs(np.fft.rfft(x[i : i + N] * np.hanning(N))) ** 2 for i in range(0, len(x) - N, HOP)])
    tot = P.sum(1)
    P = P[tot > np.quantile(tot, 0.95) * 1e-3]
    B = np.stack([P[:, (f >= a) & (f < b)].sum(1) for a, b in zip(EDGES, EDGES[1:])], 1)
    share = B / B.sum(1, keepdims=True)
    mid = share[:, 5:9].sum(1)  # 320-1400 Hz, where the singing is
    db = lambda a: 10 * np.log10(a.mean(0) + 1e-9)
    # phrasing: spread of the mid-range share between sung and unsung moments
    return db(share), db(share[mid <= np.quantile(mid, 0.25)]), float(np.quantile(mid, 0.9) - np.quantile(mid, 0.1)), float(np.median(share[:, :3].sum(1)))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--real", required=True)
    ap.add_argument("--synth", nargs="+", required=True)
    ap.add_argument("--exclude", nargs="*", default=[], help="song ids that are not begena")
    ap.add_argument("--workers", type=int, default=3)
    a = ap.parse_args()
    real = [m["file"] for m in json.loads(Path(a.real).read_text(encoding="utf-8")) if split_of(m["song_id"]) == "train" and m["song_id"] not in a.exclude]
    print(f"{'dB re total; band from Hz':34s}" + " ".join(f"{e:4d}" for e in EDGES[:-1]) + "   low share  sung/unsung spread")
    with Pool(a.workers) as pool:
        for name, files in [(f"real ({len(real)} train hymns)", real)] + [(Path(s).name, sorted(glob.glob(f"{s}/train/*.npz"))[:160]) for s in a.synth]:
            r = pool.map(measure, files, chunksize=2)
            q = lambda v: "/".join(f"{x:.2f}" for x in np.quantile(v, [0.25, 0.5, 0.75]))
            for label, i in (("all", 0), ("between phrases", 1)):
                print(f"{name + ', ' + label:34s}" + " ".join(f"{v:4.0f}" for v in np.median(np.stack([x[i] for x in r]), 0)) + (f"   {q([x[3] for x in r])}  {q([x[2] for x in r])}" if i == 0 else ""))


if __name__ == "__main__":
    main()
