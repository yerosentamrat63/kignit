import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/ear_training.dart';
import '../core/instrument.dart';
import '../core/pitch.dart';
import '../core/pluck_synth.dart';
import '../l10n/app_strings.dart';
import '../services/analytics_service.dart';
import '../services/tone_player.dart';
import '../theme/kignit_theme.dart';
import '../widgets/ear_playback.dart';
import '../widgets/kignit_notice.dart';
import '../widgets/lyre_strings.dart';

Set<int> _pitchClasses(KignitTemplate kignit, int tonicMidi) =>
    scaleDegrees(kignit).map((d) => (tonicMidi + d) % 12).toSet();

/// Lesson list: listen first, then name tones, then name whole kignits.
class EarTrainingScreen extends StatelessWidget {
  const EarTrainingScreen({
    super.key,
    required this.strings,
    required this.progress,
    required this.player,
    required this.instrument,
  });

  final AppStrings strings;
  final EarProgressStore progress;
  final TonePlayer player;
  final Instrument instrument;

  /// Plays the home tone at the chosen pitch, with the chosen instrument.
  void _playHome() => unawaited(
        player
            .play(
              progress.voiced(
                [PluckedNote(homeMidi(progress.home).toDouble(), 0)],
                instrument,
              ),
              instrument,
            )
            .catchError((Object _) => false),
      );

  void _push(BuildContext context, Widget page) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final s = strings;

    Widget section(String title, String body) => Padding(
          padding: const EdgeInsets.fromLTRB(2, 24, 2, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: KignitTheme.display(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: c.ink,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                body,
                style: KignitTheme.mono(
                    fontSize: 11.5, color: c.mute, height: 1.45),
              ),
            ],
          ),
        );

    Widget lessons(LessonKind kind) {
      final list = earLessons.where((l) => l.kind == kind).toList();
      return Material(
        color: c.card,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: c.line),
        ),
        child: Column(
          children: [
            for (final (i, lesson) in list.indexed) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: c.line),
              _LessonRow(
                title: s.earLessonTitle(lesson),
                subtitle: s.earLessonSubtitle(lesson, home: progress.home),
                best: progress.bestFor(lesson.id),
                bestLabel: s.earBest,
                onTap: () => _push(
                  context,
                  EarQuizScreen(
                    lesson: lesson,
                    strings: s,
                    progress: progress,
                    player: player,
                    instrument: instrument,
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return ListenableBuilder(
      listenable: progress,
      builder: (context, _) => EarPage(
        title: s.earTitle,
        backLabel: s.backLabel,
        trailing: Text(
          s.instrumentName(instrument),
          style: KignitTheme.mono(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: c.mute,
          ),
        ),
        children: [
          Text(
            s.earLead,
            style: KignitTheme.mono(fontSize: 13, color: c.mute, height: 1.5),
          ),
          const SizedBox(height: 16),
          EarButton(
            label: s.earExploreTitle,
            icon: Icons.hearing_rounded,
            onPressed: () =>
                _push(
              context,
              EarExploreScreen(
                strings: s,
                progress: progress,
                player: player,
                instrument: instrument,
              ),
            ),
          ),
          const SizedBox(height: 14),
          TonePitchPicker(
            strings: s,
            store: progress,
            instrument: instrument,
            onChanged: _playHome,
          ),
          section('1. ${s.earToneSection}', s.earToneSectionBody(progress.home)),
          HomeTonePicker(
            strings: s,
            store: progress,
            onChanged: _playHome,
          ),
          const SizedBox(height: 12),
          lessons(LessonKind.tone),
          section('2. ${s.earKignitSection}', s.earKignitSectionBody),
          lessons(LessonKind.kignit),
          const SizedBox(height: 20),
          Text(
            switch (instrument) {
              Instrument.kirar => s.earSoundCredit,
              Instrument.begena => s.begenaSoundCredit,
            },
            style: KignitTheme.mono(fontSize: 11, color: c.mute, height: 1.5),
          ),
        ],
      ),
    );
  }
}

class _LessonRow extends StatelessWidget {
  const _LessonRow({
    required this.title,
    required this.subtitle,
    required this.best,
    required this.bestLabel,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final int? best;
  final String bestLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 12, 13),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: KignitTheme.display(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: c.ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: KignitTheme.mono(
                        fontSize: 11.5, color: c.mute, height: 1.4),
                  ),
                ],
              ),
            ),
            if (best != null) ...[
              const SizedBox(width: 10),
              Text(
                '$bestLabel $best/$kQuestionsPerLesson',
                style: KignitTheme.mono(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: best! >= 8 ? c.sage : c.mute,
                ),
              ),
            ],
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded, color: c.mute),
          ],
        ),
      ),
    );
  }
}

