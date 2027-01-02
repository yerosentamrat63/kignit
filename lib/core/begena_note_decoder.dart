import 'dart:math' as math;
import 'dart:typed_data';

/// Decoding of the begena note model (`assets/models/begena_nmp.tflite`), in
/// plain Dart so it can be tested without the TFLite runtime.
///
/// The model is a fine-tuned Basic Pitch (Spotify, Apache-2.0). This file is a
/// port of `ml/begena/bp_common.py`; `test/begena_note_decoder_test.dart` checks
/// both give the same notes.

/// Sample rate the model expects.
const int kModelSampleRate = 22050;

/// Samples per model window (about 2 s).
const int kModelWindowSamples = 43844;

/// Output frames per window and pitches per frame (MIDI 21..108).
const int kModelWindowFrames = 172;
const int kModelPitches = 88;

const int _fftHop = 256;
const int _midiOffset = 21;
const int _overlapFrames = 30;
const int _framesPerSecond = kModelSampleRate ~/ _fftHop;
const int _overlapSamples = _overlapFrames * _fftHop;
const int _keptFrames = kModelWindowFrames - _overlapFrames;

/// Samples between the starts of two model windows.
const int kModelHopSamples = kModelWindowSamples - _overlapSamples;

/// A note found by the model.
class BegenaNote {
  const BegenaNote({
    required this.onset,
    required this.offset,
    required this.midi,
    required this.amplitude,
  });

  /// Seconds from the start of the audio.
  final double onset;
  final double offset;
  final int midi;

  /// Mean note probability over the note, 0..1.
  final double amplitude;
}

/// Number of model windows needed for [sampleCount] samples at [kModelSampleRate].
int modelWindowCount(int sampleCount) =>
    ((sampleCount + _overlapSamples ~/ 2) / kModelHopSamples).ceil();

/// Copies window [index] of [audio] into [out] (zero-padded at both ends).
void fillModelWindow(Float32List audio, int index, Float32List out) {
  final start = index * kModelHopSamples - _overlapSamples ~/ 2;
  final from = math.max(0, start);
  final to = math.min(audio.length, start + kModelWindowSamples);
  out.fillRange(0, out.length, 0.0);
  if (to > from) out.setRange(from - start, to - start, audio, from);
}

/// Collects the windows' outputs into one frames x pitches matrix.
class ModelOutputBuffer {
  ModelOutputBuffer(int sampleCount)
      : frames = math.min(
          (sampleCount * (_framesPerSecond / kModelSampleRate)).floor(),
          modelWindowCount(sampleCount) * _keptFrames,
        ) {
    onset = Float32List(frames * kModelPitches);
    note = Float32List(frames * kModelPitches);
  }

  final int frames;
  late final Float32List onset;
  late final Float32List note;

  /// Adds window [index]; both lists hold `172 x 88` values, row by row.
  void addWindow(int index, Float32List windowOnset, Float32List windowNote) {
    final at = index * _keptFrames;
    final rows = math.min(_keptFrames, frames - at);
    if (rows <= 0) return;
    const skip = (_overlapFrames ~/ 2) * kModelPitches;
    final to = at * kModelPitches;
    onset.setRange(to, to + rows * kModelPitches, windowOnset, skip);
    note.setRange(to, to + rows * kModelPitches, windowNote, skip);
  }

  List<BegenaNote> decode({
    double onsetThreshold = 0.9,
    double frameThreshold = 0.6,
    double mergeSeconds = 0.15,
  }) =>
      decodeBegenaNotes(
        onset,
        note,
        frames,
        onsetThreshold: onsetThreshold,
        frameThreshold: frameThreshold,
        mergeSeconds: mergeSeconds,
      );
}

/// Start time of output frame [frame]; each window runs slightly short, hence
/// the small correction per window (same as Basic Pitch).
double _frameTime(int frame) {
  const windowOffset = (_fftHop / kModelSampleRate) *
          (kModelWindowFrames - (kModelWindowSamples / _fftHop)) +
      0.0018;
  return frame * _fftHop / kModelSampleRate -
      windowOffset * (frame ~/ kModelWindowFrames);
}

/// The model's onsets, or sudden rises of the note activation where stronger.
Float64List _inferOnsets(Float32List onset, Float32List note, int frames) {
  const p = kModelPitches;
  final rise = Float64List(frames * p);
  var maxRise = 0.0;
  var maxOnset = 0.0;
  for (var i = 0; i < onset.length; i++) {
    if (onset[i] > maxOnset) maxOnset = onset[i];
  }
  for (var i = 2 * p; i < frames * p; i++) {
    final d = math.min(note[i] - note[i - p], note[i] - note[i - 2 * p]);
    if (d > 0) {
      rise[i] = d;
      if (d > maxRise) maxRise = d;
    }
  }
  final scale = maxRise > 0 ? maxOnset / maxRise : 0.0;
  for (var i = 0; i < rise.length; i++) {
    rise[i] = math.max(onset[i], rise[i] * scale);
  }
  return rise;
}

