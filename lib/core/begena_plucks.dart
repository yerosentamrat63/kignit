import 'dart:math' as math;
import 'dart:typed_data';

const String kBegenaPlucksAsset = 'assets/sounds/begena_plucks.wav';

/// Real begena plucks, one per pitch in [pitches].
///
/// Cut from Alemu Aga's playing in "The Harp of King David", a film by Vincent
/// Moon and Jacob Kirkegaard (youtu.be/5obSvevmoCM, CC BY). Made by
/// ml/begena/build_begena_sound.py, which also explains the notes between and
/// beyond his five strings (35, 37, 44, 52 and 54).
class BegenaPlucks {
  BegenaPlucks._(this._samples, this._rate);

  /// Reads the 16-bit mono WAV file made by the script.
  factory BegenaPlucks.fromWav(ByteData wav) {
    var at = 12;
    var rate = 0;
    while (at + 8 <= wav.lengthInBytes) {
      final name = String.fromCharCodes([
        for (var i = 0; i < 4; i++) wav.getUint8(at + i),
      ]);
      final size = wav.getUint32(at + 4, Endian.little);
      at += 8;
      if (name == 'fmt ') rate = wav.getUint32(at + 4, Endian.little);
      if (name == 'data') {
        final samples = Float32List(size ~/ 2);
        for (var i = 0; i < samples.length; i++) {
          samples[i] = wav.getInt16(at + 2 * i, Endian.little) / 32768;
        }
        return BegenaPlucks._(samples, rate);
      }
      at += size + (size & 1);
    }
    throw const FormatException('No sound in the begena file');
  }

  static const List<int> pitches = [
    31, 33, 35, 37, 39, 41, 43, 45, 47, 49, 51, 53, 55, 57, 59, 61, 63, //
  ];

  final Float32List _samples;
  final int _rate;

  /// The nearest pluck, played a little faster or slower to reach [midi].
  Float64List at(double midi, int sampleRate) {
    var best = 0;
    for (var i = 1; i < pitches.length; i++) {
      if ((pitches[i] - midi).abs() < (pitches[best] - midi).abs()) best = i;
    }
    final size = _samples.length ~/ pitches.length;
    final first = best * size;
    final step =
        math.pow(2, (midi - pitches[best]) / 12) * _rate / sampleRate;
    final out = Float64List(((size - 3) / step).floor());
    for (var i = 0; i < out.length; i++) {
      // A smooth curve through the four samples around this moment.
      final x = 1 + i * step;
      final k = x.floor();
      final f = x - k;
      final a = _samples[first + k - 1];
      final b = _samples[first + k];
      final c = _samples[first + k + 1];
      final d = _samples[first + k + 2];
      out[i] = b +
          0.5 *
              f *
              (c - a + f * (2 * a - 5 * b + 4 * c - d + f * (3 * (b - c) + d - a)));
    }
    return out;
  }
}
