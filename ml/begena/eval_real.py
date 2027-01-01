"""Weakly-labelled evaluation on real recordings of notated hymns.

Real performances repeat and reorder sections, and the notation has no timing,
so we score each notated line against its best-matching stretch of the
transcribed string sequence (semi-global alignment: free start/end in the
transcription). ``line_SER`` = mean over lines of alignment cost / line length.
A random-sequence baseline is reported alongside, since short lines can match
by chance.

    python eval_real.py --real real_audio/manifest.json --out results/real_v2.json             # v2 defaults
    python eval_real.py --real real_audio/manifest.json --weights pretrained --onset 0.7 --frame 0.5 --out results/real_zeroshot.json
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

import librosa
import numpy as np

from bp_common import build_model, notes_to_strings_estimated, output_to_notes, predict_full
from notation import load_notated_songs, string_sequence


def semiglobal_cost(line: list[int], hyp: list[int]) -> int:
    """Min edit distance of ``line`` against any substring of ``hyp``."""
    n = len(line)
    prev = list(range(n + 1))  # column for empty hyp prefix
    best = prev[n]
    for h in hyp:
        cur = [0] * (n + 1)  # free start: cost 0 at row 0
        for i in range(1, n + 1):
            cur[i] = min(prev[i] + 1, cur[i - 1] + 1, prev[i - 1] + (line[i - 1] != h))
        best = min(best, cur[n])
        prev = cur
    return best


def line_ser(lines: list[list[int]], hyp: list[int]) -> float:
    return float(np.mean([semiglobal_cost(l, hyp) / len(l) for l in lines if l]))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--real", required=True)
    ap.add_argument("--weights", default=str(Path(__file__).resolve().parent / "models" / "begena_nmp_v2.weights.h5"), help="weights .h5 or 'pretrained' (zero-shot)")
    ap.add_argument("--onset", type=float, default=0.9)
    ap.add_argument("--frame", type=float, default=0.7)
    ap.add_argument("--merge", type=float, default=0.15)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    songs = {s["id"]: s for s in load_notated_songs()}
    model = build_model(True)
    if a.weights != "pretrained":
        model.load_weights(a.weights)
    rng = np.random.default_rng(0)
    rows = []
    for m in json.loads(Path(a.real).read_text(encoding="utf-8")):
        s = songs[m["song_id"]]
        lines = [string_sequence(l) for l in s["events"]]
        audio, _ = librosa.load(m["file"], sr=22050, mono=True)
        notes = output_to_notes(predict_full(model, audio), a.onset, a.frame, merge_s=a.merge)
        kignit = s["kignit"] if s["kignit"] != "selamta" else "tizita"
        hyp, tonic = notes_to_strings_estimated(notes, kignit)
        rand = list(rng.choice([1, 2, 3, 4, 5], size=len(hyp), p=[0.17, 0.31, 0.17, 0.16, 0.19]))
        rows.append({"song_id": s["id"], "n_notes": len(hyp), "line_SER": line_ser(lines, hyp), "random_line_SER": line_ser(lines, rand), "tonic_pc": tonic})
        print(rows[-1], flush=True)
    summary = {
        "weights": a.weights,
        "n_songs": len(rows),
        "line_SER": float(np.mean([r["line_SER"] for r in rows])),
        "random_line_SER": float(np.mean([r["random_line_SER"] for r in rows])),
        "songs": rows,
    }
    Path(a.out).write_text(json.dumps(summary, indent=1))
    print(json.dumps({k: v for k, v in summary.items() if k != "songs"}, indent=1))


if __name__ == "__main__":
    main()
