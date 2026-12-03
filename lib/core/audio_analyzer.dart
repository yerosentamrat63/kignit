import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'audio_preprocessor.dart';
import 'pitch.dart';

const int maxSegmentSeconds = 120;
const int analysisSampleRate = kAnalysisSampleRate;

class SegmentAnalysisResult {
  const SegmentAnalysisResult({
    required this.histogram,
    required this.matches,
    required this.totalNotes,
    this.tuningOffsetSemitones = 0.0,
  });

  final List<double> histogram;
  final List<KignitMatch> matches;
  final int totalNotes;

  /// Estimated global tuning deviation from A=440 Hz in semitones (`[-0.5..+0.5)`).
  final double tuningOffsetSemitones;
}

/// Computes normalized peak amplitudes [0..1] across [bucketCount] columns
/// for drawing the audio waveform.
Float32List computeWaveformPeaks(Float32List samples, int bucketCount) {
  if (samples.isEmpty || bucketCount <= 0) return Float32List(0);
  final peaks = Float32List(bucketCount);
  final total = samples.length;
  final samplesPerBucket = total / bucketCount;
  for (var x = 0; x < bucketCount; x++) {
    final start = (x * samplesPerBucket).floor();
    final end = math.min(((x + 1) * samplesPerBucket).floor(), total);
    var peak = 0.0;
    for (var i = start; i < end; i++) {
      final absVal = samples[i].abs();
      if (absVal > peak) peak = absVal;
    }
    peaks[x] = peak;
  }
  return peaks;
}

/// Resamples mono samples from [fromRate] to [toRate] with anti-alias LPF
/// + linear interpolation.
Float64List downsample(Float32List data, int fromRate, int toRate) {
  return resampleLinearWithAntiAlias(data, fromRate, toRate);
}

/// Synchronous analysis helper (also used directly inside the worker isolate).
SegmentAnalysisResult analyzeSamplesSync(
  Float32List samples,
  int sampleRate,
  double startPct,
  double endPct, {
  void Function(int progress)? onProgress,
}) {
  final totalSamples = samples.length;
  final startSample = ((startPct.clamp(0, 100) / 100.0) * totalSamples).floor();
  final endSample = ((endPct.clamp(0, 100) / 100.0) * totalSamples).floor();
  final slice = endSample > startSample
      ? Float32List.sublistView(samples, startSample, endSample)
      : Float32List(0);

  onProgress?.call(3);
  final segmentData = preprocessAudioForAnalysis(
    slice,
    sampleRate,
    targetSampleRate: analysisSampleRate,
  );
  onProgress?.call(8);
  return analyzePreprocessedSync(
    segmentData,
    progressOffset: 8,
    onProgress: onProgress,
  );
}

