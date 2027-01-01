# Begena string extraction: synthetic data + fine-tuned Basic Pitch

> Continuing on another machine? Start with `HANDOFF.md`.

Goal: turn a begena recording into the hymn-book string numbers (`2 3 1 5 4`),
the same notation as `assets/data/begena_hymns.json`, with a model small enough
to run on the phone.

## Approach (why not from scratch)

1. **Start from a pretrained transcriber.** [Basic Pitch](https://github.com/spotify/basic-pitch)
   (Spotify, ICASSP 2022, Apache-2.0) is a 16.8k-parameter, instrument-agnostic
   note/onset model on a harmonic-stacked CQT, shipped as TFLite. `basic-pitch==0.4.0`
   includes its training code, and its SavedModel weights load 1:1 into the trainable
   Keras model (max output diff ~1e-7, checked in `bp_common.build_model`).
2. **Procedural synthetic data from the hymn notation**, following
   Murgul & Heizmann, *Exploring Procedural Data Generation for Automatic Acoustic
   Guitar Fingerpicking Transcription* (arXiv 2508.07987): symbolic composition →
   humanised performance → extended Karplus-Strong → augmentation. In that paper
   pure KS data came close to commercial sample-library renders, and pretraining
   on it then fine-tuning on a little real audio beat real-only training.
3. **Fine-tune** Basic Pitch on the synthetic begena audio, then map notes to
   string numbers with the kignit (the app already detects / lets the user pick it).

## Pipeline

| file | what it does |
|---|---|
| `notation.py` | parses the 157 notated hymns (640 lines, 11.4k plucks with repeats): digits = strings, `-` = hold, chunk breaks, `(2x)` `/2/` `2x` repeats, section words ignored. Book string → degree: ascending physical order `2,3,1,5,4` (same as `begena_string_extractor.dart`). |
| `synth.py` | begena model: 5 played gut strings with the tonic at G1–D3 (research: bagana strings ~50–150 Hz), kignit intervals, ascending or "wrapped" layouts, per-string detune. Extended KS (fractional delay, loop lowpass, T60, pluck-position comb, finger-noise excitation) + **jawari-like bridge buzz** (displacement-dependent delay + one-sided contact clipping: the leather/bridge contact gives a quasi-harmonic rough buzz, not noise). Finger damping, re-plucks, ~4% dirib (two strings), sympathetic partner strings (unlabelled), and an unlabelled **synthetic singing voice** following the melody (formants, vibrato). Augmentation: sound-box EQ, distortion, phone-mic high-pass (40–180 Hz), low-pass, reverb, white/pink noise 15–50 dB SNR, mains hum, MP3. |
| `extract_underlines.py` | recovers the underlined digits from the hymn-book PDFs' vector drawings → `data/underlines.json`; `data/notation_variants.json` holds other books' notations of the same hymns. |
| `make_dataset.py` | song-level split (119 train / 13 val / 25 test hymns), 4000 train + 300 val clips (60% notated hymns, 40% phrases from a string-bigram model fitted on train hymns, random kignit), 75 test renders of whole held-out hymns. ≈23.6 h of audio, ~1 min on 4 cores. |
| `train.py` | fine-tunes from the pretrained weights (or `--init scratch`), Basic Pitch targets (onset/note 88 bins, contour 264 bins, 86 fps, 2 s windows), Adam + cosine decay. |
| `compare_results.py` | song-level bootstrap CIs and paired differences between systems. |
| `evaluate.py` | note onset F1 (mir_eval, 50 ms) and **string error rate (SER)** = edit distance of the extracted string sequence / reference length, with tuning known (oracle) and with the tonic estimated from the notes (kignit given). Thresholds tuned on val, reported on test. |
| `bench_dart_extractor.py` + `dart_bench/` | runs the app's current DSP extractor (`lib/core/begena_string_extractor.dart`, unmodified) headlessly on the same test clips. |
| `export_tflite.py` | exports to TFLite with the same I/O as Basic Pitch's `nmp.tflite` (input `[1,43844,1]` at 22.05 kHz; outputs onset/note/contour), with a parity check. |
| `find_real_candidates.py`, `fetch_real.py`, `eval_real.py` | real-audio evaluation: YouTube search matched 100 of the notated hymns (`data/real_manifest.json`, 11 high / 65 medium / 24 low confidence); `fetch_real.py` downloads them given a signed-in `cookies.txt`; `eval_real.py` scores each notated line against its best-matching stretch of the transcription (semi-global alignment), with a random baseline. |

## Setup

TensorFlow 2.15 (what basic-pitch 0.4 pins) needs Python ≤ 3.11:

```sh
uv venv -p 3.11 .venv && source .venv/bin/activate
uv pip install -r requirements.txt
python make_dataset.py --out data_synth --train 4000 --val 300
python train.py --data data_synth --out runs/ft --steps 6000   # pretrained init, lr 1e-3, onset weight 0.5
python evaluate.py --data data_synth --weights runs/ft/best.weights.h5 --out runs/ft/eval.json
python compare_results.py v1=runs/ft/eval.json zeroshot=results/zeroshot_rows.json --dart results/dart_extractor.json
python export_tflite.py --weights runs/ft/best.weights.h5 --out begena_nmp.tflite
```

## Results (synthetic test set, 25 held-out hymns)

| system | string error rate |
|---|---|
| app's current DSP extractor (auto) | 0.569 |
| Basic Pitch zero-shot | 0.398 |
| v1 (`models/begena_nmp_v1.tflite`) | 0.274 |
| **v2 (`models/begena_nmp_v2.tflite`, default)** | **0.244** |

Full tables, ablations (pretrained vs scratch), error analysis and limits are in
`RESULTS.md`. Real-audio evaluation is still pending; see there.

## Models

`models/begena_nmp_v2.tflite` (177 KiB, default; v1 kept for comparison) has the same I/O as Basic Pitch's `nmp.tflite`.
Decode with onset 0.9, frame 0.7, merge 0.15 s (`bp_common.output_to_notes`), then map
notes to strings with `notes_to_strings_estimated(notes, kignit)`.
