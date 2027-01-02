"""Turn real recordings into training clips by aligning transcriptions to the notation.

Each notated line is searched for in the transcribed string sequence (semi-global
alignment, repeatedly, since lines are sung several times). Stretches that follow
the line closely become training clips:

* plucks that agree with the notation are kept as labels;
* extra detected notes (mostly the singer) are dropped, which is what teaches the
  model to ignore the voice;
* their start times are moved to the attack heard in the audio (``attack_times``);
* stretches with too many missing or wrong plucks are not used at all.

Every clip starts just before its first confirmed pluck and ends just after its
last, so no unlabelled playing is presented as silence. Output has the format of
make_dataset.py, with one sub-folder per fold so a hymn is never both trained and
tested on (folds are by hymn id).

    python pseudo_label.py --real real_audio/manifest.json --notes runs/real_v1.notes.json --out data_real
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
import soundfile as sf

from notation import load_notated_songs, string_sequence

SR = 22050


def fold_of(song_id: str, k: int = 3) -> int:
    return int(hashlib.md5(("fold" + song_id).encode()).hexdigest(), 16) % k


def align(line, hyp):
    """Best semi-global alignment: (cost, [(line index or None, hyp index or None), ...])."""
    n, m = len(line), len(hyp)
    D = np.zeros((n + 1, m + 1), int)
    D[:, 0] = np.arange(n + 1)
    for i in range(1, n + 1):
        for j in range(1, m + 1):
            D[i, j] = min(D[i - 1, j] + 1, D[i, j - 1] + 1, D[i - 1, j - 1] + (line[i - 1] != hyp[j - 1]))
    j = int(np.argmin(D[n]))
    cost, i, path = int(D[n, j]), n, []
    while i > 0:
        if j > 0 and D[i, j] == D[i - 1, j - 1] + (line[i - 1] != hyp[j - 1]):
            i, j = i - 1, j - 1
            path.append((i, j))
        elif j > 0 and D[i, j] == D[i, j - 1] + 1:
            j -= 1
            path.append((None, j))
        else:
            i -= 1
            path.append((i, None))
    return cost, path[::-1]


def stretches(lines, hyp, times, max_cost, min_len):
    """Confident, non-overlapping matches: [(hyp indices that agree, cost / length)]."""
    free = np.ones(len(hyp), bool)
    found = []
    for line in lines:
        if len(line) < min_len:
            continue
        masked = [h if f else -1 for h, f in zip(hyp, free)]
        for _ in range(8):  # a line is usually repeated
            cost, path = align(line, masked)
            if cost / len(line) > max_cost:
                break
            used = [j for _, j in path if j is not None]
            agree = [j for i, j in path if i is not None and j is not None and line[i] == masked[j]]
            lo, hi = min(used), max(used)
            gaps = np.diff([times[j] for j in agree])
            if len(agree) > 3 and gaps.max() < 4.0:  # not glued together across a pause
                found.append((agree, cost / len(line)))
            for j in range(lo, hi + 1):
                masked[j] = -1
                free[j] = False
    return found


def fine_pitch(audio, labels):
    """Semitone offset of each string from its rounded pitch, measured in the audio.

    Real begenas are not tuned to A440, and the contour target has 1/3-semitone
    bins. Per pluck: harmonic sum over the 0.35 s after the attack; per string:
    the median, which a singer on other pitches does not move much.
    """
    n, pad = int(0.35 * SR), 1 << 16
    win, offs = np.hanning(n), np.arange(-0.6, 0.61, 0.04)
    per = {}
    for on, _, midi, s in labels:
        i = int((on + 0.03) * SR)
        seg = audio[i : i + n]
        if len(seg) < n:
            continue
        X = np.log(np.abs(np.fft.rfft(seg * win, pad)) + 1e-5)
        f = 440 * 2 ** ((midi + offs - 69) / 12)
        h = np.arange(1, 21)[:, None] * f[None]
        idx = np.round(h * pad / SR).astype(int)
        per.setdefault((int(s), int(midi)), []).append(offs[np.argmax(X[idx].sum(0))])
    return {k: float(np.clip(np.median(v), -0.49, 0.49)) for k, v in per.items()}


def attack_times(audio, onsets, midis, before=0.15, after=0.04):
    """Move detected onsets to where the string is actually struck.

    The transcriber notices a softly speaking real string tens of milliseconds
    late, and a model trained on such labels learns the delay. The attack is the
    fastest rise of energy at the note's harmonics shortly before (or just after)
    the detected onset; where none stands out, the recording's median shift is used.
    """
    from scipy.signal import stft

    hop, lag, bias = 64, 8, 0.006  # rise over 23 ms; bias measured on synthetic clips
    shift = np.full(len(onsets), np.nan)
    for k, (on, midi) in enumerate(zip(onsets, midis)):
        lo = on - before
        if k and onsets[k - 1] + 0.05 > lo:  # don't land on the previous pluck
            lo = onsets[k - 1] + 0.05
        a = max(0, int((lo - 0.06) * SR))
        seg = audio[a : int((on + after + 0.03) * SR)]
        if len(seg) < 1024 + lag * hop or on <= lo:
            continue
        _, t, Z = stft(seg, SR, nperseg=1024, noverlap=1024 - hop, boundary=None, padded=False)
        h = 440 * 2 ** ((midi - 69) / 12) * np.arange(1, 16)
        e = np.log(np.abs(Z[np.round(h[h < 5000] * 1024 / SR).astype(int)]).sum(0) + 1e-3)
        rise, mid = e[lag:] - e[:-lag], a / SR + t[:-lag] + lag * hop / SR / 2
        ok = (mid >= lo) & (mid <= on + after)
        if ok.any() and rise[ok].max() > 0.25:
            shift[k] = mid[ok][np.argmax(rise[ok])] + bias - on
    return np.asarray(onsets) + np.where(np.isnan(shift), np.nanmedian(shift) if np.isfinite(shift).any() else 0.0, shift)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--real", required=True)
    ap.add_argument("--notes", required=True, help="cache written by transcribe_real.py / eval_real.py")
    ap.add_argument("--out", required=True)
    ap.add_argument("--max_cost", type=float, default=0.2, help="edits per notated pluck allowed in a stretch")
    ap.add_argument("--min_len", type=int, default=10, help="shortest notated line used (short ones match by chance)")
    ap.add_argument("--exclude", nargs="*", default=[])
    ap.add_argument("--dry", action="store_true", help="only count")
    a = ap.parse_args()
    from bp_common import notes_to_strings_estimated

    songs = {s["id"]: s for s in load_notated_songs()}
    notes = json.loads(Path(a.notes).read_text())["notes"]
    rng = np.random.default_rng(0)
    others = [string_sequence(l) for s in songs.values() for l in s["events"]]
    total = chance = 0.0
    n_clips, per_song, offsets, moved = 0, {}, [], []
    for m in json.loads(Path(a.real).read_text(encoding="utf-8")):
        if m["file"] not in notes or m["song_id"] in a.exclude:
            continue
        s, ns = songs[m["song_id"]], notes[m["file"]]
        hyp, _ = notes_to_strings_estimated(ns, s["kignit"])
        times = [n[0] for n in ns]
        lines = [string_sequence(l) for l in s["events"]]
        found = stretches(lines, hyp, times, a.max_cost, a.min_len)
        # the same search with other hymns' lines tells how many of these are luck
        fake = [x for x in (others[i] for i in rng.permutation(len(others))) if len(x) >= a.min_len][: sum(len(l) >= a.min_len for l in lines)]
        secs = lambda f: sum(times[g[-1]] - times[g[0]] for g, _ in f)
        total, chance = total + secs(found), chance + secs(stretches(fake, hyp, times, a.max_cost, a.min_len))
        per_song[m["song_id"]] = round(secs(found))
        if a.dry or not found:
            continue
        audio, _ = sf.read(m["file"], dtype="float32")
        out = Path(a.out) / f"fold{fold_of(m['song_id'])}"
        out.mkdir(parents=True, exist_ok=True)
        off = fine_pitch(audio, [(ns[j][0], 0, ns[j][2], hyp[j]) for agree, _ in found for j in agree])
        offsets.append(np.median(list(off.values())))
        struck = {}
        for agree, _ in found:
            new = attack_times(audio, [times[j] for j in agree], [ns[j][2] for j in agree])
            struck.update(zip(agree, np.maximum.accumulate(new)))
        moved += [struck[j] - times[j] for j in struck]
        for k, (agree, cost) in enumerate(found):
            t0, t1 = max(0.0, struck[agree[0]] - 0.15), times[agree[-1]] + 0.25
            lab = np.array([(struck[j] - t0, min(ns[j][1], t1) - t0, ns[j][2] + off.get((hyp[j], ns[j][2]), 0.0), hyp[j]) for j in agree], np.float32)
            clip = audio[int(t0 * SR) : int(t1 * SR)]
            np.savez(out / f"{m['song_id']}_{k:02d}.npz", audio=(np.clip(clip, -1, 1) * 32767).astype(np.int16), notes=lab,
                     meta=json.dumps({"source": m["song_id"], "kignit": s["kignit"], "cost": cost, "mode": "real"}))
            n_clips += 1
    got = [s for s, v in per_song.items() if v]
    print(f"{total / 60:.1f} min of confident playing from {len(got)} of {len(per_song)} recordings ({n_clips} clips); "
          f"the same search with other hymns' lines finds {chance / 60:.1f} min ({chance / max(total, 1e-9):.0%})")
    if offsets:
        print("tuning offset per recording, semitones (quartiles):", np.round(np.quantile(offsets, [0, 0.25, 0.5, 0.75, 1]), 2))
        print("onsets moved to the attack, ms (quartiles):", np.round(1000 * np.quantile(moved, [0.25, 0.5, 0.75])).astype(int))


if __name__ == "__main__":
    main()
