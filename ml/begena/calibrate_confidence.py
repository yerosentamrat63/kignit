"""What the model's note strength says about a note being right.

Runs the model on synthetic test clips, where every pluck is known, and prints how often
a note of each strength is right, with the line fitted to it. The app shows that as its
confidence (lib/core/begena_string_extractor.dart). With --real it also prints the
average confidence this gives on real recordings.

    python calibrate_confidence.py --weights models/begena_nmp_v3.weights.h5 --clips "data_synth_t3/test/*.npz"
"""
import argparse
import glob
import json

import numpy as np
import soundfile as sf
import tensorflow as tf

from bp_common import build_model, output_to_notes, predict_full

ap = argparse.ArgumentParser()
ap.add_argument("--weights", required=True)
ap.add_argument("--clips")
ap.add_argument("--real", help="manifest of recordings; the first minute of each is used")
ap.add_argument("--every", type=int, default=2)
ap.add_argument("--onset", type=float, default=0.9)
ap.add_argument("--frame", type=float, default=0.6)
a = ap.parse_args()
model = build_model(True)
model.load_weights(a.weights)
fast = tf.function(lambda x: model(x, training=False), reduce_retracing=True)
find = lambda x: output_to_notes(predict_full(lambda w, training=False: fast(tf.constant(w)), x), a.onset, a.frame, merge_s=0.15)

if a.clips:
    amp, ok, clip = [], [], []
    for c, f in enumerate(sorted(glob.glob(a.clips))[:: a.every]):
        z = np.load(f)
        ref = z["notes"]
        for n in find(z["audio"].astype(np.float32) / 32767):
            pitch = np.abs((n[2] - ref[:, 2] + 6) % 12 - 6) <= 0.6
            amp.append(n[3]), clip.append(c)
            ok.append(bool((pitch & (np.abs(ref[:, 0] - n[0]) < 0.08)).any()))
    amp, ok, clip = np.array(amp), np.array(ok, float), np.array(clip)
    print(f"{len(amp)} notes, {ok.mean():.0%} right")
    q = np.quantile(amp, np.linspace(0, 1, 9))
    for lo, hi in zip(q, q[1:]):
        m = (amp >= lo) & (amp <= hi)
        print(f"  strength {lo:.2f}-{hi:.2f}: {ok[m].mean():.0%} right  (n={m.sum()})")
    k, b = np.polyfit(amp, ok, 1)
    print(f"fitted: right = {k:.2f} * strength + {b:.2f}; clip means: correlation {np.corrcoef([amp[clip == c].mean() for c in set(clip)], [ok[clip == c].mean() for c in set(clip)])[0, 1]:.2f}")
if a.real:
    amp = []
    for m in json.load(open(a.real, encoding="utf-8")):
        x, _ = sf.read(m["file"], dtype="float32", frames=60 * 22050)
        amp.append([n[3] for n in find(x)])
    flat = np.concatenate([np.array(x) for x in amp if x])
    print("real recordings, strength quantiles 10/25/50/75/90%:", np.quantile(flat, [0.1, 0.25, 0.5, 0.75, 0.9]).round(2), "mean", flat.mean().round(3))
