import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kignit/core/begena_note_decoder.dart';
import 'package:kignit/core/begena_string_extractor.dart';
import 'package:kignit/core/pitch.dart';
import 'package:kignit/services/begena_note_model.dart';

/// Reference data written by `ml/begena/make_app_fixture.py` from a synthetic clip.
const _dir = 'test/fixtures';

Map<String, dynamic> _reference() =>
    jsonDecode(File('$_dir/begena_notes.json').readAsStringSync())
        as Map<String, dynamic>;

Float32List _clip() {
  final bytes = File('$_dir/begena_clip.pcm16').readAsBytesSync();
  final data = ByteData.sublistView(bytes);
  return Float32List.fromList([
    for (var i = 0; i < bytes.length; i += 2)
      data.getInt16(i, Endian.little) / 32768.0,
  ]);
}

KignitMatch _match(List<BegenaNote> notes) {
  final kignit = kignits.firstWhere((k) => k.id == KignitId.tizitaMajor);
  return KignitMatch(
    kignit: kignit,
    tonic: estimateBegenaTonic(notes, scaleDegrees(kignit)),
    score: 90,
  );
}

void _expectSameNotes(List<BegenaNote> got, List<dynamic> want) {
  expect(got.length, want.length);
  for (var i = 0; i < got.length; i++) {
    final w = (want[i] as List).cast<num>();
    expect(got[i].midi, w[2], reason: 'pitch of note $i');
    expect(got[i].onset, closeTo(w[0], 1e-5), reason: 'start of note $i');
    expect(got[i].offset, closeTo(w[1], 1e-5), reason: 'end of note $i');
    expect(got[i].amplitude, closeTo(w[3], 1e-5), reason: 'strength of note $i');
  }
}

void main() {
  test('decodes the model output into the same notes as the Python code', () {
    final ref = _reference();
    final frames = ref['frames'] as int;
    final raw = ByteData.sublistView(
      File('$_dir/begena_model_output.u16').readAsBytesSync(),
    );
    final size = frames * kModelPitches;
    Float32List matrix(int at) => Float32List.fromList([
          for (var i = 0; i < size; i++)
            raw.getUint16((at + i) * 2, Endian.little) / 65535.0,
        ]);

    final notes = decodeBegenaNotes(matrix(0), matrix(size), frames);
    _expectSameNotes(notes, ref['notes'] as List);

    // notes -> strings, with the scale the Python side used
    const scales = {
      'selamta': [0, 2, 5, 7, 9],
      'tizita': [0, 2, 4, 7, 9],
      'anchihoye': [0, 1, 5, 6, 9],
    };
    final degrees = scales[ref['kignit']]!;
    final tonic = estimateBegenaTonic(notes, degrees);
    expect(tonic, ref['tonic']);
    const bookNumbers = [2, 3, 1, 5, 4];
    expect(
      [for (final n in notes) bookNumbers[nearestScaleDegree(n.midi, tonic, degrees)]],
      ref['strings'],
    );
  });

  test('windows cover the whole clip, padded at both ends', () {
    final audio = Float32List.fromList(
      List.generate(kModelSampleRate * 5, (i) => 1.0 + i),
    );
    final window = Float32List(kModelWindowSamples);
    fillModelWindow(audio, 0, window);
    expect(window[3839], 0);
    expect(window[3840], 1.0);
    final last = modelWindowCount(audio.length) - 1;
    fillModelWindow(audio, last, window);
    final start = last * kModelHopSamples - 3840;
    expect(window[audio.length - 1 - start], audio.last);
    expect(window.last, 0);
  });

  test('stronger notes get more confidence, within limits', () {
    expect(begenaNoteConfidence(0.5), 0.15);
    expect(begenaNoteConfidence(0.7), closeTo(0.6, 0.01));
    expect(begenaNoteConfidence(0.99), 0.97);
  });

  test('silence gives no notes', () {
    final silent = ModelOutputBuffer(kModelSampleRate * 4);
    expect(silent.decode(), isEmpty);
  });

  test('falls back to signal processing when the model fails or finds nothing',
      () async {
    final audio = _clip();
    for (final finder in <BegenaNoteFinder>[
      (_, _) => throw StateError('broken model'),
      (_, _) => const [],
    ]) {
      final r = extractBegenaStringsSync(
        samples: audio,
        sampleRate: kModelSampleRate,
        findNotes: finder,
      );
      expect(r.usedModel, isFalse);
      expect(r.plucks, isNotEmpty);
    }
  });

  test('renumbering the strings equals extracting with that numbering', () {
    final audio = _clip();
    List<BegenaNote> finder(Float32List _, void Function(int) _) => [
          for (final (i, midi) in [48, 50, 52, 55, 57, 48].indexed)
            BegenaNote(onset: i * 0.5, offset: i * 0.5 + 0.3, midi: midi, amplitude: 0.8),
        ];
    for (final f in [finder, null]) {
      StringExtractionResult run(BegenaStringOrdering o) => extractBegenaStringsSync(
            samples: audio,
            sampleRate: kModelSampleRate,
            ordering: o,
            findNotes: f,
          );
      final direct = run(BegenaStringOrdering.ascendingScale);
      final renumbered = run(BegenaStringOrdering.traditionalBegena)
          .withOrdering(BegenaStringOrdering.ascendingScale);
      expect(
        [for (final p in renumbered.plucks) p.stringNumber],
        [for (final p in direct.plucks) p.stringNumber],
      );
      expect(
        [for (final l in renumbered.lines) l.chunks],
        [for (final l in direct.lines) l.chunks],
      );
      expect(renumbered.timelineGrid, direct.timelineGrid);
      expect(renumbered.ordering, BegenaStringOrdering.ascendingScale);
    }
  });

  // Runs the real model. `flutter test` has no bundled runtime, so point
  // TFLITE_LIB_PATH at the desktop library inside the flutter_litert package.
  final hasRuntime = Platform.environment['TFLITE_LIB_PATH'] != null;
  test(
    'the bundled model gives the same notes as in Python, also in an isolate',
    () async {
      final ref = _reference();
      final model = File(kBegenaModelAsset).readAsBytesSync();
      final audio = _clip();
      final notes = runBegenaNoteModel(model, audio);
      final want = ref['notes'] as List;
      expect(notes.length, want.length);
      for (var i = 0; i < notes.length; i++) {
        final w = (want[i] as List).cast<num>();
        expect(notes[i].midi, w[2]);
        expect(notes[i].onset, closeTo(w[0], 0.012)); // one output frame
      }

      final progress = <int>[];
      final r = await extractBegenaStringsInIsolate(
        samples: audio,
        sampleRate: kModelSampleRate,
        knownMatch: _match(notes),
        findNotes: begenaNoteFinder(model),
        onProgress: (_, pct) => progress.add(pct),
      );
      expect(r.usedModel, isTrue);
      expect(r.plucks.length, notes.length);
      expect(progress.last, 100);
    },
    skip: hasRuntime ? false : 'TFLITE_LIB_PATH is not set',
  );
}
