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
import scipy.signal
import tensorflow as tf
from numba import njit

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

if os.sep == "\\":
    # Keras 2.15 builds the paths inside .weights.h5 files with os.sep, so on
    # Windows it can't read files saved on Linux (and saves unreadable ones).
    from keras.src.saving.saving_lib import H5IOStore

    for _name in ("get", "make"):
        _orig = getattr(H5IOStore, _name)
        setattr(H5IOStore, _name, lambda self, path, _orig=_orig: _orig(self, path.replace("\\", "/")))

PRETRAINED_DIR = Path(basic_pitch.__file__).parent / "saved_models" / "icassp_2022" / "nmp"
N_OVERLAP_FRAMES = 30


def build_model(pretrained: bool = True) -> tf.keras.Model:
    tf.keras.backend.reset_uids()  # layer names must match the SavedModel's, also for a 2nd model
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


@njit(cache=True)
def _clear(energy, i, f):
    energy[i, f] = 0
    if f < energy.shape[1] - 1:
        energy[i, f + 1] = 0
    if f > 0:
        energy[i, f - 1] = 0


@njit(cache=True)
def _decode(energy, on_t, on_f, order, frame_thresh, min_len, tol=11):
    """Basic Pitch's note decoding: onset peaks, then leftover energy ("melodia").

    ``energy`` (frames x pitches) is consumed. ``order`` lists the cells above
    ``frame_thresh``, loudest first. Energy only ever drops to 0, so walking this
    list once visits the same maxima as Basic Pitch's repeated full argmax.
    """
    n, nf = energy.shape
    notes = []
    for t, f in zip(on_t, on_f):
        if t >= n - 1:
            continue
        i, k = t + 1, 0
        while i < n - 1 and k < tol:
            k = k + 1 if energy[i, f] < frame_thresh else 0
            i += 1
        i -= k
        if i - t <= min_len:
            continue
        for q in range(t, i):
            _clear(energy, q, f)
        notes.append((t, i, f))
    for c in order:
        mid, f = c // nf, c % nf
        if energy[mid, f] == 0:
            continue
        energy[mid, f] = 0
        i, k = mid + 1, 0
        while i < n - 1 and k < tol:
            k = k + 1 if energy[i, f] < frame_thresh else 0
            _clear(energy, i, f)
            i += 1
        end = i - 1 - k
        i, k = mid - 1, 0
        while i > 0 and k < tol:
            k = k + 1 if energy[i, f] < frame_thresh else 0
            _clear(energy, i, f)
            i -= 1
        start = i + 1 + k
        if end - start > min_len:
            notes.append((start, end, f))
    return notes


def output_to_notes(out: dict, onset_thresh=0.5, frame_thresh=0.3, min_note_ms=58.0, merge_s=0.0):
    """Model output -> list of (onset_s, offset_s, midi_int, amplitude).

    Same notes as ``note_creation.model_output_to_notes`` (checked by
    ``test_decode.py``), without its full-song rescan per note.
    """
    min_len = int(np.round(min_note_ms / 1000 * (AUDIO_SAMPLE_RATE / FFT_HOP)))
    frames = out["note"]
    onsets = note_creation.get_infered_onsets(out["onset"], frames)
    peaks = np.zeros(onsets.shape)
    idx = scipy.signal.argrelmax(onsets, axis=0)
    peaks[idx] = onsets[idx]
    on_t, on_f = (x[::-1].copy() for x in np.where(peaks >= onset_thresh))
    energy = frames.astype(np.float64)
    cells = np.flatnonzero(energy.ravel() > frame_thresh)
    order = cells[np.argsort(-energy.ravel()[cells], kind="stable")]
    times = note_creation.model_frames_to_time(out["contour"].shape[0])
    notes = sorted(
        (float(times[a]), float(times[b]), int(f) + note_creation.MIDI_OFFSET, float(np.mean(frames[a:b, f])))
        for a, b, f in _decode(energy, on_t, on_f, order, frame_thresh, min_len)
    )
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
