import 'dart:math' as math;
import 'dart:typed_data';

import 'begena_plucks.dart';

const int kSynthSampleRate = 44100;

class PluckedNote {
  const PluckedNote(
    this.midi,
    this.startSeconds, {
    this.ringSeconds = 1.4,
    this.raised = false,
  });

  final double midi;
  final double startSeconds;
  final double ringSeconds;

  /// Played above the low pitch setting.
  final bool raised;
}

double midiToHz(double midi) => 440.0 * math.pow(2, (midi - 69) / 12);

/// Renders plucked strings as 16-bit mono PCM: a begena's when [begena] is
/// given, a kirar's otherwise.
Int16List renderPlucks(List<PluckedNote> notes, {BegenaPlucks? begena}) {
  if (notes.isEmpty) return Int16List(0);
  int samples(double seconds) => (seconds * kSynthSampleRate).floor();
  // Melodies come back to the same few tones, so each is made once.
  final made = <(double, double), Float64List>{};
  Float64List soundOf(PluckedNote n) => made[(n.midi, n.ringSeconds)] ??=
      // A begena string rings until it is plucked again, so its own length counts.
      begena?.at(n.midi, kSynthSampleRate) ??
          _kirarPluck(midiToHz(n.midi), samples(n.ringSeconds));
  final total = notes
      .map((n) => samples(n.startSeconds) + soundOf(n).length)
      .reduce(math.max);
  final mix = Float64List(total);
  for (final n in notes) {
    final sound = soundOf(n);
    final start = samples(n.startSeconds);
    for (var i = 0; i < sound.length; i++) {
      mix[start + i] += sound[i];
    }
  }
  return toPcm16(mix);
}

/// Levels [mix] so its loudest point is just below the limit.
Int16List toPcm16(Float64List mix) {
  var peak = 1e-9;
  for (final v in mix) {
    peak = math.max(peak, v.abs());
  }
  final out = Int16List(mix.length);
  for (var i = 0; i < mix.length; i++) {
    out[i] = (mix[i] / peak * 0.8 * 32767).round();
  }
  return out;
}

/// A light string (Karplus-Strong: a string shape plus a little noise,
/// circulating in a delay line one period long).
Float64List _kirarPluck(double pitch, int length) {
  final period = kSynthSampleRate / pitch;
  final y = Float64List(length);

  // Same seed for every pluck, so notes differ in pitch only.
  final rng = math.Random(7);
  final burst = period.ceil() + 2;
  var low = 0.0;
  var mean = 0.0;
  for (var i = 0; i < burst && i < length; i++) {
    low += 0.45 * ((rng.nextDouble() * 2 - 1) - low);
    // Pulled aside a fifth of the way along, like a finger near the bridge.
    // This keeps the note itself equally strong at every pitch.
    final at = (i / period) % 1.0;
    final shape = at < 0.2 ? at / 0.2 : (1 - at) / 0.8;
    y[i] = shape + 0.6 * low;
    mean += y[i] / burst;
  }
  for (var i = 0; i < burst && i < length; i++) {
    y[i] -= mean;
  }

  // Averaging neighbouring samples is what makes the string fade. High notes go
  // round the loop far more often, so they average less or they'd die at once.
  final hz = kSynthSampleRate / period;
  final w = 2 * math.pi * hz / kSynthSampleRate;
  final soften = math.min(0.5, 1.5 / (hz * w * w / 2));
  final loss = math.exp(-0.8 / hz);

  // The leftover fraction of a sample goes through an all-pass filter, which
  // keeps the note in tune without dulling it.
  final delay = period - soften;
  final whole = (delay - 0.1).floor();
  final c = (1 - (delay - whole)) / (1 + (delay - whole));
  var before = 0.0;
  var lastIn = 0.0;
  var lastOut = 0.0;
  for (var i = burst; i < length; i++) {
    final now = y[i - whole];
    final x = loss * ((1 - soften) * now + soften * before);
    before = now;
    lastOut = c * x + lastIn - c * lastOut;
    lastIn = x;
    y[i] = lastOut;
  }

  _fadeEnds(y, fadeInSamples: 60, fadeOutSeconds: 0.08);
  return y;
}

void _fadeEnds(
  Float64List y, {
  required int fadeInSamples,
  required double fadeOutSeconds,
}) {
  final fadeOut = math.min(y.length, (fadeOutSeconds * kSynthSampleRate).floor());
  for (var i = 0; i < y.length; i++) {
    if (i < fadeInSamples) y[i] *= i / fadeInSamples;
    if (i > y.length - fadeOut) y[i] *= (y.length - i) / fadeOut;
  }
}
