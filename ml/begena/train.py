"""Fine-tune Basic Pitch on synthetic Begena audio.

Starts from Spotify's ICASSP-2022 weights (``--init pretrained``) or from
random init (``--init scratch``, for the ablation). Targets follow Basic
Pitch's own layout: onset / note (88 semitone bins from A0) and contour
(264 bins, 3 per semitone) at 86 frames/s over 2-second windows.

    python train.py --data DATA_DIR --out RUN_DIR --steps 6000
"""
from __future__ import annotations

import argparse
import glob
import json
import time
from pathlib import Path

import numpy as np
import tensorflow as tf

from bp_common import build_model
from basic_pitch import models as bp_models
from basic_pitch.constants import (
    ANNOT_N_FRAMES,
    ANNOTATIONS_FPS,
    AUDIO_N_SAMPLES,
    AUDIO_SAMPLE_RATE,
    N_FREQ_BINS_CONTOURS,
    N_FREQ_BINS_NOTES,
)

MIDI_A0 = 21


def load_split(data_dir: str, split: str):
    clips = []
    for f in sorted(glob.glob(f"{data_dir}/{split}/*.npz")):
        z = np.load(f)
        clips.append((z["audio"], z["notes"]))
    return clips


def make_targets(notes: np.ndarray, t0: float):
    onset = np.zeros((ANNOT_N_FRAMES, N_FREQ_BINS_NOTES), np.float32)
    note = np.zeros_like(onset)
    contour = np.zeros((ANNOT_N_FRAMES, N_FREQ_BINS_CONTOURS), np.float32)
    for on, off, midi, _ in notes:
        a = int(round((on - t0) * ANNOTATIONS_FPS))
        b = int(round((off - t0) * ANNOTATIONS_FPS))
        if b < 0 or a >= ANNOT_N_FRAMES:
            continue
        pb = int(round(midi)) - MIDI_A0
        cb = int(round((midi - MIDI_A0) * 3))
        if not (0 <= pb < N_FREQ_BINS_NOTES):
            continue
        lo, hi = max(a, 0), min(b + 1, ANNOT_N_FRAMES)
        note[lo:hi, pb] = 1.0
        if 0 <= cb < N_FREQ_BINS_CONTOURS:
            contour[lo:hi, cb] = 1.0
        if 0 <= a < ANNOT_N_FRAMES:
            onset[a, pb] = 1.0
    return onset, note, contour


def window_generator(clips, seed):
    rng = np.random.default_rng(seed)
    while True:
        audio, notes = clips[rng.integers(len(clips))]
        n = len(audio)
        if n <= AUDIO_N_SAMPLES:
            start = 0
        else:
            start = int(rng.integers(0, n - AUDIO_N_SAMPLES))
        x = audio[start : start + AUDIO_N_SAMPLES].astype(np.float32) / 32767.0
        if len(x) < AUDIO_N_SAMPLES:
            x = np.pad(x, (0, AUDIO_N_SAMPLES - len(x)))
        # random gain (the model log-normalises, but keep it realistic)
        x *= rng.uniform(0.3, 1.0) / (np.abs(x).max() + 1e-6)
        onset, note, contour = make_targets(notes, start / AUDIO_SAMPLE_RATE)
        yield x[:, None], {"onset": onset, "note": note, "contour": contour}


def dataset(clips, batch, seed):
    sig = (
        tf.TensorSpec((AUDIO_N_SAMPLES, 1), tf.float32),
        {
            "onset": tf.TensorSpec((ANNOT_N_FRAMES, N_FREQ_BINS_NOTES), tf.float32),
            "note": tf.TensorSpec((ANNOT_N_FRAMES, N_FREQ_BINS_NOTES), tf.float32),
            "contour": tf.TensorSpec((ANNOT_N_FRAMES, N_FREQ_BINS_CONTOURS), tf.float32),
        },
    )
    ds = tf.data.Dataset.from_generator(lambda: window_generator(clips, seed), output_signature=sig)
    return ds.batch(batch).prefetch(4)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--init", choices=["pretrained", "scratch"], default="pretrained")
    ap.add_argument("--steps", type=int, default=6000)
    ap.add_argument("--steps_per_epoch", type=int, default=250)
    ap.add_argument("--batch", type=int, default=16)
    ap.add_argument("--lr", type=float, default=3e-4)
    ap.add_argument("--positive_onset_weight", type=float, default=0.5)
    ap.add_argument("--unweighted_onset", action="store_true", help="plain BCE for onsets")
    ap.add_argument("--seed", type=int, default=0)
    a = ap.parse_args()
    tf.keras.utils.set_random_seed(a.seed)

    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    train = load_split(a.data, "train")
    val = load_split(a.data, "val")
    print(f"train clips {len(train)}, val clips {len(val)}", flush=True)

    model = build_model(pretrained=(a.init == "pretrained"))
    epochs = max(1, a.steps // a.steps_per_epoch)
    sched = tf.keras.optimizers.schedules.CosineDecay(a.lr, decay_steps=epochs * a.steps_per_epoch, alpha=0.05)
    model.compile(
        optimizer=tf.keras.optimizers.Adam(sched),
        loss=bp_models.loss(label_smoothing=0.2, weighted=not a.unweighted_onset, positive_weight=a.positive_onset_weight),
    )

    # fixed validation batches for a stable val loss
    vgen = window_generator(val, seed=999)
    vx, vy = [], {"onset": [], "note": [], "contour": []}
    for _ in range(256):
        x, y = next(vgen)
        vx.append(x)
        for k in vy:
            vy[k].append(y[k])
    vx = np.stack(vx)
    vy = {k: np.stack(v) for k, v in vy.items()}
    print("initial val loss:", model.evaluate(vx, vy, batch_size=32, verbose=0), flush=True)

    t0 = time.time()
    hist = model.fit(
        dataset(train, a.batch, a.seed),
        steps_per_epoch=a.steps_per_epoch,
        epochs=epochs,
        validation_data=(vx, vy),
        validation_batch_size=32,
        callbacks=[
            tf.keras.callbacks.ModelCheckpoint(str(out / "best.weights.h5"), save_best_only=True, save_weights_only=True),
            tf.keras.callbacks.CSVLogger(str(out / "history.csv")),
        ],
        verbose=2,
    )
    model.save_weights(str(out / "last.weights.h5"))
    (out / "train_config.json").write_text(json.dumps({**vars(a), "train_seconds": time.time() - t0}, indent=1))
    print(f"done in {(time.time() - t0) / 60:.1f} min; best val loss {min(hist.history['val_loss']):.4f}")


if __name__ == "__main__":
    main()
