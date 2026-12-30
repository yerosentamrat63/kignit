import 'dart:math' as math;
import 'dart:typed_data';

import 'audio_preprocessor.dart';
import 'pitch.dart';

/// Builds the pitch-class histogram for live microphone listening with the same
/// safeguards as uploaded files: rumble filtering, a silence gate, strict YIN
/// clarity, clarity weighting, and correction for instruments not tuned to A=440.
///
/// Detections are stored in 1-cent bins, so the whole recording can be re-binned
/// as the tuning estimate settles while memory stays constant.
class LivePitchAccumulator {
  static const int _binsPerSemitone = 100;
  static const int _binCount = 12 * _binsPerSemitone;
  static const int _minNotesForTuning = 8;
  static const double _minTuningAgreement = 0.42;

  final Float64List _centBins = Float64List(_binCount);
  double _sumCos = 0.0;
  double _sumSin = 0.0;
  double _totalWeight = 0.0;
  double _sumMeanSquare = 0.0;
  int _frameCount = 0;
  int _noteCount = 0;

  double? _lastMidi;

  /// Tone of the latest clear pitch after tuning correction.
  int? get lastPitchClass => _lastMidi == null
      ? null
      : (_lastMidi! - tuningOffsetSemitones).round() % 12;

  /// Number of frames that contained a clear pitch.
  int get noteCount => _noteCount;

  /// Estimated deviation from A=440 Hz in semitones (`[-0.5..+0.5]`).
  double get tuningOffsetSemitones {
    if (_noteCount < _minNotesForTuning || _totalWeight <= 0) return 0.0;
    final agreement =
        math.sqrt(_sumCos * _sumCos + _sumSin * _sumSin) / _totalWeight;
    if (agreement < _minTuningAgreement) return 0.0;
    return math.atan2(_sumSin, _sumCos) / (2.0 * math.pi);
  }

  List<double> get histogram {
    final offset = tuningOffsetSemitones;
    final hist = List<double>.filled(12, 0.0);
    for (var i = 0; i < _binCount; i++) {
      final weight = _centBins[i];
      if (weight == 0.0) continue;
      final semitone = (i + 0.5) / _binsPerSemitone - offset;
      hist[semitone.round() % 12] += weight;
    }
    return hist;
  }

  /// Analyzes one microphone frame. Returns the detected frequency in Hz,
  /// or -1 when the frame is silent or has no clear pitch.
  double addFrame(Float64List samples, int sampleRate) {
    if (samples.isEmpty) return -1;

    var mean = 0.0;
    for (final s in samples) {
      mean += s;
    }
    mean /= samples.length;
    final frame = Float64List(samples.length);
    for (var i = 0; i < samples.length; i++) {
      frame[i] = samples[i] - mean;
    }
    applyHighPassFilter(frame, sampleRate);

    final rms = computeBufferRms(frame, 0, frame.length);
    _sumMeanSquare += rms * rms;
    _frameCount++;
    final averageRms = math.sqrt(_sumMeanSquare / _frameCount);
    if (rms < math.max(0.002, averageRms * 0.18)) return -1;

    final yin = yinDetect(
      frame,
      sampleRate,
      minFreq: 55,
      maxFreq: 1600,
      threshold: 0.22,
    );
    if (yin == null || yin.freq <= 60 || yin.freq >= 1500) return -1;

    final weight = (1.0 - yin.clarity).clamp(0.15, 1.0);
    final midi = 12.0 * (math.log(yin.freq / 440.0) / math.ln2) + 69.0;
    final bin = ((midi % 12.0) * _binsPerSemitone).floor() % _binCount;
    _centBins[bin] += weight;
    final angle = 2.0 * math.pi * midi;
    _sumCos += weight * math.cos(angle);
    _sumSin += weight * math.sin(angle);
    _totalWeight += weight;
    _noteCount++;
    _lastMidi = midi;
    return yin.freq;
  }
}
