import 'dart:async';

import 'package:flutter/material.dart';

import '../core/begena_library.dart';
import '../l10n/app_strings.dart';
import '../services/audio_input_service.dart';
import '../services/audio_preview_service.dart';
import '../services/youtube_service.dart';
import '../theme/kignit_theme.dart';
import '../widgets/kignit_notice.dart';
import 'youtube_preview_screen.dart';

class YouTubeSearchScreen extends StatefulWidget {
  const YouTubeSearchScreen({
    super.key,
    required this.strings,
    required this.youtubeService,
    required this.audioInput,
    required this.libraryStore,
    required this.onOpenLanguage,
    required this.onTuneForSong,
  });

  final AppStrings strings;
  final YouTubeService youtubeService;
  final AudioInputService audioInput;
  final LibraryStore libraryStore;
  final VoidCallback onOpenLanguage;
  final void Function(BegenaSong song) onTuneForSong;

  @override
  State<YouTubeSearchScreen> createState() => _YouTubeSearchScreenState();
}

class _YouTubeSearchScreenState extends State<YouTubeSearchScreen> {
  final TextEditingController _queryController = TextEditingController();
  final AudioPreviewService _previewService = AudioPreviewService();

  YouTubeSearchMode _mode = YouTubeSearchMode.title;
  bool _loading = false;
  String? _error;
  List<YouTubeSearchResult> _results = const [];
  bool _hasSearched = false;

  static const List<String> _suggestionsEn = [
    'Alemu Aga begena',
    'Abatachen begena',
    'Getesemani begena',
    'Tizita begena',
  ];

  static const List<String> _suggestionsAm = [
    'አለሙ አጋ በገና',
    'አባታችን በገና',
    'በጌቴ ሴማኒ በገና',
    'ትዝታ በገና',
  ];

  @override
  void dispose() {
    _queryController.dispose();
    unawaited(_previewService.stop());
    super.dispose();
  }

