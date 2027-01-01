"""Shared helpers around Spotify's Basic Pitch (Apache-2.0, basic-pitch==0.4.0).

* build the trainable Keras model and load the ICASSP-2022 pretrained weights
* full-length inference with Basic Pitch's own windowing / unwrapping
* note events -> Begena string numbers (oracle or estimated tuning)
"""
from __future__ import annotations

import os
import sys
from pathlib import Path

os.environ.setdefault("TF_CPP_MIN_LOG_LEVEL", "3")

import numpy as np
import tensorflow as tf

import basic_pitch
from basic_pitch import models as bp_models
from basic_pitch import note_creation
from basic_pitch.constants import (
    ANNOTATIONS_FPS,
    AUDIO_N_SAMPLES,
    AUDIO_SAMPLE_RATE,
    FFT_HOP,
)
from basic_pitch.inference import unwrap_output, window_audio_file

sys.path.insert(0, str(Path(__file__).resolve().parent))
from notation import DEGREE_TO_STRING, KIGNIT_INTERVALS  # noqa: E402

PRETRAINED_DIR = Path(basic_pitch.__file__).parent / "saved_models" / "icassp_2022" / "nmp"
N_OVERLAP_FRAMES = 30


def build_model(pretrained: bool = True) -> tf.keras.Model:
    model = bp_models.model()
    if pretrained:
        sm = tf.saved_model.load(str(PRETRAINED_DIR))
        src = {v.name: v for v in sm.variables}
        for v in model.variables:
            v.assign(src[v.name])
    return model


def predict_full(model: tf.keras.Model, audio: np.ndarray, batch: int = 8) -> dict:
    """Run the model over a full mono 22.05 kHz signal (Basic Pitch windowing)."""
    overlap_len = N_OVERLAP_FRAMES * FFT_HOP
    hop = AUDIO_N_SAMPLES - overlap_len
    orig_len = audio.shape[0]
    padded = np.concatenate([np.zeros(overlap_len // 2, np.float32), audio.astype(np.float32)])
    wins = np.stack([w for w, _ in window_audio_file(padded, hop)])  # (n, N, 1)
    outs = {"note": [], "onset": [], "contour": []}
    for i in range(0, len(wins), batch):
        o = model(wins[i : i + batch], training=False)
        for k in outs:
            outs[k].append(np.asarray(o[k]))
    return {k: unwrap_output(np.concatenate(v), orig_len, N_OVERLAP_FRAMES) for k, v in outs.items()}


def dedupe_notes(notes, window_s: float):
    """Merge notes of the same pitch class whose onsets are within ``window_s``.

    Removes re-triggered onsets on one buzzing pluck and octave/harmonic
    duplicates; keeps the louder note. Two different strings plucked together
    (dirib) have different pitch classes and are kept.
    """
    if window_s <= 0:
        return notes
    kept = []
    for n in sorted(notes, key=lambda x: -x[3]):
        if all(abs(n[0] - k[0]) > window_s or (n[2] - k[2]) % 12 for k in kept):
            kept.append(n)
    return sorted(kept)


def output_to_notes(out: dict, onset_thresh=0.5, frame_thresh=0.3, min_note_ms=58.0, merge_s=0.0):
    """Model output -> list of (onset_s, offset_s, midi_int, amplitude)."""
    min_len = int(np.round(min_note_ms / 1000 * (AUDIO_SAMPLE_RATE / FFT_HOP)))
    _, events = note_creation.model_output_to_notes(
        out,
        onset_thresh=onset_thresh,
        frame_thresh=frame_thresh,
        min_note_len=min_len,
        melodia_trick=True,
        include_pitch_bends=False,
    )
    notes = sorted((float(s), float(e), int(p), float(a)) for s, e, p, a, _ in events)
    return dedupe_notes(notes, merge_s)


# ---------------------------------------------------------------------------
# notes -> strings
# ---------------------------------------------------------------------------
def notes_to_strings_oracle(notes, string_midi: dict) -> list[int]:
    """Map each note to the string whose pitch class is closest (octave-free)."""
    seq = []
    items = [(int(k), float(v)) for k, v in string_midi.items()]
    for _, _, p, _ in notes:
        best = min(items, key=lambda kv: abs(((p - kv[1]) + 6) % 12 - 6))
        seq.append(best[0])
    return seq


def estimate_tonic(notes, kignit: str) -> int:
    """Tonic pitch class that best explains the note pitch-class histogram.

    Begena pieces lean on string 2 (the tonic, ~30% of plucks in the hymn
    books), so ties between rotations of the same pentatonic set are broken
    by the weight of the candidate tonic itself.
    """
    hist = np.zeros(12)
    for s, e, p, a in notes:
        hist[p % 12] += 1.0
    iv = KIGNIT_INTERVALS[kignit]
    best, best_score = 0, -1.0
    for t in range(12):
        sc = sum(hist[(t + i) % 12] for i in iv) + 0.5 * hist[t]
        if sc > best_score:
            best, best_score = t, sc
    return best


def notes_to_strings_estimated(notes, kignit: str) -> tuple[list[int], int]:
    tonic = estimate_tonic(notes, kignit)
    iv = KIGNIT_INTERVALS[kignit]
    seq = []
    for _, _, p, _ in notes:
        rel = (p - tonic) % 12
        deg = min(range(5), key=lambda d: abs(((rel - iv[d]) + 6) % 12 - 6))
        seq.append(DEGREE_TO_STRING[deg])
    return seq, tonic


def edit_distance(a, b) -> int:
    d = list(range(len(b) + 1))
    for i in range(1, len(a) + 1):
        prev, d[0] = d[0], i
        for j in range(1, len(b) + 1):
            cur = d[j]
            d[j] = min(d[j] + 1, d[j - 1] + 1, prev + (a[i - 1] != b[j - 1]))
            prev = cur
    return d[len(b)]


def string_error_rate(ref, hyp) -> float:
    return edit_distance(ref, hyp) / max(1, len(ref))


FPS = ANNOTATIONS_FPS
