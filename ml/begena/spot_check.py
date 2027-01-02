"""Measure downloaded recordings so non-begena ones can be found and dropped.

Nobody has listened to these files: the numbers only rank them for a listener.
Per recording it writes the share of energy below 160 Hz (begena strings are
~50-150 Hz; kirar and voice sit higher), pluck rate, how much is silence, how
steadily something is playing, and a one-minute spectrogram strip.

    python spot_check.py --real real_audio/manifest.json --out runs/spot
"""
from __future__ import annotations

import argparse
import json
from multiprocessing import Pool
from pathlib import Path

import numpy as np
import soundfile as sf

SR, N, HOP = 22050, 4096, 1024


def measure(m):
    x, _ = sf.read(m["file"], dtype="float32")
    f = np.fft.rfftfreq(N, 1 / SR)
    idx = np.arange(0, len(x) - N, HOP)
    S = np.stack([np.abs(np.fft.rfft(x[i : i + N] * np.hanning(N))) for i in idx]).astype(np.float32)
    P = S**2
    tot = P.sum(1)
    loud = tot > np.quantile(tot, 0.95) * 1e-3  # within 30 dB of the loud parts
    band = lambda a, b: P[:, (f >= a) & (f < b)].sum(1)
    low = band(40, 160) / (tot + 1e-12)
    # attacks in the string range
    flux = np.maximum(np.diff(np.log1p(100 * S[:, (f > 40) & (f < 1200)]), axis=0), 0).sum(1)
    k = 20
    base = np.convolve(flux, np.ones(2 * k + 1) / (2 * k + 1), "same")
    peaks = (flux[1:-1] > flux[:-2]) & (flux[1:-1] >= flux[2:]) & (flux[1:-1] > 1.6 * base[1:-1])
    mid = len(S) // 2 - int(30 * SR / HOP)
    strip = 20 * np.log10(S[max(0, mid) : mid + int(60 * SR / HOP), : int(1000 / f[1])].T + 1e-4)
    return {
        "song_id": m["song_id"], "file": m["file"], "title": m["youtube_title"], "confidence": m["confidence"],
        "low_share": float(np.median(low[loud])) if loud.any() else 0.0,
        "low_present": float(np.mean(low[loud] > 0.05)) if loud.any() else 0.0,
        "silence": float(1 - loud.mean()),
        "plucks_per_s": float(peaks.sum() / (len(x) / SR)),
    }, strip


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--real", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--workers", type=int, default=4)
    a = ap.parse_args()
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    with Pool(a.workers) as pool:
        res = pool.map(measure, json.loads(Path(a.real).read_text(encoding="utf-8")), chunksize=1)
    res.sort(key=lambda r: r[0]["low_present"])
    (out / "spot.json").write_text(json.dumps([r[0] for r in res], ensure_ascii=False, indent=1), encoding="utf-8")
    for page in range(0, len(res), 20):
        part = res[page : page + 20]
        fig, axes = plt.subplots(10, 2, figsize=(16, 20))
        for ax in axes.flat:
            ax.axis("off")
        for ax, (r, s) in zip(axes.flat, part):
            ax.imshow(s, origin="lower", aspect="auto", vmin=s.max() - 65, vmax=s.max(), extent=[0, 60, 0, 1000], cmap="magma")
            ax.axis("on")
            ax.set_title(f"{r['song_id']} {r['confidence']}  low {r['low_share']:.2f}  present {r['low_present']:.2f}  plucks {r['plucks_per_s']:.1f}/s", fontsize=9)
            ax.tick_params(labelsize=6)
        fig.tight_layout()
        fig.savefig(out / f"page{page // 20 + 1}.png", dpi=70)
        plt.close(fig)
    for r, _ in res:
        print(f"{r['song_id']:5s} {r['confidence']:6s} low_share {r['low_share']:.2f} present {r['low_present']:.2f} silence {r['silence']:.2f} plucks/s {r['plucks_per_s']:.1f}")


if __name__ == "__main__":
    main()
