import 'dart:async';
import 'dart:developer' as developer;
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'audio_preprocessor.dart';
import 'begena_library.dart';
import 'begena_note_decoder.dart';
import 'pitch.dart';

/// Finds the plucked notes in mono audio at [kModelSampleRate].
///
/// Runs in a background isolate, so it may only capture sendable values.
typedef BegenaNoteFinder = List<BegenaNote> Function(
  Float32List samples,
  void Function(int pct) onProgress,
);

/// Begena string numbering convention.
enum BegenaStringOrdering {
  /// Numbering used in the hymn books: 2-3-1-5-4 from the lowest string up,
  /// with string 2 as the home note.
  traditionalBegena,

  /// Ascending scale degree order (`1`..`5` from tonic upward).
  ascendingScale,
}

class ExtractedStringPluck {
  const ExtractedStringPluck({
    required this.timeSeconds,
    required this.freq,
    required this.pitchClass,
    required this.stringNumber,
    required this.confidence,
  });

  final double timeSeconds;
  final double freq;
  final int pitchClass;

  /// Begena string number `1..5`.
  final int stringNumber;
  final double confidence;
}

class ExtractedStringLine {
  const ExtractedStringLine({
    required this.chunks,
    required this.confidence,
    required this.isUncertain,
  });

  final List<String> chunks;
  final double confidence;
  final bool isUncertain;
}

class StringExtractionResult {
  const StringExtractionResult({
    required this.tuning,
    required this.homePitchClass,
    required this.plucks,
    required this.lines,
    required this.timelineGrid,
    required this.overallConfidence,
    required this.durationSeconds,
    this.ordering = BegenaStringOrdering.traditionalBegena,
    this.usedModel = false,
  });

  final BegenaTuning tuning;

  /// Note name of the home string (string 2), `0..11` from C.
  final int homePitchClass;
  final List<ExtractedStringPluck> plucks;
  final List<ExtractedStringLine> lines;

  /// 5 rows (string 1..5) x 24 time slices (`true` if string was plucked in bucket).
  final List<List<bool>> timelineGrid;
  final int overallConfidence;
  final double durationSeconds;
  final BegenaStringOrdering ordering;

  /// True when the note model found the plucks, false for the signal-processing
  /// fallback.
  final bool usedModel;

  bool get hasLowConfidenceLines => lines.any((l) => l.isUncertain);

  /// The same result with the strings renumbered. Nothing is analysed again.
  StringExtractionResult withOrdering(BegenaStringOrdering next) {
    if (next == ordering) return this;
    final renumber = {
      for (var i = 0; i < 5; i++)
        _mapDegreeIndexToString(i, ordering): _mapDegreeIndexToString(i, next),
    };
    return StringExtractionResult(
      tuning: tuning,
      homePitchClass: homePitchClass,
      plucks: [
        for (final p in plucks)
          ExtractedStringPluck(
            timeSeconds: p.timeSeconds,
            freq: p.freq,
            pitchClass: p.pitchClass,
            stringNumber: renumber[p.stringNumber]!,
            confidence: p.confidence,
          ),
      ],
      lines: [
        for (final l in lines)
          ExtractedStringLine(
            chunks: [
              for (final chunk in l.chunks)
                chunk.split('').map((d) => renumber[int.parse(d)]).join(),
            ],
            confidence: l.confidence,
            isUncertain: l.isUncertain,
          ),
      ],
      timelineGrid: [
        for (var row = 1; row <= 5; row++)
          timelineGrid[
              renumber.entries.firstWhere((e) => e.value == row).key - 1],
      ],
      overallConfidence: overallConfidence,
      durationSeconds: durationSeconds,
      ordering: next,
      usedModel: usedModel,
    );
  }

  BegenaSong toBegenaSong({
    required String title,
    String titleEn = '',
    String zemari = '',
    String zemariEn = '',
    String? customId,
  }) {
    final safeId = customId ?? 'custom-${DateTime.now().millisecondsSinceEpoch}';
    return BegenaSong(
      id: safeId,
      title: title.trim(),
      titleEn: titleEn.trim().isNotEmpty ? titleEn.trim() : title.trim(),
      zemari: zemari.trim(),
      zemariEn: zemariEn.trim().isNotEmpty ? zemariEn.trim() : zemari.trim(),
      kignit: tuning.libraryId,
      stringNotes: [
        for (final i in tuning.intervals) (homePitchClass + i) % 12,
      ],
      level: 1,
      book: '',
      page: 1,
      // Saved songs always use the hymn-book numbering, like the library.
      strings: withOrdering(BegenaStringOrdering.traditionalBegena)
          .lines
          .map((l) => l.chunks)
          .toList(),
      lyrics: const [],
    );
  }
}

