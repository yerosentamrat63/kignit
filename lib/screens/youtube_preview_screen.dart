import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/audio_analyzer.dart';
import '../core/begena_library.dart';
import '../l10n/app_strings.dart';
import '../services/audio_input_service.dart';
import '../services/audio_preview_service.dart';
import '../services/youtube_service.dart';
import '../theme/kignit_theme.dart';
import '../widgets/kignit_notice.dart';
import 'string_extract_screen.dart';

class YouTubePreviewScreen extends StatefulWidget {
  const YouTubePreviewScreen({
    super.key,
    required this.video,
    required this.strings,
    required this.youtubeService,
    required this.audioInput,
    required this.previewService,
    required this.libraryStore,
    required this.onOpenLanguage,
    required this.onTuneForSong,
  });

  final YouTubeSearchResult video;
  final AppStrings strings;
  final YouTubeService youtubeService;
  final AudioInputService audioInput;
  final AudioPreviewService previewService;
  final LibraryStore libraryStore;
  final VoidCallback onOpenLanguage;
  final void Function(BegenaSong song) onTuneForSong;

  @override
  State<YouTubePreviewScreen> createState() => _YouTubePreviewScreenState();
}

class _YouTubePreviewScreenState extends State<YouTubePreviewScreen> {
  late int _totalDuration;
  late int _startSec;
  late int _endSec;

  bool _loadingPreview = false;
  bool _playing = false;
  int _positionSec = 0;
  String? _streamUrl;
  String? _error;

