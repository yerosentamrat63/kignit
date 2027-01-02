import 'dart:async';
import 'dart:developer' as developer;
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'audio_analyzer.dart';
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
  /// Ethiopian traditional 5-string Begena numbering used in hymn books
  /// (`2`=tonic, `3`=+2/deg1, `1`=+3/deg2, `5`=deg3, `4`=deg4).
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
    this.isDirib = false,
  });

  final double timeSeconds;
  final double freq;
  final int pitchClass;

  /// Begena string number `1..5`.
  final int stringNumber;
  final double confidence;

  /// True when two distinct scale strings sounded strongly together (ድርብ).
  final bool isDirib;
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
    required this.kignitMatch,
    required this.plucks,
    required this.lines,
    required this.timelineGrid,
    required this.overallConfidence,
    required this.durationSeconds,
    this.ordering = BegenaStringOrdering.traditionalBegena,
    this.usedModel = false,
  });

  final KignitMatch kignitMatch;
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

  /// The same plucks with the strings numbered by [next].
  StringExtractionResult withOrdering(BegenaStringOrdering next) {
    final degrees = scaleDegrees(kignitMatch.kignit);
    return _buildResult(
      plucks: [
        for (final p in plucks)
          ExtractedStringPluck(
            timeSeconds: p.timeSeconds,
            freq: p.freq,
            pitchClass: p.pitchClass,
            stringNumber: _mapDegreeIndexToString(
              degrees.indexOf((p.pitchClass - kignitMatch.tonic) % 12),
              next,
            ),
            confidence: p.confidence,
            isDirib: p.isDirib,
          ),
      ],
      kignitMatch: kignitMatch,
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
      kignit: mapKignitIdToLibraryId(kignitMatch.kignit.id),
      level: 1,
      book: '',
      page: 1,
      strings: lines.map((l) => l.chunks).toList(),
      lyrics: const [],
    );
  }
}

String mapKignitIdToLibraryId(KignitId id) => switch (id) {
      KignitId.tizitaMajor => 'tizita',
      KignitId.tizitaMinor => 'tizita',
      KignitId.batiMajor => 'bati',
      KignitId.batiMinor => 'bati',
      KignitId.ambassel => 'ambassel',
      KignitId.anchihoye => 'anchihoye',
    };

/// Applies a 2nd-order Butterworth band-pass focus (`90..450 Hz`) to isolate
/// Begena string fundamental energy while suppressing vocal sibilance and consonants.
Float64List _applyBegenaOnsetBand(Float64List input, int sampleRate) {
  final tmp = Float64List.fromList(input);
  applyHighPassFilter(tmp, sampleRate, cutoffHz: 90.0);

  final out = Float64List(tmp.length);
  const cutoffHz = 450.0;
  if (tmp.isEmpty || cutoffHz >= sampleRate * 0.45) {
    out.setAll(0, tmp);
    return out;
  }
  final omega = 2.0 * math.pi * cutoffHz / sampleRate;
  final cosW = math.cos(omega);
  final sinW = math.sin(omega);
  final alpha = sinW / math.sqrt2;
  final a0 = 1.0 + alpha;
  final b0 = ((1.0 - cosW) * 0.5) / a0;
  final b1 = (1.0 - cosW) / a0;
  final b2 = b0;
  final a1 = (-2.0 * cosW) / a0;
  final a2 = (1.0 - alpha) / a0;

  var z1 = 0.0;
  var z2 = 0.0;
  for (var i = 0; i < tmp.length; i++) {
    final x = tmp[i];
    final y = b0 * x + z1;
    z1 = b1 * x - a1 * y + z2;
    z2 = b2 * x - a2 * y;
    out[i] = y;
  }
  return out;
}

class _OnsetCandidate {
  const _OnsetCandidate(this.sampleIndex, this.rms);

  final int sampleIndex;
  final double rms;
}

