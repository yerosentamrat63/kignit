"""Transcribe the real recordings with several models in one pass (low memory).

One process reads each recording once and runs every model on it; eval_real.py
then scores from the caches this writes. Re-run any time: finished files are
skipped, so it can be used while downloads are still coming in.

    python transcribe_real.py --real real_audio/manifest.json --out results
"""
from __future__ import annotations

import argparse
import json
import time
from pathlib import Path

import soundfile as sf

MODELS = Path(__file__).resolve().parent / "models"
CONFIGS = {  # name: (weights, onset, frame, merge)
    "real_v2": (str(MODELS / "begena_nmp_v2.weights.h5"), 0.9, 0.7, 0.15),
    "real_v1": (str(MODELS / "begena_nmp_v1.weights.h5"), 0.9, 0.7, 0.15),
    "real_v1_scratch": (str(MODELS / "begena_nmp_v1_scratch.weights.h5"), 0.9, 0.7, 0.15),
    "real_zeroshot": ("pretrained", 0.7, 0.5, 0.15),
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--real", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--weights", nargs="*", default=[], metavar="NAME=FILE", help="extra models, decoded like v2")
    ap.add_argument("--only", nargs="*", help="run just these names")
    a = ap.parse_args()
    import tensorflow as tf

    from bp_common import build_model, output_to_notes, predict_full

    configs = dict(CONFIGS)
    for w in a.weights:
        name, f = w.split("=", 1)
        configs[name] = (f, 0.9, 0.7, 0.15)
    if a.only:
        configs = {k: v for k, v in configs.items() if k in a.only}
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    state = {}
    for name, (w, on, fr, mg) in configs.items():
        key = {"weights": Path(w).name, "onset": on, "frame": fr, "merge": mg}
        cache = out / f"{name}.notes.json"
        old = json.loads(cache.read_text()) if cache.exists() else {"key": None}
        model = build_model(True)
        if w != "pretrained":
            model.load_weights(w)
        fast = tf.function(lambda x, model=model: model(x, training=False), reduce_retracing=True)
        state[name] = {"key": key, "cache": cache, "model": lambda x, training=False, fast=fast: fast(tf.constant(x)),
                       "notes": old["notes"] if old["key"] == key else {}}
    files = [m["file"] for m in json.loads(Path(a.real).read_text(encoding="utf-8"))]
    for i, f in enumerate(files):
        need = [n for n, s in state.items() if f not in s["notes"]]
        if not need:
            continue
        t0 = time.time()
        audio, sr = sf.read(f, dtype="float32")
        assert sr == 22050 and audio.ndim == 1, f
        for n in need:
            s, (_, on, fr, mg) = state[n], configs[n]
            s["notes"][f] = [[round(x, 3) for x in e] for e in output_to_notes(predict_full(s["model"], audio), on, fr, merge_s=mg)]
            s["cache"].write_text(json.dumps({"key": s["key"], "notes": s["notes"]}))
        print(f"{i + 1}/{len(files)} {Path(f).stem} {time.time() - t0:.1f}s", {n: len(state[n]["notes"][f]) for n in need}, flush=True)


if __name__ == "__main__":
    main()
