import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'instrument.dart';
import 'pitch.dart';
import 'pluck_synth.dart';

const int kQuestionsPerLesson = 10;
const int _middleC = 60;
const double _noteGap = 0.42;

/// The note to start a scale on for home tone [home] (0 is C). Tones from F
/// sharp up start below middle C, so every key stays in a singable range.
int homeMidi(int home) => _middleC + (home < 6 ? home : home - 12);

KignitTemplate kignitById(KignitId id) => kignits.firstWhere((k) => k.id == id);

/// Semitone offset of a scale step; step 5 is the tonic an octave up.
int stepOffset(KignitTemplate kignit, int step) {
  final degrees = scaleDegrees(kignit);
  return degrees[step % degrees.length] + 12 * (step ~/ degrees.length);
}

/// Notes of [steps] played one after another from [tonicMidi].
List<PluckedNote> playSteps(
  KignitTemplate kignit,
  List<int> steps,
  int tonicMidi, {
  double startAt = 0,
}) =>
    [
      for (var i = 0; i < steps.length; i++)
        PluckedNote(
          (tonicMidi + stepOffset(kignit, steps[i])).toDouble(),
          startAt + i * _noteGap,
        ),
    ];

const List<int> kScaleUpDown = [0, 1, 2, 3, 4, 5, 4, 3, 2, 1, 0];

/// Every phrase starts and ends on the tonic and uses all five tones. Some
/// kignits share the same tones and differ only in which one is home, so
/// without this they could not be told apart.
const List<List<int>> kPhrases = [
  [0, 0, 1, 2, 3, 4, 3, 2, 1, 0],
  [0, 2, 1, 3, 2, 4, 3, 1, 0],
  [0, 4, 3, 2, 3, 1, 2, 1, 0],
  [0, 1, 2, 1, 3, 4, 5, 4, 2, 1, 0],
  [0, 5, 4, 3, 2, 1, 2, 1, 0],
  [0, 3, 2, 3, 4, 3, 2, 1, 0, 0],
];

enum LessonKind { tone, kignit }

class EarLesson {
  const EarLesson.tone(this.id, KignitId scale, this.steps)
      : kind = LessonKind.tone,
        choices = const [],
        toneScale = scale;

  const EarLesson.kignit(this.id, this.choices)
      : kind = LessonKind.kignit,
        steps = const [],
        toneScale = null;

  final String id;
  final LessonKind kind;

  /// Tone lessons: the scale and which of its steps can be asked.
  final KignitId? toneScale;
  final List<int> steps;

  /// Kignit lessons: the kignits to choose between.
  final List<KignitId> choices;

  int get optionCount =>
      kind == LessonKind.tone ? steps.length : choices.length;
}

const List<EarLesson> earLessons = [
  EarLesson.tone('tone-tizita-3', KignitId.tizitaMajor, [0, 2, 3]),
  EarLesson.tone('tone-tizita', KignitId.tizitaMajor, [0, 1, 2, 3, 4]),
  EarLesson.tone('tone-ambassel', KignitId.ambassel, [0, 1, 2, 3, 4]),
  EarLesson.tone('tone-anchihoye', KignitId.anchihoye, [0, 1, 2, 3, 4]),
  EarLesson.kignit('kignit-2', [KignitId.tizitaMajor, KignitId.anchihoye]),
  EarLesson.kignit('kignit-4', [
    KignitId.tizitaMajor,
    KignitId.batiMajor,
    KignitId.ambassel,
    KignitId.anchihoye,
  ]),
  EarLesson.kignit('kignit-6', KignitId.values),
];

class EarQuestion {
  const EarQuestion({
    required this.answer,
    required this.tonicMidi,
    this.phrase = const [],
  });

  /// Index into the lesson's options.
  final int answer;
  final int tonicMidi;
  final List<int> phrase;

  /// What to play for option [option]; the question itself is `notesFor(answer)`.
  List<PluckedNote> notesFor(EarLesson lesson, int option) {
    if (lesson.kind == LessonKind.kignit) {
      return playSteps(kignitById(lesson.choices[option]), phrase, tonicMidi);
    }
    // Home tone first, a short pause, then the tone to name.
    final scale = kignitById(lesson.toneScale!);
    return [
      ...playSteps(scale, const [0], tonicMidi),
      ...playSteps(scale, [lesson.steps[option]], tonicMidi, startAt: 1.0),
    ];
  }
}

