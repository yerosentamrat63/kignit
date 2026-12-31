import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kignit/core/begena_library.dart';
import 'package:kignit/core/history_store.dart';
import 'package:kignit/core/settings_store.dart';
import 'package:kignit/main.dart';
import 'package:kignit/services/analytics_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'widget_test.dart';

const String _sampleLibraryJson = '''
{
  "version": 1,
  "books": [
    {"id": "begena1", "nameAm": "በገና መዝሙሮች ቁ.1", "nameEn": "Begena Book 1"},
    {"id": "beteEnzira", "nameAm": "ቤተ-ዕንዚራ ጥራዝ 1", "nameEn": "Bete Enzira Vol. 1"}
  ],
  "songs": [
    {
      "id": "h1",
      "title": "በጌቴ ሴማኒ",
      "titleEn": "Begete Semani",
      "zemari": "መጋቤ ስብሐት ዓለሙ አጋ",
      "zemariEn": "Megabe Sibhat Alemu Aga",
      "kignit": "selamta",
      "level": 1,
      "book": "begena1",
      "page": 1,
      "strings": [["423", "224", "542", "222", "/2/"], ["423", "115", "113"]],
      "lyrics": ["በጌቴ ሴማኒ በአትክልቱ ቦታ /2/", "ለእኛ ሲል ጌታችን በዓለም ተንገላታ"]
    },
    {
      "id": "h2",
      "title": "አባታችን",
      "titleEn": "Abatachen",
      "zemari": "መጋቤ ስብሐት ዓለሙ አጋ",
      "zemariEn": "Megabe Sibhat Alemu Aga",
      "kignit": "selamta",
      "level": 2,
      "book": "begena1",
      "page": 1,
      "strings": [["4245", "313", "15423"]],
      "lyrics": ["አባታችን በሰማያት ላይ ያለህ"]
    },
    {
      "id": "h3",
      "title": "ስለ ቸርነትህ",
      "titleEn": "Sile Chernetih",
      "zemari": "ሊቀ መዘምራን ይልማ ኃይሉ",
      "zemariEn": "Liqe Mezemran Yilma Hayilu",
      "kignit": "chernet",
      "level": 3,
      "book": "beteEnzira",
      "page": 45,
      "strings": [],
      "lyrics": ["ስለ ቸርነትህ ምሥጋና ይግባህ"]
    }
  ]
}
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<({LibraryStore library, List<(String, Map<String, Object>)> events})>
      pumpLibraryApp(WidgetTester tester, {bool isAmharic = false}) async {
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({
      'kignit-onboarding-seen': true,
      'kignit-coach-detector': true,
      'kignit-coach-library': true,
      'kignit-coach-scales': true,
      'kignit-coach-tuner': true,
      'kignit-coach-history': true,
      'kignit-lang': isAmharic ? 'am' : 'en',
    });

    final settings = SettingsStore();
    final history = HistoryStore();
    final library = LibraryStore(initialAssetJson: _sampleLibraryJson);
    final events = <(String, Map<String, Object>)>[];
    AnalyticsService.instance.attachSink((name, params) async {
      events.add((name, params));
    });

    await Future.wait([settings.load(), history.load(), library.load()]);

    await tester.pumpWidget(
      KignitApp(
        settingsStore: settings,
        historyStore: history,
        libraryStore: library,
        audioInputService: FakeAudioInputService(),
      ),
    );
    await tester.pumpAndSettle();
    return (library: library, events: events);
  }

  test('LibraryStore filters, searches Amharic/English, saves, and counts retunes',
      () async {
    SharedPreferences.setMockInitialValues({});
    final store = LibraryStore(initialAssetJson: _sampleLibraryJson);
    await store.load();

    expect(store.allSongs.length, 3);

    // Search via English phonetics (including spelling variants q/k, i/e)
    store.setQuery('begete');
    expect(store.filteredSongs(isAmharic: false).map((s) => s.id), ['h1']);
    store.setQuery('abatachin');
    expect(store.filteredSongs(isAmharic: false).map((s) => s.id), ['h2']);
    store.setQuery('sele cherneteh');
    expect(store.filteredSongs(isAmharic: false).map((s) => s.id), ['h3']);

    // Search via Amharic homophone folding (ኃ -> ሀ) & compact space-less match
    store.setQuery('ይልማ ሀይሉ');
    expect(store.filteredSongs(isAmharic: true).map((s) => s.id), ['h3']);
    store.setQuery('በጌቴሴማኒ');
    expect(store.filteredSongs(isAmharic: true).map((s) => s.id), ['h1']);

    // Unified kignits: chernet normalizes to anchihoye
    expect(store.songById('h3')?.kignit, 'anchihoye');

    store.setQuery('');
    store.setOnlyWithStrings(true);
    expect(store.filteredSongs(isAmharic: false).length, 2);

    store.resetFilters();
    final sl = await store.createSetlist('Practice', initialSongId: 'h1');
    await store.toggleSongInSetlist(sl.id, 'h2');
    await store.toggleSongInSetlist(sl.id, 'h3');
    // h1 (selamta) -> h2 (selamta) -> h3 (chernet) => 1 retune
    expect(store.setlistRetuneCount(store.setlists.first), 1);
    expect(store.groupSetlistByKignit(store.setlists.first).length, 2);
  });

  test('hymns whose book names no kignit are not given one', () async {
    SharedPreferences.setMockInitialValues({});
    final store = LibraryStore();
    await store.load();
    // No book names these: ሰቀሉህ (h58) and ነፍሴ ሆይ (h209).
    for (final id in ['h58', 'h209']) {
      expect(store.songById(id)!.kignit, 'unknown', reason: id);
      expect(store.songById(id)!.canTune, isFalse, reason: id);
    }
    // Empty in Book 1, but Bete Enzira names them for the same singer.
    expect(store.songById('h28')!.kignit, 'selamta');
    expect(store.songById('h37')!.kignit, 'tizita');
    expect(store.songById('h147')!.kignit, 'tizitaMinor'); // ንዑስ ዋኔን
    expect(store.songById('h156')!.kignit, 'batiMinor'); // ንዑስ ባቲ
    expect(store.availableKignits.last, kUnknownKignit);

    // Unknown between two Selamta hymns: tuned once, never retuned.
    final list = await store.createSetlist('Mixed', initialSongId: 'h58');
    for (final id in ['h1', 'h209', 'h2', 'h12']) {
      await store.toggleSongInSetlist(list.id, id);
    }
    final setlist = store.setlists.first;
    expect(store.setlistRetuneCount(setlist), 1);
    final groups = store.groupSetlistByKignit(setlist);
    expect(groups.map((g) => g.canTune), [false, true, false, true, true]);
    expect(groups.map((g) => g.previousKignit),
        [null, null, 'selamta', 'selamta', 'selamta']);
    expect(groups.map((g) => g.needsRetune).skip(3), [false, true]);
  });

  test('bundled hymns carry the kignit printed in their own book header',
      () async {
    SharedPreferences.setMockInitialValues({});
    final store = LibraryStore();
    await store.load();
    expect(store.allSongs, hasLength(531));

    // These headers once ended up in the lyrics, leaving the default Selamta.
    const tizita = [
      'h191', 'h234', 'h253', 'h259', 'h261', 'h267', 'h293', 'h294', //
      'h299', 'h305', 'h306', 'h307', 'h308', 'h309', 'h310', 'h317',
      'h327', 'h328', 'h333', 'h334',
    ];
    for (final id in tizita) {
      expect(store.songById(id)!.kignit, 'tizita', reason: id);
    }
    expect(store.songById('h304')!.kignit, 'anchihoye');
    for (final song in store.allSongs) {
      for (final line in [song.title, ...song.lyrics]) {
        expect(line.contains('ቅኝት'), isFalse, reason: '${song.id}: $line');
      }
    }
  });

  testWidgets('Library 5-tab dock, filters, song reader, setlists, and TunerSong work end-to-end',
      (tester) async {
    final ctx = await pumpLibraryApp(tester);

    // Navigate to Library tab (2nd tab on FloatingDock)
    await tester.tap(find.bySemanticsLabel('Library'));
    await tester.pumpAndSettle();

    expect(find.text('3 hymns'), findsOneWidget);
    expect(find.text('በጌቴ ሴማኒ'), findsOneWidget);
    expect(find.text('ስለ ቸርነትህ'), findsOneWidget);

    // Search input actually filters songs live and clear resets
    await tester.enterText(
        find.byKey(const Key('library-search-input')), 'abatachin');
    await tester.pumpAndSettle();
    expect(find.text('1 hymn'), findsOneWidget);
    expect(find.text('አባታችን'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.text('3 hymns'), findsOneWidget);

    // Quick chip "With Strings"
    await tester.tap(find.text('With Strings'));
    await tester.pumpAndSettle();
    expect(find.text('2 hymns'), findsOneWidget);
    expect(find.text('ስለ ቸርነትህ'), findsNothing);

    // Open Filter Sheet -> confirm no Level filter -> Reset -> Show all 3
    await tester.tap(find.byKey(const Key('library-filter-btn')));
    await tester.pumpAndSettle();
    expect(find.text('Filters'), findsOneWidget);
    expect(find.text('LEVEL'), findsNothing);
    expect(find.text('Beginner'), findsNothing);
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show 3 hymns'));
    await tester.pumpAndSettle();
    expect(find.text('3 hymns'), findsOneWidget);

    // Open song detail -> verify string chips & lyrics & no book/page meta -> Tune for this song
    await tester.tap(find.text('በጌቴ ሴማኒ'));
    await tester.pumpAndSettle();
    expect(find.text('String numbers'), findsOneWidget);
    expect(find.textContaining('Begena Book 1'), findsNothing);
    expect(find.textContaining('p. 1'), findsNothing);
    expect(find.text('423'), findsNWidgets(2));
    expect(find.text('Tune for this song'), findsOneWidget);

    // Bookmark song & verify analytics
    await tester.tap(find.bySemanticsLabel('Saved'));
    await tester.pumpAndSettle();
    expect(ctx.library.isSaved('h1'), isTrue);

    // Route to TunerSong
    await tester.tap(find.text('Tune for this song'));
    await tester.pumpAndSettle();
    expect(find.text('TUNING FOR'), findsOneWidget);
    expect(find.text('STRINGS'), findsOneWidget);
    expect(find.text('በጌቴ ሴማኒ'), findsOneWidget);
    expect(
      ctx.events.any((e) => e.$1 == 'tune_for_song' && e.$2['song_id'] == 'h1'),
      isTrue,
    );

    // Return to My Hymns (Setlists & Saved)
    await tester.tap(find.bySemanticsLabel('Library'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.queue_music_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Saved (1)'), findsOneWidget);
  });
}
