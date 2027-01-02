import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/begena_library.dart';
import '../core/begena_string_extractor.dart';
import '../core/pitch.dart';
import '../l10n/app_strings.dart';
import '../services/audio_input_service.dart';
import '../services/begena_note_model.dart';
import '../theme/kignit_theme.dart';
import '../widgets/kignit_dialogs.dart';
import '../widgets/kignit_notice.dart';
import '../widgets/strings_scope.dart';

class StringExtractScreen extends StatefulWidget {
  const StringExtractScreen({
    super.key,
    required this.audio,
    required this.rangeLabel,
    required this.strings,
    required this.libraryStore,
    required this.onOpenLanguage,
    required this.onTuneForSong,
    this.knownMatch,
  });

  final DecodedAudioFile audio;
  final String rangeLabel;
  final AppStrings strings;
  final LibraryStore libraryStore;
  final VoidCallback onOpenLanguage;
  final void Function(BegenaSong song) onTuneForSong;
  final KignitMatch? knownMatch;

  @override
  State<StringExtractScreen> createState() => _StringExtractScreenState();
}

class _StringExtractScreenState extends State<StringExtractScreen> {
  String _stage = 'separating';
  int _progress = 10;
  bool _cancelled = false;
  BegenaStringOrdering _ordering = BegenaStringOrdering.traditionalBegena;
  bool _savedToLibrary = false;
  String? _error;

  StringExtractionResult? _result;
  late final Future<BegenaNoteFinder?> _noteFinder = loadBegenaNoteFinder();

  @override
  void initState() {
    super.initState();
    unawaited(_runExtractionPipeline());
  }

  Future<void> _runExtractionPipeline() async {
    try {
      final extracted = await extractBegenaStringsInIsolate(
        samples: widget.audio.samples,
        sampleRate: widget.audio.sampleRate,
        knownMatch: widget.knownMatch,
        ordering: _ordering,
        findNotes: await _noteFinder,
        onProgress: (stage, pct) {
          if (!mounted || _cancelled) return;
          setState(() {
            _stage = stage;
            _progress = pct.clamp(5, 99);
          });
        },
      );
      if (!mounted || _cancelled) return;
      setState(() {
        _result = extracted;
        _progress = 100;
      });
    } catch (e) {
      if (!mounted || _cancelled) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _toggleOrdering(BegenaStringOrdering next) {
    setState(() {
      _ordering = next;
      _result = _result?.withOrdering(next);
    });
  }

  /// The file name without its ending, e.g. ".mp3".
  String get _defaultTitle {
    final name = widget.audio.fileName;
    final short = name.replaceFirst(RegExp(r'\.[A-Za-z0-9]{2,4}$'), '').trim();
    return short.isEmpty ? name : short;
  }

  Future<void> _saveToLibrary() async {
    final res = _result;
    if (res == null || _savedToLibrary) return;
    final name = await askSongName(
      context,
      strings: StringsScope.of(context, widget.strings),
      initial: _defaultTitle,
    );
    if (name == null || !mounted || _savedToLibrary) return;
    final song = res.toBegenaSong(title: name);
    await widget.libraryStore.addCustomSong(song, markSaved: true);
    if (mounted) {
      setState(() => _savedToLibrary = true);
    }
  }

  void _tuneForSong() {
    final res = _result;
    if (res == null) return;
    final song = res.toBegenaSong(title: _defaultTitle);
    Navigator.of(context).popUntil((route) => route.isFirst);
    widget.onTuneForSong(song);
  }

  void _copyStringsToClipboard(StringExtractionResult res) {
    final text = res.lines.map((l) => l.chunks.join('  ')).join('\n');
    unawaited(Clipboard.setData(ClipboardData(text: text)));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          StringsScope.of(context, widget.strings).stringsCopiedMsg,
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final s = StringsScope.of(context, widget.strings);
    final res = _result;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: res == null
            ? _buildProgressBody(context, c, s)
            : _buildResultBody(context, c, s, res),
      ),
    );
  }

