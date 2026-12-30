import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kignit/core/live_pitch_accumulator.dart';
import 'package:kignit/core/pitch.dart';

const _sampleRate = 44100;

/// Plucked-string-like tone: decaying harmonics plus optional rumble and DC bias.
Float64List _frame(double freq, {double gain = 0.2, double rumble = 0, double dc = 0}) {
  return Float64List.fromList(List<double>.generate(2048, (i) {
    final t = i / _sampleRate;
    final w = 2 * math.pi * freq * t;
    return gain * (math.sin(w) + 0.5 * math.sin(2 * w) + 0.25 * math.sin(3 * w)) +
        rumble * math.sin(2 * math.pi * 30 * t) +
        dc;
  }));
}

double _hz(double midi) => 440.0 * math.pow(2, (midi - 69) / 12);

void main() {
  test('names the right scale when the instrument is about half a semitone flat', () {
    final live = LivePitchAccumulator();
    // C Tizita Minor (C D Eb G Ab), tonic and fifth emphasized.
    for (final (midi, count) in [(60, 10), (62, 6), (63, 8), (67, 8), (68, 6)]) {
      for (var i = 0; i < count; i++) {
        // Alternate 40 and 60 cents flat: plain rounding splits every note in two.
        live.addFrame(_frame(_hz(midi - (i.isEven ? 0.40 : 0.60))), _sampleRate);
      }
    }
    expect(live.tuningOffsetSemitones.abs(), closeTo(0.5, 0.03));
    final hist = live.histogram;
    expect(hist.where((v) => v > 0), hasLength(5));
    expect(matchKignit(hist).first.kignit.id, KignitId.tizitaMinor);
  });

  test('detects low begena strings through rumble and DC bias', () {
    for (final freq in [82.4, 98.0, 130.8, 220.0]) {
      final live = LivePitchAccumulator();
      final detected = live.addFrame(
          _frame(freq, gain: 0.1, rumble: 0.05, dc: 0.1), _sampleRate);
      expect(1200 * (math.log(detected / freq) / math.ln2).abs(), lessThan(25),
          reason: '$freq Hz detected as $detected');
    }
  });

  test('ignores silence and noise', () {
    final live = LivePitchAccumulator();
    final rng = math.Random(1);
    expect(live.addFrame(Float64List(2048), _sampleRate), -1);
    for (var n = 0; n < 20; n++) {
      final noise = Float64List.fromList(
          List<double>.generate(2048, (_) => 0.2 * (rng.nextDouble() * 2 - 1)));
      expect(live.addFrame(noise, _sampleRate), -1);
    }
    expect(live.noteCount, 0);
    expect(live.histogram, everyElement(0.0));
  });

  test('handles pitches at the C octave boundary', () {
    final live = LivePitchAccumulator();
    for (var i = 0; i < 10; i++) {
      live.addFrame(_frame(_hz(59.9)), _sampleRate);
    }
    expect(live.histogram[0], greaterThan(0));
    expect(live.histogram.skip(1), everyElement(0.0));
  });
}