/// Detects pluck onset sample indices using 10 ms RMS frames on the
/// Begena fundamental band (`90-450 Hz`) and adaptive positive flux peaks.
List<_OnsetCandidate> _detectPluckOnsets(Float64List signal, int sampleRate) {
  final hop = math.max(1, (sampleRate * 0.010).round()); // 10 ms
  final win = math.max(hop, (sampleRate * 0.020).round()); // 20 ms
  if (signal.length <= win) return const [];

  final frameCount = (signal.length - win) ~/ hop;
  if (frameCount < 3) return const [];

  final rms = Float64List(frameCount);
  for (var f = 0; f < frameCount; f++) {
    rms[f] = computeBufferRms(signal, f * hop, win);
  }

  final flux = Float64List(frameCount);
  for (var f = 1; f < frameCount; f++) {
    final diff = rms[f] - rms[f - 1];
    flux[f] = diff > 0 ? diff : 0.0;
  }

  final globalRms = computeBufferRms(signal, 0, signal.length);
  final minEnergy = math.max(0.015, globalRms * 0.22);
  final refractoryFrames = math.max(5, (0.115 * sampleRate / hop).round());
  final onsets = <_OnsetCandidate>[];
  var lastOnsetFrame = -refractoryFrames;

  for (var f = 1; f < frameCount - 1; f++) {
    if (f - lastOnsetFrame < refractoryFrames) continue;
    if (rms[f] < minEnergy && rms[f + 1] < minEnergy) continue;

    final lo = math.max(0, f - 15);
    final hi = math.min(frameCount, f + 16);
    var sumFlux = 0.0;
    for (var k = lo; k < hi; k++) {
      sumFlux += flux[k];
    }
    final avgFlux = sumFlux / math.max(1, hi - lo);
    final thresh = avgFlux * 1.35 + math.max(0.005, globalRms * 0.03);

    if (flux[f] >= thresh && flux[f] >= flux[f - 1] && flux[f] >= flux[f + 1]) {
      onsets.add(_OnsetCandidate(f * hop, rms[f]));
      lastOnsetFrame = f;
    }
  }

  if (onsets.length < 3) {
    final fallbackStep = math.max(1, (sampleRate * 0.25).round());
    final fallback = <_OnsetCandidate>[];
    for (var s = 0; s + win < signal.length; s += fallbackStep) {
      final r = computeBufferRms(signal, s, win);
      if (r >= minEnergy) {
        fallback.add(_OnsetCandidate(s, r));
      }
    }
    if (fallback.length > onsets.length) {
      return fallback;
    }
  }

  return onsets;
}

/// Evaluates windowed Goertzel spectral magnitude at exact [freq] Hz.
double _goertzelMag(Float64List windowedBuf, int sampleRate, double freq) {
  if (freq <= 0 || freq >= sampleRate * 0.48) return 0.0;
  final w0 = 2.0 * math.pi * freq / sampleRate;
  final coeff = 2.0 * math.cos(w0);
  var s1 = 0.0;
  var s2 = 0.0;
  for (var i = 0; i < windowedBuf.length; i++) {
    final s0 = windowedBuf[i] + coeff * s1 - s2;
    s2 = s1;
    s1 = s0;
  }
  final power = s1 * s1 + s2 * s2 - coeff * s1 * s2;
  return power > 0 ? math.sqrt(power) : 0.0;
}

List<double> _buildHannWindow(int length) {
  return List<double>.generate(
    length,
    (i) => 0.5 - 0.5 * math.cos((2.0 * math.pi * i) / (length - 1)),
    growable: false,
  );
}

int _mapDegreeIndexToString(int degreeIndex, BegenaStringOrdering ordering) {
  // Traditional Ethiopian Begena physical layout (thumb=1, index=2 tonic, middle=3,
  // ring=4 lower 6th, pinky=5 lower 5th).
  const traditionalMap = [2, 3, 1, 5, 4];
  final idx = degreeIndex.clamp(0, 4);
  return switch (ordering) {
    BegenaStringOrdering.traditionalBegena => traditionalMap[idx],
    BegenaStringOrdering.ascendingScale => idx + 1,
  };
}

