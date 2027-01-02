"""Reference data for the app's tests (test/begena_note_decoder_test.dart).

From one synthetic clip (never a downloaded recording): the audio, the model's raw
output and the notes and strings this folder's Python code gets from them.

    python make_app_fixture.py --clip data_synth/test/SOME.npz --tflite models/begena_nmp_v3.tflite --out ../../test/fixtures
"""
from __future__ import annotations

import argparse
import json
from pathlib import Path

import numpy as np
import tensorflow as tf

from basic_pitch.constants import AUDIO_N_SAMPLES
from bp_common import notes_to_strings_estimated, output_to_notes, predict_full


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--clip", required=True)
    ap.add_argument("--tflite", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--seconds", type=float, default=12.0)
    ap.add_argument("--onset", type=float, default=0.9)
    ap.add_argument("--frame", type=float, default=0.6)
    a = ap.parse_args()

    z = np.load(a.clip)
    pcm = z["audio"][: int(a.seconds * 22050)].astype("<i2")
    runner = tf.lite.Interpreter(a.tflite).get_signature_runner()

    def model(x, training=False):
        rows = [runner(input_2=w[None].astype(np.float32)) for w in x]
        return {k: np.concatenate([r[k] for r in rows]) for k in rows[0]}

    out = predict_full(model, pcm.astype(np.float32) / 32768.0)
    # stored with 16 bits; decoded from the stored values so both sides see the same input
    q = {k: np.round(np.clip(out[k], 0, 1) * 65535).astype("<u2") for k in ("onset", "note")}
    out.update({k: (v / 65535.0).astype(np.float32) for k, v in q.items()})
    notes = output_to_notes(out, a.onset, a.frame, merge_s=0.15)
    kignit = json.loads(str(z["meta"]))["kignit"]
    strings, tonic = notes_to_strings_estimated(notes, kignit)
    dst = Path(a.out)
    dst.mkdir(parents=True, exist_ok=True)
    (dst / "begena_clip.pcm16").write_bytes(pcm.tobytes())
    (dst / "begena_model_output.u16").write_bytes(q["onset"].tobytes() + q["note"].tobytes())
    (dst / "begena_notes.json").write_text(json.dumps({
        "frames": len(out["note"]), "windowSamples": AUDIO_N_SAMPLES, "onsetThreshold": a.onset, "frameThreshold": a.frame,
        "kignit": kignit, "tonic": tonic, "strings": strings, "notes": [[round(t, 6) for t in n] for n in notes],
        "played": [int(s) for on, _, _, s in z["notes"] if on < a.seconds],
    }))
    print(f"{len(notes)} notes, kignit {kignit}, strings {strings}")


if __name__ == "__main__":
    main()
