# Handoff: Begena string-extraction model (continue on your machine)

This file carries over the goal, decisions and state from the cloud session
that built `ml/begena/`, so a Claude Code session on your own computer can
pick up where it stopped. Start that session in the repo with:

> Read ml/begena/HANDOFF.md, ml/begena/README.md and ml/begena/RESULTS.md, then continue from "Not done".

## Goal

Transcribe a begena recording into hymn-book string numbers (`2 3 1 5 4 …`,
the notation in `assets/data/begena_hymns.json`) with a model small enough
for the phone, starting with begena. The hymn list with string numbers is the
training signal.

## Where things stand (1 January 2027)

* **All five steps below are done.** v3 is trained on calibrated synthetic audio plus
  56 minutes of real playing, scored on 70 real recordings, and runs in the app. Line error
  0.282 against 0.322 for the app's old extractor. Tables and method: RESULTS.md.
* The app has a Kirar / Begena switch. The library and string extraction show only on
  Begena, and ear training plays the chosen instrument's sound.
* **Not done:**
  - selamta in the app: the recordings say C D F G A, the app's library says C D E G A and
    its detector has no selamta. Waiting for a begena player to confirm by ear;
  - choosing the scale from the model's notes, the biggest gain left;
  - h295, h268, h230 and h257 need a listen: are they begena?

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

## The five steps (done; commands kept for repeating them)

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
5. **App integration:** `flutter_litert` (`tflite_flutter` is discontinued), 2 s windows at 22.05 kHz (the CQT is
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