typedef _StringCandidate = ({int degIndex, int pitchClass, double baseFreq});

/// Generates strictly one compact candidate frequency per scale degree (`0..4`)
/// inside a 9-semitone Begena/Kirar span.
List<_StringCandidate> _buildClusterCandidates(
  KignitTemplate kignit,
  int tonic,
  double offsetSemitones, {
  required int tonicOctave,
  required bool wrapUpperFifthSixthDown,
}) {
  final degrees = scaleDegrees(kignit);
  final out = <_StringCandidate>[];
  final tonicMidi = (tonicOctave + 1) * 12 + tonic;
  for (var degIdx = 0; degIdx < degrees.length; degIdx++) {
    final deg = degrees[degIdx];
    final shift = (wrapUpperFifthSixthDown && deg >= 6) ? (deg - 12) : deg;
    final midi = tonicMidi + shift + offsetSemitones;
    final hz = 440.0 * math.pow(2.0, (midi - 69.0) / 12.0);
    if (hz < 78.0 || hz > 480.0) continue;
    out.add((
      degIndex: degIdx,
      pitchClass: (tonic + deg) % 12,
      baseFreq: hz,
    ));
  }
  return out;
}

/// Evaluates candidate 1-octave instrument clusters (re-entrant Begena bass,
/// ascending Begena bass, and treble Kirar) across sampled onsets so each of the
/// 5 active scale degrees maps to strictly one physical string frequency
/// (preventing vocal octave harmonics like A3 from competing with A2).
List<_StringCandidate> _chooseCompactInstrumentCluster(
  Float64List signal,
  int sampleRate,
  KignitTemplate kignit,
  int tonic,
  double offsetSemitones,
  List<_OnsetCandidate> onsets,
) {
  final clusters = <({List<_StringCandidate> cands, bool isBass})>[
    for (final oct in const [2, 3, 4]) ...[
      (
        cands: _buildClusterCandidates(
          kignit,
          tonic,
          offsetSemitones,
          tonicOctave: oct,
          wrapUpperFifthSixthDown: true,
        ),
        isBass: oct <= 3,
      ),
      (
        cands: _buildClusterCandidates(
          kignit,
          tonic,
          offsetSemitones,
          tonicOctave: oct,
          wrapUpperFifthSixthDown: false,
        ),
        isBass: oct <= 3,
      ),
    ],
  ].where((entry) {
    if (entry.cands.length != 5) return false;
    final avgHz = entry.cands.fold<double>(0.0, (s, c) => s + c.baseFreq) / 5.0;
    return avgHz >= 95.0 && avgHz <= 420.0;
  }).toList();

  if (clusters.isEmpty) {
    return _buildClusterCandidates(
      kignit,
      tonic,
      offsetSemitones,
      tonicOctave: 3,
      wrapUpperFifthSixthDown: true,
    );
  }

  const winLen = 1024;
  if (signal.length < winLen || onsets.isEmpty) {
    return clusters.first.cands;
  }

  final hann = _buildHannWindow(winLen);
  final wBuf = Float64List(winLen);
  final sampleCount = math.min(16, onsets.length);
  final step = math.max(1, onsets.length ~/ sampleCount);
  final scores = List<double>.filled(clusters.length, 0.0);

  for (var idx = 0; idx < onsets.length; idx += step) {
    final start = math.min(
      signal.length - winLen,
      onsets[idx].sampleIndex + (sampleRate * 0.028).round(),
    );
    if (start < 0) continue;
    for (var j = 0; j < winLen; j++) {
      wBuf[j] = signal[start + j] * hann[j];
    }
    for (var ci = 0; ci < clusters.length; ci++) {
      var bestC = 0.0;
      for (final c in clusters[ci].cands) {
        final comb = _goertzelMag(wBuf, sampleRate, c.baseFreq) +
            0.55 * _goertzelMag(wBuf, sampleRate, c.baseFreq * 2.0);
        if (comb > bestC) bestC = comb;
      }
      scores[ci] += bestC;
    }
  }

  // Prefer bass Begena clusters unless a treble Kirar cluster clearly dominates (>1.35x).
  var bestBassIdx = -1;
  var bestBassScore = -1.0;
  var bestOverallIdx = 0;
  var bestOverallScore = -1.0;
  for (var ci = 0; ci < clusters.length; ci++) {
    if (scores[ci] > bestOverallScore) {
      bestOverallScore = scores[ci];
      bestOverallIdx = ci;
    }
    final minF = clusters[ci].cands.map((c) => c.baseFreq).reduce(math.min);
    final maxF = clusters[ci].cands.map((c) => c.baseFreq).reduce(math.max);
    if (clusters[ci].isBass && minF >= 85.0 && maxF <= 265.0) {
      if (scores[ci] > bestBassScore) {
        bestBassScore = scores[ci];
        bestBassIdx = ci;
      }
    }
  }

  if (bestBassIdx >= 0 && bestBassScore * 1.35 >= bestOverallScore) {
    return clusters[bestBassIdx].cands;
  }
  return clusters[bestOverallIdx].cands;
}