/// Fast YIN pitch-class accumulation over already preprocessed [kAnalysisSampleRate] PCM.
/// Caps evaluation at ~450 evenly spaced 1024-sample (64 ms) frames so even
/// 120-second clips complete in well under 1 second on mobile CPUs.
SegmentAnalysisResult analyzePreprocessedSync(
  Float64List segmentData, {
  int progressOffset = 0,
  void Function(int progress)? onProgress,
}) {
  const windowSize = 1024;
  const maxWindows = 450;

  final hist = List<double>.filled(12, 0.0);
  if (segmentData.length <= windowSize) {
    onProgress?.call(100);
    final matches = matchKignit(hist).take(5).toList();
    return SegmentAnalysisResult(
      histogram: hist,
      matches: matches,
      totalNotes: 0,
    );
  }

  final hop = math.max(512, (segmentData.length - windowSize) ~/ maxWindows);
  final globalRms = computeBufferRms(segmentData, 0, segmentData.length);
  final rmsGate = math.max(0.008, globalRms * 0.18);
  final totalWindows = math.max(1, (segmentData.length - windowSize) ~/ hop);
  final windowBuf = Float64List(windowSize);
  var lastReportPct = -1;
  final detected = <({double freq, double weight})>[];
  var windowIndex = 0;

  for (var i = 0; i + windowSize < segmentData.length; i += hop) {
    for (var j = 0; j < windowSize; j++) {
      windowBuf[j] = segmentData[i + j];
    }

    final frameRms = computeBufferRms(windowBuf, 0, windowSize);
    if (frameRms >= rmsGate) {
      final yin = yinDetect(
        windowBuf,
        analysisSampleRate,
        minFreq: 55,
        maxFreq: 1600,
        threshold: 0.22,
      );
      if (yin != null && yin.freq > 60 && yin.freq < 1500) {
        final weight = (1.0 - yin.clarity).clamp(0.15, 1.0);
        detected.add((freq: yin.freq, weight: weight));
      }
    }

    if (onProgress != null) {
      final span = 99 - progressOffset;
      final pct = progressOffset +
          ((windowIndex / totalWindows) * span).round().clamp(0, span);
      if (pct >= lastReportPct + 3) {
        lastReportPct = pct;
        onProgress(pct);
      }
    }
    windowIndex++;
  }

  // Estimate concert-pitch tuning offset (handles non-440Hz traditional Begena/Kirar tunings).
  var offsetSemitones = 0.0;
  if (detected.length >= 8) {
    var sumCos = 0.0;
    var sumSin = 0.0;
    var totalW = 0.0;
    for (final d in detected) {
      final frac = 12.0 * (math.log(d.freq / 440.0) / math.ln2);
      final angle = 2.0 * math.pi * frac;
      sumCos += d.weight * math.cos(angle);
      sumSin += d.weight * math.sin(angle);
      totalW += d.weight;
    }
    final resultant = totalW > 0
        ? math.sqrt(sumCos * sumCos + sumSin * sumSin) / totalW
        : 0.0;
    if (resultant >= 0.42) {
      offsetSemitones = math.atan2(sumSin, sumCos) / (2.0 * math.pi);
    }
  }

  for (final d in detected) {
    final noteNum = 12.0 * (math.log(d.freq / 440.0) / math.ln2) +
        69.0 -
        offsetSemitones;
    final pc = ((noteNum.round() % 12) + 12) % 12;
    hist[pc] += d.weight;
  }

  onProgress?.call(100);
  final matches = matchKignit(hist).take(5).toList();
  return SegmentAnalysisResult(
    histogram: hist,
    matches: matches,
    totalNotes: detected.length,
    tuningOffsetSemitones: offsetSemitones,
  );
}

class _IsolateRequest {
  _IsolateRequest({
    required this.sendPort,
    required this.samples,
    required this.sampleRate,
    required this.startPct,
    required this.endPct,
  });

  final SendPort sendPort;
  final TransferableTypedData samples;
  final int sampleRate;
  final double startPct;
  final double endPct;
}

void _isolateEntry(_IsolateRequest req) {
  final byteData = req.samples.materialize();
  final samples = byteData.asFloat32List();
  final result = analyzeSamplesSync(
    samples,
    req.sampleRate,
    req.startPct,
    req.endPct,
    onProgress: (pct) => req.sendPort.send(pct),
  );
  req.sendPort.send({
    'histogram': result.histogram,
    'totalNotes': result.totalNotes,
    'tuningOffsetSemitones': result.tuningOffsetSemitones,
    'matches': result.matches.map((m) => m.toJson()).toList(),
  });
}

/// Runs segment YIN pitch extraction & Kignit matching in a background Isolate,
/// emitting integer progress percentages [0..100].
Future<SegmentAnalysisResult> analyzeSegmentInIsolate({
  required Float32List samples,
  required int sampleRate,
  required double startPct,
  required double endPct,
  required void Function(int pct) onProgress,
}) async {
  final receivePort = ReceivePort();
  final errorPort = ReceivePort();
  final completer = Completer<SegmentAnalysisResult>();

  final errSub = errorPort.listen((err) {
    if (!completer.isCompleted) {
      completer.completeError(Exception('Segment analysis failed: $err'));
    }
  });

  final sub = receivePort.listen((message) {
    if (message is int) {
      onProgress(message);
    } else if (message is Map) {
      final hist = (message['histogram'] as List)
          .map((e) => (e as num).toDouble())
          .toList();
      final totalNotes = (message['totalNotes'] as num).toInt();
      final tuningOffset =
          (message['tuningOffsetSemitones'] as num?)?.toDouble() ?? 0.0;
      final matches = (message['matches'] as List)
          .map((e) => KignitMatch.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      if (!completer.isCompleted) {
        completer.complete(
          SegmentAnalysisResult(
            histogram: hist,
            matches: matches,
            totalNotes: totalNotes,
            tuningOffsetSemitones: tuningOffset,
          ),
        );
      }
    }
  });

  final transferable = TransferableTypedData.fromList([samples]);
  final isolate = await Isolate.spawn(
    _isolateEntry,
    _IsolateRequest(
      sendPort: receivePort.sendPort,
      samples: transferable,
      sampleRate: sampleRate,
      startPct: startPct,
      endPct: endPct,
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
