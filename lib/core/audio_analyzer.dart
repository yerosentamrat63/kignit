import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'pitch.dart';

const int maxSegmentSeconds = 120;
const int analysisSampleRate = 4000;

class SegmentAnalysisResult {
  const SegmentAnalysisResult({
    required this.histogram,
    required this.matches,
    required this.totalNotes,
  });

  final List<double> histogram;
  final List<KignitMatch> matches;
  final int totalNotes;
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

/// Downsamples mono samples from [fromRate] to [toRate] using block averaging.
Float64List downsample(Float32List data, int fromRate, int toRate) {
  if (fromRate == toRate) {
    final out = Float64List(data.length);
    for (var i = 0; i < data.length; i++) {
      out[i] = data[i];
    }
    return out;
  }
  final ratio = fromRate / toRate;
  final len = (data.length / ratio).floor();
  final out = Float64List(len);
  for (var i = 0; i < len; i++) {
    final start = (i * ratio).floor();
    final end = math.min(((i + 1) * ratio).floor(), data.length);
    if (end <= start) continue;
    var sum = 0.0;
    for (var j = start; j < end; j++) {
      sum += data[j];
    }
    out[i] = sum / (end - start);
  }
  return out;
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

  final segmentData = downsample(slice, sampleRate, analysisSampleRate);
  const windowSize = 1024;
  const hop = 256;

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

  final totalWindows = math.max(1, (segmentData.length - windowSize) ~/ hop);
  final windowBuf = Float64List(windowSize);
  var lastReportPct = -1;

  for (var i = 0; i + windowSize < segmentData.length; i += hop) {
    for (var j = 0; j < windowSize; j++) {
      windowBuf[j] = segmentData[i + j];
    }
    final freq = autoCorrelate(windowBuf, analysisSampleRate);
    if (freq > 60 && freq < 1500) {
      hist[freqToPitchClass(freq)] += 1;
    }

    if (onProgress != null) {
      final windowIndex = i ~/ hop;
      final pct = ((windowIndex / totalWindows) * 100).round().clamp(0, 99);
      if (pct >= lastReportPct + 3) {
        lastReportPct = pct;
        onProgress(pct);
      }
    }
  }

  onProgress?.call(100);
  final matches = matchKignit(hist).take(5).toList();
  final totalNotes = hist.fold<int>(0, (sum, v) => sum + v.round());
  return SegmentAnalysisResult(
    histogram: hist,
    matches: matches,
    totalNotes: totalNotes,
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
  final completer = Completer<SegmentAnalysisResult>();

  final sub = receivePort.listen((message) {
    if (message is int) {
      onProgress(message);
    } else if (message is Map) {
      final hist = (message['histogram'] as List)
          .map((e) => (e as num).toDouble())
          .toList();
      final totalNotes = (message['totalNotes'] as num).toInt();
      final matches = (message['matches'] as List)
          .map((e) => KignitMatch.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      if (!completer.isCompleted) {
        completer.complete(
          SegmentAnalysisResult(
            histogram: hist,
            matches: matches,
            totalNotes: totalNotes,
          ),
        );
      }
    }
  });

  final transferable = TransferableTypedData.fromList([samples]);
  await Isolate.spawn(
    _isolateEntry,
    _IsolateRequest(
      sendPort: receivePort.sendPort,
      samples: transferable,
      sampleRate: sampleRate,
      startPct: startPct,
      endPct: endPct,
    ),
  );

  try {
    return await completer.future;
  } finally {
    await sub.cancel();
    receivePort.close();
  }
}