/// Resolves modal rotation ambiguity (`G Tizita Major` vs `D Bati Major` sharing
/// the same 5 notes `{D, E, G, A, B}`) by favoring Tizita when scores are close.
KignitMatch _disambiguateBegenaMatch(List<KignitMatch> matches) {
  if (matches.isEmpty) {
    return KignitMatch(kignit: kignits.first, tonic: 0, score: 0);
  }
  final top = matches.first;
  if (top.kignit.id == KignitId.batiMajor) {
    final batiPcs = {
      for (final d in scaleDegrees(top.kignit)) (top.tonic + d) % 12,
    };
    for (final alt in matches.skip(1).take(3)) {
      if (alt.kignit.id == KignitId.tizitaMajor &&
          alt.score >= top.score * 0.85) {
        final tizitaPcs = {
          for (final d in scaleDegrees(alt.kignit)) (alt.tonic + d) % 12,
        };
        if (batiPcs.length == tizitaPcs.length &&
            batiPcs.containsAll(tizitaPcs)) {
          return alt;
        }
      }
    }
  }
  return top;
}

/// Groups chronological plucks into Begena sheet lines (`List<ExtractedStringLine>`),
/// keeping rhythmic motifs (up to 6 plucks or `>= 0.36 s` gap) together cleanly.
List<ExtractedStringLine> _groupPlucksIntoLines(
  List<ExtractedStringPluck> plucks,
) {
  if (plucks.isEmpty) return const [];

  final lines = <ExtractedStringLine>[];
  var currentLineChunks = <String>[];
  var currentLineConfs = <double>[];
  final buffer = StringBuffer();
  double? prevTime;

  void flushChunk() {
    if (buffer.isEmpty) return;
    currentLineChunks.add(buffer.toString());
    buffer.clear();
  }

  void flushLine() {
    flushChunk();
    if (currentLineChunks.isEmpty) return;
    final avgConf = currentLineConfs.isEmpty
        ? 0.0
        : currentLineConfs.reduce((a, b) => a + b) / currentLineConfs.length;
    lines.add(
      ExtractedStringLine(
        chunks: List.unmodifiable(currentLineChunks),
        confidence: avgConf,
        isUncertain: avgConf < 0.62,
      ),
    );
    currentLineChunks = <String>[];
    currentLineConfs = <double>[];
  }

  for (final pluck in plucks) {
    final dt = prevTime == null ? 0.0 : (pluck.timeSeconds - prevTime);
    if (prevTime != null) {
      if (dt >= 0.72) {
        flushLine();
      } else if (dt >= 0.36 || buffer.length >= 6) {
        flushChunk();
        if (currentLineChunks.length >= 5) {
          flushLine();
        }
      }
    }
    buffer.write(pluck.stringNumber.toString());
    currentLineConfs.add(pluck.confidence);
    prevTime = pluck.timeSeconds;
  }

  flushLine();
  return lines;
}

