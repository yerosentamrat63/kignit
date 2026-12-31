import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kignit/core/begena_library.dart';
import 'package:kignit/core/history_store.dart';
import 'package:kignit/core/settings_store.dart';
import 'package:kignit/l10n/app_strings.dart';
import 'package:kignit/main.dart';
import 'package:kignit/screens/setlists_screen.dart';
import 'package:kignit/screens/song_detail_screen.dart';
import 'package:kignit/screens/string_extract_screen.dart';
import 'package:kignit/screens/tuner_screen.dart';
import 'package:kignit/services/audio_input_service.dart';
import 'package:kignit/theme/kignit_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart' show FakeAudioInputService;

const _allGuidesSeen = <String, Object>{
  'kignit-onboarding-seen': true,
  'kignit-coach-detector': true,
  'kignit-coach-library': true,
  'kignit-coach-scales': true,
  'kignit-coach-tuner': true,
  'kignit-coach-history': true,
};

BegenaSong _extractedSong() => BegenaSong(
      id: 'custom-1',
      title: 'My clip',
      titleEn: 'My clip',
      zemari: '',
      zemariEn: '',
      kignit: 'tizitaMinor',
      level: 1,
      book: '',
      page: 1,
      strings: const [
        ['231', '542'],
      ],
      lyrics: const [],
      stringNotes: const [2, 4, 5, 9, 10], // D E F A A#
    );

