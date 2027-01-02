# Results: Begena string extraction

Contents: [v3, scored on real recordings](#v3-scored-on-real-recordings) (what the app
uses), then the earlier [synthetic-only results for v1 and v2](#synthetic-tests-v1-and-v2).

## v3, scored on real recordings

`models/begena_nmp_v3.tflite` is the model in the app. Decode with onset 0.9, frame 0.6,
merge 0.15 s.

**Recordings:** 74 recordings of notated hymns were downloaded; 70 are scored (h295,
h268, h230 and h257 are left out because it is doubtful that they are begena). Nobody
has labelled them note by note, so the score is indirect:

* **line error:** each line in the hymn book is compared with its best-matching stretch
  of the transcription (0 = same string numbers, lower is better);
* **gap:** the same for lines of *other* hymns, minus the line error. Above 0 means the
  model hears the right hymn. Wrong hymns score about 0.36, so a line error of 0.28 is
  far better than chance but far from perfect. Players also depart from the book.

Every recording is scored by weights that never saw its hymn (3 folds by hymn), with
thresholds chosen on the other folds. Brackets: 95% bootstrap over recordings.

### What the app's user gets

The app's own audio decoding (16 kHz), 2-minute segments and scale detection
(`eval_app_path.py`):

| system | line error | gap | right hymn better |
|---|---|---|---|
| app's signal-processing extractor | 0.322 | 0.046 | 81% |
| v3, synthetic audio only | 0.293 | 0.066 | 81% |
| v3, fine-tuned on real recordings | 0.300 | 0.059 | 77% |
| **v3, average of those two (shipped)** | **0.282** | **0.081** | 79% |
| shipped model, if the scale were always right | 0.248 | 0.115 | 89% |

* shipped - old extractor: line error **-0.040 [-0.063, -0.018]**, gap +0.036 [+0.017, +0.055];
* shipped - synthetic only: gap +0.015 [+0.006, +0.026]; shipped - fine-tuned: gap +0.022
  [+0.009, +0.035]. The three were compared on these same recordings, so the lead over the
  other two may be slightly flattering; the lead over the old extractor is not in doubt.
* The shipped weights use all three folds; the scores are from the matching fold models.

### Model only (clean 22 kHz audio, scale known)

| model | line error | gap |
|---|---|---|
| Basic Pitch zero-shot | 0.297 | 0.086 |
| v1 | 0.277 | 0.085 |
| v1 from scratch | 0.275 | 0.092 |
| v2 | 0.279 | 0.090 |
| v3, synthetic only | 0.270 | 0.099 |
| v3, fine-tuned (corrected labels) | 0.261 | 0.089 |

v2's clear lead over v1 on synthetic audio does not show on real audio, and neither does
a difference between pretrained and scratch.

### Synthetic check

On every third clip of two synthetic test sets (scale known, fixed thresholds), the
shipped model has a string error rate of 0.345 and note F1 of 0.76 with the calibrated
sound, and 0.333 / 0.68 with the older v2 sound. Notes start a median 1-2 ms from the
true pluck, half of them within about -8 to +14 ms. v2 is better on its own kind of audio (0.215) and
worse on the calibrated kind (0.397).

### What changed from v2

1. **Selamta's notes.** Selamta was rendered as C D E G A, the same as tizita. On 7 of 8
   recordings, then on 9 others, C D F G A fits clearly better. `data/kignit_fixes.json`
   and `KIGNIT_INTERVALS` use that. **The app's library still has the old notes** and its
   scale detection has no selamta: a begena player should confirm by ear first. 21 of the
   59 hymns marked selamta got that only as the PDF parser's default.
2. **Calibrated synthesizer** (`calibrate.py`, profile `v3`): slower playing, lost low end,
   louder and longer singing, several singers, more buzz. Measured on training hymns only.
3. **Real recordings as training data** (`pseudo_label.py`): 378 clips, 56 minutes, where
   the transcription follows the book closely. A first round put note starts about 35 ms
   late, and the model learned the delay; `attack_times()` now moves them to the attack.
4. **Averaged weights** (`average_weights.py`): halfway between the synthetic-only model
   and the one fine-tuned from it.

### Confidence shown in the app

The strength of a note predicts whether it is right (`calibrate_confidence.py`, 2,949
notes on calibrated synthetic clips): 38% for the weakest eighth, 93% for the strongest.
The app shows `2.41 * strength - 1.09`. It is fitted on synthetic audio, averages about
62% on the real recordings, and does not cover a wrongly detected scale.

### Ear training's begena sound

* A first version built from average overtone levels was rejected by the user as unnatural,
  rightly: it started at full volume and faded evenly, an octave too high. Real notes
  swell for 0.1-0.25 s, beat unevenly, then fade. The app now plays real plucks.
* Alemu Aga's five strings are at 62, 70, 105, 166 and 188 Hz (MIDI 35, 37, 44, 52, 54).
  Listing the last two an octave lower seems to work, but then bits of other strings are
  taken for their odd overtones. Check that the odd overtones are really there.
* Ear training needs exact notes, so each pluck's slow pitch drift is taken out. A test
  checks that every note is in tune and cannot be mistaken for one of its overtones,
  which a begena makes easy: some real plucks have almost no basic tone.

### Good to know

* **The biggest gain left is the scale, not the notes.** With the right scale the line
  error falls from 0.282 to 0.248. On clean audio, choosing the scale from the model's
  notes and the hymn books' string patterns, with selamta included, took an earlier v3
  from 0.292 to 0.272 (the book's scale: 0.262). Not in the app yet.
* 16 kHz audio is as good as 22 kHz for the model, so the app's decoder is unchanged.
* NumPy 1.x integers are 32-bit on Windows: `np.arange(n) * 16000` overflows within
  seconds of audio. Use float ratios for resampling positions.
* Dart and Python give the same notes: 850 of 850 on 15 clips of 30 s.

## Synthetic tests: v1 and v2

**Test set:** 25 hymns never used in training (song-level split), each rendered
3× (75 clips, whole hymns up to 60 s; 64 augmented, 11 clean).
**SER** = edit distance between extracted and true string-number sequence /
true length (lower is better); `est` = tonic estimated from the transcription
with the kignit given, `oracle` = tuning known. Thresholds for every model were
tuned on validation hymns. CIs: 95% bootstrap over hymns (`compare_results.py`).

### Headline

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
  *real* recordings is answered above: no clear difference there either.


### v2: data from the hymn-book PDFs → `models/begena_nmp_v2.tflite`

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

### What the errors are (model B, oracle tuning, before the merge step)

* insertions 16% of reference plucks, substitutions 7%, deletions 4%;
* insertions are mostly re-triggered onsets 0.1–0.3 s after a buzzing pluck and
  octave duplicates (4.7% of notes an octave+ away from any string). The 0.15 s
  same-pitch-class merge in decoding removes much of this;
* substitutions are spread out: no pair of strings is systematically confused.

### Other findings

* The strongly class-weighted onset loss (positive weight 0.95) smeared onsets
  (precision 0.29, ~3× too many notes); plain BCE under-detected onsets; a
  positive weight of 0.5 works.
* Training plateaus after ~5 epochs (1250 steps); more steps don't help.
* Un-augmented ("clean") test clips scored slightly worse for the
  pretrained-init models because every training clip was augmented. Next data
  version should leave ~20% of training clips clean.
* TFLite: 177 KiB, ~0.53 G MAC per 2 s window, max abs diff vs Keras ≤ 3e-5;
  string outputs identical to Keras on test clips.