  Widget _buildProgressBody(
    BuildContext context,
    KignitColors c,
    AppStrings s,
  ) {
    final stepOrder = ['separating', 'detecting', 'building'];
    final activeIdx = stepOrder.indexOf(_stage).clamp(0, 2);
    final stepLabels = [
      s.stepSeparateBegena,
      s.stepDetectPitches,
      s.stepBuildNumbers,
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _BackCircle(
                onTap: () {
                  _cancelled = true;
                  Navigator.of(context).maybePop();
                },
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.extractEyebrow.toUpperCase(),
                      style: KignitTheme.mono(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: c.mute,
                        letterSpacing: 1.8,
                      ),
                    ),
                    const SizedBox(height: 2),
                    RichText(
                      text: TextSpan(
                        style: KignitTheme.display(
                          fontSize: 27,
                          fontWeight: FontWeight.w800,
                          color: c.ink,
                          letterSpacing: s.isAmharic ? -0.3 : -0.8,
                        ),
                        children: [
                          TextSpan(text: '${s.extractProgressTitleA} '),
                          TextSpan(
                            text: s.extractProgressTitleB,
                            style: TextStyle(color: c.dim),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: c.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.audio.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KignitTheme.display(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: c.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.rangeLabel,
                  style: KignitTheme.mono(fontSize: 11.5, color: c.mute),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          if (_error != null) ...[
            KignitNoticeBanner(
              icon: Icons.error_outline_rounded,
              title: _error!,
              body: '',
              tone: KignitNoticeTone.warning,
            ),
            const Spacer(),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: c.card,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: c.line),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < stepLabels.length; i++) ...[
                    _PipelineStepRow(
                      label: stepLabels[i],
                      state: i < activeIdx
                          ? _StepState.done
                          : (i == activeIdx
                              ? _StepState.active
                              : _StepState.pending),
                    ),
                    if (i + 1 < stepLabels.length) const SizedBox(height: 12),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          stepLabels[activeIdx],
                          style: KignitTheme.mono(fontSize: 11, color: c.mute),
                        ),
                      ),
                      Text(
                        '$_progress%',
                        style: KignitTheme.mono(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: c.ink,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: _progress / 100.0,
                      minHeight: 8,
                      backgroundColor: c.track,
                      valueColor: AlwaysStoppedAnimation<Color>(c.acc),
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
          ],

          SizedBox(
            height: 52,
            child: OutlinedButton(
              onPressed: () {
                _cancelled = true;
                Navigator.of(context).maybePop();
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: c.ink,
                side: BorderSide(color: c.acc, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(26),
                ),
              ),
              child: Text(
                s.cancelBtn,
                style: KignitTheme.display(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: c.ink,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultBody(
    BuildContext context,
    KignitColors c,
    AppStrings s,
    StringExtractionResult res,
  ) {
    final kignitLabel =
        '${s.pitchNames[res.homePitchClass]} · ${kignitMetaOf(res.tuning.libraryId).label(s.isAmharic)}';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _BackCircle(onTap: () => Navigator.of(context).maybePop()),
              Material(
                color: c.card,
                shape: const CircleBorder(),
                child: InkWell(
                  onTap: widget.onOpenLanguage,
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: c.line),
                    ),
                    child:
                        Icon(Icons.language_rounded, size: 19, color: c.ink),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            s.extractEyebrow.toUpperCase(),
            style: KignitTheme.mono(
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              color: c.mute,
              letterSpacing: 1.8,
            ),
          ),
          const SizedBox(height: 4),
          RichText(
            text: TextSpan(
              style: KignitTheme.display(
                fontSize: 32,
                fontWeight: FontWeight.w800,
                color: c.ink,
                letterSpacing: s.isAmharic ? -0.3 : -1.0,
              ),
              children: [
                TextSpan(text: '${s.extractResultTitleA} '),
                TextSpan(
                  text: s.extractResultTitleB,
                  style: TextStyle(color: c.dim),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${widget.audio.fileName} · ${widget.rangeLabel}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: KignitTheme.mono(fontSize: 12, color: c.mute),
          ),
          const SizedBox(height: 18),

          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: c.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        kignitLabel,
                        style: KignitTheme.display(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: c.ink,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: c.sage.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        s.confidenceLabel(res.overallConfidence),
                        style: KignitTheme.mono(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: c.sage,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: res.overallConfidence / 100.0,
                    minHeight: 7,
                    backgroundColor: c.track,
                    valueColor: AlwaysStoppedAnimation<Color>(c.sage),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: c.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.stringsOverTimeLabel.toUpperCase(),
                  style: KignitTheme.mono(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: c.mute,
                    letterSpacing: 1.4,
                  ),
                ),
                const SizedBox(height: 12),
                for (var row = 0; row < res.timelineGrid.length; row++) ...[
                  Row(
                    children: [
                      SizedBox(
                        width: 18,
                        child: Text(
                          '${row + 1}',
                          style: KignitTheme.mono(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: c.mute,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Row(
                          children: [
                            for (var col = 0;
                                col < res.timelineGrid[row].length;
                                col++)
                              Expanded(
                                child: Container(
                                  height: 14,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 1.2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: res.timelineGrid[row][col]
                                        ? c.sage
                                        : c.track,
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (row + 1 < res.timelineGrid.length)
                    const SizedBox(height: 6),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: c.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.stringNumbersHeading.toUpperCase(),
                        style: KignitTheme.mono(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: c.mute,
                          letterSpacing: 1.4,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () => _toggleOrdering(
                        _ordering == BegenaStringOrdering.traditionalBegena
                            ? BegenaStringOrdering.ascendingScale
                            : BegenaStringOrdering.traditionalBegena,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: _ordering ==
                                  BegenaStringOrdering.traditionalBegena
                              ? c.acc
                              : c.chip,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: c.chipBorder),
                        ),
                        child: Text(
                          _ordering == BegenaStringOrdering.traditionalBegena
                              ? s.orderingTraditional
                              : s.orderingAscending,
                          style: KignitTheme.mono(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: _ordering ==
                                    BegenaStringOrdering.traditionalBegena
                                ? c.onAcc
                                : c.ink,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      onPressed: () => _copyStringsToClipboard(res),
                      icon: Icon(Icons.copy_rounded, size: 18, color: c.mute),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (res.lines.isEmpty)
                  Text(
                    s.noNotesWarning,
                    style: KignitTheme.display(fontSize: 14, color: c.mute),
                  )
                else
                  for (final line in res.lines) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: line.chunks.map((chunk) {
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: line.isUncertain ? c.card2 : c.chip,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: line.isUncertain
                                        ? c.dash
                                        : c.chipBorder,
                                    width: line.isUncertain ? 1.2 : 1,
                                  ),
                                ),
                                child: Text(
                                  chunk,
                                  style: KignitTheme.mono(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: c.ink,
                                    letterSpacing: 1.6,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          if (line.isUncertain) ...[
                            const SizedBox(height: 4),
                            Text(
                              s.checkByEarLabel,
                              style: KignitTheme.mono(
                                fontSize: 10.5,
                                color: c.dim,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          KignitNoticeBanner(
            icon: Icons.hearing_rounded,
            title: s.extractWarningBanner,
            body: '',
            tone: KignitNoticeTone.tip,
          ),
          const SizedBox(height: 18),

          SizedBox(
            height: 54,
            child: ElevatedButton.icon(
              onPressed: _savedToLibrary ? null : _saveToLibrary,
              style: ElevatedButton.styleFrom(
                backgroundColor: _savedToLibrary ? c.sage : c.acc,
                foregroundColor: c.onAcc,
                disabledBackgroundColor: c.sage,
                disabledForegroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(27),
                ),
              ),
              icon: Icon(
                _savedToLibrary
                    ? Icons.check_rounded
                    : Icons.bookmark_add_rounded,
                size: 20,
              ),
              label: Text(
                _savedToLibrary ? s.savedToLibraryBtn : s.saveToLibraryBtn,
                style: KignitTheme.display(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: _savedToLibrary ? Colors.white : c.onAcc,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 54,
            child: OutlinedButton.icon(
              onPressed: _tuneForSong,
              style: OutlinedButton.styleFrom(
                foregroundColor: c.ink,
                side: BorderSide(color: c.acc, width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(27),
                ),
              ),
              icon: const Icon(Icons.tune_rounded, size: 20),
              label: Text(
                s.tuneForSongBtn,
                style: KignitTheme.display(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: c.ink,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BackCircle extends StatelessWidget {
  const _BackCircle({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Material(
      color: c.card,
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: c.line),
          ),
          child: Icon(Icons.arrow_back_rounded, size: 19, color: c.ink),
        ),
      ),
    );
  }
}

enum _StepState { done, active, pending }

class _PipelineStepRow extends StatelessWidget {
  const _PipelineStepRow({required this.label, required this.state});

  final String label;
  final _StepState state;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final Color badgeColor;
    final Widget icon;
    switch (state) {
      case _StepState.done:
        badgeColor = c.sage;
        icon = const Icon(Icons.check_rounded, size: 14, color: Colors.white);
      case _StepState.active:
        badgeColor = c.acc;
        icon = SizedBox(
          width: 12,
          height: 12,
          child: CircularProgressIndicator(strokeWidth: 2, color: c.onAcc),
        );
      case _StepState.pending:
        badgeColor = c.track;
        icon = const SizedBox.shrink();
    }

    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(color: badgeColor, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: icon,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            label,
            style: KignitTheme.display(
              fontSize: 14.5,
              fontWeight:
                  state == _StepState.active ? FontWeight.w700 : FontWeight.w500,
              color: state == _StepState.pending ? c.dim : c.ink,
            ),
          ),
        ),
      ],
    );
  }
}
