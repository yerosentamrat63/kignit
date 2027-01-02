"""Render the synthetic Begena dataset.

Songs are split by hymn id so the test set only contains hymns never heard in
training. Train clips are (a) contiguous line ranges of train hymns and (b)
extra phrases sampled from a string-bigram model fitted on train hymns, each
rendered with random kignit/tonic/tempo/timbre and augmented.

Output: <out>/<split>/<clip>.npz with ``audio`` (int16, 22.05 kHz),
``notes`` (N x 4: onset_s, offset_s, midi_exact, string) and ``meta`` (json).

    python make_dataset.py --out DATA_DIR --train 4000 --val 300
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import sys
from multiprocessing import Pool
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from notation import KIGNIT_INTERVALS, Event, load_notated_songs, transition_counts  # noqa: E402
from synth import PROFILES, SR, augment, perform  # noqa: E402

KIGNITS = list(KIGNIT_INTERVALS)


def split_of(song_id: str) -> str:
    h = int(hashlib.md5(song_id.encode()).hexdigest(), 16) % 100
    if h < 13:
        return "test"
    if h < 21:
        return "val"
    return "train"


def sample_phrase_lines(trans: np.ndarray, rng: np.random.Generator) -> list:
    p = trans / trans.sum(axis=1, keepdims=True)
    lines = []
    for _ in range(rng.integers(2, 7)):
        ev = []
        prev = 0
        for i in range(rng.integers(6, 24)):
            s = int(rng.choice(6, p=p[prev]))
            if s == 0:
                s = int(rng.integers(1, 6))
            ev.append(Event("pluck", s))
            prev = s
            r = rng.random()
            if r < 0.15:
                ev.append(Event("hold"))
            elif r < 0.35:
                ev.append(Event("chunk"))
        ev.append(Event("line"))
        lines.append(ev)
    return lines


def _job(args):
    out_dir, split, idx, seed, song, trans, mode, clean_frac, profile = args
    rng = np.random.default_rng(seed)
    if mode == "song":
        lines = song["events"]
        if song.get("variant_events") and rng.random() < 0.3:  # another book's notation
            lines = song["variant_events"][int(rng.integers(len(song["variant_events"])))]
        start = int(rng.integers(0, len(lines)))
        lines = lines[start:] + lines[:start]
        kignit = song["kignit"]
        if kignit not in KIGNIT_INTERVALS or rng.random() < 0.3:
            kignit = str(rng.choice(KIGNITS))
        src = song["id"]
    elif mode == "full":  # test: whole song from the top, song's own kignit
        lines = song["events"]
        kignit = song["kignit"] if song["kignit"] in KIGNIT_INTERVALS else "selamta"
        src = song["id"]
    else:
        lines = sample_phrase_lines(trans, rng)
        kignit = str(rng.choice(KIGNITS))
        src = "markov"
    max_dur = 60.0 if mode == "full" else float(rng.uniform(12, 30))
    r = perform(lines, kignit, rng, max_duration=max_dur, profile=PROFILES[profile])
    aug = rng.random() >= clean_frac if split == "train" else rng.random() < 0.8
    audio = augment(r.audio, rng, PROFILES[profile]) if aug else r.audio
    notes = np.array(
        [(on, off, m, s) for (on, off, m), s in zip(r.notes, r.meta["strings_seq"])],
        dtype=np.float32,
    ).reshape(-1, 4)
    meta = {**r.meta, "source": src, "mode": mode, "augmented": bool(aug), "seed": seed, "profile": profile}
    path = Path(out_dir) / split / f"{split}_{idx:05d}.npz"
    np.savez(
        path,
        audio=(np.clip(audio, -1, 1) * 32767).astype(np.int16),
        notes=notes,
        meta=json.dumps(meta),
    )
    return len(audio) / SR


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--train", type=int, default=4000)
    ap.add_argument("--val", type=int, default=300)
    ap.add_argument("--test_variants", type=int, default=3)
    ap.add_argument("--markov_frac", type=float, default=0.4)
    ap.add_argument("--workers", type=int, default=os.cpu_count())
    ap.add_argument("--seed", type=int, default=1234)
    ap.add_argument("--clean_frac", type=float, default=0.2, help="share of un-augmented train clips")
    ap.add_argument("--profile", default="v2", choices=list(PROFILES), help="synth.PROFILES entry to draw from")
    ap.add_argument("--splits", default="train,val,test", help="which splits to render")
    a = ap.parse_args()

    songs = load_notated_songs()
    by_split = {"train": [], "val": [], "test": []}
    for s in songs:
        by_split[split_of(s["id"])].append(s)
    print({k: len(v) for k, v in by_split.items()})
    trans = transition_counts(by_split["train"])
    for sp in by_split:
        (Path(a.out) / sp).mkdir(parents=True, exist_ok=True)
    (Path(a.out) / "splits.json").write_text(
        json.dumps({k: [s["id"] for s in v] for k, v in by_split.items()}, indent=1)
    )

    rng = np.random.default_rng(a.seed)
    jobs = []
    for sp, n in (("train", a.train), ("val", a.val)):
        for i in range(n):
            if rng.random() < a.markov_frac:
                jobs.append((a.out, sp, i, int(rng.integers(1 << 31)), None, trans, "markov", a.clean_frac, a.profile))
            else:
                song = by_split[sp][int(rng.integers(len(by_split[sp])))]
                jobs.append((a.out, sp, i, int(rng.integers(1 << 31)), song, trans, "song", a.clean_frac, a.profile))
    i = 0
    for song in by_split["test"]:
        for _ in range(a.test_variants):
            jobs.append((a.out, "test", i, int(rng.integers(1 << 31)), song, trans, "full", a.clean_frac, a.profile))
            i += 1
    keep = set(a.splits.split(","))
    jobs = [j for j in jobs if j[1] in keep]
    with Pool(a.workers) as pool:
        total = 0.0
        for k, d in enumerate(pool.imap_unordered(_job, jobs, chunksize=4)):
            total += d
            if k % 500 == 0:
                print(f"{k}/{len(jobs)} clips, {total / 3600:.2f} h", flush=True)
    print(f"done: {len(jobs)} clips, {total / 3600:.2f} h audio")


if __name__ == "__main__":
    main()