/// Free listening: hear each kignit, tap its tones, and read what sets it apart.
class EarExploreScreen extends StatefulWidget {
  const EarExploreScreen({
    super.key,
    required this.strings,
    required this.progress,
    required this.player,
    required this.instrument,
  });

  final AppStrings strings;
  final EarProgressStore progress;
  final TonePlayer player;
  final Instrument instrument;

  @override
  State<EarExploreScreen> createState() => _EarExploreScreenState();
}

class _EarExploreScreenState extends State<EarExploreScreen>
    with WidgetsBindingObserver, EarPlayback {
  int get _tonicMidi => homeMidi(widget.progress.home);

  KignitTemplate _kignit = kignits.first;
  int _phrase = 0;

  @override
  TonePlayer get tonePlayer => widget.player;

  @override
  EarProgressStore get earStore => widget.progress;

  @override
  Instrument get instrument => widget.instrument;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) setState(stopNotes);
  }

  void _playPhrase() {
    playNotes(playSteps(_kignit, kPhrases[_phrase], _tonicMidi));
    _phrase = (_phrase + 1) % kPhrases.length;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final s = widget.strings;
    final names = scaleNotes(_kignit, widget.progress.home, amharic: s.isAmharic);

    return EarPage(
      title: s.earExploreTitle,
      backLabel: s.backLabel,
      footer: Row(
        children: [
          Expanded(
            child: EarButton(
              label: s.earPlayScale,
              icon: Icons.play_arrow_rounded,
              onPressed: () =>
                  playNotes(playSteps(_kignit, kScaleUpDown, _tonicMidi)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: EarButton(
              label: s.earPlayPhrase,
              icon: Icons.music_note_rounded,
              primary: false,
              onPressed: _playPhrase,
            ),
          ),
        ],
      ),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final k in kignits)
              ChoiceChip(
                label: Text(k.localizedName(s.isAmharic)),
                selected: k.id == _kignit.id,
                showCheckmark: false,
                onSelected: (_) {
                  setState(() => _kignit = k);
                  playNotes(playSteps(k, kScaleUpDown, _tonicMidi));
                },
                labelStyle: KignitTheme.display(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: k.id == _kignit.id ? c.onAcc : c.ink,
                ),
                backgroundColor: c.chip,
                selectedColor: c.acc,
                side: BorderSide(color: c.chipBorder),
                shape: const StadiumBorder(),
              ),
          ],
        ),
        const SizedBox(height: 16),
        HomeTonePicker(
          strings: s,
          store: widget.progress,
          // Playing also redraws the strings and tone names in the new key.
          onChanged: () =>
              playNotes(playSteps(_kignit, kScaleUpDown, _tonicMidi)),
        ),
        const SizedBox(height: 18),
        LyreStrings(
          pitchNames: s.pitchNames,
          scalePitchClasses: _pitchClasses(_kignit, _tonicMidi),
          tonic: _tonicMidi % 12,
          livePitchClass: livePitchClass,
          pluckCount: pluckCount,
        ),
        const SizedBox(height: 18),
        Text(
          s.earTapTones,
          style: KignitTheme.mono(fontSize: 11.5, color: c.mute),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var step = 0; step < names.length; step++) ...[
              if (step > 0) const SizedBox(width: 6),
              Expanded(
                child: _AnswerTile(
                  label: names[step],
                  onTap: () =>
                      playNotes(playSteps(_kignit, [step], _tonicMidi)),
                ),
              ),
            ],
          ],
        ),
        if (isMuted) ...[
          const SizedBox(height: 14),
          _MutedNotice(strings: s),
        ],
        const SizedBox(height: 16),
        TonePitchPicker(
          strings: s,
          store: widget.progress,
          instrument: widget.instrument,
          onChanged: () =>
              playNotes(playSteps(_kignit, kScaleUpDown, _tonicMidi)),
        ),
        const SizedBox(height: 16),
        KignitNoticeBanner(
          icon: Icons.hearing_rounded,
          title: s.earListenFor,
          body: s.earHint(_kignit.id),
        ),
        const SizedBox(height: 12),
        Text(
          s.earPhraseNote,
          style: KignitTheme.mono(fontSize: 11, color: c.mute, height: 1.45),
        ),
      ],
    );
  }
}

class _MutedNotice extends StatelessWidget {
  const _MutedNotice({required this.strings});

  final AppStrings strings;

  @override
  Widget build(BuildContext context) => KignitNoticeBanner(
        icon: Icons.volume_off_rounded,
        title: strings.earMutedTitle,
        body: strings.earMutedBody,
        tone: KignitNoticeTone.warning,
      );
}

