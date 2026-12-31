import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kignit/core/begena_sampler.dart';
import 'package:kignit/core/ear_training.dart';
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

        // Still ringing after a third of a second, even at the top.
        double level(double at) =>
            _window(pcm, at, 1024).map((v) => v.abs()).reduce(math.max);
        expect(level(0.33) / level(0.02), greaterThan(0.12),
            reason: 'midi $midi fades too fast');
      }
    });

    test('stays within range and ends silently', () {
      final pcm = renderPlucks(playSteps(kignits.first, kScaleUpDown, 60));
      final peak = pcm.map((v) => v.abs()).reduce(math.max);
      expect(peak, inInclusiveRange(20000, 32767));
      expect(pcm.last.abs(), lessThan(50));
    });
  });

  group('recorded begena', () {
    final samples = [
      for (final f in begenaSampleFiles.entries)
        StringSample.fromWav(
            f.value, ByteData.sublistView(File(f.key).readAsBytesSync())),
    ];

    test('every note used in lessons is in tune and clearly heard', () {
      for (var midi = 31; midi <= 64; midi++) {
        final pcm = renderSamples([PluckedNote(midi.toDouble(), 0)], samples);
        final yin = yinDetect(_window(pcm, 0.2), kSynthSampleRate,
            minFreq: 40, maxFreq: 500)!;
        final cents =
            1200 * math.log(yin.freq / midiToHz(midi.toDouble())) / math.ln2;
        expect(cents.abs(), lessThan(15),
            reason: 'midi $midi heard as ${yin.freq} Hz');
      }
    });

    test('a whole scale plays without clipping and ends silently', () async {
      SharedPreferences.setMockInitialValues({});
      final store = EarProgressStore();
      await store.setInstrument(Instrument.begena);
      final pcm = renderSamples(
          store.voiced(playSteps(kignits.first, kScaleUpDown, 60)), samples);
      final peak = pcm.map((v) => v.abs()).reduce(math.max);
      expect(peak, inInclusiveRange(20000, 32767));
      expect(pcm.last.abs(), lessThan(200));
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

  test('instrument is remembered, with its own pitch', () async {
    SharedPreferences.setMockInitialValues({});
    final store = EarProgressStore();
    await store.load();
    expect(store.instrument, Instrument.kirar);
    await store.setPitch(TonePitch.high);
    await store.setInstrument(Instrument.begena);
    expect(store.pitch, TonePitch.low);
    expect(store.voiced(const [PluckedNote(60, 0)]).single.midi, 36);
    final reopened = EarProgressStore();
    await reopened.load();
    expect(reopened.instrument, Instrument.begena);
    await reopened.setInstrument(Instrument.kirar);
    expect(reopened.pitch, TonePitch.high);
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

  test('pitch moves by whole octaves, defaults to medium, and is remembered',
      () async {
    SharedPreferences.setMockInitialValues({});
    final store = EarProgressStore();
    await store.load();
    expect(store.pitch, TonePitch.medium);
    await store.setPitch(TonePitch.high);
    final moved = store.voiced(const [PluckedNote(64, 1.5)]).single;
    expect(moved.midi, 88);
    expect(moved.startSeconds, 1.5);
    final reopened = EarProgressStore();
    await reopened.load();
    expect(reopened.pitch, TonePitch.high);
  });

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
      expect(player.played.last.first.midi, 72);
      await tester.scrollUntilVisible(find.text('High'), 100);
      await tester.tap(find.text('High'));
      await tester.pump();
      expect(player.played, hasLength(2));
      expect(player.played.last.first.midi, 84);
      expect(find.textContaining('Correct!'), findsNothing);

      await tester.tap(find.text('Begena'));
      await tester.pump();
      expect(player.instruments.last, Instrument.begena);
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
