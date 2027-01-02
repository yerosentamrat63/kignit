"""What the app's user would see on real recordings: old extractor vs the note model.

Follows the app: the recording is decoded at 16 kHz (or 22.05 kHz, app22), at most 2
minutes are analysed at a time, and the kignit and tonic come from the app's own
detector, not from the hymn book. The app's Dart code runs unmodified (dart_bench).
Every recording is transcribed by the weights that never saw its hymn ({fold}).

    python eval_app_path.py --real real_audio/manifest.json --weights runs/ft_{fold}/last.weights.h5 --work runs/app_path --dart C:/flutter/bin/dart.bat
"""
from __future__ import annotations

import argparse
import json
import shutil
import subprocess
from pathlib import Path

import numpy as np
import soundfile as sf
from scipy.signal import lfilter, resample_poly

from eval_real import boot_ci, foreign_lines, line_ser
from notation import DEGREE_TO_STRING, load_notated_songs, string_sequence
from pseudo_label import fold_of

SR, APP_SR, SEGMENT_S = 22050, 16000, 120
# scales of the app's detector (lib/core/pitch.dart)
APP_SCALES = {"tizitaMajor": [0, 2, 4, 7, 9], "tizitaMinor": [0, 2, 3, 7, 8], "batiMajor": [0, 4, 5, 7, 11],
              "batiMinor": [0, 3, 5, 7, 10], "ambassel": [0, 1, 5, 7, 8], "anchihoye": [0, 1, 5, 6, 9]}


# The index arithmetic below is in floats on purpose: NumPy 1.x integers are 32-bit on
# Windows and overflow within seconds of audio.
def app_upsample(x16):
    """audio_preprocessor.dart's resampler for 16 kHz -> 22.05 kHz (linear)."""
    n = round(len(x16) * SR / APP_SR)
    return np.interp(np.arange(n) * (APP_SR / SR), np.arange(len(x16)), x16).astype(np.float32)


def app_decode(x, rate):
    """MainActivity.kt's decoder for a 44.1 kHz file: one gentle low-pass, then linear."""
    up = resample_poly(x, 2, 1)
    w = 2 * np.pi * 0.42 * rate / (2 * SR)
    al = np.sin(w) / np.sqrt(2)
    b, a = [(1 - np.cos(w)) / 2, 1 - np.cos(w), (1 - np.cos(w)) / 2], [1 + al, -2 * np.cos(w), 1 - al]
    n = int(len(up) * rate / (2 * SR))
    y = np.interp(np.arange(n) * (2 * SR / rate), np.arange(len(up)), lfilter(b, a, up))
    return (np.round(np.clip(y, -1, 1) * 32767) / 32767).astype(np.float32)


def segments(path):
    audio, _ = sf.read(path, dtype="float32")
    for i in range(0, len(audio), SEGMENT_S * SR):
        seg = audio[i : i + SEGMENT_S * SR]
        if len(seg) >= 10 * SR:
            yield i // (SEGMENT_S * SR), seg


def run_models(recs, weights, out, onset, frame):
    import tensorflow as tf

    from bp_common import build_model, output_to_notes, predict_full

    state = json.loads(out.read_text()) if out.exists() else {}
    for fold in range(3):
        todo = [m for m in recs if fold_of(m["song_id"]) == fold and m["song_id"] not in state]
        if not todo:
            continue
        model = build_model(True)
        model.load_weights(weights.format(fold=fold))
        fast = tf.function(lambda x: model(x, training=False), reduce_retracing=True)
        run = lambda a: output_to_notes(predict_full(lambda x, training=False: fast(tf.constant(x)), a), onset, frame, merge_s=0.15)
        for m in todo:
            row = []
            for _, seg in segments(m["file"]):
                row.append({"full": run(seg), "app16": run(app_upsample(app_decode(seg, APP_SR))), "app22": run(app_decode(seg, SR))})
            state[m["song_id"]] = row
            out.write_text(json.dumps(state))
        print("fold", fold, "transcribed", flush=True)
    return state