/// Extracts Begena string numbers (`1..5`) from audio PCM:
/// 1. Preprocesses PCM (`16 kHz`, `65 Hz` 4th-order HPF, RMS normalization)
/// 2. Identifies Kignit/tonic if not supplied (`analyzePreprocessedSync`)
/// 3. Detects pluck onsets on the Begena fundamental band (`90-450 Hz`)
/// 4. Scores active scale pitches with Goertzel harmonic-comb summation (`f + 2f + 3f`),
///    suppressing subharmonics/vocal overtones and resolving `ድርብ` dyads into clean `ነጠላ` strings.
///
/// With [findNotes] (the note model) steps 3 and 4 are replaced by the model's
/// notes; they still run as the fallback when the model fails or finds nothing.
StringExtractionResult extractBegenaStringsSync({
  required Float32List samples,
  required int sampleRate,
  KignitMatch? knownMatch,
  BegenaStringOrdering ordering = BegenaStringOrdering.traditionalBegena,
  BegenaNoteFinder? findNotes,
  void Function(String stage, int pct)? onProgress,
}) {
  onProgress?.call('separating', 12);
  final preprocessed = preprocessAudioForAnalysis(
    samples,
    sampleRate,
    targetSampleRate: analysisSampleRate,
  );
  final durationSeconds = preprocessed.length / analysisSampleRate;

  if (preprocessed.length < 2048) {
    final fallbackMatch = knownMatch ??
        KignitMatch(
          kignit: kignits.first,
          tonic: 0,
          score: 0,
        );
    onProgress?.call('building', 100);
    return StringExtractionResult(
      kignitMatch: fallbackMatch,
      plucks: const [],
      lines: const [],
      timelineGrid: List.generate(5, (_) => List.filled(24, false)),
      overallConfidence: 0,
      durationSeconds: durationSeconds,
      ordering: ordering,
    );
  }

  onProgress?.call('separating', 18);
  late final KignitMatch resolvedMatch;
  var tuningOffset = 0.0;
  if (knownMatch != null) {
    resolvedMatch = knownMatch;
    final res = analyzePreprocessedSync(preprocessed);
    tuningOffset = res.tuningOffsetSemitones;
  } else {
    final res = analyzePreprocessedSync(
      preprocessed,
      onProgress: (subPct) {
        onProgress?.call(
          'separating',
          18 + ((subPct * 18) ~/ 100),
        );
      },
    );
    resolvedMatch = _disambiguateBegenaMatch(res.matches);
    tuningOffset = res.tuningOffsetSemitones;
  }

  final notes = findNotes == null
      ? null
      : _tryNoteFinder(findNotes, samples, sampleRate, onProgress);
  if (notes != null) {
    onProgress?.call('building', 92);
    return _buildResult(
      plucks: _plucksFromNotes(notes, resolvedMatch, ordering),
      kignitMatch: resolvedMatch,
      durationSeconds: durationSeconds,
      ordering: ordering,
      usedModel: true,
      onProgress: onProgress,
    );
  }

  final onsetBand = _applyBegenaOnsetBand(preprocessed, analysisSampleRate);
  onProgress?.call('separating', 40);

  onProgress?.call('detecting', 45);
  var onsets = _detectPluckOnsets(onsetBand, analysisSampleRate);
  const maxOnsets = 260;
  if (onsets.length > maxOnsets) {
    final step = onsets.length / maxOnsets;
    onsets = [
      for (var i = 0; i < maxOnsets; i++)
        onsets[(i * step).floor().clamp(0, onsets.length - 1)],
    ];
  }

  final candidates = _chooseCompactInstrumentCluster(
    preprocessed,
    analysisSampleRate,
    resolvedMatch.kignit,
    resolvedMatch.tonic,
    tuningOffset,
    onsets,
  );

  const winLen = 1024;
  final hann = _buildHannWindow(winLen);
  final wBuf = Float64List(winLen);
  final plucks = <ExtractedStringPluck>[];
  var lastProgressPct = 45;

  int? prevString;
  double prevTime = -1.0;
  double prevRms = 0.0;

  for (var idx = 0; idx < onsets.length; idx++) {
    final onset = onsets[idx];
    final start = math.min(
      preprocessed.length - winLen,
      onset.sampleIndex + (analysisSampleRate * 0.028).round(),
    );
    if (start < 0 || start + winLen > preprocessed.length) continue;

    for (var k = 0; k < winLen; k++) {
      wBuf[k] = preprocessed[start + k] * hann[k];
    }

    // Best harmonic-comb score per scale degree (0..4) across +/-18 cents.
    final degreeBest = List.generate(
      5,
      (d) => (score: 0.0, freq: 0.0, pitchClass: 0),
    );

    for (final cand in candidates) {
      var bestComb = 0.0;
      var bestFreq = cand.baseFreq;
      for (final cents in const [-18.0, 0.0, 18.0]) {
        final f = cand.baseFreq * math.pow(2.0, cents / 1200.0);
        // Include 2f/3f harmonics because Begena's buzzing bridge concentrates energy in harmonics.
        final comb = _goertzelMag(wBuf, analysisSampleRate, f) +
            0.65 * _goertzelMag(wBuf, analysisSampleRate, f * 2.0) +
            0.35 * _goertzelMag(wBuf, analysisSampleRate, f * 3.0);
        if (comb > bestComb) {
          bestComb = comb;
          bestFreq = f;
        }
      }
      if (bestComb > degreeBest[cand.degIndex].score) {
        degreeBest[cand.degIndex] = (
          score: bestComb,
          freq: bestFreq,
          pitchClass: cand.pitchClass,
        );
      }
    }

    // Rank top-2 degrees to detect ድርብ (dyads) and isolate primary ነጠላ string.
    var top1Idx = 0;
    var top2Idx = 1;
    if (degreeBest[1].score > degreeBest[0].score) {
      top1Idx = 1;
      top2Idx = 0;
    }
    for (var d = 2; d < 5; d++) {
      if (degreeBest[d].score > degreeBest[top1Idx].score) {
        top2Idx = top1Idx;
        top1Idx = d;
      } else if (degreeBest[d].score > degreeBest[top2Idx].score) {
        top2Idx = d;
      }
    }

    final top1 = degreeBest[top1Idx];
    final top2 = degreeBest[top2Idx];
    if (top1.score <= 0) continue;

    final str1 = _mapDegreeIndexToString(top1Idx, ordering);
    final str2 = _mapDegreeIndexToString(top2Idx, ordering);
    final isDirib = top2.score >= top1.score * 0.80 && str1 != str2;

    final timeSec = onset.sampleIndex / analysisSampleRate;

    // Suppress ringing wobble bounce (< 220 ms) on identical sustained note unless crisp re-pluck.
    if (prevString == str1 &&
        (timeSec - prevTime) < 0.22 &&
        onset.rms < prevRms * 1.15) {
      continue;
    }

    // In a balanced ድርብ dyad, if top1 merely carries over a drone from the prior pluck
    // while top2 introduces a distinct melodic move, prefer the active melodic string (ነጠላ).
    var chosenDeg = top1Idx;
    var chosenStr = str1;
    if (isDirib &&
        top2.score >= top1.score * 0.86 &&
        str1 == prevString &&
        str2 != prevString) {
      chosenDeg = top2Idx;
      chosenStr = str2;
    }

    final chosen = degreeBest[chosenDeg];
    final totalEnergy = degreeBest.fold<double>(0.0, (s, d) => s + d.score);
    final isolation = totalEnergy > 0
        ? (chosen.score / totalEnergy).clamp(0.2, 1.0)
        : 0.5;
    final margin = isDirib
        ? 0.72
        : ((top1.score - top2.score) / math.max(1e-6, top1.score)).clamp(0.0, 1.0);
    final conf = (isolation * 0.65 + margin * 0.35 + 0.30).clamp(0.15, 0.99);

    plucks.add(
      ExtractedStringPluck(
        timeSeconds: timeSec,
        freq: chosen.freq,
        pitchClass: chosen.pitchClass,
        stringNumber: chosenStr,
        confidence: conf,
        isDirib: isDirib,
      ),
    );
    prevString = chosenStr;
    prevTime = timeSec;
    prevRms = onset.rms;

    if (onProgress != null && onsets.isNotEmpty) {
      final pct = (45 + (((idx + 1) / onsets.length) * 43).round()).clamp(45, 88);
      if (pct >= lastProgressPct + 3 || idx + 1 == onsets.length) {
        lastProgressPct = pct;
        onProgress('detecting', pct);
      }
    }
  }

  onProgress?.call('building', 92);
  return _buildResult(
    plucks: plucks,
    kignitMatch: resolvedMatch,
    durationSeconds: durationSeconds,
    ordering: ordering,
    onProgress: onProgress,
  );
}

