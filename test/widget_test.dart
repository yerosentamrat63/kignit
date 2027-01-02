import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kignit/core/begena_library.dart';
import 'package:kignit/core/history_store.dart';
import 'package:kignit/core/instrument.dart';
import 'package:kignit/core/settings_store.dart';
import 'package:kignit/main.dart';
import 'package:kignit/services/audio_input_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeAudioInputService implements AudioInputService {
  void Function(AudioFrame frame)? _onFrame;
  bool isStreaming = false;
  DecodedAudioFile? nextFile;

  @override
  Future<void> startMicStream(void Function(AudioFrame frame) onFrame) async {
    _onFrame = onFrame;
    isStreaming = true;
  }

  @override
  Future<void> stopMicStream() async {
    isStreaming = false;
    _onFrame = null;
  }

  void emitSine(double freq, {int sampleRate = 44100}) {
    final samples = Float64List(2048);
    for (var i = 0; i < samples.length; i++) {
      samples[i] = 0.5 * math.sin(2 * math.pi * freq * i / sampleRate);
    }
    _onFrame?.call(
      AudioFrame(samples: samples, sampleRate: sampleRate, rmsLevel: 0.35),
    );
  }

  @override
  Future<DecodedAudioFile?> pickAndDecodeAudioFile() async => nextFile;

  @override
  Future<DecodedAudioFile> decodeAudioFile(
    String path, {
    String? displayName,
    int? startMs,
    int? endMs,
  }) async {
    return nextFile ??
        DecodedAudioFile(
          fileName: displayName ?? 'sample.wav',
          samples: Float32List(16000),
          sampleRate: 16000,
          durationSeconds: 1.0,
          sourcePath: path,
        );
  }

  @override
  void dispose() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<({SettingsStore settings, HistoryStore history, FakeAudioInputService audio})>
      pumpApp(
    WidgetTester tester, {
    bool skipGuides = true,
  }) async {
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues(
      skipGuides
          ? {
              'kignit-onboarding-seen': true,
              'kignit-coach-detector': true,
              'kignit-coach-library': true,
              'kignit-coach-scales': true,
              'kignit-coach-tuner': true,
              'kignit-coach-history': true,
            }
          : {},
    );
    final settings = SettingsStore();
    final history = HistoryStore();
    final library = LibraryStore(
      initialAssetJson:
          '{"version":1,"books":[],"songs":[]}',
    );
    final audio = FakeAudioInputService();
    await Future.wait([settings.load(), history.load(), library.load()]);

    await tester.pumpWidget(
      KignitApp(
        settingsStore: settings,
        historyStore: history,
        libraryStore: library,
        audioInputService: audio,
      ),
    );
    if (skipGuides) {
      await tester.pumpAndSettle();
    } else {
      // Onboarding slide 0 has a repeating animation; pump a single frame.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }
    return (settings: settings, history: history, audio: audio);
  }

  Finder mainScrollable() => find
      .descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      )
      .first;

  Future<void> scrollDownTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      150.0,
      scrollable: mainScrollable(),
    );
    await tester.pumpAndSettle();
    if (tester.getCenter(finder).dy > 720) {
      await tester.drag(mainScrollable(), const Offset(0, -140));
      await tester.pumpAndSettle();
    }
  }

  Future<void> scrollUpTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      -150.0,
      scrollable: mainScrollable(),
    );
    await tester.pumpAndSettle();
    if (tester.getCenter(finder).dy > 720) {
      await tester.drag(mainScrollable(), const Offset(0, -140));
      await tester.pumpAndSettle();
    }
  }

  Future<void> scrollToTop(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.drag(mainScrollable(), const Offset(0, 400));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('Full user journey across Detector, Scales, Tuner, History & Language',
      (tester) async {
    final ctx = await pumpApp(tester);

    // 1. Detector idle screen
    expect(find.text('Listen to Mezmur'), findsOneWidget);
    expect(find.text('Upload Audio'), findsOneWidget);

    // Start recording & feed C4, D4, E4, G4, A4 frames
    await tester.tap(find.text('Listen to Mezmur'));
    await tester.pump();
    expect(ctx.audio.isStreaming, isTrue);

    for (final freq in [261.63, 261.63, 293.66, 329.63, 392.00, 440.00]) {
      ctx.audio.emitSine(freq);
    }
    await tester.pump();

    // The live tone count is on the first screen, above the floating dock.
    expect(find.text('6'), findsOneWidget);
    expect(find.text('tones heard'), findsOneWidget);
    expect(tester.getRect(find.text('tones heard')).bottom, lessThan(420));
    expect(
      tester.getRect(find.textContaining('Stop & Analyze')).bottom,
      lessThan(740),
    );

    expect(find.text('Tone graph'), findsNothing);

    // Stop & analyze
    await scrollUpTo(tester, find.textContaining('Stop & Analyze'));
    await tester.tap(find.textContaining('Stop & Analyze'));
    await tester.pumpAndSettle();

    await scrollDownTo(tester, find.text('Detected Kignit'));
    expect(find.text('Detected Kignit'), findsOneWidget);

    await scrollDownTo(tester, find.text('Tizita (Major)').first);
    expect(find.text('Tizita (Major)'), findsWidgets);
    expect(find.textContaining('1 – 1 – 1½ – 1 – 1½'), findsWidgets);
    expect(find.textContaining('Melancholic variant'), findsNothing);

    // Save to history
    await tester.scrollUntilVisible(
      find.byType(TextField),
      -200.0,
      scrollable: mainScrollable(),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Test Mezmur');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Saved to history ✓'), findsOneWidget);

    // 2. Navigate to Scales tab & switch tonic
    await tester.tap(find.bySemanticsLabel('Scales'));
    await tester.pumpAndSettle();
    expect(find.text('Tizita (Major)'), findsOneWidget);
    expect(find.textContaining('Nostalgic, sweet pentatonic mode'), findsNothing);
    await scrollDownTo(tester, find.text('Ambassel'));
    expect(find.text('Ambassel'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('TONIC'),
      -200.0,
      scrollable: mainScrollable(),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('TONIC'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('G').first);
    await tester.pumpAndSettle();
    expect(find.text('G′'), findsWidgets);

    // 3. Navigate to Tuner tab & emit A4
    await tester.tap(find.bySemanticsLabel('Tuner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start Tuner'));
    await tester.pump();

    for (var i = 0; i < 5; i++) {
      ctx.audio.emitSine(440.0);
    }
    await tester.pump();
    expect(find.text('440.0'), findsOneWidget);

    await tester.tap(find.text('Stop Tuner'));
    await tester.pumpAndSettle();
    expect(find.text('Start Tuner'), findsOneWidget);

    // 4. Navigate to History tab & expand saved entry
    await tester.tap(find.bySemanticsLabel('History'));
    await tester.pumpAndSettle();
    expect(find.text('Test Mezmur'), findsOneWidget);

    await tester.tap(find.text('Test Mezmur'));
    await tester.pumpAndSettle();
    await scrollDownTo(tester, find.text('Delete'));
    expect(find.text('Delete'), findsOneWidget);

    // 5. Open Language & Theme screen, switch to Amharic + Dark
    await scrollToTop(tester);
    await tester.tap(find.byKey(const Key('lang-button')));
    await tester.pumpAndSettle();
    expect(find.text('Language\nቋንቋ'), findsOneWidget);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(ctx.settings.isDark, isTrue);

    await tester.tap(find.text('አማርኛ'));
    await tester.pumpAndSettle();
    expect(ctx.settings.isAmharic, isTrue);
    expect(find.text('የቅኝት ታሪክ'), findsOneWidget);
  });

  testWidgets('Audio file upload -> waveform cropper -> isolate analysis',
      (tester) async {
    final ctx = await pumpApp(tester);

    const sr = 4000;
    const freqs = [261.63, 293.66, 329.63, 392.00, 440.00];
    final samples = Float32List(sr * 5);
    for (var i = 0; i < samples.length; i++) {
      final f = freqs[(i ~/ sr) % freqs.length];
      samples[i] = math.sin(2 * math.pi * f * i / sr).toDouble();
    }
    ctx.audio.nextFile = DecodedAudioFile(
      fileName: 'begena_sample.mp3',
      samples: samples,
      sampleRate: sr,
      durationSeconds: 5.0,
    );

    await tester.tap(find.text('Upload Audio'));
    await tester.pumpAndSettle();

    await scrollDownTo(tester, find.text('begena_sample.mp3'));
    expect(find.text('begena_sample.mp3'), findsOneWidget);

    await scrollDownTo(tester, find.text('Analyze This Segment'));
    await tester.tap(find.text('Analyze This Segment'));
    await tester.pump();

    // Wait for background Isolate to finish and pump frames between real-time yields
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      if (find.text('← Adjust segment').evaluate().isNotEmpty) break;
    }
    await tester.pumpAndSettle();

    if (find.text('Detected Kignit').evaluate().isEmpty) {
      await scrollDownTo(tester, find.text('Detected Kignit'));
    }
    expect(find.text('Detected Kignit'), findsOneWidget);
    expect(find.text('← Adjust segment'), findsOneWidget);
    await scrollDownTo(tester, find.text('Want better accuracy?'));
    expect(find.text('Want better accuracy?'), findsOneWidget);
    expect(
      find.textContaining('Play the mezmur in a background music app'),
      findsOneWidget,
    );
  });

  testWidgets(
      'Detector results persist across tab switches until re-recording, and tab switch stops active recording',
      (tester) async {
    final ctx = await pumpApp(tester);

    // 1. Record and analyze a mezmur
    await tester.tap(find.text('Listen to Mezmur'));
    await tester.pump();
    expect(ctx.audio.isStreaming, isTrue);

    for (final freq in [261.63, 261.63, 293.66, 329.63, 392.00, 440.00]) {
      ctx.audio.emitSine(freq);
    }
    await tester.pump();

    await scrollUpTo(tester, find.textContaining('Stop & Analyze'));
    await tester.tap(find.textContaining('Stop & Analyze'));
    await tester.pumpAndSettle();

    await scrollDownTo(tester, find.text('Detected Kignit'));
    expect(find.text('Detected Kignit'), findsOneWidget);

    // 2. Switch to Scales, Tuner, History and back to Detector
    await tester.tap(find.bySemanticsLabel('Scales'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Tuner'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('History'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Detector'));
    await tester.pumpAndSettle();

    // Detection results must still be present
    expect(find.text('Detected Kignit'), findsOneWidget);
    expect(find.text('Tizita (Major)'), findsWidgets);

    // 3. Re-recording replaces the old result and switching tabs stops active mic
    await scrollUpTo(tester, find.text('Listen to Mezmur'));
    await tester.tap(find.text('Listen to Mezmur'));
    await tester.pump();
    expect(ctx.audio.isStreaming, isTrue);
    expect(find.text('Detected Kignit'), findsNothing);

    ctx.audio.emitSine(293.66);
    await tester.pump();

    await tester.tap(find.bySemanticsLabel('Scales'));
    await tester.pumpAndSettle();
    expect(ctx.audio.isStreaming, isFalse);

    await tester.tap(find.bySemanticsLabel('Detector'));
    await tester.pumpAndSettle();
    await scrollDownTo(tester, find.text('Detected Kignit'));
    expect(find.text('Detected Kignit'), findsOneWidget);
  });

  testWidgets('Kirar hides the library and string extraction, and is remembered',
      (tester) async {
    final ctx = await pumpApp(tester);
    expect(ctx.settings.instrument, Instrument.begena);
    expect(find.bySemanticsLabel('Library'), findsOneWidget);

    await tester.tap(find.byKey(const Key('instrument-kirar')).first);
    await tester.pumpAndSettle();
    expect(ctx.settings.instrument, Instrument.kirar);
    expect(find.bySemanticsLabel('Library'), findsNothing);
    expect(
      (await SharedPreferences.getInstance()).getString('kignit-instrument'),
      'kirar',
    );

    // Every other tab still opens, and each one has the switch.
    for (final tab in ['Scales', 'Tuner', 'History', 'Detector']) {
      await tester.tap(find.bySemanticsLabel(tab));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('instrument-begena')), findsOneWidget);
    }

    // A finished upload offers the strings on begena only.
    const sr = 4000;
    const freqs = [261.63, 293.66, 329.63, 392.00, 440.00];
    final samples = Float32List(sr * 5);
    for (var i = 0; i < samples.length; i++) {
      samples[i] = math.sin(2 * math.pi * freqs[(i ~/ sr) % 5] * i / sr);
    }
    ctx.audio.nextFile = DecodedAudioFile(
      fileName: 'sample.mp3',
      samples: samples,
      sampleRate: sr,
      durationSeconds: 5.0,
    );
    await tester.tap(find.text('Upload Audio'));
    await tester.pumpAndSettle();
    expect(find.text('Extract Begena Strings'), findsNothing);
    await ctx.settings.setInstrument(Instrument.begena);
    await tester.pumpAndSettle();
    await scrollDownTo(tester, find.text('Extract Begena Strings'));
    expect(find.text('Extract Begena Strings'), findsOneWidget);
    expect(find.bySemanticsLabel('Library'), findsOneWidget);
  });

  testWidgets('First-launch Onboarding and per-tab Coach Marks flow',
      (tester) async {
    final ctx = await pumpApp(tester, skipGuides: false);

    // Slide 0: Hear the kignit (animated lyre)
    expect(find.text('Hear the kignit'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Slide 1: Tune by ear (live animated tuner demo)
    expect(find.text('Tune by ear'), findsOneWidget);
    expect(find.text('A'), findsOneWidget);
    expect(find.textContaining('Hz'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Slide 2: Learn the scales -> Next
    expect(find.text('Learn the scales'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));

    // Slide 3: Choose your look (Light / Dark mode) -> select Dark -> Get started
    expect(find.text('Choose your look'), findsOneWidget);
    await tester.tap(find.text('Dark'));
    await tester.pump();
    expect(ctx.settings.isDark, isTrue);

    expect(find.text('Get started'), findsOneWidget);
    await tester.tap(find.text('Get started'));
    await tester.pumpAndSettle();
    expect(ctx.settings.onboardingSeen, isTrue);

    // Detector Coach Marks (5 steps)
    expect(find.text('1 / 5'), findsOneWidget);
    expect(find.text('See the scale'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    expect(find.text('2 / 5'), findsOneWidget);
    expect(find.text('Detect a mezmur'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    expect(find.text('3 / 5'), findsOneWidget);
    expect(find.text('Everything in reach'), findsOneWidget);
    expect(find.text('Browse every kignit by tonic'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    expect(find.text('4 / 5'), findsOneWidget);
    expect(find.text('Pick your instrument'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    expect(find.text('5 / 5'), findsOneWidget);
    expect(find.text('Switch language'), findsOneWidget);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    expect(ctx.settings.isCoachSeen('detector'), isTrue);
    expect(find.text('5 / 5'), findsNothing);

    // Scales Coach Marks (2 tab-specific steps only)
    await tester.tap(find.bySemanticsLabel('Scales'));
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);
    expect(find.text('Pick a tonic'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    expect(find.text('Read the scale'), findsOneWidget);
    expect(find.text('Everything in reach'), findsNothing);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    expect(ctx.settings.isCoachSeen('scales'), isTrue);

    // Tuner Coach Marks (2 tab-specific steps only)
    await tester.tap(find.bySemanticsLabel('Tuner'));
    await tester.pumpAndSettle();
    expect(find.text('1 / 2'), findsOneWidget);
    expect(find.text('Read the needle'), findsOneWidget);
    await tester.tap(find.text('SKIP'));
    await tester.pumpAndSettle();
    expect(ctx.settings.isCoachSeen('tuner'), isTrue);

    // History Coach Marks only appear when there is at least 1 entry
    await tester.tap(find.bySemanticsLabel('History'));
    await tester.pumpAndSettle();
    expect(find.text('Open a result'), findsNothing);
  });
}
