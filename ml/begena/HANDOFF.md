# Handoff: Begena string-extraction model (continue on your machine)

This file carries over the goal, decisions and state from the cloud session
that built `ml/begena/`, so a Claude Code session on your own computer can
pick up where it stopped. Start that session in the repo with:

> Read ml/begena/HANDOFF.md, ml/begena/README.md and ml/begena/RESULTS.md, then continue from "Next steps".

## Goal

Transcribe a begena recording into hymn-book string numbers (`2 3 1 5 4 …`,
the notation in `assets/data/begena_hymns.json`) with a model small enough
for the phone, starting with begena. The hymn list with string numbers is the
training signal.

## Where things stand

* **Pipeline done** (`ml/begena/`): notation parser → physical-model begena
  synthesizer → synthetic dataset → fine-tuned Spotify Basic Pitch → evaluation
  → TFLite export. See README.md for the file table.
* **Models** (`models/`, 177 KiB each, same I/O as Basic Pitch's `nmp.tflite`):
  **`begena_nmp_v2.tflite` (best, default)**, `begena_nmp_v1.tflite`,
  `begena_nmp_v1_scratch.tflite`. Decode with onset 0.9, frame 0.7, merge 0.15 s.
* **Synthetic results** (25 held-out hymns, string error rate with the tonic
  estimated): app's current DSP extractor 0.569 → zero-shot Basic Pitch 0.398 →
  v1 0.274 → **v2 0.244**. Pretrained vs scratch init: no significant difference on
  synthetic data. Full tables in RESULTS.md.
* **v2 data** (from the hymn-book PDFs): the books underline some digits
  (3.6%, nearly always a single phrase-final note; no legend in the books, read
  as held/let-ring → used for timing only). `extract_underlines.py` recovers
  them into `data/underlines.json`; `data/notation_variants.json` holds 19
  alternative notations of 18 hymns from other books; 20% of train clips are
  now un-augmented. This gave v2 (significantly better than v1, see RESULTS.md).
* **Not done — the reason for moving to your machine:** evaluation on *real*
  recordings. YouTube blocks downloads from cloud IPs without sign-in. On your
  computer yt-dlp can use your browser's existing YouTube sign-in.

## Setup on your machine

Needs Python **3.11** (basic-pitch 0.4 pins TensorFlow ≤ 2.15), ffmpeg, and
optionally the Dart SDK (only for `bench_dart_extractor.py`).

```sh
git fetch origin claude/dazzling-wozniak-f7b21d && git checkout claude/dazzling-wozniak-f7b21d
cd ml/begena
uv venv -p 3.11 .venv && source .venv/bin/activate      # Windows: .venv\Scripts\activate
uv pip install -r requirements.txt
```

Gotchas already solved: `setuptools<70` is required (resampy imports
`pkg_resources`); `numpy<2` for TF 2.15; yt-dlp needs a JS runtime for YouTube
(`pip install deno`, or install Node/Deno), which `yt-dlp[default]` + deno covers.

The synthetic dataset is not in git (3.6 GB); regenerate it in ~1–2 min:

```sh
python make_dataset.py --out data_synth_v2 --train 4000 --val 300   # v2 data (needs data/underlines.json, data/notation_variants.json)
```

The hymn-book PDFs go in `Mezmurs/` at the repo root (git-ignored) if you want
to re-run `extract_underlines.py` or `tool/parse_begena_pdfs.py`.

## Next steps (in order)

1. **Download real recordings** of the matched hymns (100 candidates in
   `data/real_manifest.json`, 76 high/medium confidence). Sign in to YouTube in
   your normal browser first, then:
   ```sh
   python fetch_real.py --cookies-from-browser chrome --out real_audio   # or firefox / edge / safari
   ```
   Spot-check a few files by ear: drop any that aren't begena (kirar, choir,
   talk-only lessons).
2. **Score on real audio** (weak labels: each notated line vs its best-matching
   stretch of the transcription; compare against the random baseline):
   ```sh
   python eval_real.py --real real_audio/manifest.json --out results/real_v2.json      # v2 = default
   python eval_real.py --real real_audio/manifest.json --weights models/begena_nmp_v1.weights.h5 --out results/real_v1.json
   python eval_real.py --real real_audio/manifest.json --weights models/begena_nmp_v1_scratch.weights.h5 --out results/real_v1_scratch.json
   python eval_real.py --real real_audio/manifest.json --weights pretrained --onset 0.7 --frame 0.5 --out results/real_zeroshot.json
   ```
   This decides pretrained vs scratch init and shows the real-vs-synthetic gap.
3. **Calibrate the synthesizer** to the real recordings: measure tonic range,
   decay, buzz brightness, tempo and voice level; adjust `synth.perform` ranges;
   re-render; retrain.
4. **Notation-aligned pseudo-labels:** transcribe real recordings, align with
   the hymn notation (semi-global alignment as in `eval_real.py`), keep
   confident alignments as training labels, fine-tune on real + synthetic.
5. **App integration:** `tflite_flutter`, 2 s windows at 22.05 kHz (the CQT is
   inside the model), port decoding (onset peaks + frame tracking + 0.15 s merge)
   and the kignit→string mapping (`bp_common.notes_to_strings_estimated`) to
   Dart; keep `lib/core/begena_string_extractor.dart` as fallback.

## Decisions and reasons (so they aren't re-litigated)

* Book string → scale degree: ascending physical order `2,3,1,5,4` (2 = tonic),
  matching the app's extractor and the Begena Zema app's "2,3,1,5,4" order.
* `-` is a hold/phrase break, never a pluck (books use it interchangeably with
  a space for the same hymn).
* Onset loss: class-weighted with positive weight **0.5**. 0.95 smears onsets
  (3× too many notes); plain BCE under-detects.
* lr 1e-3, 6000 steps, batch 16; training plateaus after ~1500 steps.
* Evaluation: thresholds tuned on val hymns only; significance by song-level
  bootstrap (`compare_results.py`).
* Never commit downloaded audio, cookies, or the PDFs (all git-ignored).

## Open question for you (the user)

What does an **underlined digit** mean in the hymn books? The data suggests a
held/sustained phrase-ending note. If it means something else (e.g. dirib,
octave, or "begena only, no singing"), tell the session so the synthesizer can
model it correctly.
