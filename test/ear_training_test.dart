import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kignit/core/ear_training.dart';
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
  bool audible = true;

  @override
  Future<bool> play(List<PluckedNote> notes) async {
    played.add(notes);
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

  group('kirar sound', () {
    late List<KirarSample> kirar;
    setUpAll(() async => kirar = await loadKirarSamples());

    test('every note used in lessons is in tune at every pitch', () {
      final used = <int>{};
      for (final lesson in earLessons) {
        for (var seed = 0; seed < 40; seed++) {
          for (final q in buildQuestions(lesson, math.Random(seed))) {
            for (var o = 0; o < lesson.optionCount; o++) {
              used.addAll(q.notesFor(lesson, o).map((n) => n.midi.round()));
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
      for (final pitch in TonePitch.values) {
        for (final note in used) {
          final midi = note + pitch.semitones;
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
      for (final pitch in TonePitch.values) {
        final pcm = renderKirar(
            playSteps(kignits.first, kScaleUpDown, 60 + pitch.semitones),
            kirar);
        final peak = pcm.map((v) => v.abs()).reduce(math.max);
        expect(peak, inInclusiveRange(20000, 32767));
        expect(pcm.last.abs(), lessThan(50));
      }
    });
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
    expect(store.pitch, TonePitch.low);
    await store.setPitch(TonePitch.medium);
    final moved = store.atChosenPitch(const [PluckedNote(64, 1.5)]).single;
    expect(moved.midi, 64);
    expect(moved.startSeconds, 1.5);
    final reopened = EarProgressStore();
    await reopened.load();
    expect(reopened.pitch, TonePitch.medium);

    // A phone that had the removed High setting falls back to low.
    SharedPreferences.setMockInitialValues({'kignit-ear-octave': 'high'});
    final old = EarProgressStore();
    await old.load();
    expect(old.pitch, TonePitch.low);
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
    expect(AppStrings.of(false).earLessonSubtitle(tone, home: 7), 'G  B  D');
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

    Future<void> open(WidgetTester tester, EarLesson lesson) async {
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