/// How the five played strings of a begena are tuned, from the lowest string up.
///
/// The hymn books number the strings 2-3-1-5-4 from lowest to highest, with
/// string 2 as the home note.
class BegenaTuning {
  const BegenaTuning(this.libraryId, this.intervals, {this.kignitId, this.bias = 0});

  /// Kignit id used by the hymn library.
  final String libraryId;

  /// Semitones above the home string, lowest string first.
  final List<int> intervals;

  /// Matching scale in [kignits], or null for Selamta, which only begena uses.
  final KignitId? kignitId;

  /// Small handicap for tunings that are rarely heard on begena, so a tuning
  /// almost every hymn uses wins a near tie.
  final double bias;
}

const List<BegenaTuning> kBegenaTunings = [
  BegenaTuning('selamta', [0, 2, 5, 7, 9]),
  BegenaTuning('tizita', [0, 2, 4, 7, 9], kignitId: KignitId.tizitaMajor),
  BegenaTuning('anchihoye', [0, 1, 5, 6, 9], kignitId: KignitId.anchihoye),
  BegenaTuning('ambassel', [0, 1, 5, 7, 8],
      kignitId: KignitId.ambassel, bias: 0.04),
  BegenaTuning('tizitaMinor', [0, 2, 3, 7, 8],
      kignitId: KignitId.tizitaMinor, bias: 0.04),
  BegenaTuning('bati', [0, 4, 5, 7, 11],
      kignitId: KignitId.batiMajor, bias: 0.04),
  BegenaTuning('batiMinor', [0, 3, 5, 7, 10],
      kignitId: KignitId.batiMinor, bias: 0.04),
];

int _mapDegreeIndexToString(int degreeIndex, BegenaStringOrdering ordering) {
  final idx = degreeIndex.clamp(0, 4);
  return switch (ordering) {
    BegenaStringOrdering.traditionalBegena => kBegenaStringOrder[idx],
    BegenaStringOrdering.ascendingScale => idx + 1,
  };
}

// The begena buzzes, so most of its sound is in the harmonics and the note
// itself can be almost silent. Everything below works on harmonic patterns at
// 4 kHz, which keeps the 60-110 Hz strings that a plain pitch tracker or a
// rumble filter would lose.
const int _kRate = 4000;
const int _kHop = 40; // 10 ms
const int _kFft = 2048;
const int _kBins = _kFft ~/ 2;
const int _kPitchWindow = 512;
const int _kAttackWindow = 256;
const int _kHarmonics = 12;
const double _kGridLow = 30.0; // MIDI
const int _kGridSize = 340; // 0.1 semitone steps

double _midiToHz(double midi) =>
    440.0 * math.pow(2.0, (midi - 69.0) / 12.0).toDouble();

double _gridMidi(int index) => _kGridLow + index * 0.1;

/// Radix-2 FFT with precomputed tables.
class _Fft {
  _Fft(this.size)
      : _cos = Float64List(size ~/ 2),
        _sin = Float64List(size ~/ 2),
        _rev = Int32List(size) {
    for (var i = 0; i < size ~/ 2; i++) {
      _cos[i] = math.cos(2 * math.pi * i / size);
      _sin[i] = -math.sin(2 * math.pi * i / size);
    }
    for (var i = 1, j = 0; i < size; i++) {
      var bit = size >> 1;
      for (; j & bit != 0; bit >>= 1) {
        j ^= bit;
      }
      j ^= bit;
      _rev[i] = j;
    }
  }

  final int size;
  final Float64List _cos;
  final Float64List _sin;
  final Int32List _rev;

  void transform(Float64List re, Float64List im) {
    for (var i = 0; i < size; i++) {
      final j = _rev[i];
      if (j > i) {
        final tr = re[i];
        re[i] = re[j];
        re[j] = tr;
        final ti = im[i];
        im[i] = im[j];
        im[j] = ti;
      }
    }
    for (var len = 2; len <= size; len <<= 1) {
      final half = len >> 1;
      final step = size ~/ len;
      for (var i = 0; i < size; i += len) {
        for (var k = 0, t = 0; k < half; k++, t += step) {
          final a = i + k;
          final b = a + half;
          final xr = re[b] * _cos[t] - im[b] * _sin[t];
          final xi = re[b] * _sin[t] + im[b] * _cos[t];
          re[b] = re[a] - xr;
          im[b] = im[a] - xi;
          re[a] += xr;
          im[a] += xi;
        }
      }
    }
  }
}