  bool _fetchingForDetect = false;
  String _fetchPhase = '';
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _totalDuration = math.max(30, widget.video.durationSeconds);
    _startSec = 0;
    _endSec = math.min(_totalDuration, 35);
    _positionSec = _startSec;
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    unawaited(widget.previewService.stop());
    super.dispose();
  }

  Future<void> _togglePlayback() async {
    if (_loadingPreview) return;
    if (_playing) {
      await widget.previewService.pause();
      _pollTimer?.cancel();
      if (mounted) setState(() => _playing = false);
      return;
    }

    setState(() {
      _loadingPreview = true;
      _error = null;
    });

    try {
      final url = _streamUrl ??
          await widget.youtubeService.resolvePreviewStreamUrl(widget.video.id);
      _streamUrl = url;
      final seekMs = (_positionSec < _startSec || _positionSec >= _endSec)
          ? _startSec * 1000
          : _positionSec * 1000;
      await widget.previewService.start(url, positionMs: seekMs);
      _startPolling();
      if (mounted) {
        setState(() {
          _loadingPreview = false;
          _playing = true;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadingPreview = false;
          _playing = false;
          _error = e.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 300), (_) async {
      final state = await widget.previewService.state();
      if (!mounted) return;
      final posSec = state.positionMs ~/ 1000;
      final reportedDur = state.durationMs ~/ 1000;
      setState(() {
        _playing = state.playing || state.preparing;
        _positionSec = posSec;
        if (reportedDur > _totalDuration && widget.video.durationSeconds == 0) {
          _totalDuration = reportedDur;
        }
        if (state.error != null) {
          _error = state.error;
        }
      });
      // Pause politely once playback reaches selected End marker.
      if (state.playing && posSec >= _endSec) {
        await widget.previewService.pause();
        await widget.previewService.seek(_startSec * 1000);
        if (mounted) {
          setState(() {
            _playing = false;
            _positionSec = _startSec;
          });
        }
      }
    });
  }

  void _applyRange(int start, int end) {
    final maxStart = math.max(0, _totalDuration - 5);
    final safeStart = start < 0 ? 0 : (start > maxStart ? maxStart : start);
    var safeEnd = end < safeStart + 5
        ? safeStart + 5
        : (end > _totalDuration ? _totalDuration : end);
    if (safeEnd - safeStart > maxSegmentSeconds) {
      safeEnd = safeStart + maxSegmentSeconds;
    }
    setState(() {
      _startSec = safeStart;
      _endSec = safeEnd;
      if (_positionSec < safeStart || _positionSec > safeEnd) {
        _positionSec = safeStart;
      }
    });
    if (_playing) {
      unawaited(widget.previewService.seek(safeStart * 1000));
    }
  }

  Future<void> _useForKignitDetection() async {
    if (_fetchingForDetect) return;
    await widget.previewService.pause();
    _pollTimer?.cancel();

    setState(() {
      _playing = false;
      _fetchingForDetect = true;
      _fetchPhase = 'downloading';
      _error = null;
    });

    try {
      final clip = await widget.youtubeService.fetchAndDecodeClip(
        video: widget.video,
        startSeconds: _startSec,
        endSeconds: _endSec,
        audioInput: widget.audioInput,
        onStatus: (step) {
          if (mounted) setState(() => _fetchPhase = step);
        },
      );
      if (!mounted) return;
      Navigator.of(context).pop(clip);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _fetchingForDetect = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _openStringExtractor() async {
    await widget.previewService.pause();
    _pollTimer?.cancel();
    if (!mounted) return;
    setState(() => _playing = false);

    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => StringExtractScreen.fromYouTube(
          video: widget.video,
          startSeconds: _startSec,
          endSeconds: _endSec,
          strings: widget.strings,
          youtubeService: widget.youtubeService,
          audioInput: widget.audioInput,
          libraryStore: widget.libraryStore,
          onOpenLanguage: widget.onOpenLanguage,
          onTuneForSong: widget.onTuneForSong,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final s = widget.strings;
    final selectedDur = math.max(0, _endSec - _startSec);

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Back & Language row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Material(
                    color: c.card,
                    shape: const CircleBorder(),
                    child: InkWell(
                      onTap: () => Navigator.of(context).maybePop(),
                      customBorder: const CircleBorder(),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: c.line),
                        ),
                        child: Icon(Icons.arrow_back_rounded,
                            size: 19, color: c.ink),
                      ),
                    ),
                  ),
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
                        child: Icon(Icons.language_rounded,
                            size: 19, color: c.ink),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Thumbnail player hero (.thumb.big)
              ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: SizedBox(
                  height: 197,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (widget.video.thumbnailUrl.isNotEmpty)
                        Image.network(
                          widget.video.thumbnailUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              Container(color: c.card2),
                        )
                      else
                        Container(color: c.card2),
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.12),
                              Colors.black.withValues(alpha: 0.55),
                            ],
                          ),
                        ),
                      ),
                      Center(
                        child: GestureDetector(
                          onTap: _togglePlayback,
                          child: Container(
                            width: 58,
                            height: 58,
                            decoration: BoxDecoration(
                              color: c.card.withValues(alpha: 0.94),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.25),
                                  blurRadius: 14,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: _loadingPreview
                                ? Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: c.acc,
                                    ),
                                  )
                                : Icon(
                                    _playing
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    size: 32,
                                    color: c.ink,
                                  ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 12,
                        bottom: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${formatSecondsMmSs(_positionSec)} / ${formatSecondsMmSs(_totalDuration)}',
                            style: KignitTheme.mono(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              Text(
                widget.video.title,
                style: KignitTheme.display(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: c.ink,
                  letterSpacing: -0.4,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                widget.video.channel,
                style: KignitTheme.mono(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: c.mute,
                ),
              ),
              const SizedBox(height: 20),

              Text(
                s.ytSelectPartHeading.toUpperCase(),
                style: KignitTheme.mono(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: c.mute,
                  letterSpacing: 1.3,
                ),
              ),
              const SizedBox(height: 10),

              // Range slider card
              Container(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                decoration: BoxDecoration(
                  color: c.card,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: c.line),
                ),
                child: Column(
                  children: [
                    RangeSlider(
                      values: RangeValues(
                        _startSec.toDouble(),
                        _endSec.toDouble(),
                      ),
                      min: 0,
                      max: _totalDuration.toDouble(),
                      activeColor: c.acc,
                      inactiveColor: c.track,
                      onChanged: (values) {
                        var sVal = values.start.round();
                        var eVal = values.end.round();
                        if (eVal - sVal < 5) {
                          eVal = math.min(_totalDuration, sVal + 5);
                        }
                        if (eVal - sVal > maxSegmentSeconds) {
                          if ((sVal - _startSec).abs() >
                              (eVal - _endSec).abs()) {
                            eVal = sVal + maxSegmentSeconds;
                          } else {
                            sVal = eVal - maxSegmentSeconds;
                          }
                        }
                        _applyRange(sVal, eVal);
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '0:00',
                            style: KignitTheme.mono(fontSize: 11, color: c.dim),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: c.card2,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              s.selectedDurationLabel(
                                formatSecondsMmSs(selectedDur),
                              ),
                              style: KignitTheme.mono(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: c.ink,
                              ),
                            ),
                          ),
                          Text(
                            formatSecondsMmSs(_totalDuration),
                            style: KignitTheme.mono(fontSize: 11, color: c.dim),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Quick presets
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _PresetChip(
                      label: s.ytPresetWhole,
                      active: _startSec == 0 &&
                          _endSec == math.min(_totalDuration, maxSegmentSeconds),
                      onTap: () => _applyRange(
                        0,
                        math.min(_totalDuration, maxSegmentSeconds),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _PresetChip(
                      label: s.ytPresetFirst30,
                      active: _startSec == 0 &&
                          _endSec == math.min(_totalDuration, 30),
                      onTap: () => _applyRange(0, math.min(_totalDuration, 30)),
                    ),
                    const SizedBox(width: 8),
                    _PresetChip(
                      label: s.ytPresetOneVerse,
                      active: _startSec > 0 && _endSec - _startSec <= 35,
                      onTap: () {
                        final midStart = (_totalDuration * 0.25).round();
                        _applyRange(
                          midStart,
                          math.min(_totalDuration, midStart + 30),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Dual Start / End cards with -5s / +5s nudge buttons (.stbox)
              Row(
                children: [
                  Expanded(
                    child: _TimeAdjustCard(
                      label: s.ytStartLabel,
                      seconds: _startSec,
                      onMinus: () => _applyRange(_startSec - 5, _endSec),
                      onPlus: () => _applyRange(_startSec + 5, _endSec),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _TimeAdjustCard(
                      label: s.ytEndLabel,
                      seconds: _endSec,
                      onMinus: () => _applyRange(_startSec, _endSec - 5),
                      onPlus: () => _applyRange(_startSec, _endSec + 5),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              Text(
                s.ytSliceOnlyHint,
                textAlign: TextAlign.center,
                style: KignitTheme.mono(fontSize: 11.5, color: c.mute),
              ),

              if (_error != null) ...[
                const SizedBox(height: 12),
                KignitNoticeBanner(
                  icon: Icons.error_outline_rounded,
                  title: _error!,
                  body: '',
                  tone: KignitNoticeTone.warning,
                ),
              ],

              const SizedBox(height: 18),

              // Primary CTA: Extract Begena Strings
              SizedBox(
                height: 54,
                child: ElevatedButton.icon(
                  onPressed: _fetchingForDetect ? null : _openStringExtractor,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.acc,
                    foregroundColor: c.onAcc,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(27),
                    ),
                  ),
                  icon: const Icon(Icons.graphic_eq_rounded, size: 20),
                  label: Text(
                    s.extractStringsBtn,
                    style: KignitTheme.display(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: c.onAcc,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Secondary CTA: Use for Kignit Detection
              SizedBox(
                height: 54,
                child: OutlinedButton(
                  onPressed: _fetchingForDetect ? null : _useForKignitDetection,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: c.ink,
                    side: BorderSide(color: c.acc, width: 1.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(27),
                    ),
                  ),
                  child: _fetchingForDetect
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: c.acc,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              _fetchPhase == 'decoding'
                                  ? s.loadingAudio
                                  : s.stepDownloadClip,
                              style: KignitTheme.display(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: c.ink,
                              ),
                            ),
                          ],
                        )
                      : Text(
                          s.useForKignitBtn,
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
        ),
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? c.acc : c.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: active ? c.acc : c.chipBorder,
          ),
        ),
        child: Text(
          label,
          style: KignitTheme.display(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: active ? c.onAcc : c.ink,
          ),
        ),
      ),
    );
  }
}

class _TimeAdjustCard extends StatelessWidget {
  const _TimeAdjustCard({
    required this.label,
    required this.seconds,
    required this.onMinus,
    required this.onPlus,
  });

  final String label;
  final int seconds;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Container(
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
            label,
            style: KignitTheme.mono(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: c.mute,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                formatSecondsMmSs(seconds),
                style: KignitTheme.display(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: c.ink,
                  letterSpacing: -0.6,
                ),
              ),
              Row(
                children: [
                  _NudgeButton(label: '−', onTap: onMinus),
                  const SizedBox(width: 6),
                  _NudgeButton(label: '+', onTap: onPlus),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NudgeButton extends StatelessWidget {
  const _NudgeButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: c.chip,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: c.chipBorder),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: KignitTheme.display(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: c.ink,
          ),
        ),
      ),
    );
  }
}
