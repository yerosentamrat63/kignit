import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kignit/core/audio_analyzer.dart';
import 'package:kignit/core/audio_preprocessor.dart';
import 'package:kignit/core/begena_library.dart';
import 'package:kignit/core/begena_string_extractor.dart';
import 'package:kignit/core/pitch.dart';
import 'package:kignit/services/audio_input_service.dart';
import 'package:kignit/services/youtube_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubAudioInputService implements AudioInputService {
  int decodeCalls = 0;

  @override
  Future<DecodedAudioFile> decodeAudioFile(
    String path, {
    String? displayName,
    int? startMs,
    int? endMs,
  }) async {
    decodeCalls++;
    return DecodedAudioFile(
      fileName: displayName ?? 'clip.m4a',
      samples: Float32List(16000),
      sampleRate: 16000,
      durationSeconds: 1.0,
      sourcePath: path,
    );
  }

  @override
  Future<DecodedAudioFile?> pickAndDecodeAudioFile() async => null;

  @override
  Future<void> startMicStream(void Function(AudioFrame frame) onFrame) async {}

  @override
  Future<void> stopMicStream() async {}

  @override
  void dispose() {}
}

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

      // Verify clean pitch recovery around C4 after anti-alias LPF + 65 Hz HPF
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
      // D Ambassel: D4(293.66), D#4(311.13), G4(392.00), A4(440.00), A#4(466.16)
      const freqs = [293.66, 293.66, 311.13, 392.00, 440.00, 466.16, 293.66];
      const noteSamples = sr ~/ 2;
      final raw = Float32List(freqs.length * noteSamples);
      for (var k = 0; k < freqs.length; k++) {
        for (var i = 0; i < noteSamples; i++) {
          final t = i / sr;
          raw[k * noteSamples + i] =
              0.04 * math.sin(2 * math.pi * freqs[k] * t) +
              0.015 * math.sin(2 * math.pi * freqs[k] * 2 * t) +
              0.18 * math.sin(2 * math.pi * 40.0 * t); // 40 Hz mains/stage hum
        }
      }

      final result = analyzeSamplesSync(raw, sr, 0, 100);
      expect(result.totalNotes, greaterThan(20));
      expect(result.matches.first.kignit.id, KignitId.ambassel);
      expect(result.matches.first.tonic, 2);
    });
  });

  group('Begena String Number Extractor', () {
    test('detects plucks and maps C Tizita Major strings 1-5 accurately', () {
      const sr = 16000;
      // C Tizita Major degrees: C(0)->1, D(2)->2, E(4)->3, G(7)->4, A(9)->5
      // Play sequence: 4 (G3=196), 2 (D3=146.83), 3 (E3=164.81), 1 (C3=130.81), 5 (A3=220)
      final targetStrings = [4, 2, 3, 1, 5];
      final targetFreqs = [196.00, 146.83, 164.81, 130.81, 220.00];
      const slotSamples = 6400; // 0.40s per pluck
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

      final extracted = extractBegenaStringsSync(
        samples: pcm,
        sampleRate: sr,
        knownMatch: known,
      );

      expect(extracted.plucks.map((p) => p.stringNumber).toList(),
          equals(targetStrings));
      expect(extracted.lines, isNotEmpty);
      expect(extracted.timelineGrid.length, 5);
      expect(extracted.timelineGrid.first.length, 24);
      expect(extracted.overallConfidence, greaterThan(50));

      final inverted = extractBegenaStringsSync(
        samples: pcm,
        sampleRate: sr,
        knownMatch: known,
        invertStrings: true,
      );
      expect(
        inverted.plucks.map((p) => p.stringNumber).toList(),
        equals(targetStrings.map((s) => 6 - s).toList()),
      );
    });

    test('saves extracted BegenaSong into LibraryStore custom hymns', () async {
      SharedPreferences.setMockInitialValues({});
      final store = LibraryStore(initialAssetJson: '{"books":[],"songs":[]}');
      await store.load();

      final tizitaMajor =
          kignits.firstWhere((k) => k.id == KignitId.tizitaMajor);
      final result = StringExtractionResult(
        kignitMatch: KignitMatch(kignit: tizitaMajor, tonic: 0, score: 90),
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
        customId: 'yt-abc12345',
      );
      await store.addCustomSong(song);

      expect(store.songById('yt-abc12345'), isNotNull);
      expect(store.isSaved('yt-abc12345'), isTrue);

      final reloaded = LibraryStore(initialAssetJson: '{"books":[],"songs":[]}');
      await reloaded.load();
      expect(reloaded.songById('yt-abc12345')?.strings.first, ['423', '224']);
    });
  });

  group('YouTubeService backend & AudioClipCache', () {
    test('searches backend and caches decoded clips across calls', () async {
      final tempDir = await Directory.systemTemp.createTemp('kignit_yt_test_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });

      var clipRequests = 0;
      final mockHttp = MockClient((req) async {
        if (req.url.path == '/yt/search') {
          return http.Response(
            jsonEncode({
              'results': [
                {
                  'id': 'dQw4w9WgXcQ',
                  'title': 'Abatachen Begena Mezmur',
                  'channel': 'Alemu Aga',
                  'durationSec': 185,
                  'thumbnailUrl': 'https://i.ytimg.com/vi/dQw4w9WgXcQ/hq.jpg',
                  'viewCount': 42000,
                },
              ],
            }),
            200,
          );
        }
        if (req.url.path == '/yt/clip') {
          clipRequests++;
          return http.Response.bytes(
            Uint8List.fromList(List<int>.filled(2048, 42)),
            200,
          );
        }
        return http.Response('not found', 404);
      });

      final audioInput = _StubAudioInputService();
      final service = YouTubeService(
        backendBaseUrl: 'https://yt.example.test',
        httpClient: mockHttp,
        cache: AudioClipCache(cacheDirectory: tempDir),
      );
      addTearDown(service.dispose);

      final results = await service.searchMezmurs('Abatachen');
      expect(results, hasLength(1));
      expect(results.first.title, 'Abatachen Begena Mezmur');
      expect(results.first.formattedDuration, '3:05');

      final firstClip = await service.fetchAndDecodeClip(
        video: results.first,
        startSeconds: 10,
        endSeconds: 40,
        audioInput: audioInput,
      );
      expect(firstClip.usedBackend, isTrue);
      expect(firstClip.fromCache, isFalse);
      expect(clipRequests, 1);
      expect(audioInput.decodeCalls, 1);

      // Second request with identical range hits memory cache: zero network & zero decode
      final secondClip = await service.fetchAndDecodeClip(
        video: results.first,
        startSeconds: 10,
        endSeconds: 40,
        audioInput: audioInput,
      );
      expect(secondClip.fromCache, isTrue);
      expect(clipRequests, 1);
      expect(audioInput.decodeCalls, 1);
    });
  });
}