/// Magnitude spectrum of [signal] every 10 ms, one row of [_kBins] per frame.
List<Float32List> _spectrogram(Float64List signal, int window, _Fft fft) {
  final frames = signal.length ~/ _kHop + 1;
  final hann = Float64List(window);
  for (var i = 0; i < window; i++) {
    hann[i] = 0.5 - 0.5 * math.cos(2 * math.pi * i / (window - 1));
  }
  final out = List<Float32List>.generate(frames, (_) => Float32List(_kBins));
  final re = Float64List(_kFft);
  final im = Float64List(_kFft);

  void fill(Float64List target, int frame) {
    target.fillRange(0, _kFft, 0);
    if (frame >= frames) return;
    final start = frame * _kHop - window ~/ 2;
    for (var i = 0; i < window; i++) {
      final at = start + i;
      if (at >= 0 && at < signal.length) target[i] = signal[at] * hann[i];
    }
  }

  // Two real frames fit in one complex transform.
  for (var f = 0; f < frames; f += 2) {
    fill(re, f);
    fill(im, f + 1);
    fft.transform(re, im);
    for (var k = 0; k < _kBins; k++) {
      final m = (_kFft - k) % _kFft;
      final ar = 0.5 * (re[k] + re[m]);
      final ai = 0.5 * (im[k] - im[m]);
      out[f][k] = math.sqrt(ar * ar + ai * ai);
      if (f + 1 < frames) {
        final br = 0.5 * (im[k] + im[m]);
        final bi = 0.5 * (re[m] - re[k]);
        out[f + 1][k] = math.sqrt(br * br + bi * bi);
      }
    }
  }
  return out;
}

/// Reads how strongly a pitch's harmonics stand out from the gaps between them.
class _HarmonicComb {
  _HarmonicComb(double freq) {
    var total = 0.0;
    for (var h = 1; h <= _kHarmonics; h++) {
      if ((h + 0.5) * freq >= _kRate * 0.46) break;
      final w = h == 1 ? 0.7 : 1 / math.sqrt(h);
      _add(h * freq, w);
      _add((h - 0.5) * freq, -0.5 * w);
      _add((h + 0.5) * freq, -0.5 * w);
      total += w;
    }
    for (var i = 0; i < _weights.length; i++) {
      _weights[i] /= total;
    }
  }

  final List<int> _bins = [];
  final List<double> _weights = [];

  void _add(double freq, double weight) {
    final p = freq * _kFft / _kRate;
    final i = p.floor();
    _bins
      ..add(i)
      ..add(i + 1);
    _weights
      ..add(weight * (1 - (p - i)))
      ..add(weight * (p - i));
  }

  double score(Float32List logFrame) {
    var s = 0.0;
    for (var i = 0; i < _bins.length; i++) {
      s += logFrame[_bins[i]] * _weights[i];
    }
    return s;
  }
}

typedef _TuningFit = ({BegenaTuning tuning, List<int> grid, double score});

