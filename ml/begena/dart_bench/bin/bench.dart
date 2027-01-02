// Runs the app's production Begena extractor over raw float32 clips.
// Input manifest: [{"file": ".../x.f32", "sr": 22050, "kignit": "anchihoye", "tonic": 7}, ...]
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dart_bench/begena_string_extractor.dart';
import 'package:dart_bench/pitch.dart';

KignitTemplate templateFor(String k) {
  final id = switch (k) {
    'selamta' || 'tizita' => KignitId.tizitaMajor,
    'tizita_minor' => KignitId.tizitaMinor,
    'bati' => KignitId.batiMajor,
    'bati_minor' => KignitId.batiMinor,
    'ambassel' => KignitId.ambassel,
    _ => KignitId.anchihoye,
  };
  return kignits.firstWhere((t) => t.id == id);
}

void main(List<String> args) {
  final items = jsonDecode(File(args[0]).readAsStringSync()) as List;
  final out = <Map<String, dynamic>>[];
  for (final it in items) {
    final bytes = File(it['file'] as String).readAsBytesSync();
    final samples = bytes.buffer.asFloat32List(bytes.offsetInBytes, bytes.lengthInBytes ~/ 4);
    final sr = it['sr'] as int;
    final res = <String, dynamic>{'file': it['file']};
    for (final mode in (it['modes'] as List?) ?? const ['oracle', 'auto']) {
      final known = mode == 'oracle'
          ? KignitMatch(kignit: templateFor(it['kignit'] as String), tonic: it['tonic'] as int, score: 1)
          : null;
      final sw = Stopwatch()..start();
      final r = extractBegenaStringsSync(samples: Float32List.fromList(samples), sampleRate: sr, knownMatch: known);
      res[mode] = {
        'plucks': [for (final p in r.plucks) [p.timeSeconds, p.freq, p.stringNumber]],
        'kignit': r.kignitMatch.kignit.id.name,
        'tonic': r.kignitMatch.tonic,
        'ms': sw.elapsedMilliseconds,
      };
    }
    out.add(res);
    stderr.write('.');
  }
  File(args[1]).writeAsStringSync(jsonEncode(out));
}
