import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'audio_analyzer.dart';
import 'audio_preprocessor.dart';
import 'begena_library.dart';
import 'pitch.dart';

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

  /// Begena string number `1..5` mapped from the detected scale.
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
    required this.kignitMatch,
    required this.plucks,
    required this.lines,
    required this.timelineGrid,
    required this.overallConfidence,
    required this.durationSeconds,
  });

  final KignitMatch kignitMatch;
  final List<ExtractedStringPluck> plucks;
  final List<ExtractedStringLine> lines;

  /// 5 rows (string 1..5) x 24 time slices (`true` if string was plucked in bucket).
  final List<List<bool>> timelineGrid;
  final int overallConfidence;
  final double durationSeconds;

  bool get hasLowConfidenceLines => lines.any((l) => l.isUncertain);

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

/// Applies a 2nd-order Butterworth low-pass filter at [cutoffHz] to attenuate
/// vocal sibilance & high-frequency percussion above Begena fundamental harmonics.
Float64List _applyBandLimitLpf(
  Float64List input,
  int sampleRate, {
  double cutoffHz = 950.0,
}) {
  final out = Float64List(input.length);
  if (input.isEmpty || cutoffHz >= sampleRate * 0.45) {
    out.setAll(0, input);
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
  for (var i = 0; i < input.length; i++) {
    final x = input[i];
    final y = b0 * x + z1;
    z1 = b1 * x - a1 * y + z2;
    z2 = b2 * x - a2 * y;
    out[i] = y;
  }
  return out;
}

/// Detects pluck onset sample indices using 10 ms RMS frames and adaptive
/// positive flux thresholding with a 95 ms refractory window.
List<int> _detectPluckOnsets(Float64List signal, int sampleRate) {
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
  final minEnergy = math.max(0.012, globalRms * 0.25);
  final refractoryFrames = math.max(4, (0.095 * sampleRate / hop).round());
  final onsets = <int>[];
  var lastOnsetFrame = -refractoryFrames;

  for (var f = 1; f < frameCount - 1; f++) {
    if (f - lastOnsetFrame < refractoryFrames) continue;
    if (rms[f] < minEnergy && rms[f + 1] < minEnergy) continue;

    // Local flux baseline across +-15 frames (~150 ms)
    final lo = math.max(0, f - 15);
    final hi = math.min(frameCount, f + 16);
    var sumFlux = 0.0;
    for (var k = lo; k < hi; k++) {
      sumFlux += flux[k];
    }
    final avgFlux = sumFlux / math.max(1, hi - lo);
    final thresh = avgFlux * 1.45 + 0.004;

    if (flux[f] >= thresh && flux[f] >= flux[f - 1] && flux[f] >= flux[f + 1]) {
      onsets.add(f * hop);
      lastOnsetFrame = f;
    }
  }

  // Fallback for slow/legato recordings with smooth dynamics: sample voiced frames evenly.
  if (onsets.length < 3) {
    final fallbackStep = math.max(1, (sampleRate * 0.22).round());
    final fallback = <int>[];
    for (var s = 0; s + win < signal.length; s += fallbackStep) {
      if (computeBufferRms(signal, s, win) >= minEnergy) {
        fallback.add(s);
      }
    }
    if (fallback.length > onsets.length) {
      return fallback;
    }
  }

  return onsets;
}

/// Maps [pitchClass] to Begena string `1..5` on [kignit] + [tonic].
({int stringNumber, double degreeConfidence}) _mapPitchToString({
  required int pitchClass,
  required KignitTemplate kignit,
  required int tonic,
  required bool invertStrings,
}) {
  final degrees = scaleDegrees(kignit);
  var bestIndex = 0;
  var bestDist = 99;
  final relPc = ((pitchClass - tonic) % 12 + 12) % 12;

  for (var i = 0; i < degrees.length; i++) {
    final deg = ((degrees[i] % 12) + 12) % 12;
    final rawDiff = (relPc - deg).abs();
    final circDist = math.min(rawDiff, 12 - rawDiff);
    if (circDist < bestDist) {
      bestDist = circDist;
      bestIndex = i;
    }
  }

  final mapped = invertStrings ? (degrees.length - bestIndex) : (bestIndex + 1);
  final degreeConfidence = switch (bestDist) {
    0 => 1.0,
    1 => 0.65,
    _ => 0.30,
  };
  return (stringNumber: mapped.clamp(1, 5), degreeConfidence: degreeConfidence);
}

/// Groups chronological plucks into Begena sheet lines (`List<ExtractedStringLine>`),
/// inserting beat chunk boundaries every 3-4 notes or natural pauses (>= 420 ms)
/// and line breaks at breath pauses (>= 750 ms) or after 5 chunks.
List<ExtractedStringLine> _groupPlucksIntoLines(
  List<ExtractedStringPluck> plucks,
) {
  if (plucks.isEmpty) return const [];

  final lines = <ExtractedStringLine>[];
  var currentLineChunks = <String>[];
  var currentLineConfs = <double>[];
  final buffer = StringBuffer();
  final chunkConfs = <double>[];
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
        isUncertain: avgConf < 0.64,
      ),
    );
    currentLineChunks = <String>[];
    currentLineConfs = <double>[];
  }

  for (final pluck in plucks) {
    final dt = prevTime == null ? 0.0 : (pluck.timeSeconds - prevTime);
    if (prevTime != null) {
      if (dt >= 0.78) {
        flushLine();
      } else if (dt >= 0.42 || buffer.length >= 4) {
        flushChunk();
        if (currentLineChunks.length >= 5) {
          flushLine();
        }
      }
    }
    buffer.write(pluck.stringNumber.toString());
    currentLineConfs.add(pluck.confidence);
    chunkConfs.add(pluck.confidence);
    prevTime = pluck.timeSeconds;
  }

  flushLine();
  return lines;
}

