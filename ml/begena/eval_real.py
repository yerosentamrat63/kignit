"""Weakly-labelled evaluation on real recordings of notated hymns.

Real performances repeat and reorder sections, and the notation has no timing,
so we score each notated line against its best-matching stretch of the
transcribed string sequence (semi-global alignment: free start/end in the
transcription). ``line_SER`` = mean over lines of alignment cost / line length.

A line can match a long transcription by chance, so two baselines are reported:

* ``random_line_SER``: a random string sequence of the same length;
* ``foreign_line_SER``: the same transcription scored against lines of *other*
  hymns with the same length. This is the one that matters. It keeps the real
  melody statistics, so ``gap`` = foreign - own is > 0 only if the transcription
  carries information about the hymn that was actually played.

CIs are 95% bootstraps over recordings. Transcriptions are cached next to
``--out`` so re-scoring is instant.

    python eval_real.py --real real_audio/manifest.json --out results/real_v2.json             # v2 defaults
    python eval_real.py --real real_audio/manifest.json --weights pretrained --onset 0.7 --frame 0.5 --out results/real_zeroshot.json
"""
from __future__ import annotations

import argparse
import json
from multiprocessing import Pool
from pathlib import Path

import numpy as np
from numba import njit

from notation import load_notated_songs, string_sequence

N_FOREIGN = 40  # foreign lines drawn per own line


@njit(cache=True)
def _semiglobal(line, hyp):
    n = line.shape[0]
    prev = np.arange(n + 1)  # column for empty hyp prefix
    cur = np.zeros(n + 1, np.int64)
    best = prev[n]
    for h in hyp:
        cur[0] = 0  # free start
        for i in range(1, n + 1):
            cur[i] = min(prev[i] + 1, cur[i - 1] + 1, prev[i - 1] + (line[i - 1] != h))
        best = min(best, cur[n])
        prev, cur = cur, prev
    return best


def semiglobal_cost(line, hyp) -> int:
    """Min edit distance of ``line`` against any substring of ``hyp``."""
    return int(_semiglobal(np.asarray(line, np.int64), np.asarray(hyp, np.int64)))


def line_ser(lines, hyp) -> float:
    return float(np.mean([semiglobal_cost(l, hyp) / len(l) for l in lines if len(l)]))


def foreign_lines(song_id, lines, pool, rng):
    """For each own line, lines of other hymns with (nearly) the same length."""
    out = []
    for l in lines:
        for tol in (0, 1, 2, 4, 8, 99):
            c = [x for sid, x in pool if sid != song_id and abs(len(x) - len(l)) <= tol]
            if len(c) >= 15:
                break
        out.append([c[i] for i in rng.choice(len(c), size=N_FOREIGN)])
    return out


def score(hyp, lines, foreign, rng) -> dict:
    rand = rng.choice([1, 2, 3, 4, 5], size=len(hyp), p=[0.17, 0.31, 0.17, 0.16, 0.19])
    own = line_ser(lines, hyp)
    fore = float(np.mean([line_ser(f, hyp) for f in foreign]))
    return {"line_SER": own, "foreign_line_SER": fore, "random_line_SER": line_ser(lines, rand), "gap": fore - own}


def boot_ci(x, n=4000, seed=0):
    x = np.asarray(x, float)
    b = np.random.default_rng(seed).choice(x, (n, len(x))).mean(1)
    return [float(np.quantile(b, 0.025)), float(np.quantile(b, 0.975))]


_W = {}


def _init_worker(weights, threads):
    import tensorflow as tf

    from bp_common import build_model

    tf.config.threading.set_intra_op_parallelism_threads(threads)
    tf.config.threading.set_inter_op_parallelism_threads(1)
    _W["model"] = build_model(True)
    if weights != "pretrained":
        _W["model"].load_weights(weights)


def _transcribe_one(args):
    f, onset, frame, merge = args
    import soundfile as sf

    from bp_common import output_to_notes, predict_full

    audio, sr = sf.read(f, dtype="float32")
    assert sr == 22050 and audio.ndim == 1, f
    return f, [[round(x, 3) for x in n] for n in output_to_notes(predict_full(_W["model"], audio, batch=16), onset, frame, merge_s=merge)]


def transcribe(files, weights, onset, frame, merge, cache, workers=4):
    """{file: [[onset, offset, midi, amp], ...]}, reusing ``cache`` if it matches."""
    key = {"weights": Path(weights).name, "onset": onset, "frame": frame, "merge": merge}
    have = {}
    if cache.exists():
        c = json.loads(cache.read_text())
        have = c["notes"] if c["key"] == key else {}
    todo = [f for f in files if f not in have]
    if todo:
        workers = min(workers, len(todo))
        with Pool(workers, _init_worker, (weights, 2)) as pool:
            for i, (f, notes) in enumerate(pool.imap_unordered(_transcribe_one, [(f, onset, frame, merge) for f in todo])):
                have[f] = notes
                print(f"{i + 1}/{len(todo)} {Path(f).stem} {len(notes)} notes", flush=True)
                cache.write_text(json.dumps({"key": key, "notes": have}))
    return have


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--real", required=True)
    ap.add_argument("--weights", default=str(Path(__file__).resolve().parent / "models" / "begena_nmp_v2.weights.h5"), help="weights .h5 or 'pretrained' (zero-shot)")
    ap.add_argument("--onset", type=float, default=0.9)
    ap.add_argument("--frame", type=float, default=0.7)
    ap.add_argument("--merge", type=float, default=0.15)
    ap.add_argument("--workers", type=int, default=4)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    from bp_common import notes_to_strings_estimated

    songs = {s["id"]: s for s in load_notated_songs()}
    pool = [(sid, string_sequence(l)) for sid, s in songs.items() for l in s["events"]]
    manifest = json.loads(Path(a.real).read_text(encoding="utf-8"))
    out = Path(a.out)
    notes = transcribe([m["file"] for m in manifest], a.weights, a.onset, a.frame, a.merge, out.with_suffix(".notes.json"), a.workers)
    rows = []
    for m in manifest:
        s = songs[m["song_id"]]
        rng = np.random.default_rng(int(m["song_id"][1:]))  # same foreign lines for every model
        lines = [string_sequence(l) for l in s["events"]]
        hyp, tonic = notes_to_strings_estimated(notes[m["file"]], s["kignit"])
        rows.append({"song_id": s["id"], "confidence": m["confidence"], "kignit": s["kignit"], "n_notes": len(hyp), "notes_per_s": len(hyp) / m["duration"],
                     "tonic_pc": int(tonic), **score(hyp, lines, foreign_lines(s["id"], lines, pool, rng), rng)})
    mean = lambda k: float(np.mean([r[k] for r in rows]))
    summary = {
        "weights": Path(a.weights).name, "thresholds": [a.onset, a.frame, a.merge], "n_songs": len(rows),
        **{k: mean(k) for k in ("line_SER", "foreign_line_SER", "random_line_SER", "gap", "notes_per_s")},
        "gap_ci": boot_ci([r["gap"] for r in rows]),
        "share_gap_positive": float(np.mean([r["gap"] > 0 for r in rows])),
        "songs": rows,
    }
    out.write_text(json.dumps(summary, indent=1))
    print(json.dumps({k: v for k, v in summary.items() if k != "songs"}, indent=1))


if __name__ == "__main__":
    main()
