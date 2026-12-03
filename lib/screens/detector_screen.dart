import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/audio_analyzer.dart';
import '../core/begena_library.dart';
import '../core/history_store.dart';
import '../core/pitch.dart';
import '../l10n/app_strings.dart';
import '../services/analytics_service.dart';
import '../services/audio_input_service.dart';
import '../services/youtube_service.dart';
import '../theme/kignit_theme.dart';
import '../widgets/kignit_header.dart';
import '../widgets/kignit_notice.dart';
import '../widgets/match_result_card.dart';
import '../widgets/note_ring_painter.dart';
import '../widgets/waveform_cropper.dart';
import 'string_extract_screen.dart';
import 'youtube_search_screen.dart';

enum DetectorStatus {
  idle,
  recording,
  loading,
  cropping,
  analyzing,
  done,
  error,
}

class _PendingSave {
  const _PendingSave({
    required this.method,
    required this.duration,
    required this.matches,
    required this.histogram,
    required this.totalNotes,
    this.fileName,
  });

  final DetectionMethod method;
  final double duration;
  final List<KignitMatch> matches;
  final List<double> histogram;
  final int totalNotes;
  final String? fileName;
}

class DetectorScreen extends StatefulWidget {
  const DetectorScreen({
    super.key,
    required this.strings,
    required this.audioInput,
    required this.historyStore,
    required this.onOpenLanguage,
    this.libraryStore,
    this.youtubeService,
    this.onTuneForSong,
    this.isTabActive = true,
    this.globeKey,
    this.ringKey,
    this.actionsKey,
  });

  final AppStrings strings;
  final AudioInputService audioInput;
  final HistoryStore historyStore;
  final LibraryStore? libraryStore;
  final YouTubeService? youtubeService;
  final void Function(BegenaSong song)? onTuneForSong;
  final VoidCallback onOpenLanguage;
  final bool isTabActive;
  final Key? globeKey;
  final Key? ringKey;
  final Key? actionsKey;

  @override
  State<DetectorScreen> createState() => _DetectorScreenState();
}

class _DetectorScreenState extends State<DetectorScreen> {
  DetectorStatus _status = DetectorStatus.idle;
  String? _error;
  List<double> _histogram = List<double>.filled(12, 0.0);
  List<KignitMatch> _matches = [];
  double _elapsed = 0.0;
  int _progress = 0;
  double _liveLevel = 0.0;
  double _liveFreq = 0.0;

  DecodedAudioFile? _loadedAudio;
  YouTubeClipSelection? _youtubeClip;
  Float32List _waveformPeaks = Float32List(0);
  double _segmentStart = 0.0;
  double _segmentEnd = 100.0;
  double _selectedDuration = 0.0;

  _PendingSave? _pendingEntry;
  final TextEditingController _nameController = TextEditingController();
  bool _savedFlash = false;

  Timer? _elapsedTimer;
  Timer? _savedFlashTimer;
  DateTime? _recordingStartedAt;