def run_dart(recs, work, dart):
    from bench_dart_extractor import prepare_harness

    out = work / "dart.json"
    if out.exists():
        return json.loads(out.read_text())
    h = work / "dart_bench"
    if h.exists():
        shutil.rmtree(h)
    prepare_harness(work)
    subprocess.run([dart, "pub", "get"], cwd=h, check=True, capture_output=True)
    exe = work / "bench.exe"
    subprocess.run([dart, "compile", "exe", "bin/bench.dart", "-o", str(exe)], cwd=h, check=True, capture_output=True)
    state = {}
    for m in recs:  # a few MB per recording on disk at a time
        items = []
        for k, seg in segments(m["file"]):
            f = work / f"seg{k}.f32"
            app_decode(seg, APP_SR).tofile(f)
            items.append({"file": str(f), "sr": APP_SR, "kignit": "tizita", "tonic": 0, "modes": ["auto"]})
        (work / "man.json").write_text(json.dumps(items))
        subprocess.run([str(exe), str(work / "man.json"), str(work / "res.json")], check=True, capture_output=True)
        state[m["song_id"]] = [r["auto"] for r in json.loads((work / "res.json").read_text())]
        for it in items:
            Path(it["file"]).unlink()
    out.write_text(json.dumps(state))
    return state


def tonic_of(notes, iv):
    hist = np.zeros(12)
    for n in notes:
        hist[n[2] % 12] += 1
    return int(np.argmax([hist[[(t + i) % 12 for i in iv]].sum() + 0.5 * hist[t] for t in range(12)]))


def strings(notes, tonic, iv):
    return [DEGREE_TO_STRING[min(range(5), key=lambda d: abs(((n[2] - tonic - iv[d]) + 6) % 12 - 6))] for n in notes]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--real", required=True)
    ap.add_argument("--weights", required=True)
    ap.add_argument("--work", required=True)
    ap.add_argument("--dart", default="dart")
    ap.add_argument("--onset", type=float, default=0.9)
    ap.add_argument("--frame", type=float, default=0.6)
    ap.add_argument("--exclude", nargs="*", default=[])
    ap.add_argument("--step", choices=["model", "dart", "report"], default="report")
    a = ap.parse_args()
    from notation import KIGNIT_INTERVALS

    work = Path(a.work).resolve()
    work.mkdir(parents=True, exist_ok=True)
    recs = [m for m in json.loads(Path(a.real).read_text(encoding="utf-8")) if m["song_id"] not in a.exclude]
    if a.step == "dart":
        return run_dart(recs, work, a.dart)
    notes = run_models(recs, a.weights, work / "notes.json", a.onset, a.frame)
    if a.step == "model":
        return
    old = run_dart(recs, work, a.dart)

    songs = {s["id"]: s for s in load_notated_songs()}
    pool = [(sid, string_sequence(l)) for sid, s in songs.items() for l in s["events"]]
    rows = {}
    for m in recs:
        sid = m["song_id"]
        s = songs[sid]
        lines = [string_sequence(l) for l in s["events"]]
        foreign = foreign_lines(sid, lines, pool, np.random.default_rng(int(sid[1:])))
        book = KIGNIT_INTERVALS[s["kignit"]]
        hyps = {"old extractor": [p[2] for o in old[sid] for p in o["plucks"]]}
        for src, what in (("app16", "16 kHz audio"), ("app22", "22 kHz audio"), ("full", "clean 22 kHz")):
            flat = [n for seg in notes[sid] for n in seg[src]]
            hyps[f"model, {what}, app's scale"] = [
                x for seg, o in zip(notes[sid], old[sid]) for x in strings(seg[src], o["tonic"], APP_SCALES[o["kignit"]])]
            hyps[f"model, {what}, book's scale"] = strings(flat, tonic_of(flat, book), book)
        for k, h in hyps.items():
            own = line_ser(lines, h)
            rows.setdefault(k, []).append([own, float(np.mean([line_ser(f, h) for f in foreign])) - own, len(h) / m["duration"]])
    rows = {k: np.array(v) for k, v in rows.items()}
    for k, r in rows.items():
        ci = boot_ci(r[:, 1])
        print(f"{k:38s} line error {r[:, 0].mean():.3f}  gap {r[:, 1].mean():+.3f} [{ci[0]:+.3f}, {ci[1]:+.3f}]  "
              f"right hymn better {np.mean(r[:, 1] > 0):.0%}  notes/s {r[:, 2].mean():.2f}")
    (work / "report.json").write_text(json.dumps({"songs": [m["song_id"] for m in recs], **{k: v.tolist() for k, v in rows.items()}}))


if __name__ == "__main__":
    main()