/// Synchronous Begena String Number Extraction (`1..5`) using:
/// 1. Shared preprocessing (16 kHz linear resample, 65 Hz HPF, RMS normalization)
/// 2. Begena-band pluck filtering (65-950 Hz) + Kignit identification
/// 3. Onset detection + decay-window clarity-weighted YIN median pitch
/// 4. 5-string scale snapping & phrase grouping
StringExtractionResult extractBegenaStringsSync({
  required Float32List samples,
  required int sampleRate,
  KignitMatch? knownMatch,
  bool invertStrings = false,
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
    );
  }

  onProgress?.call('separating', 18);
  final resolvedMatch = knownMatch ??
      (() {
        final res = analyzePreprocessedSync(
          preprocessed,
          onProgress: (subPct) {
            onProgress?.call(
              'separating',
              18 + ((subPct * 18) ~/ 100),
            );
          },
        );
        return res.matches.isNotEmpty
            ? res.matches.first
            : KignitMatch(kignit: kignits.first, tonic: 0, score: 0);
      })();

  final begenaBand = _applyBandLimitLpf(preprocessed, analysisSampleRate);
  onProgress?.call('separating', 40);

  onProgress?.call('detecting', 45);
  var onsets = _detectPluckOnsets(begenaBand, analysisSampleRate);
  const maxOnsets = 240;
  if (onsets.length > maxOnsets) {
    final step = onsets.length / maxOnsets;
    onsets = [
      for (var i = 0; i < maxOnsets; i++)
        onsets[(i * step).floor().clamp(0, onsets.length - 1)],
    ];
  }

  final plucks = <ExtractedStringPluck>[];
  const yinWindow = 1024;
  final frameBuf = Float64List(yinWindow);
  var lastProgressPct = 45;

  for (var idx = 0; idx < onsets.length; idx++) {
    final onset = onsets[idx];
    final nextOnset = idx + 1 < onsets.length
        ? onsets[idx + 1]
        : begenaBand.length;

    // Skip ~25 ms finger-buzz transient; sample up to 3 windows in [onset+25ms .. +200ms].
    final decayStart = math.min(
      begenaBand.length - yinWindow,
      onset + (analysisSampleRate * 0.025).round(),
    );
    final decayEnd = math.min(
      begenaBand.length,
      math.min(
        nextOnset - (analysisSampleRate * 0.010).round(),
        onset + (analysisSampleRate * 0.200).round(),
      ),
    );

    if (decayStart < 0 || decayStart + yinWindow > begenaBand.length) {
      continue;
    }

    final effectiveEnd = math.max(decayStart + yinWindow, decayEnd);
    final span = math.max(0, effectiveEnd - yinWindow - decayStart);
    final yinHop = math.max(384, (span / 2).ceil());
    final estimates = <({double freq, double clarity})>[];

    for (var pos = decayStart, count = 0;
        pos + yinWindow <= effectiveEnd &&
            pos + yinWindow <= begenaBand.length &&
            count < 3;
        pos += yinHop, count++) {
      for (var k = 0; k < yinWindow; k++) {
        frameBuf[k] = begenaBand[pos + k];
      }
      final yin = yinDetect(
        frameBuf,
        analysisSampleRate,
        minFreq: 55,
        maxFreq: 1250,
        threshold: 0.24,
      );
      if (yin != null && yin.freq >= 58 && yin.freq <= 1200) {
        estimates.add((freq: yin.freq, clarity: yin.clarity));
      }
    }

    if (estimates.isNotEmpty) {
      estimates.sort((a, b) => a.freq.compareTo(b.freq));
      final median = estimates[estimates.length ~/ 2];
      final avgClarity = estimates.fold<double>(
            0.0,
            (s, e) => s + e.clarity,
          ) /
          estimates.length;
      final pc = freqToPitchClass(median.freq);
      final mapped = _mapPitchToString(
        pitchClass: pc,
        kignit: resolvedMatch.kignit,
        tonic: resolvedMatch.tonic,
        invertStrings: invertStrings,
      );
      final pitchConfidence = (1.0 - avgClarity).clamp(0.1, 1.0);
      final combinedConf =
          (pitchConfidence * 0.65 + mapped.degreeConfidence * 0.35)
              .clamp(0.05, 1.0);

      plucks.add(
        ExtractedStringPluck(
          timeSeconds: onset / analysisSampleRate,
          freq: median.freq,
          pitchClass: pc,
          stringNumber: mapped.stringNumber,
          confidence: combinedConf,
        ),
      );
    }

    if (onProgress != null && onsets.isNotEmpty) {
      final pct = (45 + (((idx + 1) / onsets.length) * 43).round()).clamp(45, 88);
      if (pct >= lastProgressPct + 3 || idx + 1 == onsets.length) {
        lastProgressPct = pct;
        onProgress('detecting', pct);
      }
    }
  }

  onProgress?.call('building', 90);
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
    kignitMatch: resolvedMatch,
    plucks: plucks,
    lines: lines,
    timelineGrid: grid,
    overallConfidence: avgConfidence,
    durationSeconds: durationSeconds,
  );
}