/// Finds the tuning and home pitch whose five strings explain the most sound.
_TuningFit _findTuning(
  List<Float32List> logSpec,
  List<bool> loud,
  List<_HarmonicComb> combs,
  KignitMatch? hint,
) {
  // The tuning does not change during a clip, so ~3000 frames are plenty.
  final step = math.max(2, logSpec.length ~/ 3000);
  final rows = <Float32List>[];
  final winners = <int>[];
  var total = 0.0;
  for (var f = 0; f < logSpec.length; f += step) {
    if (!loud[f]) continue;
    final power = Float32List(_kGridSize);
    var best = 0;
    for (var g = 0; g < _kGridSize; g++) {
      final v = combs[g].score(logSpec[f]);
      power[g] = v > 0 ? v * v : 0;
      if (power[g] > power[best]) best = g;
    }
    total += power[best];
    winners.add(best);
    // Allow each string to sit 10 cents off the ideal scale.
    final wide = Float32List(_kGridSize);
    for (var g = 0; g < _kGridSize; g++) {
      var v = power[g];
      if (g > 0 && power[g - 1] > v) v = power[g - 1];
      if (g + 1 < _kGridSize && power[g + 1] > v) v = power[g + 1];
      wide[g] = v;
    }
    rows.add(wide);
  }

  final hintNotes = hint == null
      ? null
      : {for (final d in scaleDegrees(hint.kignit)) (hint.tonic + d) % 12};

  var best = (
    tuning: kBegenaTunings.first,
    grid: [for (final d in kBegenaTunings.first.intervals) 60 + d * 10],
    score: 0.0,
  );
  var bestRanked = double.negativeInfinity;
  for (final tuning in kBegenaTunings) {
    final d = tuning.intervals;
    for (var home = 0; home + d.last * 10 < _kGridSize; home++) {
      final a = home + d[1] * 10;
      final b = home + d[2] * 10;
      final c = home + d[3] * 10;
      final e = home + d[4] * 10;
      var sum = 0.0;
      for (final row in rows) {
        var m = row[home];
        if (row[a] > m) m = row[a];
        if (row[b] > m) m = row[b];
        if (row[c] > m) m = row[c];
        if (row[e] > m) m = row[e];
        sum += m;
      }
      final score = total > 0 ? sum / total : 0.0;
      var ranked = score - tuning.bias;
      // Above this the "strings" are more likely the singer's voice.
      if (_gridMidi(home) > 46) ranked -= 0.06;
      if (hintNotes != null) {
        final pc = _gridMidi(home).round();
        if (d.every((x) => hintNotes.contains((pc + x) % 12))) ranked += 0.05;
      }
      if (ranked > bestRanked) {
        bestRanked = ranked;
        best = (
          tuning: tuning,
          grid: [for (final x in d) home + x * 10],
          score: score,
        );
      }
    }
  }

  // Real strings are not tuned to the piano: move each to where it was heard.
  final tuned = [
    for (final g in best.grid)
      () {
        final votes = List<int>.filled(9, 0);
        for (final w in winners) {
          if ((w - g).abs() <= 4) votes[w - g + 4]++;
        }
        var top = 4;
        for (var i = 0; i < 9; i++) {
          if (votes[i] > votes[top]) top = i;
        }
        return (g + top - 4).clamp(0, _kGridSize - 1);
      }(),
  ];
  return (tuning: best.tuning, grid: tuned, score: best.score);
}

typedef _Note = ({int frame, int string, double confidence});