/// [home] is the home tone of tone lessons, 0 for C.
List<EarQuestion> buildQuestions(
  EarLesson lesson,
  math.Random rng, {
  int home = 0,
}) {
  // Every option comes up about equally often, in random order.
  final answers = [
    for (var i = 0; i < kQuestionsPerLesson; i++) i % lesson.optionCount,
  ]..shuffle(rng);
  return [
    for (final a in answers)
      EarQuestion(
        answer: a,
        // Tone lessons stay on the learner's home tone; kignit lessons move it
        // so the learner hears the shape, not one fixed pitch.
        tonicMidi: lesson.kind == LessonKind.tone
            ? homeMidi(home)
            : _middleC - 5 + rng.nextInt(10),
        phrase: lesson.kind == LessonKind.kignit
            ? kPhrases[rng.nextInt(kPhrases.length)]
            : const [],
      ),
  ];
}

/// How high the played tones are. Whole octaves only, so C is still C. Each
/// instrument offers two of these: Kirar low and medium, Begena low and high.
enum TonePitch {
  low,
  medium,
  high;

  /// The choices offered for [instrument].
  static List<TonePitch> choicesFor(Instrument instrument) =>
      switch (instrument) {
        // Mezmurs are not sung higher than an octave above the kirar's strings.
        Instrument.kirar => const [low, medium],
        // Two octaves up no longer sounds like a begena.
        Instrument.begena => const [low, high],
      };

  static TonePitch usualFor(Instrument instrument) => switch (instrument) {
        Instrument.kirar => low,
        // Where a begena is really tuned: its strings are about 50-105 Hz.
        Instrument.begena => low,
      };

  /// Semitones from the home tone's written octave. Kirar low is where its own
  /// strings are and medium an octave above. Begena strings are about two
  /// octaves lower than the written tones, and its two choices are an octave
  /// apart.
  int semitonesFor(Instrument instrument) => switch (instrument) {
        Instrument.kirar => this == low ? -12 : 0,
        Instrument.begena => this == low ? -24 : -12,
      };
}

/// Best score per lesson, the chosen pitch and home tone, kept on the phone.
class EarProgressStore extends ChangeNotifier {
  static const _key = 'kignit-ear-best';
  static String _pitchKey(Instrument instrument) => switch (instrument) {
        Instrument.kirar => 'kignit-ear-octave',
        Instrument.begena => 'kignit-ear-pitch-begena',
      };
  static const _homeKey = 'kignit-ear-home';

  Map<String, int> _best = {};
  final Map<Instrument, TonePitch> _pitch = {};

  int _home = 0;

  /// Each instrument keeps its own choice.
  TonePitch pitchOf(Instrument instrument) =>
      _pitch[instrument] ?? TonePitch.usualFor(instrument);

  /// Pitch class of the home tone, 0 for C. Both instruments share it.
  int get home => _home;

  Future<void> setHome(int value) async {
    if (value == _home) return;
    _home = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_homeKey, value);
  }

  Future<void> setPitch(Instrument instrument, TonePitch value) async {
    if (value == pitchOf(instrument)) return;
    _pitch[instrument] = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pitchKey(instrument), value.name);
  }

  /// [notes] as [instrument] plays them, at its chosen pitch. Begena strings are
  /// low and need a little longer each to be heard clearly. Kirar notes above
  /// its low setting are marked raised, so they use the raised recordings.
  List<PluckedNote> voiced(List<PluckedNote> notes, Instrument instrument) {
    final pitch = pitchOf(instrument);
    final shift = pitch.semitonesFor(instrument);
    final stretch = instrument == Instrument.begena ? 1.5 : 1.0;
    final raised = instrument == Instrument.kirar && pitch != TonePitch.low;
    return [
      for (final n in notes)
        PluckedNote(n.midi + shift, n.startSeconds * stretch,
            ringSeconds: n.ringSeconds, raised: raised),
    ];
  }

  int? bestFor(String lessonId) => _best[lessonId];

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final i in Instrument.values) {
        final saved = TonePitch.values.asNameMap()[prefs.getString(_pitchKey(i))];
        if (TonePitch.choicesFor(i).contains(saved)) _pitch[i] = saved!;
      }
      _home = (prefs.getInt(_homeKey) ?? 0) % 12;
      final raw = prefs.getString(_key);
      if (raw != null) _best = Map<String, int>.from(jsonDecode(raw) as Map);
    } catch (_) {
      _best = {};
    }
    notifyListeners();
  }

  /// Returns true when [score] beats the previous best.
  Future<bool> record(String lessonId, int score) async {
    final previous = _best[lessonId];
    if (previous != null && score <= previous) return false;
    _best[lessonId] = score;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(_best));
    return true;
  }
}