/// Turns the model's activations into notes, earliest first.
///
/// Notes start at onset peaks and last while the note activation stays above
/// [frameThreshold]; strong activation left over afterwards also becomes notes.
/// Notes of one pitch class within [mergeSeconds] are one pluck (a re-triggered
/// buzz or an octave ghost), so only the strongest is kept.
List<BegenaNote> decodeBegenaNotes(
  Float32List onset,
  Float32List note,
  int frames, {
  double onsetThreshold = 0.9,
  double frameThreshold = 0.6,
  double mergeSeconds = 0.15,
}) {
  const p = kModelPitches;
  const tolerance = 11;
  const minLength = 5; // 58 ms
  if (frames < 3) return const [];

  final onsets = _inferOnsets(onset, note, frames);
  final energy = Float64List.fromList(note);
  final found = <BegenaNote>[];

  void clear(int t, int f) {
    final i = t * p + f;
    energy[i] = 0;
    if (f < p - 1) energy[i + 1] = 0;
    if (f > 0) energy[i - 1] = 0;
  }

  void addNote(int from, int to, int f) {
    var sum = 0.0;
    for (var t = from; t < to; t++) {
      sum += note[t * p + f];
    }
    found.add(
      BegenaNote(
        onset: _frameTime(from),
        offset: _frameTime(to),
        midi: f + _midiOffset,
        amplitude: sum / (to - from),
      ),
    );
  }

  // Latest onset first, so a note ends where the next one on its pitch begins.
  for (var t = frames - 2; t >= 1; t--) {
    for (var f = p - 1; f >= 0; f--) {
      final v = onsets[t * p + f];
      if (v < onsetThreshold ||
          v <= onsets[(t - 1) * p + f] ||
          v <= onsets[(t + 1) * p + f]) {
        continue;
      }
      var end = t + 1;
      var quiet = 0;
      while (end < frames - 1 && quiet < tolerance) {
        quiet = energy[end * p + f] < frameThreshold ? quiet + 1 : 0;
        end++;
      }
      end -= quiet;
      if (end - t <= minLength) continue;
      for (var q = t; q < end; q++) {
        clear(q, f);
      }
      addNote(t, end, f);
    }
  }

  final order = <int>[
    for (var i = 0; i < energy.length; i++)
      if (energy[i] > frameThreshold) i,
  ]..sort((a, b) {
      final c = note[b].compareTo(note[a]);
      return c != 0 ? c : a - b;
    });
  for (final cell in order) {
    if (energy[cell] == 0) continue;
    final mid = cell ~/ p;
    final f = cell % p;
    energy[cell] = 0;
    var i = mid + 1;
    var quiet = 0;
    while (i < frames - 1 && quiet < tolerance) {
      quiet = energy[i * p + f] < frameThreshold ? quiet + 1 : 0;
      clear(i, f);
      i++;
    }
    final end = i - 1 - quiet;
    i = mid - 1;
    quiet = 0;
    while (i > 0 && quiet < tolerance) {
      quiet = energy[i * p + f] < frameThreshold ? quiet + 1 : 0;
      clear(i, f);
      i--;
    }
    final start = i + 1 + quiet;
    if (end - start > minLength) addNote(start, end, f);
  }

  return _mergeRetriggers(found, mergeSeconds);
}

int _byTime(BegenaNote a, BegenaNote b) {
  var c = a.onset.compareTo(b.onset);
  if (c == 0) c = a.offset.compareTo(b.offset);
  return c != 0 ? c : a.midi - b.midi;
}

List<BegenaNote> _mergeRetriggers(List<BegenaNote> notes, double window) {
  final loudestFirst = [...notes]..sort((a, b) {
      final c = b.amplitude.compareTo(a.amplitude);
      return c != 0 ? c : _byTime(a, b);
    });
  final kept = <BegenaNote>[];
  for (final n in loudestFirst) {
    final repeats = kept.any(
      (k) => (n.onset - k.onset).abs() <= window && (n.midi - k.midi) % 12 == 0,
    );
    if (!repeats) kept.add(n);
  }
  return kept..sort(_byTime);
}

/// Pitch class (0 = C) that fits [notes] best as the tonic of the scale with
/// these [degrees] (semitones above the tonic).
///
/// String 2, the tonic, is the most played string in the hymn books, so between
/// equally good fits the one with the more played tonic wins.
int estimateBegenaTonic(List<BegenaNote> notes, List<int> degrees) {
  final count = List<int>.filled(12, 0);
  for (final n in notes) {
    count[n.midi % 12]++;
  }
  var best = 0;
  var bestScore = -1.0;
  for (var t = 0; t < 12; t++) {
    var score = 0.5 * count[t];
    for (final d in degrees) {
      score += count[(t + d) % 12];
    }
    if (score > bestScore) {
      best = t;
      bestScore = score;
    }
  }
  return best;
}

/// Index of the scale degree closest to [midi], ignoring octaves.
int nearestScaleDegree(int midi, int tonic, List<int> degrees) {
  var best = 0;
  var bestDistance = 12;
  for (var d = 0; d < degrees.length; d++) {
    final distance = ((midi - tonic - degrees[d] + 6) % 12 - 6).abs();
    if (distance < bestDistance) {
      best = d;
      bestDistance = distance;
    }
  }
  return best;
}

/// Chance that a note of this [amplitude] is right, measured on test clips where
/// every pluck is known (ml/begena/calibrate_confidence.py): from 4 in 10 for the
/// weakest notes to 9 in 10 for the strongest. It says nothing about the scale.
double begenaNoteConfidence(double amplitude) =>
    (2.41 * amplitude - 1.09).clamp(0.15, 0.97);