/// Follows which string is ringing, frame by frame, then splits repeated plucks.
List<_Note> _followStrings(
  List<Float32List> logSpec,
  List<Float32List> attackSpec,
  List<bool> loud,
  List<_HarmonicComb> combs,
  List<int> stringGrid,
  void Function(double done) onProgress,
) {
  const switchCost = 1.2;
  final n = logSpec.length;
  final scores = List<Float64List>.generate(n, (_) => Float64List(5));
  final from = List<Uint8List>.generate(n, (_) => Uint8List(5));
  final run = Float64List(5);

  for (var f = 0; f < n; f++) {
    var lead = 0;
    for (var s = 1; s < 5; s++) {
      if (run[s] > run[lead]) lead = s;
    }
    final jump = run[lead] - switchCost;
    for (var s = 0; s < 5; s++) {
      var v = double.negativeInfinity;
      for (var o = -2; o <= 2; o++) {
        final g = stringGrid[s] + o;
        if (g < 0 || g >= _kGridSize) continue;
        final x = combs[g].score(logSpec[f]);
        if (x > v) v = x;
      }
      scores[f][s] = v;
      if (run[s] >= jump) {
        from[f][s] = s;
      } else {
        run[s] = jump;
        from[f][s] = lead;
      }
      if (loud[f]) run[s] += v;
    }
    if (f % 400 == 0) onProgress(f / n);
  }

  final path = Uint8List(n);
  var at = 0;
  for (var s = 1; s < 5; s++) {
    if (run[s] > run[at]) at = s;
  }
  for (var f = n - 1; f >= 0; f--) {
    path[f] = at;
    at = from[f][at];
  }

  final segments = <({int start, int end, int string})>[];
  for (var i = 0; i < n;) {
    var j = i;
    var heard = 0;
    while (j < n && path[j] == path[i]) {
      if (loud[j]) heard++;
      j++;
    }
    if (j - i >= 5 && heard * 2 > j - i) {
      final last = segments.isEmpty ? null : segments.last;
      if (last != null && last.string == path[i] && i - last.end < 12) {
        segments.last = (start: last.start, end: j, string: last.string);
      } else {
        segments.add((start: i, end: j, string: path[i]));
      }
    }
    i = j;
  }

  final notes = <_Note>[];
  for (final seg in segments) {
    var margin = 0.0;
    for (var f = seg.start; f < seg.end; f++) {
      var other = double.negativeInfinity;
      for (var s = 0; s < 5; s++) {
        if (s != seg.string && scores[f][s] > other) other = scores[f][s];
      }
      margin += scores[f][seg.string] - other;
    }
    margin /= seg.end - seg.start;
    final confidence = (0.45 + margin * 0.6).clamp(0.15, 0.95);
    notes.add((frame: seg.start, string: seg.string, confidence: confidence));

    // The same string plucked again: its harmonics jump back up.
    final freq = _midiToHz(_gridMidi(stringGrid[seg.string]));
    final bins = [
      for (var h = 1; h <= _kHarmonics && h * freq <= _kRate * 0.45; h++)
        (h * freq * _kFft / _kRate).round(),
    ];
    final energy = Float64List(seg.end - seg.start);
    for (var f = 0; f < energy.length; f++) {
      var sum = 1e-6;
      for (final b in bins) {
        sum += attackSpec[seg.start + f][b];
      }
      energy[f] = math.log(sum);
    }
    var last = 0;
    for (var i = 12; i < energy.length - 8;) {
      var low = energy[i];
      for (var k = math.max(0, i - 8); k < i; k++) {
        if (energy[k] < low) low = energy[k];
      }
      var high = energy[i];
      for (var k = 1; k < 6; k++) {
        if (energy[i + k] > high) high = energy[i + k];
      }
      if (high - low > 0.6 && energy[i + 5] >= energy[i] && i - last >= 20) {
        var hit = i;
        var rise = double.negativeInfinity;
        for (var k = 0; k < 6; k++) {
          final d = energy[i + k + 1] - energy[i + k];
          if (d > rise) {
            rise = d;
            hit = i + k;
          }
        }
        notes.add((
          frame: seg.start + hit,
          string: seg.string,
          confidence: confidence,
        ));
        last = hit;
        i = hit + 20;
      } else {
        i++;
      }
    }
  }
  return notes;
}

/// Groups plucks into short written phrases. Pauses are judged against the
/// clip's own pace, because begena is played much slower than kirar.
List<ExtractedStringLine> _groupPlucksIntoLines(
  List<ExtractedStringPluck> plucks,
) {
  if (plucks.isEmpty) return const [];
  final gaps = [
    for (var i = 1; i < plucks.length; i++)
      plucks[i].timeSeconds - plucks[i - 1].timeSeconds,
  ]..sort();
  final usual = gaps.isEmpty ? 0.3 : gaps[gaps.length ~/ 2];
  final phraseGap = math.max(0.36, usual * 1.8);
  final lineGap = math.max(0.9, usual * 3.5);

  final lines = <ExtractedStringLine>[];
  var chunks = <String>[];
  var confidences = <double>[];
  var chunk = '';

  void endLine() {
    if (chunk.isNotEmpty) chunks.add(chunk);
    chunk = '';
    if (chunks.isEmpty) return;
    final avg = confidences.reduce((a, b) => a + b) / confidences.length;
    lines.add(
      ExtractedStringLine(
        chunks: List.unmodifiable(chunks),
        confidence: avg,
        isUncertain: avg < 0.55,
      ),
    );
    chunks = <String>[];
    confidences = <double>[];
  }

  for (var i = 0; i < plucks.length; i++) {
    if (i > 0) {
      final gap = plucks[i].timeSeconds - plucks[i - 1].timeSeconds;
      if (gap >= lineGap) {
        endLine();
      } else if (gap >= phraseGap || chunk.length >= 6) {
        chunks.add(chunk);
        chunk = '';
        if (chunks.length >= 5) endLine();
      }
    }
    chunk += '${plucks[i].stringNumber}';
    confidences.add(plucks[i].confidence);
  }
  endLine();
  return lines;
}

List<List<bool>> _timelineGrid(
  List<ExtractedStringPluck> plucks,
  double durationSeconds,
) {
  const columns = 24;
  final grid = List.generate(5, (_) => List.filled(columns, false));
  if (durationSeconds <= 0) return grid;
  for (final p in plucks) {
    final col = (p.timeSeconds / durationSeconds * columns)
        .floor()
        .clamp(0, columns - 1);
    grid[p.stringNumber - 1][col] = true;
  }
  return grid;
}

