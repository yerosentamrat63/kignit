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
| `find_real_candidates.py`, `fetch_real.py`, `spot_check.py` | real recordings: YouTube search matched 100 of the notated hymns (`data/real_manifest.json`, 11 high / 65 medium / 24 low confidence); `fetch_real.py` downloads them (a current yt-dlp needs no sign-in for nearly all of them); `spot_check.py` draws spectrograms to weed out recordings without a begena. |
| `transcribe_real.py`, `eval_real.py`, `eval_folds.py` | real-audio scores. Each notated line is compared with its best-matching stretch of the transcription (semi-global alignment), and so are lines of the same length from *other* hymns; the difference (`gap`) shows whether the model hears the right hymn. `eval_folds.py` does this for models trained on real audio: every recording is scored by weights that never saw its hymn. |
| `eval_app_path.py` | the same scores for what the app's user sees: the app's audio decoding, 2-minute segments and scale detection, with the app's current extractor (run from its Dart code) next to the model. |
| `calibrate.py` | measures real recordings (pitch, tempo, low end, noise, voice level) for the `v3` profile in `synth.py`. |
| `pseudo_label.py` | turns real recordings into training clips: stretches of the transcription that follow the hymn's notation closely, with note starts moved to the attack heard in the audio. Writes `data_real*/` (git-ignored: it is cut from downloaded audio). |
| `average_weights.py` | averages a model with the one it was fine-tuned from. |
| `calibrate_confidence.py` | how often a note of a given strength is right; gives the confidence the app shows. |
| `measure_pluck.py` | overtone levels and fading of real begena plucks. |
| `cut_plucks.py` | lifts single plucks out of a solo recording by subtracting the other strings. |
| `build_begena_sound.py` | makes the app's begena sound from those plucks. |
| `make_app_fixture.py` | reference data for the app's tests, from a synthetic clip. |
| `test_decode.py` | checks the fast note decoder against Basic Pitch's own. |

## Setup

TensorFlow 2.15 (what basic-pitch 0.4 pins) needs Python ≤ 3.11:

```sh
uv venv -p 3.11 .venv && source .venv/bin/activate   # Windows: .venv\Scripts\activate
uv pip install -r requirements.txt
python make_dataset.py --out data_synth --train 4000 --val 300
python train.py --data data_synth --out runs/ft --steps 6000   # pretrained init, lr 1e-3, onset weight 0.5
python evaluate.py --data data_synth --weights runs/ft/best.weights.h5 --out runs/ft/eval.json
python compare_results.py v1=runs/ft/eval.json zeroshot=results/zeroshot_rows.json --dart results/dart_extractor.json
python export_tflite.py --weights runs/ft/best.weights.h5 --out begena_nmp.tflite
```

## Results

On 70 real recordings, through the app's own audio decoding and scale detection, scored
by weights that never saw the hymn (lower is better; lines of *other* hymns score about 0.36):

| system | line error |
|---|---|
| app's signal-processing extractor | 0.322 |
| **v3 (`models/begena_nmp_v3.tflite`, in the app)** | **0.282** |
| v3, if the scale were always right | 0.248 |

Full tables, how the score works, what changed from v2 and the limits are in `RESULTS.md`.

## Models

`models/begena_nmp_v3.tflite` (177 KiB) has the same I/O as Basic Pitch's `nmp.tflite`.
Decode with onset 0.9, frame 0.6, merge 0.15 s (`bp_common.output_to_notes`), then map
notes to strings with `notes_to_strings_estimated(notes, kignit)`. v1 and v2 are kept for
comparison (frame 0.7).

Making v3, given the recordings in `real_audio/`:

```sh
python make_dataset.py --out data_synth_v3 --train 4000 --val 300 --profile v3
python train.py --data data_synth_v3 --out runs/v3 --steps 2500
python pseudo_label.py --help     # recordings -> data_real2/
python train.py --data data_synth_v3 --init_weights runs/v3/best.weights.h5 --real data_real2 \
    --real_frac 0.5 --band_frac 0.25 --hold_fold -1 --steps 1500 --lr 5e-4 --out runs/ft_-1   # 0, 1, 2 for the fold models
python average_weights.py runs/v3/best.weights.h5 runs/ft_-1/last.weights.h5 --out models/begena_nmp_v3.weights.h5
python export_tflite.py --weights models/begena_nmp_v3.weights.h5 --out models/begena_nmp_v3.tflite
```

## In the app

* `assets/models/begena_nmp.tflite` is a copy of the v3 model. `flutter_litert` runs it
  (`tflite_flutter` is discontinued).
* `lib/services/begena_note_model.dart` runs the model, `lib/core/begena_note_decoder.dart`
  turns its output into notes, and `lib/core/begena_string_extractor.dart` maps them to
  strings. If the model fails or finds nothing, the old extractor is used.
* After changing the model: copy it to `assets/models/`, rebuild the test data with
  `make_app_fixture.py`, refit the confidence with `calibrate_confidence.py`, and run
  `flutter test`. The test that runs the real model needs `TFLITE_LIB_PATH` set to the
  desktop library inside the `flutter_litert` package.
* Ear training's begena sound, `assets/sounds/begena_plucks.wav`, is made of real plucks
  from "The Harp of King David", Alemu Aga filmed by Vincent Moon and Jacob Kirkegaard
  (youtu.be/5obSvevmoCM, marked CC BY on YouTube; the app shows the credit).
  `cut_plucks.py` lifts single plucks out of the recording, `build_begena_sound.py` turns
  the best ones into one slot per pitch, and `lib/core/begena_plucks.dart` plays them. If
  you change the pitches, change them in both places.
