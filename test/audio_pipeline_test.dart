import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kignit/core/audio_analyzer.dart';
import 'package:kignit/core/audio_preprocessor.dart';
import 'package:kignit/core/begena_library.dart';
import 'package:kignit/core/begena_string_extractor.dart';
import 'package:kignit/core/pitch.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Audio preprocessing pipeline (16 kHz, 65 Hz HPF, RMS norm)', () {
    test('attenuates DC bias + sub-60 Hz rumble and levels quiet audio', () {
      const srcRate = 44100;
      const seconds = 1.0;
      final n = (srcRate * seconds).round();
      final samples = Float32List(n);

      // Quiet 261.63 Hz C4 melody signal (0.04 amplitude) mixed with heavy 35 Hz
      // rumble (0.12 amplitude) + 0.25 DC bias + 15 kHz out-of-band component.
      for (var i = 0; i < n; i++) {
        final t = i / srcRate;
        samples[i] = (0.25 +
                0.12 * math.sin(2 * math.pi * 35.0 * t) +
                0.04 * math.sin(2 * math.pi * 261.63 * t) +
                0.15 * math.sin(2 * math.pi * 15000.0 * t))
            .toDouble();
      }

      final processed = preprocessAudioForAnalysis(samples, srcRate);
      expect(processed.length, closeTo(16000, 10));

      final mean = processed.reduce((a, b) => a + b) / processed.length;
      expect(mean.abs(), lessThan(0.02));

      final rms = computeBufferRms(processed, 0, processed.length);
      expect(rms, greaterThan(0.08));

      final yin = yinDetect(
        Float64List.sublistView(processed, 4096, 6144),
        kAnalysisSampleRate,
        minFreq: 55,
        maxFreq: 1600,
        threshold: 0.15,
      );
      expect(yin, isNotNull);
      expect(yin!.freq, closeTo(261.63, 4.0));
    });

    test('identifies 44.1 kHz quiet Ambassel audio cleanly at 16 kHz', () {
      const sr = 44100;
      const freqs = [293.66, 293.66, 311.13, 392.00, 440.00, 466.16, 293.66];
      const noteSamples = sr ~/ 2;
      final raw = Float32List(freqs.length * noteSamples);
      for (var k = 0; k < freqs.length; k++) {
        for (var i = 0; i < noteSamples; i++) {
          final t = i / sr;
          raw[k * noteSamples + i] =
              0.04 * math.sin(2 * math.pi * freqs[k] * t) +
              0.015 * math.sin(2 * math.pi * freqs[k] * 2 * t) +
              0.18 * math.sin(2 * math.pi * 40.0 * t);
        }
      }

      final result = analyzeSamplesSync(raw, sr, 0, 100);
      expect(result.totalNotes, greaterThan(20));
      expect(result.matches.first.kignit.id, KignitId.ambassel);
      expect(result.matches.first.tonic, 2);
    });

    test('120-second 16 kHz upload analysis finishes quickly with smooth progress',
        () async {
      // Simulate 120s of decoded 16 kHz mono audio (1.92M samples) playing G Bati Major
      const sr = 16000;
      const totalSeconds = 120;
      final samples = Float32List(sr * totalSeconds);
      // G Bati Major (intervals 0,4,5,7,11): G4(392), B4(493.88), C5(523.25), D5(587.33), F#5(739.99)
      const freqs = [392.00, 392.00, 493.88, 523.25, 587.33, 739.99, 392.00];
      const slot = 8000; // 0.5s notes

      for (var pos = 0, note = 0; pos + slot <= samples.length; pos += slot, note++) {
        final f = freqs[note % freqs.length];
        for (var i = 0; i < slot; i++) {
          final t = i / sr;
          samples[pos + i] = (0.28 *
                  (math.sin(2 * math.pi * f * t) +
                      0.4 * math.sin(2 * math.pi * f * 2 * t)))
              .toDouble();
        }
      }

      final progressEvents = <int>[];
      final sw = Stopwatch()..start();
      final result = await analyzeSegmentInIsolate(
        samples: samples,
        sampleRate: sr,
        startPct: 0,
        endPct: 100,
        onProgress: progressEvents.add,
      );
      sw.stop();

      expect(sw.elapsedMilliseconds, lessThan(2500));
      expect(progressEvents.length, greaterThanOrEqualTo(20));
      expect(progressEvents.last, 100);
      expect(result.matches.first.kignit.id, KignitId.batiMajor);
      expect(result.matches.first.tonic, 7); // G
    });
  });

  group('Begena String Number Extractor', () {
    test('detects plucks and maps C Tizita Major strings 1-5 accurately', () {
      const sr = 16000;
      final targetStrings = [4, 2, 3, 1, 5];
      final targetFreqs = [196.00, 146.83, 164.81, 130.81, 220.00];
      const slotSamples = 6400;
      final pcm = Float32List(targetFreqs.length * slotSamples);

      for (var p = 0; p < targetFreqs.length; p++) {
        final f = targetFreqs[p];
        final base = p * slotSamples;
        for (var i = 0; i < slotSamples; i++) {
          final t = i / sr;
          final env = i < 160 ? i / 160.0 : math.exp(-t * 7.5);
          pcm[base + i] = (0.45 *
                  env *
                  (math.sin(2 * math.pi * f * t) +
                      0.35 * math.sin(2 * math.pi * f * 2 * t)))
              .toDouble();
        }
      }

      final tizitaMajor =
          kignits.firstWhere((k) => k.id == KignitId.tizitaMajor);
      final known = KignitMatch(kignit: tizitaMajor, tonic: 0, score: 95);

      final ascending = extractBegenaStringsSync(
        samples: pcm,
        sampleRate: sr,
        knownMatch: known,
        ordering: BegenaStringOrdering.ascendingScale,
      );

      expect(
        ascending.plucks.map((p) => p.stringNumber).toList(),
        equals(targetStrings),
      );
      expect(ascending.lines, isNotEmpty);
      expect(ascending.timelineGrid.length, 5);
      expect(ascending.timelineGrid.first.length, 24);
      expect(ascending.overallConfidence, greaterThan(50));

      // Verify Ethiopian Traditional Begena numbering: deg0->2, deg1->3, deg2->1, deg3->5, deg4->4
      final traditional = extractBegenaStringsSync(
        samples: pcm,
        sampleRate: sr,
        knownMatch: known,
        ordering: BegenaStringOrdering.traditionalBegena,
      );
      expect(
        traditional.plucks.map((p) => p.stringNumber).toList(),
        equals([5, 3, 1, 2, 4]),
      );
    });

    test('handles D Tizita Begena bass + ድርብ dyads into clean ነጠላ strings', () {
      const sr = 16000;
      final dTizita = kignits.firstWhere((k) => k.id == KignitId.tizitaMajor);
      final known = KignitMatch(kignit: dTizita, tonic: 2, score: 95); // D

      // Low to high the hymn books number the strings 2-3-1-5-4, so with D as
      // the home note: 2=D2, 3=E2, 1=F#2, 5=A2, 4=B2.
      final events = <(double f1, double? f2, int expected)>[
        (123.47, null, 4),
        (110.00, 293.66, 5), // A2 with a high note sounding above it
        (73.42, 146.83, 2), // D2 with its octave
        (82.41, null, 3),
        (92.50, 146.83 * 2, 1),
      ];
      const slot = 6400;
      final pcm = Float32List(events.length * slot);
      for (var idx = 0; idx < events.length; idx++) {
        final (f1, f2, _) = events[idx];
        final base = idx * slot;
        for (var i = 0; i < slot; i++) {
          final t = i / sr;
          final env = i < 160 ? i / 160.0 : math.exp(-t * 6.5);
          var sig = 0.42 * math.sin(2 * math.pi * f1 * t) +
              0.20 * math.sin(2 * math.pi * f1 * 2 * t);
          if (f2 != null) {
            sig += 0.25 * math.sin(2 * math.pi * f2 * t);
          }
          pcm[base + i] = env * sig;
        }
      }

      final extracted = extractBegenaStringsSync(
        samples: pcm,
        sampleRate: sr,
        knownMatch: known,
      );
      expect(
        extracted.plucks.map((p) => p.stringNumber).toList(),
        equals(events.map((e) => e.$3).toList()),
      );
    });

    test('runs auto-kignit + 60s string extraction in Isolate without stalling',
        () async {
      const sr = 16000;
      const totalSeconds = 60;
      final pcm = Float32List(sr * totalSeconds);
      // C Tizita Major phrase emphasizing tonic C3(130.81) & third E3(164.81)
      final freqs = [130.81, 130.81, 146.83, 164.81, 164.81, 196.00, 220.00, 130.81];
      const slotSamples = 6400;

      for (var base = 0, p = 0; base + slotSamples <= pcm.length; base += slotSamples, p++) {
        final f = freqs[p % freqs.length];
        for (var i = 0; i < slotSamples; i++) {
          final t = i / sr;
          final env = i < 160 ? i / 160.0 : math.exp(-t * 7.5);
          pcm[base + i] = (0.42 *
                  env *
                  (math.sin(2 * math.pi * f * t) +
                      0.35 * math.sin(2 * math.pi * f * 2 * t)))
              .toDouble();
        }
      }

      final stages = <String>{};
      final pcts = <int>[];
      final sw = Stopwatch()..start();
      final result = await extractBegenaStringsInIsolate(
        samples: pcm,
        sampleRate: sr,
        onProgress: (stage, pct) {
          stages.add(stage);
          pcts.add(pct);
        },
      );
      sw.stop();

      expect(sw.elapsedMilliseconds, lessThan(2500));
      expect(stages, containsAll(['separating', 'detecting', 'building']));
      expect(pcts.last, 100);
      expect(result.tuning.libraryId, 'tizita');
      expect(result.homePitchClass, 0);
      expect(result.plucks.length, greaterThan(50));
    });

    test('saves extracted BegenaSong into LibraryStore custom hymns', () async {
      SharedPreferences.setMockInitialValues({});
      final store = LibraryStore(initialAssetJson: '{"books":[],"songs":[]}');
      await store.load();

      final result = StringExtractionResult(
        tuning:
            kBegenaTunings.firstWhere((t) => t.libraryId == 'tizitaMinor'),
        homePitchClass: 2,
        plucks: const [],
        lines: const [
          ExtractedStringLine(
            chunks: ['423', '224'],
            confidence: 0.9,
            isUncertain: false,
          ),
        ],
        timelineGrid: List.generate(5, (_) => List.filled(24, false)),
        overallConfidence: 90,
        durationSeconds: 12.0,
      );

      final song = result.toBegenaSong(
        title: 'Abatachen Clip',
        zemari: 'Alemu Aga',
        customId: 'custom-abc12345',
      );
      await store.addCustomSong(song);

      expect(store.songById('custom-abc12345'), isNotNull);
      expect(store.isSaved('custom-abc12345'), isTrue);

      final reloaded = LibraryStore(initialAssetJson: '{"books":[],"songs":[]}');
      await reloaded.load();
      final song2 = reloaded.songById('custom-abc12345')!;
      expect(song2.strings.first, ['423', '224']);
      // The minor scale and the key it was heard in both survive.
      expect(song2.kignit, 'tizitaMinor');
      expect(song2.tuningNotes, [2, 4, 5, 9, 10]);

      final list = await reloaded.createSetlist('A', initialSongId: song2.id);
      await reloaded.renameCustomSong(song2.id, ' New name ');
      expect(reloaded.songById(song2.id)!.title, 'New name');
      expect(reloaded.songById(song2.id)!.tuningNotes, [2, 4, 5, 9, 10]);

      await reloaded.deleteCustomSong(song2.id);
      final after = LibraryStore(initialAssetJson: '{"books":[],"songs":[]}');
      await after.load();
      expect(after.songById(song2.id), isNull);
      expect(after.isSaved(song2.id), isFalse);
      expect(
        after.setlists.firstWhere((s) => s.id == list.id).songIds,
        isEmpty,
      );
    });

    test('hymns from the books cannot be deleted or renamed', () async {
      SharedPreferences.setMockInitialValues({});
      final store = LibraryStore(
        initialAssetJson: '{"books":[],"songs":[{"id":"h1","title":"A"}]}',
      );
      await store.load();
      await store.deleteCustomSong('h1');
      await store.renameCustomSong('h1', 'B');
      expect(store.songById('h1')?.title, 'A');
    });

    // Real begena strings lie around 60-125 Hz and buzz: nearly all the sound
    // is in the harmonics. Tuned a little off the piano, as players tune.
    for (final (id, home) in [
      ('selamta', 36.2),
      ('selamta', 35.4),
      ('tizita', 38.4),
      ('tizita', 35.0),
      ('anchihoye', 35.9),
      ('anchihoye', 37.0),
      ('anchihoye', 40.0),
      ('tizitaMinor', 38.0),
      ('batiMinor', 36.0),
    ]) {
      test('reads low, buzzing begena strings: $id at $home', () {
        const sr = 16000;
        const slot = 8000;
        final tuning = kBegenaTunings.firstWhere((t) => t.libraryId == id);
        const book = '2315423451342222315544113';
        final pcm = Float32List(book.length * slot);
        for (var p = 0; p < book.length; p++) {
          final degree = kBegenaStringOrder.indexOf(int.parse(book[p]));
          final midi = home + tuning.intervals[degree];
          final f = 440 * math.pow(2, (midi - 69) / 12);
          for (var i = 0; i < slot; i++) {
            final t = i / sr;
            var v = 0.02 * math.sin(2 * math.pi * f * t);
            for (var h = 2; h <= 12; h++) {
              v += math.sin(2 * math.pi * f * h * t + h) / h;
            }
            pcm[p * slot + i] =
                0.2 * v * (i < 160 ? i / 160 : math.exp(-t * 4));
          }
        }

        final result = extractBegenaStringsSync(samples: pcm, sampleRate: sr);
        expect(result.tuning.libraryId, id);
        expect(result.homePitchClass, home.round() % 12);
        expect(result.plucks.map((p) => p.stringNumber).join(), book);
        expect(result.lines.expand((l) => l.chunks).join(), book);

        final scale = result.withOrdering(BegenaStringOrdering.ascendingScale);
        expect(
          scale.lines.expand((l) => l.chunks).join(),
          [
            for (final d in book.split(''))
              kBegenaStringOrder.indexOf(int.parse(d)) + 1,
          ].join(),
        );
        // Saving always keeps the book numbering.
        expect(scale.toBegenaSong(title: 'x').strings.expand((l) => l).join(), book);
      });
    }

    test('silence gives no strings', () {
      final result = extractBegenaStringsSync(
        samples: Float32List(16000 * 3),
        sampleRate: 16000,
      );
      expect(result.plucks, isEmpty);
      expect(result.overallConfidence, 0);
    });
  });
}