/// Extracts begena string numbers (`1..5`) from audio:
/// 1. Finds which tuning, at which pitch, best explains the sound.
/// 2. Follows which of its five strings is ringing.
/// 3. Splits repeated plucks and groups the numbers into phrases.
///
/// [knownMatch] is the detector's guess. It is only a hint: the detector also
/// hears the singer, and it does not know which string is the lowest.
///
/// With [findNotes] (the note model) the model finds the plucks in place of
/// step 2 and the pluck splitting of step 3; step 1 still names the tuning and
/// home note. Step 2 runs as the fallback when the model fails or finds nothing.
StringExtractionResult extractBegenaStringsSync({
  required Float32List samples,
  required int sampleRate,
  KignitMatch? knownMatch,
  BegenaStringOrdering ordering = BegenaStringOrdering.traditionalBegena,
  BegenaNoteFinder? findNotes,
  void Function(String stage, int pct)? onProgress,
}) {
  onProgress?.call('separating', 12);
  final signal = resampleLinearWithAntiAlias(samples, sampleRate, _kRate);
  final durationSeconds = signal.length / _kRate;
  applyHighPassFilter(signal, _kRate, cutoffHz: 40.0);
  normalizeRmsAndSoftClip(signal);
  onProgress?.call('separating', 18);

  final level = computeBufferRms(signal, 0, signal.length);
  if (signal.length < _kPitchWindow || level < 0.002) {
    onProgress?.call('building', 100);
    return StringExtractionResult(
      tuning: kBegenaTunings.first,
      homePitchClass: 0,
      plucks: const [],
      lines: const [],
      timelineGrid: _timelineGrid(const [], 0),
      overallConfidence: 0,
      durationSeconds: durationSeconds,
      ordering: ordering,
    );
  }

  final fft = _Fft(_kFft);
  final spec = _spectrogram(signal, _kPitchWindow, fft);
  final attackSpec = _spectrogram(signal, _kAttackWindow, fft);
  onProgress?.call('separating', 40);

  // Skip silence, then compress so quiet harmonics count too.
  final frameLevel = Float64List(spec.length);
  var peak = 0.0;
  for (var f = 0; f < spec.length; f++) {
    var sum = 0.0;
    for (final v in spec[f]) {
      sum += v * v;
      if (v > peak) peak = v;
    }
    frameLevel[f] = math.sqrt(sum);
  }
  final sorted = Float64List.fromList(frameLevel)..sort();
  final gate = sorted[(sorted.length * 0.95).floor()] * 0.08;
  final loud = [for (final v in frameLevel) v > gate];
  final floor = peak * 1e-3;
  for (final row in spec) {
    for (var k = 0; k < row.length; k++) {
      row[k] = math.log(row[k] + floor);
    }
  }

  onProgress?.call('detecting', 45);
  final combs = [
    for (var g = 0; g < _kGridSize; g++) _HarmonicComb(_midiToHz(_gridMidi(g))),
  ];
  final fit = _findTuning(spec, loud, combs, knownMatch);
  onProgress?.call('detecting', 65);

  // Name the home note after the whole tuning, not one string that may be off.
  var home = 0.0;
  for (var s = 0; s < 5; s++) {
    home += (_gridMidi(fit.grid[s]) - fit.tuning.intervals[s]) / 5;
  }
  final homePitchClass = home.round() % 12;
  final tuningConfidence = (fit.score * 100 - 5).round().clamp(0, 95);

  final modelNotes = findNotes == null
      ? null
      : _tryNoteFinder(
          findNotes,
          samples,
          sampleRate,
          (pct) => onProgress?.call('detecting', 65 + (pct * 23) ~/ 100),
        );
  if (modelNotes != null) {
    onProgress?.call('building', 92);
    final plucks = _plucksFromNotes(
      modelNotes,
      fit,
      homePitchClass,
      ordering,
    );
    final noteConfidence = (plucks
                .map((p) => p.confidence)
                .reduce((a, b) => a + b) /
            plucks.length *
            100)
        .round();
    final result = StringExtractionResult(
      tuning: fit.tuning,
      homePitchClass: homePitchClass,
      plucks: plucks,
      lines: _groupPlucksIntoLines(plucks),
      timelineGrid: _timelineGrid(plucks, durationSeconds),
      // Only as sure as the weaker of the tuning and the plucks.
      overallConfidence: math.min(tuningConfidence, noteConfidence),
      durationSeconds: durationSeconds,
      ordering: ordering,
      usedModel: true,
    );
    onProgress?.call('building', 100);
    return result;
  }

  final notes = _followStrings(
    spec,
    attackSpec,
    loud,
    combs,
    fit.grid,
    (done) => onProgress?.call('detecting', 65 + (done * 23).round()),
  );

  onProgress?.call('building', 92);
  final plucks = [
    for (final n in notes)
      ExtractedStringPluck(
        timeSeconds: n.frame * _kHop / _kRate,
        freq: _midiToHz(_gridMidi(fit.grid[n.string])),
        pitchClass: (homePitchClass + fit.tuning.intervals[n.string]) % 12,
        stringNumber: _mapDegreeIndexToString(n.string, ordering),
        confidence: n.confidence,
      ),
  ];

  final result = StringExtractionResult(
    tuning: fit.tuning,
    homePitchClass: homePitchClass,
    plucks: plucks,
    lines: _groupPlucksIntoLines(plucks),
    timelineGrid: _timelineGrid(plucks, durationSeconds),
    overallConfidence: plucks.isEmpty ? 0 : tuningConfidence,
    durationSeconds: durationSeconds,
    ordering: ordering,
  );
  onProgress?.call('building', 100);
  return result;
}

