import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kignit/core/audio_analyzer.dart';
import 'package:kignit/core/history_store.dart';
import 'package:kignit/core/begena_library.dart';
import 'package:kignit/core/pitch.dart';
import 'package:shared_preferences/shared_preferences.dart';

Float64List _sineWave(double freq, int sampleRate, int length) {
  final buf = Float64List(length);
  for (var i = 0; i < length; i++) {
    buf[i] = math.sin(2 * math.pi * freq * i / sampleRate);
  }
  return buf;
}

void main() {
  group('YIN pitch detection & note mapping', () {
    test('detects pure sine frequencies accurately', () {
      const sr = 44100;
      for (final target in [110.0, 261.63, 440.0, 587.33]) {
        final buf = _sineWave(target, sr, 2048);
        final res = yinDetect(buf, sr, minFreq: 55, threshold: 0.1);
        expect(res, isNotNull);
        expect(res!.freq, closeTo(target, 1.5));
        expect(res.clarity, lessThan(0.1));
      }
    });

    test('returns null for silence', () {
      final silence = Float64List(2048);
      expect(yinDetect(silence, 44100), isNull);
      expect(autoCorrelate(silence, 44100), -1);
    });

    test('maps frequencies to pitch classes and localized note names', () {
      expect(freqToPitchClass(440.0), 9); // A
      expect(freqToPitchClass(261.63), 0); // C

      final readingEn = freqToNote(440.0, amharic: false);
      expect(readingEn.noteName, 'A');
      expect(readingEn.octave, 4);
      expect(readingEn.cents, 0);

      final readingAm = freqToNote(440.0, amharic: true);
      expect(readingAm.noteName, 'ላ');
      expect(readingAm.octave, 4);
    });
  });

  group('Kignit matching & scales', () {
    test('identifies Tizita Major on G and Ambassel on D', () {
      // G Tizita Major: G(7), A(9), B(11), D(2), E(4)
      final tizitaHist = List<double>.filled(12, 0.0);
      tizitaHist[7] = 50;
      tizitaHist[9] = 30;
      tizitaHist[11] = 40;
      tizitaHist[2] = 40;
      tizitaHist[4] = 30;
      final tizitaTop = matchKignit(tizitaHist).first;
      expect(tizitaTop.kignit.id, KignitId.tizitaMajor);
      expect(tizitaTop.tonic, 7);

      // D Ambassel: D(2), D#(3), G(7), A(9), A#(10)
      final ambasselHist = List<double>.filled(12, 0.0);
      ambasselHist[2] = 50;
      ambasselHist[3] = 30;
      ambasselHist[7] = 30;
      ambasselHist[9] = 40;
      ambasselHist[10] = 30;
      final ambasselTop = matchKignit(ambasselHist).first;
      expect(ambasselTop.kignit.id, KignitId.ambassel);
      expect(ambasselTop.tonic, 2);

      // C Bati Major: C(0), E(4), F(5), G(7), B(11)
      final batiHist = List<double>.filled(12, 0.0);
      batiHist[0] = 50;
      batiHist[4] = 40;
      batiHist[5] = 30;
      batiHist[7] = 40;
      batiHist[11] = 30;
      final batiTop = matchKignit(batiHist).first;
      expect(batiTop.kignit.id, KignitId.batiMajor);
      expect(batiTop.tonic, 0);
    });

    test('every scale is distinct and wins on its own notes', () {
      expect(kignits.map((k) => k.profile.join(',')).toSet(),
          hasLength(kignits.length));
      for (final k in kignits) {
        for (var tonic = 0; tonic < 12; tonic++) {
          final hist = List<double>.generate(
              12, (i) => k.profile[(i - tonic + 12) % 12] * 10.0);
          final top = matchKignit(hist).first;
          expect((top.kignit.id, top.tonic), (k.id, tonic));
        }
      }
    });

    test('Tizita Minor, Bati Minor and Anchihoye use the published notes', () {
      KignitTemplate byId(KignitId id) =>
          kignits.firstWhere((k) => k.id == id);
      expect(scaleDegrees(byId(KignitId.tizitaMinor)), [0, 2, 3, 7, 8]);
      expect(scaleDegrees(byId(KignitId.batiMinor)), [0, 3, 5, 7, 10]);
      expect(scaleDegrees(byId(KignitId.anchihoye)),
          kBegenaKignits.firstWhere((k) => k.id == 'anchihoye').intervals);
    });

    test('computes scale notes and intervals accurately', () {
      final tizitaMajor = kignits.firstWhere(
        (k) => k.id == KignitId.tizitaMajor,
      );
      expect(scaleIntervals(tizitaMajor), [2, 2, 3, 2, 3]);
      expect(formatScaleSteps(tizitaMajor), '1 – 1 – 1½ – 1 – 1½');
      final batiMajor = kignits.firstWhere(
        (k) => k.id == KignitId.batiMajor,
      );
      expect(scaleIntervals(batiMajor), [4, 1, 2, 4, 1]);
      expect(formatScaleSteps(batiMajor), '2 – ½ – 1 – 2 – ½');
      expect(scaleNotes(batiMajor, 0), ['C', 'E', 'F', 'G', 'B', 'C′']);
      final ambassel = kignits.firstWhere((k) => k.id == KignitId.ambassel);
      expect(formatScaleSteps(ambassel), '½ – 2 – 1 – ½ – 2');
      expect(scaleNotes(tizitaMajor, 0), ['C', 'D', 'E', 'G', 'A', 'C′']);
      expect(
        scaleNotes(tizitaMajor, 0, amharic: true),
        ['ዶ', 'ሬ', 'ሚ', 'ሶ', 'ላ', 'ዶ′'],
      );
    });

    test('analyzeSamplesSync detects C Tizita Major melody', () {
      const sr = 4000;
      const freqs = [261.63, 261.63, 293.66, 329.63, 329.63, 392.00, 440.00, 261.63];
      const samplesPerNote = sr ~/ 2; // 0.5s per segment
      final samples = Float32List(freqs.length * samplesPerNote);

      for (var n = 0; n < freqs.length; n++) {
        final f = freqs[n];
        for (var i = 0; i < samplesPerNote; i++) {
          samples[n * samplesPerNote + i] =
              math.sin(2 * math.pi * f * i / sr).toDouble();
        }
      }

      final res = analyzeSamplesSync(samples, sr, 0, 100);
      expect(res.totalNotes, greaterThan(10));
      expect(res.matches.first.kignit.id, KignitId.tizitaMajor);
      expect(res.matches.first.tonic, 0);
    });

    test('analyzeSegmentInIsolate runs in background isolate and reports progress', () async {
      const sr = 4000;
      const freqs = [261.63, 261.63, 293.66, 329.63, 329.63, 392.00, 440.00, 261.63];
      const samplesPerNote = sr ~/ 2;
      final samples = Float32List(freqs.length * samplesPerNote);
      for (var n = 0; n < freqs.length; n++) {
        final f = freqs[n];
        for (var i = 0; i < samplesPerNote; i++) {
          samples[n * samplesPerNote + i] =
              math.sin(2 * math.pi * f * i / sr).toDouble();
        }
      }

      final progressEvents = <int>[];
      final res = await analyzeSegmentInIsolate(
        samples: samples,
        sampleRate: sr,
        startPct: 0,
        endPct: 100,
        onProgress: progressEvents.add,
      );
      expect(progressEvents, isNotEmpty);
      expect(progressEvents.last, 100);
      expect(res.matches.first.kignit.id, KignitId.tizitaMajor);
    });
  });

  group('HistoryStore persistence', () {
    test('saves, deletes, clears, and caps at 50 entries', () async {
      SharedPreferences.setMockInitialValues({});
      final store = HistoryStore();
      await store.load();
      expect(store.entries, isEmpty);

      final sampleMatches = matchKignit([5, 0, 3, 0, 4, 0, 0, 4, 0, 3, 0, 0])
          .take(5)
          .toList();

      for (var i = 0; i < 55; i++) {
        await store.saveEntry(
          method: DetectionMethod.mic,
          matches: sampleMatches,
          histogram: [5, 0, 3, 0, 4, 0, 0, 4, 0, 3, 0, 0],
          totalNotes: 19,
          name: 'Mezmur $i',
          duration: 12.0,
        );
      }
      expect(store.entries.length, maxHistoryEntries);
      expect(store.entries.first.name, 'Mezmur 54');

      final reloaded = HistoryStore();
      await reloaded.load();
      expect(reloaded.entries.length, maxHistoryEntries);
      expect(reloaded.entries.first.name, 'Mezmur 54');

      await store.deleteEntry(store.entries.first.id);
      expect(store.entries.length, maxHistoryEntries - 1);

      await store.clearAll();
      expect(store.entries, isEmpty);
    });
  });
}
