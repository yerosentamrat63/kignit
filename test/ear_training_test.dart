import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kignit/core/begena_plucks.dart';
import 'package:kignit/core/ear_training.dart';
import 'package:kignit/core/instrument.dart';
import 'package:kignit/core/kirar_sampler.dart';
import 'package:kignit/core/pitch.dart';
import 'package:kignit/core/pluck_synth.dart';
import 'package:kignit/l10n/app_strings.dart';
import 'package:kignit/screens/ear_training_screen.dart';
import 'package:kignit/services/tone_player.dart';
import 'package:kignit/theme/kignit_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeTonePlayer implements TonePlayer {
  final List<List<PluckedNote>> played = [];
  final List<Instrument> instruments = [];
  bool audible = true;

  @override
  Future<bool> play(List<PluckedNote> notes, Instrument instrument) async {
    played.add(notes);
    instruments.add(instrument);
    return audible;
  }

  @override
  Future<void> stop() async {}
}

Float64List _window(Int16List pcm, double atSeconds, [int length = 4096]) {
  final start = (atSeconds * kSynthSampleRate).round();
  return Float64List.fromList(
      [for (var i = 0; i < length; i++) pcm[start + i] / 32768]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BegenaPlucks begena;
  late List<KirarSample> kirar;
  setUpAll(() async {
    begena = BegenaPlucks.fromWav(await rootBundle.load(kBegenaPlucksAsset));
    kirar = await loadKirarSamples();
  });

  /// Every written note the lessons, the home tones and the scale player use.
  Set<int> writtenNotes() {
    final used = <int>{};
    for (final lesson in earLessons) {
      for (var home = 0; home < 12; home++) {
        for (var seed = 0; seed < 40; seed++) {
          for (final q in buildQuestions(lesson, math.Random(seed), home: home)) {
            for (var o = 0; o < lesson.optionCount; o++) {
              used.addAll(q.notesFor(lesson, o).map((n) => n.midi.round()));
            }
          }
        }
      }
    }
    for (var home = 0; home < 12; home++) {
      for (final kignit in kignits) {
        used.addAll(playSteps(kignit, kScaleUpDown, homeMidi(home))
            .map((n) => n.midi.round()));
      }
    }
    return used;
  }

  /// The notes [instrument] really plays, at each pitch it offers.
  Set<int> playedNotes(Instrument instrument) => {
        for (final pitch in TonePitch.choicesFor(instrument))
          for (final note in writtenNotes())
            note + pitch.semitonesFor(instrument),
      };

  group('kirar sound', () {

    test('every note used in lessons is in tune at every pitch', () {
      final used = writtenNotes();
      for (final pitch in TonePitch.choicesFor(Instrument.kirar)) {
        for (final note in used) {
          final midi = note + pitch.semitonesFor(Instrument.kirar);
          final pcm = renderKirar([
            PluckedNote(midi.toDouble(), 0, raised: pitch != TonePitch.low)
          ], kirar);
          final hz = yinDetect(_window(pcm, 0.12), kSynthSampleRate,
                  minFreq: 70, maxFreq: 2000)!
              .freq;
          final cents =
              1200 * math.log(hz / midiToHz(midi.toDouble())) / math.ln2;
          expect(cents.abs(), lessThan(12), reason: 'midi $midi is $hz Hz');

          double level(double at) =>
              _window(pcm, at, 1024).map((v) => v.abs()).reduce(math.max);
          expect(level(0.25) / level(0.02), greaterThan(0.12),
              reason: 'midi $midi fades too fast');
        }
      }
    });

    test('low keeps the real strings; medium does not mix them in', () {
      final strings = [
        for (final s in kirar)
          if (!s.name.startsWith('up')) s,
      ];
      for (var midi = 43; midi <= 62; midi++) {
        final low = [PluckedNote(midi.toDouble(), 0)];
        expect(renderKirar(low, kirar), renderKirar(low, strings));
      }
      const c4 = [PluckedNote(60, 0, raised: true)];
      expect(renderKirar(c4, kirar), isNot(renderKirar(c4, strings)));
    });

    test('stays within range and ends silently', () {
      for (final pitch in TonePitch.choicesFor(Instrument.kirar)) {
        final pcm = renderKirar(
            playSteps(kignits.first, kScaleUpDown,
                60 + pitch.semitonesFor(Instrument.kirar)),
            kirar);
        final peak = pcm.map((v) => v.abs()).reduce(math.max);
        expect(peak, inInclusiveRange(20000, 32767));
        expect(pcm.last.abs(), lessThan(50));
      }
    });
  });

  group('plucked string sound', () {
    test('every note used in lessons is in tune', () {
      for (var midi = 55; midi <= 100; midi++) {
        final pcm = renderPlucks([PluckedNote(midi.toDouble(), 0)]);
        final hz = yinDetect(_window(pcm, 0.25), kSynthSampleRate,
                minFreq: 100, maxFreq: 3000)!
            .freq;
        final cents =
            1200 * math.log(hz / midiToHz(midi.toDouble())) / math.ln2;
        expect(cents.abs(), lessThan(8), reason: 'midi $midi heard as $hz Hz');
      }
    });

    test('every begena note used in lessons is in tune and rings', () {
      // The plucks are recorded at MIDI 31-63; the lowest and highest home
      // tones reach a little past that and are played slower or faster.
      final notes = playedNotes(Instrument.begena);
      expect(notes.reduce(math.min), greaterThanOrEqualTo(30));
      expect(notes.reduce(math.max), lessThanOrEqualTo(65));
      for (final midi in notes) {
        final pcm =
            renderPlucks([PluckedNote(midi.toDouble(), 0)], begena: begena);
        final sound = _window(pcm, 0.2, 12000);
        final period = kSynthSampleRate / midiToHz(midi.toDouble());

        // How badly the sound matches itself [lag] samples later: 0 is perfect.
        double mismatch(double lag) {
          final whole = lag.floor();
          final part = lag - whole;
          var diff = 0.0;
          var power = 0.0;
          for (var i = 0; i < 9000; i++) {
            final later = sound[i + whole] * (1 - part) +
                sound[i + whole + 1] * part;
            diff += (sound[i] - later) * (sound[i] - later);
            power += sound[i] * sound[i] + later * later;
          }
          return diff / power;
        }

        var best = 0;
        for (var cents = -40; cents <= 40; cents++) {
          if (mismatch(period * math.pow(2, cents / 1200)) <
              mismatch(period * math.pow(2, best / 1200))) {
            best = cents;
          }
        }
        expect(best.abs(), lessThan(10), reason: 'midi $midi is off pitch');
        // Strong overtones belong to a begena, but must not pass for the note.
        for (var k = 2; k <= 5; k++) {
          expect(mismatch(period / k) - mismatch(period), greaterThan(0.3),
              reason: 'midi $midi could be heard as its overtone $k');
        }

        double level(double at) =>
            _window(pcm, at, 2048).map((v) => v.abs()).reduce(math.max);
        expect(level(0.5) / level(0.03), greaterThan(0.15),
            reason: 'midi $midi fades too fast');
      }
    });

    test('stays within range and ends silently', () {
      for (final plucks in [null, begena]) {
        final pcm = renderPlucks(
          playSteps(kignits.first, kScaleUpDown, 48),
          begena: plucks,
        );
        final peak = pcm.map((v) => v.abs()).reduce(math.max);
        expect(peak, inInclusiveRange(20000, 32767));
        expect(pcm.last.abs(), lessThan(50));
      }
    });

    test('kirar and begena sound different', () {
      const note = [PluckedNote(55, 0)];
      expect(
        renderPlucks(note, begena: begena).take(20000),
        isNot(orderedEquals(renderPlucks(note).take(20000))),
      );
      expect(
        renderPlucks(note, begena: begena).take(20000),
        isNot(orderedEquals(renderKirar(note, kirar).take(20000))),
      );
    });
  });

  test('each lesson says exactly what can be chosen', () {
    final en = AppStrings.of(false);
    expect([for (final l in earLessons) en.earLessonTitle(l)], [
      'Level 1 · 3 tones',
      'Level 2 · Tizita (Major) tones',
      'Level 3 · Ambassel tones',
      'Level 4 · Anchihoye tones',
      'Level 1 · 2 kignits',
      'Level 2 · 4 kignits',
      'Level 3 · 6 kignits',
    ]);
    expect(en.earLessonSubtitle(earLessons[0]), 'Choose C, E or G');
    expect(en.earLessonSubtitle(earLessons[4]),
        'Choose Tizita (Major) or Anchihoye');
  });

  group('lessons', () {
    test('practice melodies stay in their kignit and centre on the tonic', () {
      for (final kignit in kignits) {
        for (final phrase in kPhrases) {
          expect(phrase.first, 0);
          expect(phrase.last, 0);
          expect(phrase.map((s) => s % 5).toSet(), {0, 1, 2, 3, 4});
          final hist = List<double>.filled(12, 0);
          for (final n in playSteps(kignit, phrase, 62)) {
            hist[n.midi.round() % 12]++;
          }
          final heard = {
            for (var i = 0; i < 12; i++)
              if (hist[i] > 0) i,
          };
          expect(
              heard, scaleDegrees(kignit).map((d) => (d + 62) % 12).toSet());
        }
      }
    });

    test('questions cover every option and only valid ones', () {
      for (final lesson in earLessons) {
        final qs = buildQuestions(lesson, math.Random(3));
        expect(qs, hasLength(kQuestionsPerLesson));
        expect(qs.map((q) => q.answer).toSet(),
            {for (var i = 0; i < lesson.optionCount; i++) i});
      }
    });

    test('only a better score replaces the best, and it is remembered',
        () async {
      SharedPreferences.setMockInitialValues({});
      final store = EarProgressStore();
      await store.load();
      expect(await store.record('kignit-2', 6), isTrue);
      expect(await store.record('kignit-2', 4), isFalse);
      final reopened = EarProgressStore();
      await reopened.load();
      expect(reopened.bestFor('kignit-2'), 6);
    });
  });

  test('pitch moves by whole octaves, defaults to low, and is remembered',
      () async {
    SharedPreferences.setMockInitialValues({});
    final store = EarProgressStore();
    await store.load();
    // Kirar: low (its own strings) by default, medium an octave up.
    expect(store.pitchOf(Instrument.kirar), TonePitch.low);
    expect(TonePitch.choicesFor(Instrument.kirar),
        [TonePitch.low, TonePitch.medium]);
    const note = [PluckedNote(64, 1)];
    final low = store.voiced(note, Instrument.kirar).single;
    expect(low.midi, 52);
    expect(low.raised, isFalse);
    await store.setPitch(Instrument.kirar, TonePitch.medium);
    final moved = store.voiced(note, Instrument.kirar).single;
    expect(moved.midi, 64);
    expect(moved.raised, isTrue);
    expect(moved.startSeconds, 1);
    // The begena keeps its own choice, and starts where one is really tuned.
    expect(store.pitchOf(Instrument.begena), TonePitch.low);
    expect(store.voiced(note, Instrument.begena).single.midi, 40);
    await store.setPitch(Instrument.begena, TonePitch.high);
    final begena = store.voiced(note, Instrument.begena).single;
    expect(begena.midi, 52);
    expect(begena.raised, isFalse);
    // Its low notes get more time each.
    expect(begena.startSeconds, 1.5);
    final reopened = EarProgressStore();
    await reopened.load();
    expect(reopened.pitchOf(Instrument.kirar), TonePitch.medium);
    expect(reopened.pitchOf(Instrument.begena), TonePitch.high);

    // A phone that had the removed kirar High setting falls back to low.
    SharedPreferences.setMockInitialValues({'kignit-ear-octave': 'high'});
    final old = EarProgressStore();
    await old.load();
    expect(old.pitchOf(Instrument.kirar), TonePitch.low);
  });

  test('home tone is remembered and moves tone lessons to that key', () async {
    SharedPreferences.setMockInitialValues({});
    final store = EarProgressStore();
    await store.load();
    expect(store.home, 0);
    await store.setHome(7);
    final reopened = EarProgressStore();
    await reopened.load();
    expect(reopened.home, 7);

    final tone = earLessons.first;
    for (var home = 0; home < 12; home++) {
      for (final q in buildQuestions(tone, math.Random(1), home: home)) {
        expect(q.tonicMidi % 12, home);
      }
    }
    expect(AppStrings.of(false).earLessonSubtitle(tone, home: 7),
        'Choose G, B or D');
    expect(AppStrings.of(false).earToneSectionBody(7),
        'You hear two tones. The first is always G. '
        'Pick which tone the second one was.');
    expect(AppStrings.of(true).earToneSectionBody(7),
        'ሁለት ድምፆች ይሰማሉ። የመጀመሪያው ሁልጊዜ ሶ ነው። '
        'ሁለተኛው የትኛው እንደሆነ ይምረጡ።');
    expect(AppStrings.of(false).earToneSectionBody(0), contains('always C.'));
  });

  for (final amharic in [false, true]) {
    testWidgets('choosing D plays and names the scale in D (am: $amharic)',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final player = FakeTonePlayer();
      final progress = EarProgressStore();
      await tester.pumpWidget(MaterialApp(
        theme: KignitTheme.buildTheme(KignitColors.light),
        home: EarExploreScreen(
          strings: AppStrings.of(amharic),
          progress: progress,
          player: player,
          instrument: Instrument.kirar,
        ),
      ));
      await tester.scrollUntilVisible(
          find.byKey(const ValueKey('home-tone-2')), 80);
      await tester.tap(find.byKey(const ValueKey('home-tone-2')));
      await tester.pump();
      expect(player.played.last.map((n) => n.midi).take(6),
          [50, 52, 54, 57, 59, 62]);
      expect(progress.home, 2);
      await tester.scrollUntilVisible(
          find.text(amharic ? 'ሬ′' : 'D′'), 80);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  group('quiz', () {
    late FakeTonePlayer player;
    late EarProgressStore progress;

    Future<void> open(
      WidgetTester tester,
      EarLesson lesson, {
      Instrument instrument = Instrument.kirar,
    }) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      player = FakeTonePlayer();
      progress = EarProgressStore();
      await tester.pumpWidget(MaterialApp(
        theme: KignitTheme.buildTheme(KignitColors.light),
        home: EarQuizScreen(
          lesson: lesson,
          strings: AppStrings.of(false),
          progress: progress,
          player: player,
          instrument: instrument,
          random: math.Random(1),
        ),
      ));
      await tester.pump();
    }

    testWidgets('plays, scores and saves a full lesson', (tester) async {
      final lesson = earLessons.firstWhere((l) => l.id == 'kignit-2');
      await open(tester, lesson);
      final answers = buildQuestions(lesson, math.Random(1));
      expect(player.played, hasLength(1));

      for (var i = 0; i < answers.length; i++) {
        // Miss the first one on purpose.
        final option = i == 0 ? 1 - answers[i].answer : answers[i].answer;
        final name = kignitById(lesson.choices[option]).name;
        await tester.tap(find.text(name).first);
        await tester.pump();
        if (i == 0) {
          expect(find.textContaining('It was '), findsOneWidget);
          final before = player.played.length;
          await tester.tap(find.text(name).first); // Compare by ear.
          await tester.pump();
          expect(player.played, hasLength(before + 1));
        } else {
          expect(find.textContaining('Correct!'), findsOneWidget);
        }
        await tester.tap(find.text(i == 9 ? 'See score' : 'Next'));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('9/10'), findsOneWidget);
      expect(progress.bestFor(lesson.id), 9);
    });

    testWidgets('changing the pitch replays the question at that pitch',
        (tester) async {
      await open(tester, earLessons.first);
      expect(player.played.last.first.midi, 48);
      await tester.scrollUntilVisible(find.text('Medium'), 100);
      await tester.tap(find.text('Medium'));
      await tester.pump();
      expect(player.played, hasLength(2));
      expect(player.played.last.first.midi, 60);
      expect(find.textContaining('Correct!'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('on begena the questions use the begena sound, lower down',
        (tester) async {
      await open(tester, earLessons.first, instrument: Instrument.begena);
      expect(player.instruments, [Instrument.begena]);
      expect(player.played.last.first.midi, 36);
      expect(find.text('Medium'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('tells the learner when media volume is off', (tester) async {
      await open(tester, earLessons.first);
      player.audible = false;
      await tester.pump(const Duration(seconds: 4));
      await tester.tap(find.text('Play again'));
      await tester.pump();
      await tester.pump();
      expect(find.text('No sound'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
