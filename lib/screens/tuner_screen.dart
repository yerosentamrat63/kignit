import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../core/begena_library.dart';
import '../core/pitch.dart';
import '../l10n/app_strings.dart';
import '../services/audio_input_service.dart';
import '../theme/kignit_theme.dart';
import '../widgets/begena_badges.dart';
import '../widgets/kignit_header.dart';
import '../widgets/tuner_gauge.dart';

class TunerScreen extends StatefulWidget {
  const TunerScreen({
    super.key,
    required this.strings,
    required this.audioInput,
    required this.onOpenLanguage,
    this.isTabActive = true,
    this.targetSong,
    this.onClearTargetSong,
    this.onTapTargetSong,
    this.globeKey,
    this.instrumentSwitch,
    this.gaugeKey,
    this.startKey,
  });

  final AppStrings strings;
  final AudioInputService audioInput;
  final VoidCallback onOpenLanguage;
  final bool isTabActive;
  final BegenaSong? targetSong;
  final VoidCallback? onClearTargetSong;
  final ValueChanged<BegenaSong>? onTapTargetSong;
  final Key? globeKey;
  final Widget? instrumentSwitch;
  final Key? gaugeKey;
  final Key? startKey;

  @override
  State<TunerScreen> createState() => _TunerScreenState();
}

