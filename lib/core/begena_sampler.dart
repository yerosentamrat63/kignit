import 'dart:math' as math;
import 'dart:typed_data';

import 'pluck_synth.dart';

/// One recorded string and the pitch it was played at.
class StringSample {
  StringSample(this.hz, this.data);

  /// Reads a 16-bit mono WAV recorded at [kSynthSampleRate].
  factory StringSample.fromWav(double hz, ByteData wav) {
    for (var at = 12; at + 8 <= wav.lengthInBytes;) {
      final id = String.fromCharCodes(
          [for (var i = 0; i < 4; i++) wav.getUint8(at + i)]);
      final size = wav.getUint32(at + 4, Endian.little);
      if (id == 'data') {
        return StringSample(
          hz,
          Float32List.fromList([
            for (var i = 0; i + 1 < size; i += 2)
              wav.getInt16(at + 8 + i, Endian.little) / 32768,
          ]),
        );
      }
      at += 8 + size + (size & 1);
    }
    throw const FormatException('WAV file has no audio');
  }

  final double hz;
  final Float32List data;
}

/// The recorded begena strings, with the measured pitch of each.
const Map<String, double> begenaSampleFiles = {
  'assets/audio/begena/s1.wav': 58.10,
  'assets/audio/begena/s2.wav': 77.43,
  'assets/audio/begena/s3.wav': 101.78,
};

/// Plays [notes] with the recorded string nearest in pitch, sped up or slowed
/// down to land exactly on the note. Returns 16-bit mono PCM.
Int16List renderSamples(List<PluckedNote> notes, List<StringSample> samples) {
  if (notes.isEmpty) return Int16List(0);
  final parts = <({int start, Float64List audio})>[];
  for (var i = 0; i < notes.length; i++) {
    final note = notes[i];
    final hz = midiToHz(note.midi);
    final sample = samples.reduce((a, b) =>
        (math.log(a.hz / hz)).abs() <= (math.log(b.hz / hz)).abs() ? a : b);
    final step = hz / sample.hz;
    var length = ((sample.data.length - 3) / step).floor();

    // Damp each string shortly after the next is plucked, as a player does;
    // low strings left ringing together turn to mud.
    if (i + 1 < notes.length) {
      final gap = notes[i + 1].startSeconds - note.startSeconds;
      length = math.min(length, ((gap + 0.12) * kSynthSampleRate).round());
    }
    final fade = math.min(length, (0.1 * kSynthSampleRate).round());
    final audio = Float64List(length);
    for (var k = 0; k < length; k++) {
      final gain = k > length - fade ? (length - k) / fade : 1.0;
      audio[k] = _read(sample.data, k * step) * gain;
    }
    parts.add((
      start: (note.startSeconds * kSynthSampleRate).round(),
      audio: audio,
    ));
  }

  final mix = Float64List(
      parts.map((p) => p.start + p.audio.length).reduce(math.max));
  for (final p in parts) {
    for (var k = 0; k < p.audio.length; k++) {
      mix[p.start + k] += p.audio[k];
    }
  }
  return toPcm16(mix);
}

/// Smooth (cubic) read between samples, to avoid adding hiss.
double _read(Float32List d, double at) {
  final i = at.floor();
  final t = at - i;
  final a = i > 0 ? d[i - 1] : 0.0;
  final b = d[i], c = d[i + 1], e = d[i + 2];
  return b +
      0.5 * t * (c - a + t * (2 * a - 5 * b + 4 * c - e + t * (3 * (b - c) + e - a)));
}
