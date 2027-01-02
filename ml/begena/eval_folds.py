"""Fair comparison of models on the real recordings, including models trained on them.

* A model trained on real audio is given as NAME=path/with/{fold}.h5: every
  recording is transcribed by the weights that never saw its hymn.
* Decoding thresholds are chosen per model on the other folds' recordings, so no
  model is helped or hurt by thresholds picked for another.
* Score: eval_real.py's ``gap`` (how much better the right hymn's lines match than
  other hymns' lines), plus the error rate on the right lines.

    python eval_folds.py --real real_audio/manifest.json --out results/real_folds.json v1=models/begena_nmp_v1.weights.h5 ft=runs/ft_{fold}/best.weights.h5 zeroshot=pretrained
"""
from __future__ import annotations

import argparse
import json
from itertools import product
from pathlib import Path

import numpy as np
import soundfile as sf

from eval_real import boot_ci, foreign_lines, line_ser
from notation import load_notated_songs, string_sequence
from pseudo_label import fold_of

GRID = list(product((0.5, 0.6, 0.7, 0.8, 0.9), (0.3, 0.5, 0.7)))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("models", nargs="+", metavar="NAME=WEIGHTS")
    ap.add_argument("--real", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--exclude", nargs="*", default=[])
    a = ap.parse_args()
    import tensorflow as tf

    from bp_common import build_model, notes_to_strings_estimated, output_to_notes, predict_full

    songs = {s["id"]: s for s in load_notated_songs()}
    pool = [(sid, string_sequence(l)) for sid, s in songs.items() for l in s["events"]]
    recs = [m for m in json.loads(Path(a.real).read_text(encoding="utf-8")) if m["song_id"] not in a.exclude]
    folds = np.array([fold_of(m["song_id"]) for m in recs])
    out = Path(a.out)
    state = json.loads(out.read_text()) if out.exists() else {}
    for spec in a.models:
        name, path = spec.split("=", 1)
        done = state.setdefault(name, {"weights": path, "rows": {}})["rows"]
        for fold in range(3):
            todo = [m for m, f in zip(recs, folds) if f == fold and m["song_id"] not in done]
            if not todo:
                continue
            model = build_model(True)
            if path != "pretrained":
                model.load_weights(path.format(fold=fold))
            fast = tf.function(lambda x: model(x, training=False), reduce_retracing=True)
            for m in todo:
                s = songs[m["song_id"]]
                lines = [string_sequence(l) for l in s["events"]]
                foreign = foreign_lines(s["id"], lines, pool, np.random.default_rng(int(s["id"][1:])))
                audio, _ = sf.read(m["file"], dtype="float32")
                pred = predict_full(lambda x, training=False: fast(tf.constant(x)), audio)
                row = []
                for on, fr in GRID:
                    hyp, _ = notes_to_strings_estimated(output_to_notes(pred, on, fr, merge_s=0.15), s["kignit"])
                    own = line_ser(lines, hyp)
                    row.append([own, float(np.mean([line_ser(f, hyp) for f in foreign])) - own, len(hyp) / m["duration"]])
                done[m["song_id"]] = row
            out.write_text(json.dumps(state))
            print(name, "fold", fold, "done", flush=True)
    report(state, [m["song_id"] for m in recs], folds)


def report(state, ids, folds):
    picked = {}
    for name, st in state.items():
        R = np.array([st["rows"][i] for i in ids])  # recordings x thresholds x (own, gap, rate)
        best = {f: int(R[folds != f, :, 1].mean(0).argmax()) for f in range(3)}
        picked[name] = np.stack([R[k, best[f]] for k, f in enumerate(folds)])
        r, ci = picked[name], boot_ci(picked[name][:, 1])
        print(f"{name:14s} own {r[:, 0].mean():.3f}  gap {r[:, 1].mean():.3f} [{ci[0]:.3f}, {ci[1]:.3f}]  right hymn better {np.mean(r[:, 1] > 0):.0%}  "
              f"notes/s {r[:, 2].mean():.2f}  thresholds {[GRID[best[f]] for f in range(3)]}")
    names = list(picked)
    for n in names[1:]:
        d = picked[n][:, 1] - picked[names[0]][:, 1]
        ci = boot_ci(d)
        print(f"  {n} - {names[0]}: {d.mean():+.3f} [{ci[0]:+.3f}, {ci[1]:+.3f}]")


if __name__ == "__main__":
    main()
