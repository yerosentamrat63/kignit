# Results — synthetic Begena string extraction (v1, v2)

**Test set:** 25 hymns never used in training (song-level split), each rendered
3× (75 clips, whole hymns up to 60 s; 64 augmented, 11 clean).
**SER** = edit distance between extracted and true string-number sequence /
true length (lower is better); `est` = tonic estimated from the transcription
with the kignit given, `oracle` = tuning known. Thresholds for every model were
tuned on validation hymns. CIs: 95% bootstrap over hymns (`compare_results.py`).

## Headline

| system | SER (tonic est.) | 95% CI | SER (oracle) | note F1 | clean-audio SER |
|---|---|---|---|---|---|
| App's current DSP extractor, auto kignit/tonic | 0.569 | 0.52–0.62 | — | 0.40 | 0.464 |
| App's current DSP extractor, given true kignit+tonic | 0.478 | 0.43–0.53 | — | 0.43 | 0.340 |
| Basic Pitch zero-shot (Spotify weights) | 0.398 | 0.36–0.44 | 0.377 | 0.59 | 0.415 |
| Fine-tuned from pretrained, lr 3e-4 (B) | 0.293 | 0.27–0.32 | 0.270 | 0.75 | 0.273 |
| **Fine-tuned from pretrained, lr 1e-3 (E) → `models/begena_nmp_v1.tflite`** | **0.274** | 0.25–0.30 | 0.258 | 0.76 | 0.235 |
| Trained from scratch, lr 1e-3 (D) → `models/begena_nmp_v1_scratch.tflite` | **0.266** | 0.24–0.30 | 0.247 | 0.80 | 0.192 |

(For the app extractor, SER is computed on the string numbers it actually shows
the user. Decoding for the models: onset 0.9/0.8, frame 0.7, same-pitch-class
merge window 0.15 s.)

Paired differences (hymn-level bootstrap):

* every trained model beats the app's DSP extractor by 0.20–0.30 SER and zero-shot
  Basic Pitch by 0.10–0.13 (all significant);
* **pretrained vs scratch at the same learning rate: −0.008 [−0.028, +0.012], not
  significant.** The early gap (B vs D) came from the learning rate, not the init.
  With ~24 h of in-domain synthetic audio the pretrained prior does not help *on
  synthetic test data*, matching the "transfer is limited when target data is
  plentiful" finding for violin (arXiv 2508.13516). Whether the prior helps on
  *real* recordings (the domain shift that matters) is untested; that is why both
  models are kept, and `begena_nmp_v1` (pretrained init) is the default.


## v2: data from the hymn-book PDFs → `models/begena_nmp_v2.tflite` (new default)

Changes to the training data only (same recipe as E: pretrained init, lr 1e-3,
onset weight 0.5, 6000 steps; same test set as v1, rendered before these changes):

* underlined digits recovered from the PDFs (`extract_underlines.py`, 345 plucks)
  rendered as held, undamped notes (timing only; labels unchanged);
* 19 alternative notations of 18 hymns from other books (`data/notation_variants.json`),
  used for 30% of those hymns' clips;
* 20% of training clips left un-augmented.

| model | SER (tonic est.) | 95% CI | SER (oracle) | note F1 | clean-audio SER |
|---|---|---|---|---|---|
| v1 (E) | 0.274 | 0.25–0.30 | 0.258 | 0.76 | 0.235 |
| **v2 (F)** | **0.244** | 0.22–0.27 | 0.226 | 0.81 | 0.200 |

v2 − v1: **−0.031 [−0.041, −0.021]** (significant); v2 also beats the
from-scratch v1 model by −0.023 [−0.041, −0.005]. Against the app's current
extractor (0.569 auto / 0.478 with true kignit+tonic) v2 cuts string errors by
more than half.

What the PDFs showed about the notation: the JSON's notation matches the books
(text extraction is clean; `ll` is the font's `1`, the lone `7` is a `(7x)`
repeat). 106 hymns appear in more than one book; 88 have identical pluck
sequences, and the other 18 differ mostly where one book writes `-` and
another a space, which confirms `-` is a hold or phrase break, not a pluck.

## What the errors are (model B, oracle tuning, before the merge step)

* insertions 16% of reference plucks, substitutions 7%, deletions 4%;
* insertions are mostly re-triggered onsets 0.1–0.3 s after a buzzing pluck and
  octave duplicates (4.7% of notes an octave+ away from any string). The 0.15 s
  same-pitch-class merge in decoding removes much of this;
* substitutions are spread out: no pair of strings is systematically confused.

## Other findings

* The strongly class-weighted onset loss (positive weight 0.95) smeared onsets
  (precision 0.29, ~3× too many notes); plain BCE under-detected onsets; a
  positive weight of 0.5 works.
* Training plateaus after ~5 epochs (1250 steps); more steps don't help.
* Un-augmented ("clean") test clips scored slightly worse for the
  pretrained-init models because every training clip was augmented. Next data
  version should leave ~20% of training clips clean.
* TFLite: 177 KiB, ~0.53 G MAC per 2 s window, max abs diff vs Keras ≤ 3e-5;
  string outputs identical to Keras on test clips.

## Limits: read before trusting these numbers

* **All numbers are on synthetic audio.** The synthesizer is a physical model
  guided by the literature (low gut strings, jawari-like buzz, voice), but it has
  not been calibrated against real begena recordings yet.
* **Real-audio evaluation is blocked** on YouTube sign-in: 100 notated hymns were
  matched to YouTube recordings (`data/real_manifest.json`, 76 high/medium
  confidence), and `fetch_real.py` + `eval_real.py` are ready, but downloading
  needs a `cookies.txt` from a signed-in browser.
* The test renders use each hymn's own kignit; `selamta` is rendered with the
  Tizita-major intervals (same as `kBegenaKignits`).

## Recommended next steps

1. **Get real audio** (`fetch_real.py --cookies cookies.txt`) and run `eval_real.py`
   for v1, v1_scratch and zero-shot. This is the decisive test.
2. **Calibrate the synthesizer** against the real recordings (tonic range, buzz
   depth, decay, tempo, voice level), re-render, retrain. Also keep ~20% clean clips.
3. **Notation-aligned pseudo-labels:** transcribe real recordings, align with the
   hymn's notation (DTW / semi-global alignment as in `eval_real.py`), keep
   confident alignments as labels, and fine-tune. This turns the 157 notated hymns
   plus their recordings into real training data.
4. **App integration:** add `tflite_flutter`, feed 2 s windows at 22.05 kHz (the CQT
   is inside the model), port the decoding (onset peak-picking + frame tracking +
   0.15 s merge) and the kignit → string mapping to Dart, and keep the DSP extractor
   as a fallback.