  @override
  void didUpdateWidget(covariant DetectorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isTabActive &&
        !widget.isTabActive &&
        _status == DetectorStatus.recording) {
      unawaited(_stopRecording());
    }
  }

  @override
  void dispose() {
    _elapsedTimer?.cancel();
    _savedFlashTimer?.cancel();
    _nameController.dispose();
    unawaited(widget.audioInput.stopMicStream());
    super.dispose();
  }

  String _formatTime(double seconds) {
    final m = (seconds ~/ 60).toString();
    final s = (seconds % 60).floor().toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _startRecording() async {
    setState(() {
      _error = null;
      _matches = [];
      _pendingEntry = null;
      _savedFlash = false;
      _histogram = List<double>.filled(12, 0.0);
      _liveLevel = 0.0;
      _liveFreq = 0.0;
      _elapsed = 0.0;
      _loadedAudio = null;
      _waveformPeaks = Float32List(0);
      _status = DetectorStatus.recording;
    });

    try {
      await widget.audioInput.startMicStream((frame) {
        if (!mounted || _status != DetectorStatus.recording) return;
        final freq = autoCorrelate(frame.samples, frame.sampleRate);
        final nextHist = List<double>.from(_histogram);
        if (freq > 60 && freq < 1500) {
          nextHist[freqToPitchClass(freq)] += 1;
        }
        setState(() {
          _liveLevel = frame.rmsLevel;
          _liveFreq = freq;
          _histogram = nextHist;
        });
      });

      if (!mounted) return;
      _recordingStartedAt = DateTime.now();
      _elapsedTimer?.cancel();
      _elapsedTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
        if (!mounted || _recordingStartedAt == null) return;
        final secs =
            DateTime.now().difference(_recordingStartedAt!).inMilliseconds /
                1000.0;
        setState(() => _elapsed = secs);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _status = DetectorStatus.error;
      });
    }
  }

  Future<void> _stopRecording() async {
    _elapsedTimer?.cancel();
    _elapsedTimer = null;
    await widget.audioInput.stopMicStream();
    if (!mounted) return;

    setState(() => _status = DetectorStatus.analyzing);

    final results = matchKignit(_histogram).take(5).toList();
    final totalNotes = _histogram.fold<int>(0, (sum, v) => sum + v.round());

    setState(() {
      _matches = results;
      _status = DetectorStatus.done;
      _pendingEntry = _PendingSave(
        method: DetectionMethod.mic,
        duration: _elapsed,
        matches: results,
        histogram: List<double>.from(_histogram),
        totalNotes: totalNotes,
      );
      _nameController.clear();
      _savedFlash = false;
    });
    AnalyticsService.instance.logDetection(
      method: 'mic',
      kignit: results.isNotEmpty ? results.first.kignit.id.name : 'none',
      toneCount: totalNotes,
    );
  }

  Future<void> _pickAndLoadFile() async {
    setState(() {
      _error = null;
      _matches = [];
      _pendingEntry = null;
      _savedFlash = false;
      _status = DetectorStatus.loading;
    });

    try {
      final decoded = await widget.audioInput.pickAndDecodeAudioFile();
      if (!mounted) return;
      if (decoded == null) {
        setState(() {
          _status = _matches.isNotEmpty
              ? DetectorStatus.done
              : DetectorStatus.idle;
        });
        return;
      }

      final duration = decoded.durationSeconds > 0
          ? decoded.durationSeconds
          : decoded.samples.length / decoded.sampleRate;
      final initialEnd = duration > 0
          ? math.min(100.0, (maxSegmentSeconds / duration) * 100.0)
          : 100.0;
      final peaks = computeWaveformPeaks(decoded.samples, 140);

      setState(() {
        _loadedAudio = decoded;
        _youtubeClip = null;
        _waveformPeaks = peaks;
        _segmentStart = 0.0;
        _segmentEnd = initialEnd;
        _selectedDuration = math.min(duration, maxSegmentSeconds.toDouble());
        _histogram = List<double>.filled(12, 0.0);
        _status = DetectorStatus.cropping;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _status = DetectorStatus.error;
      });
    }
  }

  Future<void> _openYouTubeSearch() async {
    final yt = widget.youtubeService;
    final lib = widget.libraryStore;
    final onTune = widget.onTuneForSong;
    if (yt == null || lib == null || onTune == null) return;

    if (_status == DetectorStatus.recording) {
      await _stopRecording();
    }

    if (!mounted) return;
    final clip = await Navigator.of(context).push<YouTubeClipSelection>(
      MaterialPageRoute<YouTubeClipSelection>(
        builder: (_) => YouTubeSearchScreen(
          strings: widget.strings,
          youtubeService: yt,
          audioInput: widget.audioInput,
          libraryStore: lib,
          onOpenLanguage: widget.onOpenLanguage,
          onTuneForSong: onTune,
        ),
      ),
    );
    if (!mounted || clip == null) return;

    final audio = clip.decodedAudio;
    final duration = audio.durationSeconds > 0
        ? audio.durationSeconds
        : audio.samples.length / math.max(1, audio.sampleRate);
    final peaks = computeWaveformPeaks(audio.samples, 140);
    setState(() {
      _error = null;
      _matches = [];
      _pendingEntry = null;
      _loadedAudio = audio;
      _youtubeClip = clip;
      _waveformPeaks = peaks;
      _segmentStart = 0.0;
      _segmentEnd = 100.0;
      _selectedDuration = math.min(duration, maxSegmentSeconds.toDouble());
      _histogram = List<double>.filled(12, 0.0);
      _status = DetectorStatus.cropping;
    });
  }

  void _openStringExtractor() {
    final audio = _loadedAudio;
    final lib = widget.libraryStore;
    final onTune = widget.onTuneForSong;
    if (audio == null || lib == null || onTune == null) return;

    final total = audio.samples.length;
    final startIdx = ((_segmentStart.clamp(0, 100) / 100.0) * total).floor();
    final endIdx = ((_segmentEnd.clamp(0, 100) / 100.0) * total).floor();
    final sliced = endIdx > startIdx
        ? DecodedAudioFile(
            fileName: audio.fileName,
            samples: Float32List.sublistView(audio.samples, startIdx, endIdx),
            sampleRate: audio.sampleRate,
            durationSeconds: (endIdx - startIdx) / math.max(1, audio.sampleRate),
            sourcePath: audio.sourcePath,
          )
        : audio;

    final rangeLabel = _youtubeClip != null
        ? _youtubeClip!.rangeLabel
        : '${_formatTime((_segmentStart / 100.0) * audio.durationSeconds)} – ${_formatTime((_segmentEnd / 100.0) * audio.durationSeconds)}';

    unawaited(
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => StringExtractScreen.fromDecodedAudio(
            audio: sliced,
            rangeLabel: rangeLabel,
            strings: widget.strings,
            libraryStore: lib,
            onOpenLanguage: widget.onOpenLanguage,
            onTuneForSong: onTune,
            knownMatch: _matches.isNotEmpty ? _matches.first : null,
          ),
        ),
      ),
    );
  }

  void _handleStartChange(double value) {
    final audio = _loadedAudio;
    if (audio == null || audio.durationSeconds <= 0) return;
    final dur = audio.durationSeconds;
    final maxEnd = math.min(100.0, value + (maxSegmentSeconds / dur) * 100.0);
    final newEnd = math.min(_segmentEnd, maxEnd);
    final newStart = math.max(0.0, math.min(value, newEnd - 0.5));
    setState(() {
      _segmentStart = newStart;
      _segmentEnd = newEnd;
      _selectedDuration = ((newEnd - newStart) / 100.0) * dur;
    });
  }

  void _handleEndChange(double value) {
    final audio = _loadedAudio;
    if (audio == null || audio.durationSeconds <= 0) return;
    final dur = audio.durationSeconds;
    final minStart = math.max(0.0, value - (maxSegmentSeconds / dur) * 100.0);
    final newStart = math.max(_segmentStart, minStart);
    final newEnd = math.min(100.0, math.max(value, newStart + 0.5));
    setState(() {
      _segmentStart = newStart;
      _segmentEnd = newEnd;
      _selectedDuration = ((newEnd - newStart) / 100.0) * dur;
    });
  }

  void _resetCrop() {
    final audio = _loadedAudio;
    if (audio == null || audio.durationSeconds <= 0) return;
    final dur = audio.durationSeconds;
    final initialEnd = math.min(100.0, (maxSegmentSeconds / dur) * 100.0);
    setState(() {
      _segmentStart = 0.0;
      _segmentEnd = initialEnd;
      _selectedDuration = math.min(dur, maxSegmentSeconds.toDouble());
    });
  }

  Future<void> _analyzeSegment() async {
    final audio = _loadedAudio;
    if (audio == null) return;

    setState(() {
      _error = null;
      _matches = [];
      _histogram = List<double>.filled(12, 0.0);
      _progress = 0;
      _status = DetectorStatus.analyzing;
    });

    try {
      final result = await analyzeSegmentInIsolate(
        samples: audio.samples,
        sampleRate: audio.sampleRate,
        startPct: _segmentStart,
        endPct: _segmentEnd,
        onProgress: (pct) {
          if (!mounted) return;
          setState(() => _progress = pct);
        },
      );
      if (!mounted) return;

      setState(() {
        _histogram = result.histogram;
        _matches = result.matches;
        _status = DetectorStatus.done;
        _pendingEntry = _PendingSave(
          method: DetectionMethod.file,
          fileName: audio.fileName,
          duration: _selectedDuration,
          matches: result.matches,
          histogram: result.histogram,
          totalNotes: result.totalNotes,
        );
        _nameController.clear();
        _savedFlash = false;
      });
      AnalyticsService.instance.logDetection(
        method: 'file',
        kignit: result.matches.isNotEmpty
            ? result.matches.first.kignit.id.name
            : 'none',
        toneCount: result.totalNotes,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _status = DetectorStatus.error;
      });
    }
  }

  Future<void> _saveToHistory() async {
    final entry = _pendingEntry;
    if (entry == null) return;
    await widget.historyStore.saveEntry(
      method: entry.method,
      fileName: entry.fileName,
      name: _nameController.text,
      duration: entry.duration,
      matches: entry.matches,
      histogram: entry.histogram,
      totalNotes: entry.totalNotes,
    );
    if (!mounted) return;
    setState(() {
      _pendingEntry = null;
      _nameController.clear();
      _savedFlash = true;
    });
    _savedFlashTimer?.cancel();
    _savedFlashTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _savedFlash = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final s = widget.strings;
    final totalNotes = _histogram.fold<int>(0, (sum, v) => sum + v.round());

    return ListView(
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.viewPaddingOf(context).top + 20,
        20,
        112 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      children: [
        KignitHeader(
          showBrand: true,
          brandName: s.brand,
          titleA: s.detectorTitleA,
          titleB: s.detectorTitleB,
          lead: s.detectorLead,
          isAmharic: s.isAmharic,
          onLanguageTap: widget.onOpenLanguage,
          langSemanticLabel: s.langLabel,
          globeKey: widget.globeKey,
        ),
        const SizedBox(height: 12),

        if (_status == DetectorStatus.idle ||
            _status == DetectorStatus.recording ||
            _status == DetectorStatus.error) ...[
          Center(
            child: Container(
              key: widget.ringKey,
              child: NoteRingWidget(
                pitchNames: s.pitchNames,
                activeMatch: _matches.isNotEmpty ? _matches.first : null,
                histogram: _histogram,
                liveLevel: _liveLevel,
                isRecording: _status == DetectorStatus.recording,
              ),
            ),
          ),
          const SizedBox(height: 16),
        ] else
          const SizedBox(height: 12),

        // Primary Action Buttons
        Column(
          key: widget.actionsKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_status != DetectorStatus.recording)
              SizedBox(
                height: 56,
                child: ElevatedButton.icon(
                  onPressed: _status == DetectorStatus.analyzing ||
                          _status == DetectorStatus.loading
                      ? null
                      : _startRecording,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.acc,
                    foregroundColor: c.onAcc,
                    disabledBackgroundColor: c.acc.withValues(alpha: 0.4),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                    ),
                  ),
                  icon: const Icon(Icons.mic_none_rounded, size: 22),
                  label: Text(
                    s.listenBtn,
                    style: KignitTheme.display(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: c.onAcc,
                      letterSpacing: -0.17,
                    ),
                  ),
                ),
              )
            else
              SizedBox(
                height: 56,
                child: ElevatedButton.icon(
                  onPressed: _stopRecording,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.dangerFg,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                    ),
                  ),
                  icon: const Icon(Icons.stop_rounded, size: 22),
                  label: Text(
                    s.stopAnalyzeBtn(_elapsed),
                    style: KignitTheme.display(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      letterSpacing: -0.17,
                    ),
                  ),
                ),
              ),

            if (_status != DetectorStatus.cropping &&
                _status != DetectorStatus.loading) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 56,
                child: OutlinedButton.icon(
                  onPressed: _status == DetectorStatus.recording ||
                          _status == DetectorStatus.analyzing
                      ? null
                      : _pickAndLoadFile,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: c.ink,
                    disabledForegroundColor: c.mute.withValues(alpha: 0.5),
                    side: BorderSide(
                      color: _status == DetectorStatus.recording
                          ? c.acc.withValues(alpha: 0.35)
                          : c.acc,
                      width: 1.5,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                    ),
                  ),
                  icon: const Icon(Icons.upload_rounded, size: 22),
                  label: Text(
                    s.uploadBtn,
                    style: KignitTheme.display(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: _status == DetectorStatus.recording ? c.mute : c.ink,
                      letterSpacing: -0.17,
                    ),
                  ),
                ),
              ),
              if (widget.youtubeService != null &&
                  widget.libraryStore != null &&
                  widget.onTuneForSong != null) ...[
                const SizedBox(height: 12),
                SizedBox(
                  height: 56,
                  child: OutlinedButton.icon(
                    onPressed: _status == DetectorStatus.recording ||
                            _status == DetectorStatus.analyzing
                        ? null
                        : _openYouTubeSearch,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: c.ink,
                      disabledForegroundColor: c.mute.withValues(alpha: 0.5),
                      side: BorderSide(
                        color: _status == DetectorStatus.recording
                            ? c.acc.withValues(alpha: 0.35)
                            : c.acc,
                        width: 1.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                    ),
                    icon: const Icon(Icons.smart_display_rounded, size: 22),
                    label: Text(
                      s.findOnYouTubeBtn,
                      style: KignitTheme.display(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: _status == DetectorStatus.recording
                            ? c.mute
                            : c.ink,
                        letterSpacing: -0.17,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),

        if (_status == DetectorStatus.idle ||
            _status == DetectorStatus.done ||
            _status == DetectorStatus.error) ...[
          const SizedBox(height: 16),
          CollapsibleTipBanner(
            icon: Icons.volume_up_rounded,
            title: s.speakerHintTitle,
            body: s.speakerHint,
          ),
        ],

        if (_error != null) ...[
          const SizedBox(height: 14),
          KignitNoticeBanner(
            icon: Icons.error_outline_rounded,
            title: _error!,
            tone: KignitNoticeTone.warning,
          ),
        ],

        // Live Input Card (Recording state)
        if (_status == DetectorStatus.recording) ...[
          const SizedBox(height: 16),
          _buildLiveInputCard(context),
        ],

        // File Loading Spinner
        if (_status == DetectorStatus.loading) ...[
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 28),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: c.line, width: 1),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: c.acc,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  s.loadingAudio,
                  style: KignitTheme.mono(fontSize: 13.5, color: c.mute),
                ),
              ],
            ),
          ),
        ],

        // Analyzing Progress Card
        if (_status == DetectorStatus.analyzing && _progress > 0) ...[
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: c.line, width: 1),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      s.analyzingSegment.toUpperCase(),
                      style: KignitTheme.mono(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: c.mute,
                        letterSpacing: 1.2,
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
                const SizedBox(height: 10),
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
        ],

        // Waveform Cropper Card
        if (_status == DetectorStatus.cropping && _loadedAudio != null) ...[
          const SizedBox(height: 18),
          _buildCroppingCard(context, _loadedAudio!),
        ],

        // Pitch Distribution Card
        if (totalNotes > 0) ...[
          const SizedBox(height: 18),
          _buildHistogramCard(context, totalNotes),
        ],

        // Results Section
        if (_matches.isNotEmpty) ...[
          const SizedBox(height: 24),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Text(
                s.detectedKignitHeading,
                style: KignitTheme.display(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: c.ink,
                  letterSpacing: s.isAmharic ? -0.2 : -0.7,
                ),
              ),
              if (_loadedAudio != null)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (widget.libraryStore != null &&
                        widget.onTuneForSong != null)
                      TextButton(
                        onPressed: _openStringExtractor,
                        style: TextButton.styleFrom(
                          foregroundColor: c.ink,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(color: c.chipBorder, width: 1),
                          ),
                        ),
                        child: Text(
                          s.extractStringsBtn,
                          style: KignitTheme.mono(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: c.ink,
                          ),
                        ),
                      ),
                    TextButton(
                      onPressed: () =>
                          setState(() => _status = DetectorStatus.cropping),
                      style: TextButton.styleFrom(
                        foregroundColor: c.ink,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: c.chipBorder, width: 1),
                        ),
                      ),
                      child: Text(
                        s.adjustSegmentBtn,
                        style: KignitTheme.mono(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: c.ink,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),

          if (_pendingEntry != null) ...[
            _buildSaveHistoryCard(context, _pendingEntry!),
            const SizedBox(height: 14),
          ] else if (_savedFlash) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: c.sage.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: c.sage.withValues(alpha: 0.4),
                  width: 1,
                ),
              ),
              child: Text(
                s.savedToHistory,
                textAlign: TextAlign.center,
                style: KignitTheme.mono(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: c.sage,
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],

          for (var i = 0; i < _matches.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            DetailedMatchCard(
              match: _matches[i],
              isTop: i == 0,
              strings: s,
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildLiveInputCard(BuildContext context) {
    final c = context.kignit;
    final s = widget.strings;
    final hasPitch = _liveFreq > 60 && _liveFreq < 1500;
    final noteReading = hasPitch
        ? freqToNote(_liveFreq, amharic: s.isAmharic)
        : null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.line, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.liveInputLabel.toUpperCase(),
                style: KignitTheme.mono(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                  color: c.mute,
                  letterSpacing: s.isAmharic ? 0.5 : 1.4,
                ),
              ),
              Text(
                noteReading != null
                    ? '${noteReading.noteName}${noteReading.octave} · ${_liveFreq.toStringAsFixed(0)} Hz'
                    : s.noClearPitch,
                style: KignitTheme.mono(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: noteReading != null ? c.sage : c.mute,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: (_liveLevel * 4.0).clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: c.track,
              valueColor: AlwaysStoppedAnimation<Color>(c.acc),
            ),
          ),
          if (_liveLevel < 0.01 && _elapsed > 2.0) ...[
            const SizedBox(height: 12),
            KignitNoticeBanner(
              icon: Icons.mic_off_rounded,
              title: s.lowMicTitle,
              body: s.lowMicWarning,
              tone: KignitNoticeTone.warning,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCroppingCard(BuildContext context, DecodedAudioFile audio) {
    final c = context.kignit;
    final s = widget.strings;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: c.line, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_youtubeClip != null) ...[
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: c.sage.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${s.ytLoadedFromYt} · ${_youtubeClip!.rangeLabel}',
                              style: KignitTheme.mono(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: c.sage,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: () => setState(() {
                              _youtubeClip = null;
                              _loadedAudio = null;
                              _status = DetectorStatus.idle;
                            }),
                            child: Icon(Icons.close_rounded,
                                size: 16, color: c.mute),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                    ],
                    Text(
                      audio.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KignitTheme.mono(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: c.ink,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                s.totalDurationLabel(_formatTime(audio.durationSeconds)),
                style: KignitTheme.mono(fontSize: 11.5, color: c.mute),
              ),
            ],
          ),
          const SizedBox(height: 12),
          WaveformPreview(
            peaks: _waveformPeaks,
            startPct: _segmentStart,
            endPct: _segmentEnd,
          ),
          const SizedBox(height: 10),
          SegmentRangeSlider(
            startPct: _segmentStart,
            endPct: _segmentEnd,
            fileDuration: audio.durationSeconds,
            onStartChanged: _handleStartChange,
            onEndChanged: _handleEndChange,
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: c.card2,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  s.selectedDurationLabel(_formatTime(_selectedDuration)),
                  style: KignitTheme.mono(fontSize: 11.5, color: c.ink),
                ),
                Text(
                  s.maxDurationLabel(maxSegmentSeconds),
                  style: KignitTheme.mono(fontSize: 11.5, color: c.mute),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed: _resetCrop,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: c.ink,
                      side: BorderSide(color: c.acc, width: 1.5),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: Text(
                      s.resetBtn,
                      style: KignitTheme.display(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: c.ink,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: _analyzeSegment,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.acc,
                      foregroundColor: c.onAcc,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: Text(
                      s.analyzeSegmentBtn,
                      style: KignitTheme.display(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: c.onAcc,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (widget.libraryStore != null && widget.onTuneForSong != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 46,
              child: OutlinedButton.icon(
                onPressed: _openStringExtractor,
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.ink,
                  side: BorderSide(color: c.chipBorder, width: 1.2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(23),
                  ),
                ),
                icon: const Icon(Icons.graphic_eq_rounded, size: 18),
                label: Text(
                  s.extractStringsBtn,
                  style: KignitTheme.display(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: c.ink,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHistogramCard(BuildContext context, int totalNotes) {
    final c = context.kignit;
    final s = widget.strings;
    final maxHist = math.max(1.0, _histogram.reduce(math.max));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.line, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.pitchDistributionLabel(totalNotes).toUpperCase(),
            style: KignitTheme.mono(
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              color: c.mute,
              letterSpacing: s.isAmharic ? 0.5 : 1.4,
            ),
          ),
          const SizedBox(height: 10),
          ToneConfidenceBanner(
            totalNotes: totalNotes,
            title: s.toneProgressTitle(totalNotes),
            subtitle: s.aimLongerTip,
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 120,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 12; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              width: double.infinity,
                              height: _histogram[i] > 0
                                  ? math.max(3.0, (_histogram[i] / maxHist) * 96.0)
                                  : 0.0,
                              decoration: BoxDecoration(
                                color: c.acc,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(4),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          s.pitchNames[i],
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          style: KignitTheme.mono(
                            fontSize: 9.5,
                            color: c.mute,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSaveHistoryCard(BuildContext context, _PendingSave entry) {
    final c = context.kignit;
    final s = widget.strings;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.acc.withValues(alpha: 0.35), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.saveToHistoryLabel.toUpperCase(),
            style: KignitTheme.mono(
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              color: c.mute,
              letterSpacing: s.isAmharic ? 0.5 : 1.4,
            ),
          ),
          if (entry.totalNotes == 0) ...[
            const SizedBox(height: 10),
            KignitNoticeBanner(
              icon: Icons.music_off_rounded,
              title: s.noNotesTitle,
              body: s.noNotesWarning,
              tone: KignitNoticeTone.warning,
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _nameController,
                  style: KignitTheme.mono(fontSize: 13.5, color: c.ink),
                  decoration: InputDecoration(
                    hintText: entry.method == DetectionMethod.file &&
                            entry.fileName != null
                        ? entry.fileName
                        : s.mezmurNameHint,
                    hintStyle: KignitTheme.mono(
                      fontSize: 13,
                      color: c.mute.withValues(alpha: 0.65),
                    ),
                    filled: true,
                    fillColor: c.card2,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: c.line, width: 1),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: c.line, width: 1),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: c.acc, width: 1.5),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 46,
                child: ElevatedButton(
                  onPressed: _saveToHistory,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.acc,
                    foregroundColor: c.onAcc,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    s.saveBtn,
                    style: KignitTheme.display(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: c.onAcc,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