enum _AnswerState { normal, correct, wrong, faded }

class _AnswerTile extends StatelessWidget {
  const _AnswerTile({
    required this.label,
    required this.onTap,
    this.state = _AnswerState.normal,
  });

  final String label;
  final VoidCallback onTap;
  final _AnswerState state;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final (bg, border, fg, icon) = switch (state) {
      _AnswerState.correct => (
          c.sage.withValues(alpha: 0.18),
          c.sage,
          c.sage,
          Icons.check_rounded,
        ),
      _AnswerState.wrong => (
          c.dangerBg,
          c.dangerBorder,
          c.dangerFg,
          Icons.close_rounded,
        ),
      _AnswerState.faded => (c.card2, c.line, c.mute, null),
      _AnswerState.normal => (c.card, c.chipBorder, c.ink, null),
    };
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: border, width: 1.2),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: 56,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) Icon(icon, size: 16, color: fg),
                Text(
                  label,
                  style: KignitTheme.display(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ten questions: hear something, name it, then compare the answers by ear.
class EarQuizScreen extends StatefulWidget {
  const EarQuizScreen({
    super.key,
    required this.lesson,
    required this.strings,
    required this.progress,
    required this.player,
    required this.instrument,
    this.random,
  });

  final EarLesson lesson;
  final AppStrings strings;
  final EarProgressStore progress;
  final TonePlayer player;
  final Instrument instrument;
  final math.Random? random;

  @override
  State<EarQuizScreen> createState() => _EarQuizScreenState();
}

class _EarQuizScreenState extends State<EarQuizScreen>
    with WidgetsBindingObserver, EarPlayback {
  late final math.Random _random = widget.random ?? math.Random();
  late List<EarQuestion> _questions = _newQuestions();
  int _index = 0;
  int _score = 0;
  int? _picked;
  int? _heard;
  bool _finished = false;
  bool _newBest = false;

  List<EarQuestion> _newQuestions() =>
      buildQuestions(widget.lesson, _random, home: widget.progress.home);

  EarQuestion get _question => _questions[_index];
  bool get _isTone => widget.lesson.kind == LessonKind.tone;

  @override
  TonePlayer get tonePlayer => widget.player;

  @override
  EarProgressStore get earStore => widget.progress;

  @override
  Instrument get instrument => widget.instrument;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _playQuestion();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) setState(stopNotes);
  }

  void _playQuestion() => _playOption(_question.answer);

  void _playOption(int option) {
    _heard = option;
    playNotes(_question.notesFor(widget.lesson, option));
  }

  void _choose(int option) {
    if (_picked != null) {
      _playOption(option); // After answering, tiles become a comparison tool.
      return;
    }
    setState(() {
      _picked = option;
      if (option == _question.answer) _score++;
    });
  }

  Future<void> _next() async {
    stopNotes();
    if (_index + 1 < _questions.length) {
      setState(() {
        _index++;
        _picked = null;
      });
      _playQuestion();
      return;
    }
    setState(() => _finished = true);
    AnalyticsService.instance
        .logEarLesson(lessonId: widget.lesson.id, score: _score);
    final best = await widget.progress.record(widget.lesson.id, _score);
    if (mounted) setState(() => _newBest = best);
  }

  void _restart() {
    setState(() {
      _questions = _newQuestions();
      _index = 0;
      _score = 0;
      _picked = null;
      _finished = false;
      _newBest = false;
    });
    _playQuestion();
  }

  KignitTemplate _scaleOf(int option) => kignitById(
      widget.lesson.toneScale ?? widget.lesson.choices[option]);

  String _optionLabel(int option) {
    final s = widget.strings;
    if (!_isTone) return _scaleOf(option).localizedName(s.isAmharic);
    final offset = stepOffset(_scaleOf(option), widget.lesson.steps[option]);
    return s.pitchNames[(_question.tonicMidi + offset) % 12];
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    if (_finished) return _buildResult(context);

    final c = context.kignit;
    final picked = _picked;
    final answered = picked != null;
    final count = widget.lesson.optionCount;

    _AnswerState stateOf(int i) {
      if (picked == null) return _AnswerState.normal;
      if (i == _question.answer) return _AnswerState.correct;
      return i == picked ? _AnswerState.wrong : _AnswerState.faded;
    }

    Widget tile(int i) => Expanded(
          child: _AnswerTile(
            label: _optionLabel(i),
            state: stateOf(i),
            onTap: () => _choose(i),
          ),
        );
    final perRow = _isTone ? count : 2;

    return EarPage(
      title: s.earQuizTitle(widget.lesson),
      backLabel: s.backLabel,
      trailing: Text(
        '${_index + 1}/${_questions.length}',
        style: KignitTheme.mono(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: c.mute,
        ),
      ),
      footer: answered
          ? EarButton(
              label: _index + 1 < _questions.length ? s.earNext : s.earSeeScore,
              onPressed: _next,
            )
          : null,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: (_index + (answered ? 1 : 0)) / _questions.length,
            minHeight: 5,
            backgroundColor: c.track,
            valueColor: AlwaysStoppedAnimation<Color>(c.acc),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          _isTone ? s.earToneQuestion : s.earKignitQuestion,
          style: KignitTheme.display(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: c.ink,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          answered
              ? s.earCompareHint
              : (_isTone
                  ? s.earToneInstruction(s.pitchNames[_question.tonicMidi % 12])
                  : s.earKignitInstruction),
          style: KignitTheme.mono(fontSize: 12, color: c.mute, height: 1.45),
        ),
        const SizedBox(height: 18),
        SizedBox(
          height: 224,
          // The strings stay hidden until the answer is in, or they'd show it.
          child: answered
              ? LyreStrings(
                  pitchNames: s.pitchNames,
                  scalePitchClasses: _pitchClasses(
                      _scaleOf(_heard ?? _question.answer),
                      _question.tonicMidi),
                  tonic: _question.tonicMidi % 12,
                  livePitchClass: livePitchClass,
                  pluckCount: pluckCount,
                )
              : _ReplayPanel(
                  isPlaying: isPlaying,
                  label: isPlaying ? s.earPlaying : s.earPlayAgain,
                  onTap: _playQuestion,
                ),
        ),
        const SizedBox(height: 18),
        for (var row = 0; row < count; row += perRow) ...[
          if (row > 0) const SizedBox(height: 8),
          Row(
            children: [
              for (var i = row; i < math.min(row + perRow, count); i++) ...[
                if (i > row) const SizedBox(width: 8),
                tile(i),
              ],
            ],
          ),
        ],
        if (isMuted) ...[
          const SizedBox(height: 14),
          _MutedNotice(strings: s),
        ],
        if (answered) ...[
          const SizedBox(height: 16),
          KignitNoticeBanner(
            icon: picked == _question.answer
                ? Icons.check_rounded
                : Icons.hearing_rounded,
            title: picked == _question.answer
                ? s.earCorrect(_optionLabel(_question.answer))
                : s.earWrong(_optionLabel(_question.answer)),
            body: _isTone ? null : s.earHint(_scaleOf(_question.answer).id),
            tone: picked == _question.answer
                ? KignitNoticeTone.good
                : KignitNoticeTone.tip,
          ),
        ],
        const SizedBox(height: 18),
        TonePitchPicker(
          strings: s,
          store: widget.progress,
          instrument: widget.instrument,
          onChanged: () => _playOption(
              answered ? _heard ?? _question.answer : _question.answer),
        ),
      ],
    );
  }

  Widget _buildResult(BuildContext context) {
    final c = context.kignit;
    final s = widget.strings;
    return EarPage(
      title: s.earQuizTitle(widget.lesson),
      backLabel: s.backLabel,
      footer: Row(
        children: [
          Expanded(
            child: EarButton(
              label: s.earDone,
              primary: false,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: EarButton(label: s.earTryAgain, onPressed: _restart),
          ),
        ],
      ),
      children: [
        const SizedBox(height: 72),
        Text(
          '$_score/${_questions.length}',
          textAlign: TextAlign.center,
          style: KignitTheme.display(
            fontSize: 84,
            fontWeight: FontWeight.w800,
            color: _score >= 8 ? c.sage : c.ink,
            height: 1,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          s.earResult(_score),
          textAlign: TextAlign.center,
          style: KignitTheme.mono(fontSize: 13.5, color: c.mute, height: 1.5),
        ),
        if (_newBest) ...[
          const SizedBox(height: 14),
          Text(
            s.earNewBest,
            textAlign: TextAlign.center,
            style: KignitTheme.display(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: c.sage,
            ),
          ),
        ],
      ],
    );
  }
}

class _ReplayPanel extends StatelessWidget {
  const _ReplayPanel({
    required this.isPlaying,
    required this.label,
    required this.onTap,
  });

  final bool isPlaying;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Material(
      color: c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: c.line),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isPlaying ? c.sage : c.acc,
              ),
              child: Icon(
                isPlaying ? Icons.graphic_eq_rounded : Icons.play_arrow_rounded,
                size: 42,
                color: c.onAcc,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              label,
              style: KignitTheme.mono(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: c.mute,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