/// A begena playing [numbers] in Tizita with D as the home string.
DecodedAudioFile _begenaClip(String numbers) {
  const sr = 16000;
  const slot = 8000;
  final pcm = Float32List(numbers.length * slot);
  for (var p = 0; p < numbers.length; p++) {
    final degree = kBegenaStringOrder.indexOf(int.parse(numbers[p]));
    final midi = 38 + const [0, 2, 4, 7, 9][degree];
    final f = 440 * math.pow(2, (midi - 69) / 12);
    for (var i = 0; i < slot; i++) {
      final t = i / sr;
      var v = 0.0;
      for (var h = 1; h <= 10; h++) {
        v += math.sin(2 * math.pi * f * h * t + h) / h;
      }
      pcm[p * slot + i] = 0.2 * v * (i < 160 ? i / 160 : math.exp(-t * 4));
    }
  }
  return DecodedAudioFile(
    fileName: 'My song.mp3',
    samples: pcm,
    sampleRate: sr,
    durationSeconds: pcm.length / sr,
    sourcePath: '',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void usePhoneSize(WidgetTester tester, {double height = 1688}) {
    tester.view.physicalSize = Size(780, height);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
  }

  Future<({HistoryStore history, LibraryStore library, FakeAudioInputService audio})>
      pumpApp(WidgetTester tester, {BegenaSong? song}) async {
    SharedPreferences.setMockInitialValues(_allGuidesSeen);
    final settings = SettingsStore();
    final history = HistoryStore();
    final library = LibraryStore(initialAssetJson: '{"books":[],"songs":[]}');
    final audio = FakeAudioInputService();
    await Future.wait([settings.load(), history.load(), library.load()]);
    if (song != null) await library.addCustomSong(song);
    await tester.pumpWidget(
      KignitApp(
        settingsStore: settings,
        historyStore: history,
        libraryStore: library,
        audioInputService: audio,
      ),
    );
    await tester.pumpAndSettle();
    return (history: history, library: library, audio: audio);
  }

  Future<void> detectSomething(
    WidgetTester tester,
    FakeAudioInputService audio,
  ) async {
    await tester.tap(find.text('Listen to Mezmur'));
    await tester.pump();
    for (final f in [261.63, 293.66, 329.63, 392.0, 440.0]) {
      audio.emitSine(f);
    }
    await tester.pump();
    await tester.tap(find.textContaining('Stop & Analyze'));
    await tester.pumpAndSettle();
  }

  testWidgets('cancelling the file picker keeps the result on screen',
      (tester) async {
    usePhoneSize(tester, height: 3600);
    final app = await pumpApp(tester);
    await detectSomething(tester, app.audio);
    expect(find.text('Detected Kignit'), findsOneWidget);

    await tester.tap(find.text('Upload Audio'));
    await tester.pumpAndSettle();
    expect(find.text('Detected Kignit'), findsOneWidget);

    // Choosing a file does replace it.
    app.audio.nextFile = _begenaClip('23');
    await tester.tap(find.text('Upload Audio'));
    await tester.pumpAndSettle();
    expect(find.text('Detected Kignit'), findsNothing);
  });

  testWidgets('clearing history asks first', (tester) async {
    usePhoneSize(tester);
    final app = await pumpApp(tester);
    await app.history.saveEntry(
      method: DetectionMethod.mic,
      duration: 5,
      matches: const [],
      histogram: List.filled(12, 0),
      totalNotes: 3,
    );
    await tester.tap(find.bySemanticsLabel('History'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    expect(find.text('Delete all history?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(app.history.entries, hasLength(1));

    await tester.tap(find.text('Clear all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(app.history.entries, isEmpty);
  });

  testWidgets('My Hymns changes language at once; songs can be renamed and deleted',
      (tester) async {
    usePhoneSize(tester);
    final app = await pumpApp(tester, song: _extractedSong());
    await tester.tap(find.bySemanticsLabel('Library'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.queue_music_rounded));
    await tester.pumpAndSettle();
    expect(find.text('No setlists yet'), findsOneWidget);

    Future<void> pickLanguage(String name) async {
      await tester.tap(find.byIcon(Icons.language_rounded).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
    }

    await pickLanguage('አማርኛ');
    expect(find.text('No setlists yet'), findsNothing);
    expect(find.text('እስካሁን Setlist አልተፈጠረም'), findsOneWidget);
    await pickLanguage('English');
    expect(find.text('No setlists yet'), findsOneWidget);

    await tester.tap(find.textContaining('Saved'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('My clip').first);
    await tester.pumpAndSettle();
    // Its own key and the minor scale, not C major.
    expect(find.textContaining('Tizita (Minor) · D E F A A#'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Better name');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(app.library.songById('custom-1')!.title, 'Better name');
    expect(find.text('Better name'), findsWidgets);

    await tester.tap(find.byIcon(Icons.delete_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Delete song?'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(app.library.songById('custom-1'), isNull);
    expect(find.text('Better name'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tuner uses the notes and numbers of an extracted song',
      (tester) async {
    usePhoneSize(tester, height: 2400);
    await tester.pumpWidget(
      MaterialApp(
        theme: KignitTheme.buildTheme(KignitColors.light),
        home: Scaffold(
          body: TunerScreen(
            strings: AppStrings.of(false),
            audioInput: FakeAudioInputService(),
            onOpenLanguage: () {},
            targetSong: _extractedSong(),
          ),
        ),
      ),
    );
    final texts = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data)
        .toList();
    expect(
      texts.sublist(texts.length - 10),
      ['2', 'D', '3', 'E', '1', 'F', '5', 'A', '4', 'A#'],
    );
  });

  testWidgets('tuner numbers hymns from the books 2-3-1-5-4, low to high',
      (tester) async {
    usePhoneSize(tester, height: 2400);
    for (final (kignit, notes) in [
      ('selamta', ['C', 'D', 'F', 'G', 'A']),
      ('tizita', ['C', 'D', 'E', 'G', 'A']),
      ('anchihoye', ['C', 'C#', 'F', 'F#', 'A']),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(kignit),
          theme: KignitTheme.buildTheme(KignitColors.light),
          home: Scaffold(
            body: TunerScreen(
              strings: AppStrings.of(false),
              audioInput: FakeAudioInputService(),
              onOpenLanguage: () {},
              targetSong: BegenaSong.fromJson({'id': 'h1', 'kignit': kignit}),
            ),
          ),
        ),
      );
      final texts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data)
          .toList();
      expect(texts.sublist(texts.length - 10), [
        for (var i = 0; i < 5; i++) ...['${kBegenaStringOrder[i]}', notes[i]],
      ]);
    }
  });

  testWidgets('a hymn with no known kignit offers no tuning', (tester) async {
    usePhoneSize(tester, height: 2400);
    SharedPreferences.setMockInitialValues({});
    // Real files only load outside the test's fake clock.
    final store = LibraryStore();
    await tester.runAsync(store.load);
    final list = await store.createSetlist('Mixed', initialSongId: 'h58');
    await store.toggleSongInSetlist(list.id, 'h209');
    final s = AppStrings.of(false);

    Future<void> show(Widget screen) async {
      await tester.pumpWidget(MaterialApp(
        key: UniqueKey(),
        theme: KignitTheme.buildTheme(KignitColors.light),
        home: screen,
      ));
      await tester.pumpAndSettle();
    }

    Widget detail(String id) => SongDetailScreen(
          songId: id,
          libraryStore: store,
          strings: s,
          onTuneForSong: (_) {},
        );

    await show(detail('h58'));
    expect(find.text('Kignit not known'), findsOneWidget);
    expect(find.text(s.kignitUnknownNote), findsOneWidget);
    expect(find.text(s.tuneForSongBtn), findsNothing);

    await show(detail('h1'));
    expect(find.text(s.tuneForSongBtn), findsOneWidget);
    expect(find.textContaining('C D F G A'), findsOneWidget);

    Widget setlist() => SetlistDetailScreen(
          setlistId: list.id,
          libraryStore: store,
          strings: s,
          onTuneForSong: (_) {},
        );
    await show(setlist());
    expect(find.text(s.startPracticeBtn), findsNothing);
    expect(find.text(s.tuneShortBtn), findsNothing);

    await store.toggleSongInSetlist(list.id, 'h1');
    await show(setlist());
    expect(find.text(s.startPracticeBtn), findsOneWidget);
    expect(find.text(s.tuneFirstLabel), findsOneWidget);
    expect(find.text(s.tuneShortBtn), findsOneWidget);
  });

  testWidgets('extractor shows, copies, renumbers and saves the numbers',
      (tester) async {
    usePhoneSize(tester, height: 2600);
    SharedPreferences.setMockInitialValues({});
    final library = LibraryStore(initialAssetJson: '{"books":[],"songs":[]}');
    await library.load();
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );

    await tester.runAsync(() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: KignitTheme.buildTheme(KignitColors.light),
          home: StringExtractScreen(
            audio: _begenaClip('231542345134'),
            rangeLabel: '0:00 – 0:06',
            strings: AppStrings.of(false),
            libraryStore: library,
            onOpenLanguage: () {},
            onTuneForSong: (_) {},
          ),
        ),
      );
      for (var i = 0; i < 100 && find.text('231542').evaluate().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await tester.pump();
      }
    });
    expect(find.text('231542'), findsOneWidget);
    expect(find.text('345134'), findsOneWidget);
    expect(find.text('D · Tizita · Wanen'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.copy_rounded));
    await tester.pump();
    expect(copied, contains('231542'));
    expect(find.text('String numbers copied'), findsOneWidget);
    expect(find.text('Saved to Library ✓'), findsNothing);

    await tester.tap(find.text('Begena (2-3-1-5-4)'));
    await tester.pump();
    expect(find.text('123451'), findsOneWidget);

    await tester.pumpAndSettle(const Duration(seconds: 3));
    await tester.tap(find.text('Save to Library'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'My song'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Practice');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final saved = library.savedSongs.single;
    expect(saved.title, 'Practice');
    expect(saved.strings.expand((l) => l).join(), '231542345134');
    expect(saved.tuningNotes, [2, 4, 6, 9, 11]);
    expect(find.text('Saved to Library ✓'), findsOneWidget);
  });
}
