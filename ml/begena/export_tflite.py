"""Export fine-tuned weights to TFLite (same I/O as Basic Pitch's nmp.tflite).

Input: float32 [1, 43844, 1] mono audio at 22.05 kHz (2 s window).
Outputs: onset [1,172,88], note [1,172,88], contour [1,172,264].

    python export_tflite.py --weights RUN/best.weights.h5 --out begena_nmp.tflite
"""
from __future__ import annotations

import argparse

import numpy as np
import tensorflow as tf

from bp_common import build_model
from basic_pitch.constants import AUDIO_N_SAMPLES


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--weights", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()

    model = build_model(pretrained=True)
    model.load_weights(a.weights)

    @tf.function(input_signature=[tf.TensorSpec([1, AUDIO_N_SAMPLES, 1], tf.float32, name="input_2")])
    def serve(x):
        o = model(x, training=False)
        return {"onset": o["onset"], "note": o["note"], "contour": o["contour"]}

    conv = tf.lite.TFLiteConverter.from_concrete_functions([serve.get_concrete_function()], model)
    conv.target_spec.supported_ops = [tf.lite.OpsSet.TFLITE_BUILTINS]
    tfl = conv.convert()
    with open(a.out, "wb") as f:
        f.write(tfl)

    # parity check against Keras
    x = (np.random.default_rng(0).standard_normal((1, AUDIO_N_SAMPLES, 1)) * 0.1).astype(np.float32)
    interp = tf.lite.Interpreter(model_content=tfl)
    runner = interp.get_signature_runner()
    got = runner(input_2=x)
    ref = model(x, training=False)
    for k in ("onset", "note", "contour"):
        print(k, got[k].shape, "max abs diff", float(np.abs(got[k] - np.asarray(ref[k])).max()))
    print(f"wrote {a.out} ({len(tfl) / 1024:.0f} KiB)")


if __name__ == "__main__":
    main()