class _TunerScreenState extends State<TunerScreen>
    with SingleTickerProviderStateMixin {
  bool _active = false;
  int _pitchClass = -1;
  int _octave = 0;
  int _cents = 0;
  double _freq = 0.0;
  double _targetCents = 0.0;
  double _smoothCents = 0.0;
  String? _error;

  int _candidatePitchClass = -1;
  int _candidateCount = 0;
  int? _selectedStringIdx;

  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) {
      if (!_active) return;
      final diff = _targetCents - _smoothCents;
      if (diff.abs() > 0.05) {
        setState(() {
          _smoothCents += diff * 0.12;
        });
      }
    });
  }

  @override
  void didUpdateWidget(covariant TunerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isTabActive && !widget.isTabActive && _active) {
      unawaited(_stop());
    }
    if (oldWidget.targetSong?.id != widget.targetSong?.id) {
      _selectedStringIdx = null;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    unawaited(widget.audioInput.stopMicStream());
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _error = null;
      _active = true;
      _pitchClass = -1;
      _cents = 0;
      _freq = 0;
      _targetCents = 0;
      _smoothCents = 0;
      _candidatePitchClass = -1;
      _candidateCount = 0;
    });

    try {
      await widget.audioInput.startMicStream((frame) {
        if (!mounted || !_active) return;
        final detection = yinDetect(
          frame.samples,
          frame.sampleRate,
          minFreq: 55,
          threshold: 0.1,
        );
        if (detection != null &&
            detection.freq > 50 &&
            detection.freq < 2000) {
          final reading = freqToNote(
            detection.freq,
            amharic: widget.strings.isAmharic,
          );
          _targetCents = reading.cents.toDouble();

          var nextPitchClass = _pitchClass;
          var nextOctave = _octave;
          if (reading.pitchClass != _pitchClass) {
            if (_candidatePitchClass == reading.pitchClass) {
              _candidateCount += 1;
            } else {
              _candidatePitchClass = reading.pitchClass;
              _candidateCount = 1;
            }
            if (_candidateCount >= 4) {
              nextPitchClass = reading.pitchClass;
              nextOctave = reading.octave;
            }
          } else {
            _candidateCount = 0;
          }

          setState(() {
            _pitchClass = nextPitchClass;
            _octave = nextOctave;
            _cents = reading.cents;
            _freq = (detection.freq * 10).round() / 10.0;
          });
        }
      });

      if (!mounted) return;
      if (!_ticker.isActive) {
        _ticker.start();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _active = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _stop() async {
    _ticker.stop();
    await widget.audioInput.stopMicStream();
    if (!mounted) return;
    setState(() {
      _active = false;
      _pitchClass = -1;
      _cents = 0;
      _freq = 0;
      _targetCents = 0;
      _smoothCents = 0;
      _candidatePitchClass = -1;
      _candidateCount = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final s = widget.strings;
    final names = s.pitchNames;
    final displayedNote =
        _pitchClass >= 0 && _pitchClass < 12 ? names[_pitchClass] : '—';
    final inTune = _pitchClass >= 0 && _cents.abs() <= 3;
    final song = widget.targetSong;
    final songKignitMeta = song != null ? kignitMetaOf(song.kignit) : null;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.viewPaddingOf(context).top + 20,
        20,
        112 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      children: [
        KignitHeader(
          eyebrow: s.tunerEyebrow,
          titleA: song != null ? s.tuneBegenaTitleA : s.tunerTitleA,
          titleB: song != null ? s.tuneBegenaTitleB : s.tunerTitleB,
          isAmharic: s.isAmharic,
          onLanguageTap: widget.onOpenLanguage,
          langSemanticLabel: s.langLabel,
          globeKey: widget.globeKey,
          instrumentSwitch: widget.instrumentSwitch,
        ),
        if (song != null && songKignitMeta != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: c.line, width: 1),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => widget.onTapTargetSong?.call(song),
                    behavior: HitTestBehavior.opaque,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.tuningForLabel,
                          style: KignitTheme.mono(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: c.mute,
                            letterSpacing: 1.1,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          song.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: KignitTheme.display(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: c.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            KignitTag(
                              kignitId: song.kignit,
                              isAmharic: s.isAmharic,
                            ),
                            if (song.zemari.isNotEmpty)
                              Text(
                                song.displayZemari(s.isAmharic),
                                style: KignitTheme.display(
                                  fontSize: 12,
                                  color: c.mute,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: s.chromaticModeLabel,
                  onPressed: widget.onClearTargetSong,
                  icon: Icon(Icons.close_rounded, color: c.mute, size: 19),
                ),
              ],
            ),
          ),
        ],
        SizedBox(height: song != null ? 14 : 26),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: c.line, width: 1),
          ),
          child: Column(
            children: [
              Container(
                key: widget.gaugeKey,
                child: TunerGauge(
                  active: _active,
                  note: displayedNote,
                  octave: _octave,
                  cents: _cents,
                  smoothCents: _smoothCents,
                ),
              ),
              if (!_active) ...[
                const SizedBox(height: 22),
                SizedBox(
                  key: widget.startKey,
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton.icon(
                    onPressed: _start,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.acc,
                      foregroundColor: c.onAcc,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                    ),
                    icon: const Icon(Icons.mic_none_rounded, size: 22),
                    label: Text(
                      s.startTunerBtn,
                      style: KignitTheme.display(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: c.onAcc,
                        letterSpacing: -0.17,
                      ),
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: c.dangerBg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: c.dangerBorder, width: 1),
                    ),
                    child: Text(
                      _error!,
                      style: KignitTheme.mono(fontSize: 12, color: c.dangerFg),
                    ),
                  ),
                ],
              ] else ...[
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: _StatCard(
                        label: s.centsStatusLabel(_cents),
                        value: _pitchClass >= 0
                            ? '${_cents > 0 ? '+' : ''}$_cents'
                            : '—',
                        unit: '¢',
                        isAmharic: s.isAmharic,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _StatCard(
                        label: s.freqLabel,
                        value: _freq > 0 ? _freq.toStringAsFixed(1) : '—',
                        unit: s.hzUnit,
                        isAmharic: s.isAmharic,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (var i = 0; i < 12; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        width: 26,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: i == _pitchClass
                              ? (inTune ? c.sage : c.acc.withValues(alpha: 0.16))
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(7),
                          border: i == _pitchClass && !inTune
                              ? Border.all(color: c.acc, width: 1)
                              : null,
                        ),
                        child: Text(
                          names[i],
                          style: KignitTheme.mono(
                            fontSize: 10,
                            fontWeight: i == _pitchClass
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: i == _pitchClass
                                ? (inTune ? c.onAcc : c.ink)
                                : c.mute,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: OutlinedButton.icon(
                    onPressed: _stop,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: c.ink,
                      side: BorderSide(color: c.acc, width: 1.5),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(26),
                      ),
                    ),
                    icon: const Icon(Icons.stop_rounded, size: 18),
                    label: Text(
                      s.stopTunerBtn,
                      style: KignitTheme.display(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: c.ink,
                        letterSpacing: -0.16,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (songKignitMeta != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: c.line, width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.stringsHeading,
                      style: KignitTheme.mono(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: c.mute,
                        letterSpacing: 1.3,
                      ),
                    ),
                    Text(
                      songKignitMeta.label(s.isAmharic),
                      style: KignitTheme.mono(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: c.acc,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (var i = 0; i < 5; i++)
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(right: i < 4 ? 6 : 0),
                          child: _BegenaStringTile(
                            stringNumber: i + 1,
                            noteName: names[songKignitMeta.intervals[i] % 12],
                            isSelected: _selectedStringIdx == i,
                            isDetectedMatch: _active &&
                                _pitchClass ==
                                    (songKignitMeta.intervals[i] % 12),
                            isInTune: inTune &&
                                _pitchClass ==
                                    (songKignitMeta.intervals[i] % 12),
                            onTap: () => setState(() {
                              _selectedStringIdx =
                                  _selectedStringIdx == i ? null : i;
                            }),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _BegenaStringTile extends StatelessWidget {
  const _BegenaStringTile({
    required this.stringNumber,
    required this.noteName,
    required this.isSelected,
    required this.isDetectedMatch,
    required this.isInTune,
    required this.onTap,
  });

  final int stringNumber;
  final String noteName;
  final bool isSelected;
  final bool isDetectedMatch;
  final bool isInTune;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final active = isSelected || isDetectedMatch;
    final bg = isInTune
        ? c.sage
        : active
            ? c.acc
            : c.card2;
    final fg = (active || isInTune) ? c.onAcc : c.ink;
    final subFg = (active || isInTune) ? c.onAcc.withValues(alpha: 0.78) : c.mute;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Column(
            children: [
              Text(
                '$stringNumber',
                style: KignitTheme.mono(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: subFg,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                noteName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KignitTheme.display(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.unit,
    required this.isAmharic,
  });

  final String label;
  final String value;
  final String unit;
  final bool isAmharic;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: c.card2,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: KignitTheme.mono(
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              color: c.mute,
              letterSpacing: isAmharic ? 0.4 : 1.4,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: KignitTheme.display(
                    fontSize: 38,
                    fontWeight: FontWeight.w800,
                    color: c.ink,
                    height: 1.0,
                    letterSpacing: -1.5,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                unit,
                style: KignitTheme.mono(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: c.mute,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