/// Plucks found by the note model, or null when it fails or finds nothing.
List<BegenaNote>? _tryNoteFinder(
  BegenaNoteFinder findNotes,
  Float32List samples,
  int sampleRate,
  void Function(int pct) onProgress,
) {
  try {
    final audio = sampleRate == kModelSampleRate
        ? samples
        : Float32List.fromList(
            resampleLinearWithAntiAlias(samples, sampleRate, kModelSampleRate),
          );
    final notes = findNotes(audio, onProgress);
    return notes.isEmpty ? null : notes;
  } catch (e, st) {
    developer.log(
      'Begena note model failed, using the fallback extractor',
      name: 'kignit',
      error: e,
      stackTrace: st,
    );
    return null;
  }
}

/// Puts each of the model's notes on the nearest string of the tuning that
/// [_findTuning] heard, ignoring octaves (the model sometimes hears a string an
/// octave off).
List<ExtractedStringPluck> _plucksFromNotes(
  List<BegenaNote> notes,
  _TuningFit fit,
  int homePitchClass,
  BegenaStringOrdering ordering,
) {
  final intervals = fit.tuning.intervals;
  return [
    for (final n in notes)
      () {
        final string = nearestScaleDegree(n.midi, homePitchClass, intervals);
        return ExtractedStringPluck(
          timeSeconds: n.onset,
          freq: _midiToHz(_gridMidi(fit.grid[string])),
          pitchClass: (homePitchClass + intervals[string]) % 12,
          stringNumber: _mapDegreeIndexToString(string, ordering),
          confidence: begenaNoteConfidence(n.amplitude),
        );
      }(),
  ];
}

class _ExtractIsolateRequest {
  _ExtractIsolateRequest({
    required this.sendPort,
    required this.samples,
    required this.sampleRate,
    required this.knownMatchJson,
    required this.orderingIndex,
    required this.findNotes,
  });

  final SendPort sendPort;
  final TransferableTypedData samples;
  final int sampleRate;
  final Map<String, dynamic>? knownMatchJson;
  final int orderingIndex;
  final BegenaNoteFinder? findNotes;
}

