"""Benchmark the app's current DSP extractor (lib/core/begena_string_extractor.dart)
on the same synthetic test clips, using the headless harness in ``dart_bench/``.

    python bench_dart_extractor.py --data DATA_DIR --dart /path/to/dart --out result.json
"""
from __future__ import annotations

import argparse
import glob
import json
import shutil
import subprocess
import tempfile
from pathlib import Path

import numpy as np

from bp_common import string_error_rate
from evaluate import clip_metrics, summarize

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]


def prepare_harness(work: Path) -> Path:
    h = work / "dart_bench"
    shutil.copytree(HERE / "dart_bench", h)
    for f in ["begena_string_extractor", "begena_note_decoder", "audio_analyzer", "audio_preprocessor", "pitch"]:
        shutil.copy(REPO / "lib" / "core" / f"{f}.dart", h / "lib" / f"{f}.dart")
    return h


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True)
    ap.add_argument("--dart", default="dart")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()

    work = Path(tempfile.mkdtemp())
    h = prepare_harness(work)
    files = sorted(glob.glob(f"{a.data}/test/*.npz"))
    manifest = []
    metas = {}
    for f in files:
        z = np.load(f)
        meta = json.loads(str(z["meta"]))
        raw = work / (Path(f).stem + ".f32")
        (z["audio"].astype(np.float32) / 32767.0).tofile(raw)
        tonic = int(round(meta["string_midi"]["2"])) % 12
        manifest.append({"file": str(raw), "sr": 22050, "kignit": meta["kignit"], "tonic": tonic})
        metas[str(raw)] = (f, meta, z["notes"])
    (work / "manifest.json").write_text(json.dumps(manifest))
    subprocess.run([a.dart, "pub", "get"], cwd=h, check=True, capture_output=True)
    subprocess.run([a.dart, "run", "bin/bench.dart", str(work / "manifest.json"), str(work / "out.json")], cwd=h, check=True)
    results = json.loads((work / "out.json").read_text())

    summary = {}
    for mode in ["oracle", "auto"]:
        rows = []
        for r in results:
            f, meta, ref = metas[r["file"]]
            plucks = r[mode]["plucks"]
            notes = [(t, t + 0.2, int(round(69 + 12 * np.log2(fr / 440.0))), 1.0) for t, fr, _ in plucks if fr > 0]
            m = clip_metrics(notes, ref, meta)
            # the app's own string numbers (what the user actually sees)
            ref_seq = [int(s) for s in ref[:, 3]]
            m["SER_app"] = string_error_rate(ref_seq, [int(s) for _, _, s in plucks])
            m["augmented"] = meta.get("augmented", True)
            m["ms"] = r[mode]["ms"]
            m["file"] = Path(f).name
            m["song"] = meta.get("source")
            rows.append(m)
        s = summarize(rows)
        s["SER_app"] = float(np.mean([r["SER_app"] for r in rows]))
        s["SER_app_clean"] = float(np.mean([r["SER_app"] for r in rows if not r["augmented"]] or [np.nan]))
        s["ms_per_clip"] = float(np.mean([r["ms"] for r in rows]))
        summary[mode] = s
        summary[mode + "_rows"] = rows
    print(json.dumps({k: v for k, v in summary.items() if not k.endswith("_rows")}, indent=1))
    Path(a.out).write_text(json.dumps(summary, indent=1))


if __name__ == "__main__":
    main()
