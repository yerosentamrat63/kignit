"""Check bp_common.output_to_notes against Basic Pitch's own decoder, note for note.

    python test_decode.py real_audio/a.wav [more.wav ...]
"""
import sys
import time
from pathlib import Path

import numpy as np
import soundfile as sf
from basic_pitch import note_creation

from bp_common import build_model, output_to_notes, predict_full

model = build_model(True)
model.load_weights(str(Path(__file__).resolve().parent / "models" / "begena_nmp_v2.weights.h5"))
for f in sys.argv[1:]:
    x, _ = sf.read(f, dtype="float32", frames=22050 * 60)  # the original decoder is slow on whole songs
    out = predict_full(model, x)
    for on, fr in [(0.9, 0.7), (0.5, 0.3), (0.3, 0.2)]:
        t0 = time.time()
        _, ev = note_creation.model_output_to_notes(
            {k: v.copy() for k, v in out.items()}, on, fr, min_note_len=5, melodia_trick=True, include_pitch_bends=False
        )
        t1 = time.time()
        a = sorted((float(s), float(e), int(p), float(v)) for s, e, p, v, _ in ev)
        b = output_to_notes(out, on, fr)
        t2 = time.time()
        assert len(a) == len(b) and np.allclose(a, b, atol=1e-6), (f, on, fr, len(a), len(b))
        print(f"{Path(f).stem} onset {on} frame {fr}: {len(a)} notes identical, {t1 - t0:.2f}s -> {t2 - t1:.2f}s")