class _ExtractIsolateRequest {
  _ExtractIsolateRequest({
    required this.sendPort,
    required this.samples,
    required this.sampleRate,
    required this.knownMatchJson,
    required this.invertStrings,
  });

  final SendPort sendPort;
  final TransferableTypedData samples;
  final int sampleRate;
  final Map<String, dynamic>? knownMatchJson;
  final bool invertStrings;
}

void _extractIsolateEntry(_ExtractIsolateRequest req) {
  final byteData = req.samples.materialize();
  final samples = byteData.asFloat32List();
  final knownMatch = req.knownMatchJson == null
      ? null
      : KignitMatch.fromJson(req.knownMatchJson!);

  final result = extractBegenaStringsSync(
    samples: samples,
    sampleRate: req.sampleRate,
    knownMatch: knownMatch,
    invertStrings: req.invertStrings,
    onProgress: (stage, pct) => req.sendPort.send({'stage': stage, 'pct': pct}),
  );

  req.sendPort.send({
    'done': true,
    'kignitMatch': result.kignitMatch.toJson(),
    'overallConfidence': result.overallConfidence,
    'durationSeconds': result.durationSeconds,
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
Future<StringExtractionResult> extractBegenaStringsInIsolate({
  required Float32List samples,
  required int sampleRate,
  KignitMatch? knownMatch,
  bool invertStrings = false,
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
      invertStrings: invertStrings,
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