StringExtractionResult _buildResult({
  required List<ExtractedStringPluck> plucks,
  required KignitMatch kignitMatch,
  required double durationSeconds,
  required BegenaStringOrdering ordering,
  bool usedModel = false,
  void Function(String stage, int pct)? onProgress,
}) {
  final lines = _groupPlucksIntoLines(plucks);

  const colCount = 24;
  final grid = List.generate(5, (_) => List.filled(colCount, false));
  if (durationSeconds > 0) {
    for (final pluck in plucks) {
      final bucket = ((pluck.timeSeconds / durationSeconds) * colCount)
          .floor()
          .clamp(0, colCount - 1);
      grid[pluck.stringNumber - 1][bucket] = true;
    }
  }

  final avgConfidence = plucks.isEmpty
      ? 0
      : ((plucks.fold<double>(0.0, (s, p) => s + p.confidence) /
                  plucks.length) *
              100)
          .round()
          .clamp(0, 99);

  onProgress?.call('building', 100);
  return StringExtractionResult(
    kignitMatch: kignitMatch,
    plucks: plucks,
    lines: lines,
    timelineGrid: grid,
    overallConfidence: avgConfidence,
    durationSeconds: durationSeconds,
    ordering: ordering,
    usedModel: usedModel,
  );
}

/// Plucks found by the note model, or null when it fails or finds nothing.
List<BegenaNote>? _tryNoteFinder(
  BegenaNoteFinder findNotes,
  Float32List samples,
  int sampleRate,
  void Function(String stage, int pct)? onProgress,
) {
  try {
    final audio = sampleRate == kModelSampleRate
        ? samples
        : Float32List.fromList(
            resampleLinearWithAntiAlias(samples, sampleRate, kModelSampleRate),
          );
    final notes = findNotes(
      audio,
      (pct) => onProgress?.call('detecting', 45 + (pct * 43) ~/ 100),
    );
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

List<ExtractedStringPluck> _plucksFromNotes(
  List<BegenaNote> notes,
  KignitMatch match,
  BegenaStringOrdering ordering,
) {
  final degrees = scaleDegrees(match.kignit);
  return [
    for (var i = 0; i < notes.length; i++)
      () {
        final n = notes[i];
        final degree = nearestScaleDegree(n.midi, match.tonic, degrees);
        final together = [
          if (i > 0) notes[i - 1],
          if (i + 1 < notes.length) notes[i + 1],
        ].any((o) => (o.onset - n.onset).abs() < 0.05);
        return ExtractedStringPluck(
          timeSeconds: n.onset,
          freq: 440.0 * math.pow(2.0, (n.midi - 69) / 12.0),
          pitchClass: (match.tonic + degrees[degree]) % 12,
          stringNumber: _mapDegreeIndexToString(degree, ordering),
          confidence: begenaNoteConfidence(n.amplitude),
          isDirib: together,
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
    'kignitMatch': result.kignitMatch.toJson(),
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
            'isDirib': p.isDirib,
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
        final match = KignitMatch.fromJson(
          Map<String, dynamic>.from(msg['kignitMatch'] as Map),
        );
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
                isDirib: m['isDirib'] == true,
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
              kignitMatch: match,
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