  Future<void> _runSearch([String? overrideQuery]) async {
    final q = (overrideQuery ?? _queryController.text).trim();
    if (overrideQuery != null) {
      _queryController.text = overrideQuery;
      _queryController.selection = TextSelection.fromPosition(
        TextPosition(offset: overrideQuery.length),
      );
    }
    if (q.isEmpty) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
      _hasSearched = true;
    });

    try {
      final list = await widget.youtubeService.searchMezmurs(q, mode: _mode);
      if (!mounted) return;
      setState(() {
        _results = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _openVideo(YouTubeSearchResult video) async {
    final selection = await Navigator.of(context).push<YouTubeClipSelection>(
      MaterialPageRoute<YouTubeClipSelection>(
        builder: (_) => YouTubePreviewScreen(
          video: video,
          strings: widget.strings,
          youtubeService: widget.youtubeService,
          audioInput: widget.audioInput,
          previewService: _previewService,
          libraryStore: widget.libraryStore,
          onOpenLanguage: widget.onOpenLanguage,
          onTuneForSong: widget.onTuneForSong,
        ),
      ),
    );
    if (!mounted || selection == null) return;
    Navigator.of(context).pop(selection);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final s = widget.strings;
    final suggestions = s.isAmharic ? _suggestionsAm : _suggestionsEn;

    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top nav + title bar
              Row(
                children: [
                  _CircleNavButton(
                    icon: Icons.arrow_back_rounded,
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.ytSearchEyebrow.toUpperCase(),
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
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                              color: c.ink,
                              letterSpacing: s.isAmharic ? -0.3 : -0.9,
                              height: 1.0,
                            ),
                            children: [
                              TextSpan(text: '${s.ytSearchTitleA} '),
                              TextSpan(
                                text: s.ytSearchTitleB,
                                style: TextStyle(color: c.dim),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  _CircleNavButton(
                    icon: Icons.language_rounded,
                    onTap: widget.onOpenLanguage,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Search pill input (.qrow)
              Container(
                height: 52,
                padding: const EdgeInsets.only(left: 16, right: 8),
                decoration: BoxDecoration(
                  color: c.card,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: c.acc, width: 1.5),
                ),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, size: 20, color: c.mute),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _queryController,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _runSearch(),
                        onChanged: (_) => setState(() {}),
                        style: KignitTheme.display(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w500,
                          color: c.ink,
                        ),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          hintText: s.ytSearchHint,
                          hintStyle: KignitTheme.display(
                            fontSize: 15,
                            color: c.dim,
                          ),
                        ),
                      ),
                    ),
                    if (_queryController.text.isNotEmpty)
                      IconButton(
                        onPressed: () {
                          _queryController.clear();
                          setState(() {});
                        },
                        icon: Icon(Icons.close_rounded, size: 18, color: c.mute),
                        visualDensity: VisualDensity.compact,
                      ),
                    GestureDetector(
                      onTap: _loading ? null : () => _runSearch(),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: c.acc,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.arrow_forward_rounded,
                          size: 18,
                          color: c.onAcc,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Mode segmented toggle (Title / Zemari)
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: c.seg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _SegmentButton(
                        label: s.ytModeTitle,
                        active: _mode == YouTubeSearchMode.title,
                        onTap: () {
                          if (_mode == YouTubeSearchMode.title) return;
                          setState(() => _mode = YouTubeSearchMode.title);
                          if (_queryController.text.trim().isNotEmpty) {
                            unawaited(_runSearch());
                          }
                        },
                      ),
                    ),
                    Expanded(
                      child: _SegmentButton(
                        label: s.ytModeZemari,
                        active: _mode == YouTubeSearchMode.zemari,
                        onTap: () {
                          if (_mode == YouTubeSearchMode.zemari) return;
                          setState(() => _mode = YouTubeSearchMode.zemari);
                          if (_queryController.text.trim().isNotEmpty) {
                            unawaited(_runSearch());
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              if (_error != null) ...[
                KignitNoticeBanner(
                  icon: Icons.wifi_off_rounded,
                  title: _error!,
                  body: '',
                  tone: KignitNoticeTone.warning,
                ),
                const SizedBox(height: 12),
              ],

              // Main content area
              Expanded(
                child: _loading
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(color: c.acc),
                            const SizedBox(height: 12),
                            Text(
                              s.ytSearchHint,
                              style: KignitTheme.mono(
                                fontSize: 12,
                                color: c.mute,
                              ),
                            ),
                          ],
                        ),
                      )
                    : !_hasSearched
                        ? _buildStarterView(context, suggestions)
                        : _results.isEmpty
                            ? Center(
                                child: Text(
                                  s.noMatchingHymns,
                                  style: KignitTheme.display(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: c.mute,
                                  ),
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Text(
                                      s.ytResultsCount(_results.length).toUpperCase(),
                                      style: KignitTheme.mono(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: c.mute,
                                        letterSpacing: 1.2,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: ListView.separated(
                                      itemCount: _results.length,
                                      separatorBuilder: (_, _) =>
                                          const SizedBox(height: 10),
                                      itemBuilder: (context, idx) =>
                                          _YouTubeResultCard(
                                        item: _results[idx],
                                        onTap: () => _openVideo(_results[idx]),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStarterView(BuildContext context, List<String> suggestions) {
    final c = context.kignit;
    final s = widget.strings;
    return ListView(
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: c.line, width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                s.ytSearchEmptyHint,
                style: KignitTheme.display(
                  fontSize: 15,
                  color: c.ink,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: suggestions
                    .map(
                      (q) => ActionChip(
                        onPressed: () => _runSearch(q),
                        backgroundColor: c.chip,
                        side: BorderSide(color: c.chipBorder),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                        label: Text(
                          q,
                          style: KignitTheme.display(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: c.ink,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CircleNavButton extends StatelessWidget {
  const _CircleNavButton({required this.icon, required this.onTap});

  final IconData icon;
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
          child: Icon(icon, size: 19, color: c.ink),
        ),
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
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
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: active ? c.card : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: c.shadow.withValues(alpha: 0.08),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: KignitTheme.display(
            fontSize: 13.5,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? c.ink : c.mute,
          ),
        ),
      ),
    );
  }
}

class _YouTubeResultCard extends StatelessWidget {
  const _YouTubeResultCard({required this.item, required this.onTap});

  final YouTubeSearchResult item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Material(
      color: c.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: c.line, width: 1),
          ),
          child: Row(
            children: [
              // 118 x 70 thumbnail with duration overlay
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 118,
                  height: 70,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (item.thumbnailUrl.isNotEmpty)
                        Image.network(
                          item.thumbnailUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            color: c.card2,
                            child: Icon(Icons.music_note_rounded, color: c.dim),
                          ),
                        )
                      else
                        Container(
                          color: c.card2,
                          child: Icon(Icons.music_note_rounded, color: c.dim),
                        ),
                      if (item.durationSeconds > 0)
                        Positioned(
                          right: 5,
                          bottom: 5,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              item.formattedDuration,
                              style: KignitTheme.mono(
                                fontSize: 10.5,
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
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: KignitTheme.display(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: c.ink,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      item.channel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KignitTheme.mono(
                        fontSize: 11.5,
                        color: c.mute,
                      ),
                    ),
                    if (item.formattedViews.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.formattedViews,
                        style: KignitTheme.mono(
                          fontSize: 10.5,
                          color: c.dim,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: c.dim),
            ],
          ),
        ),
      ),
    );
  }
}
