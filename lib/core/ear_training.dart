import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

/// How high the played tones are. Whole octaves only, so C is still C.
/// Low is where a kirar's own strings are; medium is an octave above. Mezmurs
/// are not sung higher than that.
enum TonePitch {
  low(-12),
  medium(0);

  const TonePitch(this.semitones);
  final int semitones;
}

/// Best score per lesson, the chosen pitch and home tone, kept on the phone.
class EarProgressStore extends ChangeNotifier {
  static const _key = 'kignit-ear-best';
  static const _pitchKey = 'kignit-ear-octave';
  static const _homeKey = 'kignit-ear-home';

  Map<String, int> _best = {};
  TonePitch _pitch = TonePitch.low;

  int _home = 0;

  TonePitch get pitch => _pitch;

  /// Pitch class of the home tone, 0 for C.
  int get home => _home;

  Future<void> setHome(int value) async {
    if (value == _home) return;
    _home = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_homeKey, value);
  }

  Future<void> setPitch(TonePitch value) async {
    if (value == _pitch) return;
    _pitch = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pitchKey, value.name);
  }

  /// [notes] moved to the chosen pitch.
  List<PluckedNote> atChosenPitch(List<PluckedNote> notes) => [
        for (final n in notes)
          PluckedNote(n.midi + _pitch.semitones, n.startSeconds,
              ringSeconds: n.ringSeconds, raised: _pitch != TonePitch.low),
      ];

  int? bestFor(String lessonId) => _best[lessonId];

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _pitch = TonePitch.values.asNameMap()[prefs.getString(_pitchKey)] ??
          TonePitch.low;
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
