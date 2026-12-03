import 'dart:math' as math;
import 'dart:typed_data';

/// Unified internal PCM analysis sample rate (Hz).
/// 16 kHz provides 8 kHz Nyquist bandwidth (eliminating aliasing on krar/begena harmonics)
/// with 4x finer YIN lag resolution than 4 kHz while keeping FFT/YIN loops mobile-fast.
const int kAnalysisSampleRate = 16000;

/// Computes root-mean-square amplitude over [length] samples starting at [offset].
double computeBufferRms(Float64List buf, int offset, int length) {
  if (length <= 0 || offset < 0 || offset + length > buf.length) return 0.0;
  var sumSq = 0.0;
  for (var i = offset; i < offset + length; i++) {
    final s = buf[i];
    sumSq += s * s;
  }
  return math.sqrt(sumSq / length);
}

/// Resamples mono [input] from [fromRate] to [toRate] using a 2nd-order
/// Butterworth anti-aliasing low-pass filter (when downsampling) followed by
/// linear interpolation. Handles upsampling cleanly as well.
Float64List resampleLinearWithAntiAlias(
  Float32List input,
  int fromRate,
  int toRate,
) {
  if (input.isEmpty) return Float64List(0);
  if (fromRate <= 0 || toRate <= 0 || fromRate == toRate) {
    final copy = Float64List(input.length);
    for (var i = 0; i < input.length; i++) {
      copy[i] = input[i];
    }
    return copy;
  }

  // Anti-alias low-pass filter before downsampling to prevent high harmonics
  // (> toRate / 2) from folding back into the pitch detection band.
  final filtered = Float64List(input.length);
  if (fromRate > toRate) {
    final cutoff = 0.38 * toRate;
    final omega = 2.0 * math.pi * cutoff / fromRate;
    final cosW = math.cos(omega);
    final sinW = math.sin(omega);
    final alpha = sinW / math.sqrt2;
    final a0 = 1.0 + alpha;
    final b0 = ((1.0 - cosW) * 0.5) / a0;
    final b1 = (1.0 - cosW) / a0;
    final b2 = b0;
    final a1 = (-2.0 * cosW) / a0;
    final a2 = (1.0 - alpha) / a0;

    var z1a = 0.0;
    var z2a = 0.0;
    var z1b = 0.0;
    var z2b = 0.0;
    for (var i = 0; i < input.length; i++) {
      final x = input[i].toDouble();
      final y1 = b0 * x + z1a;
      z1a = b1 * x - a1 * y1 + z2a;
      z2a = b2 * x - a2 * y1;

      final y2 = b0 * y1 + z1b;
      z1b = b1 * y1 - a1 * y2 + z2b;
      z2b = b2 * y1 - a2 * y2;
      filtered[i] = y2;
    }
  } else {
    for (var i = 0; i < input.length; i++) {
      filtered[i] = input[i].toDouble();
    }
  }

  final outLength = math.max(1, ((input.length * toRate) / fromRate).round());
  final output = Float64List(outLength);
  final step = fromRate / toRate;
  final maxSrcIndex = filtered.length - 1;

  for (var i = 0; i < outLength; i++) {
    final pos = i * step;
    final idx0 = pos.floor().clamp(0, maxSrcIndex);
    final idx1 = math.min(idx0 + 1, maxSrcIndex);
    final frac = pos - idx0;
    output[i] = filtered[idx0] + (filtered[idx1] - filtered[idx0]) * frac;
  }
  return output;
}

/// Applies an in-place 4th-order (-24 dB/oct) high-pass biquad cascade at
/// [cutoffHz] (default 65 Hz) to reject sub-bass rumble, stage thumps, and DC
/// bias while preserving Begena/Kirar fundamentals (>= 75 Hz).
void applyHighPassFilter(
  Float64List buffer,
  int sampleRate, {
  double cutoffHz = 65.0,
}) {
  if (buffer.isEmpty || sampleRate <= 0 || cutoffHz <= 0) return;
  if (cutoffHz >= sampleRate * 0.45) return;

  final omega = 2.0 * math.pi * cutoffHz / sampleRate;
  final cosW = math.cos(omega);
  final sinW = math.sin(omega);
  final alpha = sinW / math.sqrt2;
  final a0 = 1.0 + alpha;
  final b0 = ((1.0 + cosW) * 0.5) / a0;
  final b1 = (-(1.0 + cosW)) / a0;
  final b2 = b0;
  final a1 = (-2.0 * cosW) / a0;
  final a2 = (1.0 - alpha) / a0;

  // Two cascaded biquad stages for steep -24 dB/octave sub-65 Hz rolloff.
  for (var pass = 0; pass < 2; pass++) {
    var z1 = 0.0;
    var z2 = 0.0;
    for (var i = 0; i < buffer.length; i++) {
      final x = buffer[i];
      final y = b0 * x + z1;
      z1 = b1 * x - a1 * y + z2;
      z2 = b2 * x - a2 * y;
      buffer[i] = y;
    }
  }
}

/// Removes DC offset, applies RMS gain leveling to [targetRms] (ignoring
/// pure silence below [minRmsThreshold]), and soft-limits peaks above 0.90.
void normalizeRmsAndSoftClip(
  Float64List buffer, {
  double targetRms = 0.14,
  double minRmsThreshold = 0.002,
  double maxGain = 24.0,
}) {
  if (buffer.isEmpty) return;

  var mean = 0.0;
  for (var i = 0; i < buffer.length; i++) {
    mean += buffer[i];
  }
  mean /= buffer.length;

  var sumSq = 0.0;
  for (var i = 0; i < buffer.length; i++) {
    final centered = buffer[i] - mean;
    buffer[i] = centered;
    sumSq += centered * centered;
  }

  final rms = math.sqrt(sumSq / buffer.length);
  if (rms < minRmsThreshold) return;

  final gain = (targetRms / rms).clamp(0.05, maxGain);
  for (var i = 0; i < buffer.length; i++) {
    final scaled = buffer[i] * gain;
    if (scaled > 0.90) {
      buffer[i] = math.min(0.98, 0.90 + (scaled - 0.90) / (1.0 + (scaled - 0.90) * 4.0));
    } else if (scaled < -0.90) {
      final mag = -scaled - 0.90;
      buffer[i] = -math.min(0.98, 0.90 + mag / (1.0 + mag * 4.0));
    } else {
      buffer[i] = scaled;
    }
  }
}

/// Unified preprocessing pipeline shared across uploaded local audio and
/// downloaded YouTube clips:
/// 1. Anti-alias LPF + linear resample to [targetSampleRate] (16 kHz)
/// 2. 65 Hz 2nd-order Butterworth high-pass filter
/// 3. DC removal + RMS leveling + peak soft-limiting
Float64List preprocessAudioForAnalysis(
  Float32List samples,
  int srcSampleRate, {
  int targetSampleRate = kAnalysisSampleRate,
}) {
  final resampled = resampleLinearWithAntiAlias(
    samples,
    srcSampleRate,
    targetSampleRate,
  );
  if (resampled.isEmpty) return resampled;
  applyHighPassFilter(resampled, targetSampleRate, cutoffHz: 65.0);
  normalizeRmsAndSoftClip(resampled);
  return resampled;
}
