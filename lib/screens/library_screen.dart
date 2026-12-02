import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/begena_library.dart';
import '../l10n/app_strings.dart';
import '../services/analytics_service.dart';
import '../theme/kignit_theme.dart';
import '../widgets/begena_badges.dart';
import 'setlists_screen.dart';
import 'song_detail_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    required this.libraryStore,
    required this.strings,
    required this.onOpenLanguage,
    required this.onTuneForSong,
    this.globeKey,
    this.searchKey,
    this.setlistsKey,
  });

  final LibraryStore libraryStore;
  final AppStrings strings;
  final VoidCallback onOpenLanguage;
  final ValueChanged<BegenaSong> onTuneForSong;
  final Key? globeKey;
  final Key? searchKey;
  final Key? setlistsKey;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

sealed class _LibItem {
  const _LibItem(this.extent);
  final double extent;
}

class _LibHeaderItem extends _LibItem {
  const _LibHeaderItem(this.letter) : super(30.0);
  final String letter;
}

class _LibSongItem extends _LibItem {
  const _LibSongItem(this.song) : super(78.0);
  final BegenaSong song;
}

class _LibraryScreenState extends State<LibraryScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    if (widget.libraryStore.query.isNotEmpty) {
      _searchCtrl.text = widget.libraryStore.query;
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _openSetlists({bool initialSavedTab = false}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SetlistsScreen(
          libraryStore: widget.libraryStore,
          strings: widget.strings,
          onOpenLanguage: widget.onOpenLanguage,
          onTuneForSong: widget.onTuneForSong,
          initialSavedTab: initialSavedTab,
        ),
      ),
    );
  }

  void _openSong(BegenaSong song) {
    AnalyticsService.instance.logOpenSong(
      songId: song.id,
      kignit: song.kignit,
      hasStrings: song.hasStrings,
    );
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SongDetailScreen(
          songId: song.id,
          libraryStore: widget.libraryStore,
          strings: widget.strings,
          onTuneForSong: widget.onTuneForSong,
        ),
      ),
    );
  }

  void _openFilters() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => LibraryFiltersSheet(
        libraryStore: widget.libraryStore,
        strings: widget.strings,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.libraryStore,
      builder: (context, _) {
        final c = context.kignit;
        final s = widget.strings;
        final store = widget.libraryStore;
        final songs = store.filteredSongs(isAmharic: s.isAmharic);
        final availableKignits = store.availableKignits;

        // Build grouped list + letter jump offset map for A-Z / Fidel ordering
        final items = <_LibItem>[];
        final letterOffsets = <String, double>{};
        var accOffset = 0.0;
        String? prevLetter;
        final showLetters = store.sort == LibrarySort.titleAsc;

        for (final song in songs) {
          if (showLetters) {
            final l = song.indexLetter(s.isAmharic);
            if (l != prevLetter) {
              letterOffsets[l] = accOffset;
              const h = 30.0;
              items.add(_LibHeaderItem(l));
              accOffset += h;
              prevLetter = l;
            }
          }
          items.add(_LibSongItem(song));
          accOffset += 78.0;
        }

        final railLetters = letterOffsets.keys.toList();
        final topPad = MediaQuery.viewPaddingOf(context).top;
        final bottomPad = MediaQuery.viewPaddingOf(context).bottom;

        return Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Fixed header + search + chips area
                Padding(
                  padding: EdgeInsets.fromLTRB(20, topPad + 16, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Top Bar (Eyebrow + Setlists button + Globe)
                      SizedBox(
                        height: 44,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              s.libraryEyebrow.toUpperCase(),
                              style: KignitTheme.mono(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: c.mute,
                                letterSpacing: s.isAmharic ? 0.6 : 1.76,
                              ),
                            ),
                            Row(
                              children: [
                                KignitCircleBtn(
                                  btnKey: widget.setlistsKey,
                                  icon: Icons.queue_music_rounded,
                                  semanticLabel: s.setlistsTab,
                                  badgeCount: store.setlists.length +
                                      store.savedIds.length,
                                  onTap: () => _openSetlists(),
                                ),
                                const SizedBox(width: 8),
                                KignitCircleBtn(
                                  btnKey: widget.globeKey,
                                  icon: Icons.language_rounded,
                                  semanticLabel: s.langLabel,
                                  onTap: widget.onOpenLanguage,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Display h1
                      RichText(
                        text: TextSpan(
                          style: KignitTheme.display(
                            fontSize: 34,
                            fontWeight: FontWeight.w800,
                            color: c.ink,
                            height: 1.04,
                            letterSpacing: s.isAmharic ? -0.3 : -1.1,
                          ),
                          children: [
                            TextSpan(text: '${s.libraryTitleA} '),
                            TextSpan(
                              text: s.libraryTitleB,
                              style: TextStyle(color: c.acc),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Pill Search + Filter trigger
                      Container(
                        key: widget.searchKey,
                        height: 52,
                        padding: const EdgeInsets.only(left: 16, right: 6),
                        decoration: BoxDecoration(
                          color: c.card,
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(color: c.line, width: 1),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.search_rounded, size: 19, color: c.mute),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                key: const Key('library-search-input'),
                                controller: _searchCtrl,
                                textInputAction: TextInputAction.search,
                                onChanged: (val) {
                                  store.setQuery(val);
                                  if (_scrollCtrl.hasClients &&
                                      _scrollCtrl.offset > 0) {
                                    _scrollCtrl.jumpTo(0);
                                  }
                                },
                                onSubmitted: (_) =>
                                    FocusScope.of(context).unfocus(),
                                style: KignitTheme.display(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                  color: c.ink,
                                ),
                                decoration: InputDecoration(
                                  border: InputBorder.none,
                                  isDense: true,
                                  hintText: s.searchHymnsHint,
                                  hintStyle: KignitTheme.display(
                                    fontSize: 14,
                                    color: c.mute,
                                  ),
                                ),
                              ),
                            ),
                            if (store.query.isNotEmpty)
                              IconButton(
                                icon: Icon(Icons.close_rounded,
                                    size: 18, color: c.mute),
                                visualDensity: VisualDensity.compact,
                                onPressed: () {
                                  _searchCtrl.clear();
                                  store.setQuery('');
                                },
                              ),
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Material(
                                  color: store.activeFilterCount > 0
                                      ? c.acc
                                      : c.card2,
                                  shape: CircleBorder(
                                    side: BorderSide(color: c.line),
                                  ),
                                  child: InkWell(
                                    key: const Key('library-filter-btn'),
                                    onTap: _openFilters,
                                    customBorder: const CircleBorder(),
                                    child: SizedBox(
                                      width: 40,
                                      height: 40,
                                      child: Icon(
                                        Icons.tune_rounded,
                                        size: 18,
                                        color: store.activeFilterCount > 0
                                            ? c.onAcc
                                            : c.ink,
                                      ),
                                    ),
                                  ),
                                ),
                                if (store.activeFilterCount > 0)
                                  Positioned(
                                    top: -2,
                                    right: -2,
                                    child: Container(
                                      width: 16,
                                      height: 16,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: c.sage,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                            color: c.card, width: 1.5),
                                      ),
                                      child: Text(
                                        '${store.activeFilterCount}',
                                        style: KignitTheme.mono(
                                          fontSize: 9,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),

                // Horizontal filter chips bar
                SizedBox(
                  height: 34,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    children: [
                      _QuickChip(
                        label: s.filterAll,
                        selected: store.filterKignit == null &&
                            store.filterLevel == null &&
                            !store.onlyWithStrings,
                        onTap: () => store.resetFilters(),
                      ),
                      const SizedBox(width: 6),
                      _QuickChip(
                        label: s.filterWithStrings,
                        selected: store.onlyWithStrings,
                        onTap: () =>
                            store.setOnlyWithStrings(!store.onlyWithStrings),
                      ),
                      for (final k in availableKignits) ...[
                        const SizedBox(width: 6),
                        _QuickChip(
                          label: k.label(s.isAmharic),
                          selected: store.filterKignit == k.id,
                          onTap: () => store.setFilterKignit(
                            store.filterKignit == k.id ? null : k.id,
                          ),
                        ),
                      ],
                      const SizedBox(width: 6),
                      _QuickChip(
                        label: s.levelBeginner,
                        selected: store.filterLevel == 1,
                        onTap: () => store.setFilterLevel(
                          store.filterLevel == 1 ? null : 1,
                        ),
                      ),
                    ],
                  ),
                ),

                // Meta count + sort row
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.hymnCountLabel(songs.length),
                        style: KignitTheme.mono(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: c.mute,
                          letterSpacing: 0.4,
                        ),
                      ),
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: store.cycleSort,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: c.card,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: c.line),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.swap_vert_rounded,
                                  size: 13, color: c.mute),
                              const SizedBox(width: 4),
                              Text(
                                s.sortLabel(store.sort.name),
                                style: KignitTheme.mono(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: c.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Songs list or empty state
                Expanded(
                  child: !store.loaded
                      ? const SizedBox.shrink()
                      : songs.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.menu_book_rounded,
                                        size: 36, color: c.mute),
                                    const SizedBox(height: 10),
                                    Text(
                                      s.noMatchingHymns,
                                      style: KignitTheme.display(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: c.ink,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    OutlinedButton(
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        store.setQuery('');
                                        store.resetFilters();
                                      },
                                      style: OutlinedButton.styleFrom(
                                        side: BorderSide(color: c.acc),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(20),
                                        ),
                                      ),
                                      child: Text(
                                        s.resetFiltersBtn,
                                        style: KignitTheme.display(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: c.ink,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.builder(
                              controller: _scrollCtrl,
                              padding: EdgeInsets.fromLTRB(
                                20,
                                0,
                                railLetters.length > 3 ? 34 : 20,
                                108 + bottomPad,
                              ),
                              itemCount: items.length,
                              itemBuilder: (context, idx) {
                                final item = items[idx];
                                switch (item) {
                                  case _LibHeaderItem(:final letter):
                                    return SizedBox(
                                      height: 30,
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          letter,
                                          style: KignitTheme.mono(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            color: c.mute,
                                            letterSpacing: 1.2,
                                          ),
                                        ),
                                      ),
                                    );
                                  case _LibSongItem(:final song):
                                    return SizedBox(
                                      height: 78,
                                      child: Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 7),
                                        child: _SongRowCard(
                                          song: song,
                                          isAmharic: s.isAmharic,
                                          isSaved: store.isSaved(song.id),
                                          onTap: () => _openSong(song),
                                          onToggleSave: () {
                                            final next =
                                                !store.isSaved(song.id);
                                            store.toggleSaved(song.id);
                                            AnalyticsService.instance
                                                .logToggleSaved(
                                              songId: song.id,
                                              saved: next,
                                            );
                                          },
                                        ),
                                      ),
                                    );
                                }
                              },
                            ),
                ),
              ],
            ),

            // Quick-jump Alphabet / Fidel Rail
            if (railLetters.length > 3)
              Positioned(
                right: 4,
                top: topPad + 245,
                bottom: 112 + bottomPad,
                child: _AlphabetRail(
                  letters: railLetters,
                  onSelectLetter: (l) {
                    final offset = letterOffsets[l];
                    if (offset != null && _scrollCtrl.hasClients) {
                      final max = _scrollCtrl.position.maxScrollExtent;
                      _scrollCtrl.jumpTo(offset.clamp(0.0, max));
                    }
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Material(
      color: selected ? c.acc : c.card,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? c.acc : c.line, width: 1),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Text(
            label,
            style: KignitTheme.display(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: selected ? c.onAcc : c.ink,
              height: 1.1,
            ),
          ),
        ),
      ),
    );
  }
}

class _SongRowCard extends StatelessWidget {
  const _SongRowCard({
    required this.song,
    required this.isAmharic,
    required this.isSaved,
    required this.onTap,
    required this.onToggleSave,
  });

  final BegenaSong song;
  final bool isAmharic;
  final bool isSaved;
  final VoidCallback onTap;
  final VoidCallback onToggleSave;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Material(
      color: c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: c.line, width: 1),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: KignitTheme.display(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: c.ink,
                              height: 1.15,
                            ),
                          ),
                        ),
                        if (!isAmharic && song.titleEn.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              song.titleEn,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: KignitTheme.display(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: c.mute,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        KignitTag(kignitId: song.kignit, isAmharic: isAmharic),
                        const SizedBox(width: 6),
                        DifficultyDots(level: song.level),
                        if (song.hasStrings) ...[
                          const SizedBox(width: 6),
                          Icon(
                            Icons.graphic_eq_rounded,
                            size: 13,
                            color: c.sage,
                          ),
                        ],
                        if (song.zemari.isNotEmpty) ...[
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              song.displayZemari(isAmharic),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: KignitTheme.display(
                                fontSize: 11.5,
                                color: c.mute,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onToggleSave,
                icon: Icon(
                  isSaved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  size: 19,
                  color: isSaved ? c.acc : c.dim,
                ),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AlphabetRail extends StatefulWidget {
  const _AlphabetRail({
    required this.letters,
    required this.onSelectLetter,
  });

  final List<String> letters;
  final ValueChanged<String> onSelectLetter;

  @override
  State<_AlphabetRail> createState() => _AlphabetRailState();
}

class _AlphabetRailState extends State<_AlphabetRail> {
  String? _activeLetter;
  double _bubbleTop = 0;

  void _pickAt(Offset localPos, double totalHeight) {
    if (widget.letters.isEmpty || totalHeight <= 0) return;
    final frac = (localPos.dy / totalHeight).clamp(0.0, 0.9999);
    final idx = (frac * widget.letters.length).floor();
    final letter = widget.letters[idx];
    final nextTop = (localPos.dy - 28).clamp(0.0, (totalHeight - 56).clamp(0.0, double.infinity));
    if (_activeLetter != letter) {
      HapticFeedback.selectionClick();
      widget.onSelectLetter(letter);
    }
    setState(() {
      _activeLetter = letter;
      _bubbleTop = nextTop;
    });
  }

  void _clearActive() {
    if (_activeLetter != null) {
      setState(() => _activeLetter = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return LayoutBuilder(
      builder: (context, constraints) {
        final h = constraints.maxHeight;
        final step = (widget.letters.length / 24).ceil().clamp(1, 4);
        final isActive = _activeLetter != null;

        return SizedBox(
          width: 96,
          height: h,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Animated floating enlarged letter bubble while held/dragged
              AnimatedPositioned(
                duration: const Duration(milliseconds: 55),
                curve: Curves.easeOut,
                right: 36,
                top: _bubbleTop,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 140),
                    opacity: isActive ? 1.0 : 0.0,
                    child: AnimatedScale(
                      duration: const Duration(milliseconds: 160),
                      curve: Curves.easeOutBack,
                      scale: isActive ? 1.0 : 0.55,
                      child: Container(
                        width: 56,
                        height: 56,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: c.acc,
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(28),
                            bottomLeft: Radius.circular(28),
                            topRight: Radius.circular(28),
                            bottomRight: Radius.circular(8),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: c.shadow,
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Text(
                          _activeLetter ?? '',
                          style: KignitTheme.display(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: c.onAcc,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Interactive right-hand rail
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                child: GestureDetector(
                  key: const Key('alphabet-rail'),
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => _pickAt(d.localPosition, h),
                  onTapUp: (_) => _clearActive(),
                  onTapCancel: _clearActive,
                  onVerticalDragStart: (d) => _pickAt(d.localPosition, h),
                  onVerticalDragUpdate: (d) => _pickAt(d.localPosition, h),
                  onVerticalDragEnd: (_) => _clearActive(),
                  onVerticalDragCancel: _clearActive,
                  child: Container(
                    width: 26,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: c.card.withValues(alpha: isActive ? 0.94 : 0.72),
                      borderRadius: BorderRadius.circular(13),
                      border: isActive
                          ? Border.all(color: c.acc.withValues(alpha: 0.45))
                          : null,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        for (var i = 0; i < widget.letters.length; i += step)
                          AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 100),
                            style: KignitTheme.mono(
                              fontSize: _activeLetter == widget.letters[i]
                                  ? 12.5
                                  : 9.5,
                              fontWeight: FontWeight.w700,
                              color: _activeLetter == widget.letters[i]
                                  ? c.acc
                                  : c.mute,
                              height: 1.0,
                            ),
                            child: Text(widget.letters[i]),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class LibraryFiltersSheet extends StatefulWidget {
  const LibraryFiltersSheet({
    super.key,
    required this.libraryStore,
    required this.strings,
  });

  final LibraryStore libraryStore;
  final AppStrings strings;

  @override
  State<LibraryFiltersSheet> createState() => _LibraryFiltersSheetState();
}

class _LibraryFiltersSheetState extends State<LibraryFiltersSheet> {
  String? _kignit;
  int? _level;
  String? _zemari;
  bool _onlyStrings = false;

  @override
  void initState() {
    super.initState();
    _kignit = widget.libraryStore.filterKignit;
    _level = widget.libraryStore.filterLevel;
    _zemari = widget.libraryStore.filterZemari;
    _onlyStrings = widget.libraryStore.onlyWithStrings;
  }

  int _previewCount() {
    return widget.libraryStore.allSongs.where((s) {
      if (_kignit != null && s.kignit != _kignit) return false;
      if (_level != null && s.level != _level) return false;
      if (_zemari != null && s.zemari != _zemari) return false;
      if (_onlyStrings && !s.hasStrings) return false;
      return true;
    }).length;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final s = widget.strings;
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    final kignits = widget.libraryStore.availableKignits;
    final zemaris = widget.libraryStore.availableZemaris;
    final count = _previewCount();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.84,
      ),
      padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + bottom),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        border: Border(top: BorderSide(color: c.line)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 38,
            height: 4,
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: c.line,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.filtersTitle,
                style: KignitTheme.display(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: c.ink,
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  _kignit = null;
                  _level = null;
                  _zemari = null;
                  _onlyStrings = false;
                }),
                child: Text(
                  s.filterReset,
                  style: KignitTheme.display(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: c.acc,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SheetLabel(text: s.filterKignitHeading),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _FilterPill(
                        label: s.filterAll,
                        selected: _kignit == null,
                        onTap: () => setState(() => _kignit = null),
                      ),
                      for (final k in kignits)
                        _FilterPill(
                          label: k.label(s.isAmharic),
                          selected: _kignit == k.id,
                          onTap: () => setState(
                              () => _kignit = _kignit == k.id ? null : k.id),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _SheetLabel(text: s.filterLevelHeading),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: c.seg,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        _LevelSegBtn(
                          label: s.filterAll,
                          selected: _level == null,
                          onTap: () => setState(() => _level = null),
                        ),
                        for (var lvl = 1; lvl <= 3; lvl++)
                          _LevelSegBtn(
                            label: s.levelLabel(lvl),
                            selected: _level == lvl,
                            onTap: () => setState(() => _level = lvl),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Material(
                    type: MaterialType.transparency,
                    child: SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      activeTrackColor: c.acc,
                      title: Text(
                        s.filterWithStrings,
                        style: KignitTheme.display(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: c.ink,
                        ),
                      ),
                      value: _onlyStrings,
                      onChanged: (v) => setState(() => _onlyStrings = v),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _SheetLabel(text: s.filterSingerHeading),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _FilterPill(
                        label: s.filterAll,
                        selected: _zemari == null,
                        onTap: () => setState(() => _zemari = null),
                      ),
                      for (final z in zemaris.take(18))
                        _FilterPill(
                          label:
                              '${s.isAmharic ? z.nameAm : z.nameEn} (${z.count})',
                          selected: _zemari == z.nameAm,
                          onTap: () => setState(() => _zemari =
                              _zemari == z.nameAm ? null : z.nameAm),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: () {
                widget.libraryStore.applyFilters(
                  kignit: _kignit,
                  level: _level,
                  zemari: _zemari,
                  onlyWithStrings: _onlyStrings,
                );
                AnalyticsService.instance.logFilterApplied(
                  kignit: _kignit,
                  level: _level,
                  onlyWithStrings: _onlyStrings,
                );
                Navigator.of(context).pop();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: c.acc,
                foregroundColor: c.onAcc,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(26),
                ),
              ),
              child: Text(
                s.showHymnsBtn(count),
                style: KignitTheme.display(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: c.onAcc,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetLabel extends StatelessWidget {
  const _SheetLabel({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Text(
      text.toUpperCase(),
      style: KignitTheme.mono(
        fontSize: 10.5,
        fontWeight: FontWeight.w600,
        color: c.mute,
        letterSpacing: 1.2,
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Material(
      color: selected ? c.acc : c.card2,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? c.acc : c.line),
      ),
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          child: Text(
            label,
            style: KignitTheme.display(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected ? c.onAcc : c.ink,
            ),
          ),
        ),
      ),
    );
  }
}

class _LevelSegBtn extends StatelessWidget {
  const _LevelSegBtn({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? c.card : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: KignitTheme.display(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: selected ? c.ink : c.mute,
            ),
          ),
        ),
      ),
    );
  }
}