void _extractIsolateEntry(_ExtractIsolateRequest req) {
  final byteData = req.samples.materialize();
  final samples = byteData.asFloat32List();
  final knownMatch = req.knownMatchJson == null
      ? null
      : KignitMatch.fromJson(req.knownMatchJson!);
  final ordering = BegenaStringOrdering.values[
      req.orderingIndex.clamp(0, BegenaStringOrdering.values.length - 1)];

  final result = extractBegenaStringsSync(
    samples: samples,
    sampleRate: req.sampleRate,
    knownMatch: knownMatch,
    ordering: ordering,
    findNotes: req.findNotes,
    onProgress: (stage, pct) => req.sendPort.send({'stage': stage, 'pct': pct}),
  );

  req.sendPort.send({
    'done': true,
    'tuningIndex': kBegenaTunings.indexOf(result.tuning),
    'homePitchClass': result.homePitchClass,
    'overallConfidence': result.overallConfidence,
    'durationSeconds': result.durationSeconds,
    'orderingIndex': result.ordering.index,
    'usedModel': result.usedModel,
    'timelineGrid': result.timelineGrid,
    'plucks': result.plucks
        .map(
          (p) => {
            'timeSeconds': p.timeSeconds,
            'freq': p.freq,
            'pitchClass': p.pitchClass,
            'stringNumber': p.stringNumber,
            'confidence': p.confidence,
          },
        )
        .toList(),
    'lines': result.lines
        .map(
          (l) => {
            'chunks': l.chunks,
            'confidence': l.confidence,
            'isUncertain': l.isUncertain,
          },
        )
        .toList(),
  });
}

/// Runs Begena String Number extraction in a background Isolate, streaming
/// stage/progress updates (`separating`, `detecting`, `building`).
///
/// With [findNotes] the note model finds the plucks; see [extractBegenaStringsSync].
Future<StringExtractionResult> extractBegenaStringsInIsolate({
  required Float32List samples,
  required int sampleRate,
  KignitMatch? knownMatch,
  BegenaStringOrdering ordering = BegenaStringOrdering.traditionalBegena,
  BegenaNoteFinder? findNotes,
  required void Function(String stage, int pct) onProgress,
}) async {
  final receivePort = ReceivePort();
  final errorPort = ReceivePort();
  final completer = Completer<StringExtractionResult>();

  final errSub = errorPort.listen((err) {
    if (!completer.isCompleted) {
      completer.completeError(
        Exception('String extractor isolate error: $err'),
      );
    }
  });

  final sub = receivePort.listen((msg) {
    if (msg is Map) {
      if (msg['done'] == true) {
        final grid = (msg['timelineGrid'] as List)
            .map((row) => (row as List).map((b) => b as bool).toList())
            .toList();
        final plucks = (msg['plucks'] as List)
            .map((p) {
              final m = Map<String, dynamic>.from(p as Map);
              return ExtractedStringPluck(
                timeSeconds: (m['timeSeconds'] as num).toDouble(),
                freq: (m['freq'] as num).toDouble(),
                pitchClass: (m['pitchClass'] as num).toInt(),
                stringNumber: (m['stringNumber'] as num).toInt(),
                confidence: (m['confidence'] as num).toDouble(),
              );
            })
            .toList();
        final lines = (msg['lines'] as List)
            .map((l) {
              final m = Map<String, dynamic>.from(l as Map);
              return ExtractedStringLine(
                chunks: (m['chunks'] as List).map((e) => e.toString()).toList(),
                confidence: (m['confidence'] as num).toDouble(),
                isUncertain: m['isUncertain'] as bool,
              );
            })
            .toList();

        if (!completer.isCompleted) {
          completer.complete(
            StringExtractionResult(
              tuning: kBegenaTunings[(msg['tuningIndex'] as num).toInt()],
              homePitchClass: (msg['homePitchClass'] as num).toInt(),
              plucks: plucks,
              lines: lines,
              timelineGrid: grid,
              overallConfidence: (msg['overallConfidence'] as num).toInt(),
              durationSeconds: (msg['durationSeconds'] as num).toDouble(),
              ordering: BegenaStringOrdering.values[
                  (msg['orderingIndex'] as num? ?? 0).toInt().clamp(0, 1)],
              usedModel: msg['usedModel'] == true,
            ),
          );
        }
      } else if (msg.containsKey('stage')) {
        onProgress(
          msg['stage'] as String,
          (msg['pct'] as num).toInt(),
        );
      }
    }
  });

  final transferable = TransferableTypedData.fromList([samples]);
  final isolate = await Isolate.spawn(
    _extractIsolateEntry,
    _ExtractIsolateRequest(
      sendPort: receivePort.sendPort,
      samples: transferable,
      sampleRate: sampleRate,
      knownMatchJson: knownMatch?.toJson(),
      orderingIndex: ordering.index,
      findNotes: findNotes,
    ),
    onError: errorPort.sendPort,
    errorsAreFatal: true,
  );

  try {
    return await completer.future;
  } finally {
    await sub.cancel();
    await errSub.cancel();
    receivePort.close();
    errorPort.close();
    isolate.kill(priority: Isolate.immediate);
  }
}
