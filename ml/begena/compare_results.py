"""Compare systems on the synthetic test set with song-level bootstrap CIs.

Each held-out hymn is rendered 3x, so resampling is done over hymns, not clips.

    python compare_results.py NAME=path/to/eval.json ... [--dart dart_extractor.json] [--metric SER_est]
"""
from __future__ import annotations

import argparse
import json

import numpy as np


def per_song(rows, metric):
    by = {}
    for r in rows:
        by.setdefault(r["song"], []).append(r[metric])
    return {k: float(np.mean(v)) for k, v in by.items()}


def boot(values: np.ndarray, n=5000, seed=0):
    rng = np.random.default_rng(seed)
    idx = rng.integers(0, len(values), size=(n, len(values)))
    m = values[idx].mean(axis=1)
    return float(values.mean()), float(np.percentile(m, 2.5)), float(np.percentile(m, 97.5))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("systems", nargs="+", help="NAME=eval.json (evaluate.py output with test_rows)")
    ap.add_argument("--dart", help="bench_dart_extractor.py output")
    ap.add_argument("--metric", default="SER_est")
    a = ap.parse_args()
    systems = {}
    for s in a.systems:
        name, path = s.split("=", 1)
        systems[name] = per_song(json.load(open(path))["test_rows"], a.metric)
    if a.dart:
        d = json.load(open(a.dart))
        # the app's own string numbers: auto (kignit+tonic detected) and oracle kignit+tonic
        systems["app_dsp_auto"] = per_song(d["auto_rows"], "SER_app")
        systems["app_dsp_oracle"] = per_song(d["oracle_rows"], "SER_app")
    songs = sorted(set.intersection(*[set(v) for v in systems.values()]))
    print(f"{len(songs)} held-out hymns, metric {a.metric} (app rows use the app's own string numbers)")
    for name, v in systems.items():
        m, lo, hi = boot(np.array([v[s] for s in songs]))
        print(f"  {name:16s} {m:.3f}  [95% CI {lo:.3f}-{hi:.3f}]")
    names = list(systems)
    print("paired differences (row - col), song-level bootstrap:")
    for i, x in enumerate(names):
        for y in names[i + 1 :]:
            d = np.array([systems[x][s] - systems[y][s] for s in songs])
            m, lo, hi = boot(d)
            flag = "*" if lo > 0 or hi < 0 else " "
            print(f"  {x:>16s} - {y:<16s} {m:+.3f} [{lo:+.3f}, {hi:+.3f}] {flag}")


if __name__ == "__main__":
    main()
