import 'dart:math' as math;
import 'dart:typed_data';

import 'pluck_synth.dart';

/// One recorded kirar string and the note it sounds.
class KirarSample {
  const KirarSample(this.name, this.midi, this.pcm);

  final String name;
  final double midi;
  final Int16List pcm;
}

/// Files in assets/audio/kirar and their measured notes. The first five are
/// strings as played. A kirar has no strings higher than those, so the "up"
/// files are the G sharp string raised in pitch, with the sound of the kirar's
/// body kept where it was. Raising the body too makes it sound like a zither.
const Map<String, double> kirarSampleFiles = {
  'e3': 52.133,
  'fs3': 54.157,
  'gs3': 56.406,
  'b3': 59.204,
  'cs4': 61.129,
  'up60': 60,
  'up62': 62,
  'up64': 64,
  'up66': 66,
  'up68': 68,
  'up72': 72,
  'up74': 74,
  'up76': 76,
  'up78': 78,
  'up80': 80,
  'up82': 82,
  'up84': 84,
  'up86': 86,
  'up88': 88,
};

/// Reads the samples out of a 16-bit mono 44.1 kHz WAV file.
Int16List wavSamples(ByteData wav) {
  var at = 12;
  while (at + 8 <= wav.lengthInBytes) {
    final id = wav.getUint32(at);
    final size = wav.getUint32(at + 4, Endian.little);
    if (id == 0x64617461) {
      return Int16List.fromList([
        for (var i = 0; i < size ~/ 2; i++)
          wav.getInt16(at + 8 + i * 2, Endian.little),
      ]);
    }
    at += 8 + size + (size & 1);
  }
  throw const FormatException('WAV file has no sound data');
}

/// Strings that sound plainer than the raised ones. They suit the low pitch but
/// would stand out next to raised notes.
const Set<String> _plainStrings = {'b3', 'cs4'};

/// Raised notes that would take over from the real B and C sharp strings.
const Set<String> _shadowsStrings = {'up60', 'up62'};

/// Low notes use the strings as played wherever one is near; the rest use the
/// raised set, so Medium and High change evenly from key to key.
List<KirarSample> _choicesFor(PluckedNote note, List<KirarSample> samples) => [
      for (final s in samples)
        if (note.raised
            ? !_plainStrings.contains(s.name)
            : !_shadowsStrings.contains(s.name))
          s,
    ];

/// Mixes [notes] from the recorded string nearest to each one, played slightly
/// faster or slower to land exactly on the note. Returns 16-bit mono PCM.
Int16List renderKirar(List<PluckedNote> notes, List<KirarSample> samples) {
  if (notes.isEmpty) return Int16List(0);
  final total = notes
      .map((n) => ((n.startSeconds + n.ringSeconds) * kSynthSampleRate).ceil())
      .reduce(math.max);
  final mix = Float64List(total);
  for (final n in notes) {
    final sample = _choicesFor(n, samples).reduce((a, b) =>
        (a.midi - n.midi).abs() <= (b.midi - n.midi).abs() ? a : b);
    _addSample(mix, n, sample);
  }

  var peak = 1e-9;
  for (final v in mix) {
    peak = math.max(peak, v.abs());
  }
  return Int16List.fromList(
      [for (final v in mix) (v / peak * 0.8 * 32767).round()]);
}

void _addSample(Float64List mix, PluckedNote note, KirarSample sample) {
  final pcm = sample.pcm;
  final speed = math.pow(2, (note.midi - sample.midi) / 12).toDouble();
  final start = (note.startSeconds * kSynthSampleRate).floor();
  final ring = (note.ringSeconds * kSynthSampleRate).floor();
  final fadeOut = math.min(ring, (0.08 * kSynthSampleRate).floor());
  double at(int i) => i < 0 || i >= pcm.length ? 0 : pcm[i].toDouble();

  for (var i = 0; i < ring && start + i < mix.length; i++) {
    final position = i * speed;
    final k = position.floor();
    if (k >= pcm.length) break;
    // A curve through four neighbours; straight lines would add hiss.
    final t = position - k;
    final p0 = at(k - 1), p1 = at(k), p2 = at(k + 1), p3 = at(k + 2);
    final v = p1 +
        0.5 *
            t *
            (p2 -
                p0 +
                t *
                    (2 * p0 -
                        5 * p1 +
                        4 * p2 -
                        p3 +
                        t * (3 * (p1 - p2) + p3 - p0)));
    final left = ring - i;
    mix[start + i] += left < fadeOut ? v * left / fadeOut : v;
  }
}
