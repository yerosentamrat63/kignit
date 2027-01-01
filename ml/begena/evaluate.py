"""Evaluate a Basic Pitch model on synthetic Begena clips.

Metrics per clip, averaged:
* note onset P/R/F1 (mir_eval, 50 ms onset tolerance, semitone pitch; offsets ignored)
* string error rate (SER = edit distance / reference length) of the extracted
  string-number sequence, with the tuning known (oracle) and with the tonic
  estimated from the transcription (kignit given, as the user picks it in the app)
* tonic-estimation accuracy

Thresholds are tuned on validation clips, then applied to the test split.

    python evaluate.py --data DATA_DIR --weights pretrained|RUN/best.weights.h5 --out result.json
"""
from __future__ import annotations

import argparse
import glob
import itertools
import json
from pathlib import Path

import mir_eval
import numpy as np

from bp_common import (
    build_model,
    notes_to_strings_estimated,
    notes_to_strings_oracle,
    output_to_notes,
    predict_full,
    string_error_rate,
)

GRID = list(itertools.product([0.3, 0.5, 0.7, 0.8, 0.9, 0.95], [0.2, 0.3, 0.5, 0.7], [0.0, 0.08, 0.15]))


def midi_hz(m):
    return 440.0 * 2.0 ** ((np.asarray(m, float) - 69.0) / 12.0)


def load_model(weights: str):
    model = build_model(pretrained=True)
    if weights != "pretrained":
        model.load_weights(weights)
    return model


def clip_metrics(notes, ref_notes, meta):
    ref_int = np.round(ref_notes[:, 2])
    ref_iv = ref_notes[:, :2].astype(float)
    if notes:
        est = np.array(notes)
        est_iv = np.stack([est[:, 0], np.maximum(est[:, 1], est[:, 0] + 0.01)], 1)
        p, r, f, _ = mir_eval.transcription.precision_recall_f1_overlap(
            ref_iv, midi_hz(ref_int), est_iv, midi_hz(est[:, 2]), onset_tolerance=0.05, pitch_tolerance=50.0, offset_ratio=None
        )
    else:
        p = r = f = 0.0
    ref_seq = [int(s) for s in ref_notes[:, 3]]
    oracle = notes_to_strings_oracle(notes, meta["string_midi"])
    kignit = meta["kignit"]
    est_seq, tonic = notes_to_strings_estimated(notes, kignit) if notes else ([], -1)
    true_tonic = int(round(meta["string_midi"]["2"] if "2" in meta["string_midi"] else meta["string_midi"][2])) % 12
    return {
        "P": p,
        "R": r,
        "F1": f,
        "SER_oracle": string_error_rate(ref_seq, oracle),
        "SER_est": string_error_rate(ref_seq, est_seq),
        "tonic_ok": float(tonic == true_tonic),
        "n_ref": len(ref_seq),
        "n_est": len(notes),
    }


def run(model, files, grid):
    """Return {(on,fr): [metrics per clip]} for every threshold pair."""
    res = {g: [] for g in grid}
    for f in files:
        z = np.load(f)
        audio = z["audio"].astype(np.float32) / 32767.0
        meta = json.loads(str(z["meta"]))
        out = predict_full(model, audio)
        for g in grid:
            notes = output_to_notes(out, onset_thresh=g[0], frame_thresh=g[1], merge_s=g[2])
            m = clip_metrics(notes, z["notes"], meta)
            m["augmented"] = meta.get("augmented", True)
            m["file"] = Path(f).name
            m["song"] = meta.get("source")
            res[g].append(m)
    return res


def summarize(rows):
    keys = ["P", "R", "F1", "SER_oracle", "SER_est", "tonic_ok"]
    return {k: float(np.mean([r[k] for r in rows])) for k in keys} | {"n_clips": len(rows)}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True)
    ap.add_argument("--weights", default="pretrained")
    ap.add_argument("--n_val", type=int, default=60)
    ap.add_argument("--thresholds", type=float, nargs=3, metavar=("ONSET", "FRAME", "MERGE_S"),
                    help="skip val tuning and use these")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    model = load_model(a.weights)

    if a.thresholds:
        best = tuple(a.thresholds)
        vres = {best: [{k: np.nan for k in ["P", "R", "F1", "SER_oracle", "SER_est", "tonic_ok"]}]}
    else:
        val_files = sorted(glob.glob(f"{a.data}/val/*.npz"))[: a.n_val]
        vres = run(model, val_files, GRID)
        best = min(GRID, key=lambda g: np.mean([r["SER_oracle"] for r in vres[g]]))
    print("best thresholds on val (onset, frame, merge_s):", best, summarize(vres[best]), flush=True)

    test_files = sorted(glob.glob(f"{a.data}/test/*.npz"))
    tres = run(model, test_files, [best])[best]
    summary = {
        "weights": a.weights,
        "thresholds": {"onset": best[0], "frame": best[1], "merge_s": best[2]},
        "val": summarize(vres[best]),
        "test_all": summarize(tres),
        "test_clean": summarize([r for r in tres if not r["augmented"]]),
        "test_augmented": summarize([r for r in tres if r["augmented"]]),
        "test_rows": tres,
    }
    print(json.dumps({k: v for k, v in summary.items() if k != "test_rows"}, indent=1))
    Path(a.out).parent.mkdir(parents=True, exist_ok=True)
    Path(a.out).write_text(json.dumps(summary, indent=1))


if __name__ == "__main__":
    main()
