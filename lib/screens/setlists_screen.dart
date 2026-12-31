import 'package:flutter/material.dart';

import '../core/begena_library.dart';
import '../l10n/app_strings.dart';
import '../services/analytics_service.dart';
import '../theme/kignit_theme.dart';
import '../widgets/begena_badges.dart';
import '../widgets/grain_overlay.dart';
import '../widgets/strings_scope.dart';
import 'song_detail_screen.dart';

class SetlistsScreen extends StatefulWidget {
  const SetlistsScreen({
    super.key,
    required this.libraryStore,
    required this.strings,
    required this.onOpenLanguage,
    required this.onTuneForSong,
    this.initialSavedTab = false,
  });

  final LibraryStore libraryStore;
  final AppStrings strings;
  final VoidCallback onOpenLanguage;
  final ValueChanged<BegenaSong> onTuneForSong;
  final bool initialSavedTab;

  @override
  State<SetlistsScreen> createState() => _SetlistsScreenState();
}

class _SetlistsScreenState extends State<SetlistsScreen> {
  late bool _showSaved;

  @override
  void initState() {
    super.initState();
    _showSaved = widget.initialSavedTab;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.libraryStore,
      builder: (context, _) {
        final c = context.kignit;
        final s = StringsScope.of(context, widget.strings);
        final setlists = widget.libraryStore.setlists;
        final savedSongs = widget.libraryStore.savedSongs;

        return Scaffold(
          backgroundColor: c.bg,
          body: Stack(
            children: [
              Positioned.fill(child: GrainOverlay(isDark: c.isDark)),
              ListView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  MediaQuery.viewPaddingOf(context).top + 16,
                  20,
                  40 + MediaQuery.viewPaddingOf(context).bottom,
                ),
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      KignitCircleBtn(
                        icon: Icons.arrow_back_rounded,
                        semanticLabel: s.backLabel,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                      KignitCircleBtn(
                        icon: Icons.language_rounded,
                        semanticLabel: s.langLabel,
                        onTap: widget.onOpenLanguage,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  RichText(
                    text: TextSpan(
                      style: KignitTheme.display(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        color: c.ink,
                        height: 1.05,
                        letterSpacing: s.isAmharic ? -0.3 : -1.1,
                      ),
                      children: [
                        TextSpan(text: '${s.myHymnsTitleA} '),
                        TextSpan(
                          text: s.myHymnsTitleB,
                          style: TextStyle(color: c.acc),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Segmented toggle: Setlists / Saved
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: c.seg,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _SegPill(
                            label: '${s.setlistsTab} (${setlists.length})',
                            selected: !_showSaved,
                            onTap: () => setState(() => _showSaved = false),
                          ),
                        ),
                        Expanded(
                          child: _SegPill(
                            label: '${s.savedTab} (${savedSongs.length})',
                            selected: _showSaved,
                            onTap: () => setState(() => _showSaved = true),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  if (!_showSaved) ...[
                    if (setlists.isEmpty)
                      _EmptyBox(
                        icon: Icons.queue_music_rounded,
                        title: s.noSetlistsYet,
                        body: s.noSetlistsSub,
                      )
                    else
                      for (final sl in setlists)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _SetlistCard(
                            setlist: sl,
                            libraryStore: widget.libraryStore,
                            strings: s,
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => SetlistDetailScreen(
                                    setlistId: sl.id,
                                    libraryStore: widget.libraryStore,
                                    strings: s,
                                    onTuneForSong: (song) {
                                      Navigator.of(context).pop();
                                      widget.onTuneForSong(song);
                                    },
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final name = await showNewSetlistDialog(context, s);
                          if (name != null) {
                            final created =
                                await widget.libraryStore.createSetlist(name);
                            AnalyticsService.instance
                                .logCreateSetlist(setlistId: created.id);
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: c.ink,
                          side: BorderSide(color: c.acc, width: 1.5),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                        icon: const Icon(Icons.add_rounded, size: 19),
                        label: Text(
                          s.newSetlistBtn,
                          style: KignitTheme.display(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: c.ink,
                          ),
                        ),
                      ),
                    ),
                  ] else ...[
                    if (savedSongs.isEmpty)
                      _EmptyBox(
                        icon: Icons.bookmark_border_rounded,
                        title: s.noSavedYet,
                        body: s.noSavedSub,
                      )
                    else
                      for (final song in savedSongs)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _SavedSongTile(
                            song: song,
                            isAmharic: s.isAmharic,
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => SongDetailScreen(
                                    songId: song.id,
                                    libraryStore: widget.libraryStore,
                                    strings: s,
                                    onTuneForSong: (target) {
                                      Navigator.of(context).pop();
                                      widget.onTuneForSong(target);
                                    },
                                  ),
                                ),
                              );
                            },
                            onUnsave: () =>
                                widget.libraryStore.toggleSaved(song.id),
                          ),
                        ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SegPill extends StatelessWidget {
  const _SegPill({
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
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? c.card : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: c.line,
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: KignitTheme.display(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: selected ? c.ink : c.mute,
          ),
        ),
      ),
    );
  }
}

class _SetlistCard extends StatelessWidget {
  const _SetlistCard({
    required this.setlist,
    required this.libraryStore,
    required this.strings,
    required this.onTap,
  });

  final BegenaSetlist setlist;
  final LibraryStore libraryStore;
  final AppStrings strings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final s = strings;
    final songs = libraryStore.songsForSetlist(setlist);
    final retunes = libraryStore.setlistRetuneCount(setlist);
    final kignits = libraryStore.setlistDistinctKignits(setlist);

    return Material(
      color: c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: c.line, width: 1),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      setlist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KignitTheme.display(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: c.ink,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: c.mute,
                    size: 20,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${s.hymnCountLabel(songs.length)} · ${s.retuneCountLabel(retunes)}',
                style: KignitTheme.mono(
                  fontSize: 11,
                  color: c.mute,
                  letterSpacing: 0.4,
                ),
              ),
              if (kignits.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: kignits
                      .map((k) => KignitTag(kignitId: k, isAmharic: s.isAmharic))
                      .toList(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SavedSongTile extends StatelessWidget {
  const _SavedSongTile({
    required this.song,
    required this.isAmharic,
    required this.onTap,
    required this.onUnsave,
  });

  final BegenaSong song;
  final bool isAmharic;
  final VoidCallback onTap;
  final VoidCallback onUnsave;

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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KignitTheme.display(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: c.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (song.zemari.isNotEmpty)
                          Text(
                            song.displayZemari(isAmharic),
                            style: KignitTheme.display(
                              fontSize: 12.5,
                              color: c.mute,
                            ),
                          ),
                        KignitTag(kignitId: song.kignit, isAmharic: isAmharic),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onUnsave,
                icon: Icon(Icons.bookmark_rounded, color: c.acc, size: 20),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyBox extends StatelessWidget {
  const _EmptyBox({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: c.line),
      ),
      child: Column(
        children: [
          Icon(icon, size: 32, color: c.mute),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: KignitTheme.display(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: c.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            textAlign: TextAlign.center,
            style: KignitTheme.display(
              fontSize: 13.5,
              color: c.mute,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class SetlistDetailScreen extends StatelessWidget {
  const SetlistDetailScreen({
    super.key,
    required this.setlistId,
    required this.libraryStore,
    required this.strings,
    required this.onTuneForSong,
  });

  final String setlistId;
  final LibraryStore libraryStore;
  final AppStrings strings;
  final ValueChanged<BegenaSong> onTuneForSong;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: libraryStore,
      builder: (context, _) {
        final c = context.kignit;
        final s = StringsScope.of(context, strings);
        final sl = libraryStore.setlists
            .cast<BegenaSetlist?>()
            .firstWhere((x) => x?.id == setlistId, orElse: () => null);
        if (sl == null) {
          return Scaffold(
            backgroundColor: c.bg,
            body: SafeArea(
              child: Center(
                child: IconButton(
                  icon: Icon(Icons.arrow_back_rounded, color: c.ink),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          );
        }

        final songs = libraryStore.songsForSetlist(sl);
        final retunes = libraryStore.setlistRetuneCount(sl);
        final groups = libraryStore.groupSetlistByKignit(sl);

        return Scaffold(
          backgroundColor: c.bg,
          body: Stack(
            children: [
              Positioned.fill(child: GrainOverlay(isDark: c.isDark)),
              ListView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  MediaQuery.viewPaddingOf(context).top + 16,
                  20,
                  40 + MediaQuery.viewPaddingOf(context).bottom,
                ),
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      KignitCircleBtn(
                        icon: Icons.arrow_back_rounded,
                        semanticLabel: s.backLabel,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                      KignitCircleBtn(
                        icon: Icons.delete_outline_rounded,
                        semanticLabel: s.deleteBtn,
                        onTap: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              backgroundColor: c.card,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                              title: Text(
                                s.deleteSetlistTitle,
                                style: KignitTheme.display(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                  color: c.ink,
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(ctx).pop(false),
                                  child: Text(s.cancelBtn),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.of(ctx).pop(true),
                                  child: Text(
                                    s.deleteBtn,
                                    style: TextStyle(color: c.dangerFg),
                                  ),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            await libraryStore.deleteSetlist(sl.id);
                            if (context.mounted) Navigator.of(context).pop();
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    sl.name,
                    style: KignitTheme.display(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      color: c.ink,
                      height: 1.08,
                      letterSpacing: s.isAmharic ? -0.3 : -1.0,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${s.hymnCountLabel(songs.length)} · ${s.retuneCountLabel(retunes)}',
                    style: KignitTheme.mono(
                      fontSize: 11.5,
                      color: c.mute,
                      letterSpacing: 0.4,
                    ),
                  ),
                  if (songs.any((song) => song.canTune)) ...[
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          final first = songs.firstWhere((s) => s.canTune);
                          AnalyticsService.instance.logTuneForSong(
                            songId: first.id,
                            kignit: first.kignit,
                          );
                          Navigator.of(context).pop();
                          onTuneForSong(first);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: c.acc,
                          foregroundColor: c.onAcc,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(26),
                          ),
                        ),
                        icon: const Icon(Icons.play_arrow_rounded, size: 22),
                        label: Text(
                          s.startPracticeBtn,
                          style: KignitTheme.display(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: c.onAcc,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  if (songs.isEmpty)
                    _EmptyBox(
                      icon: Icons.music_note_rounded,
                      title: s.noMatchingHymns,
                      body: s.noSetlistsSub,
                    )
                  else
                    for (final g in groups) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 10, bottom: 8),
                        child: Row(
                          children: [
                            KignitTag(
                              kignitId: g.kignit,
                              isAmharic: s.isAmharic,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                !g.canTune
                                    ? ''
                                    : g.previousKignit == null
                                        ? s.tuneFirstLabel
                                        : g.needsRetune
                                            ? s.retuneHereLabel
                                            : s.keepTuningLabel,
                                style: KignitTheme.mono(
                                  fontSize: 10.5,
                                  color: c.mute,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                            if (g.canTune)
                              OutlinedButton.icon(
                                onPressed: () {
                                  final target = g.songs.first;
                                  AnalyticsService.instance.logTuneForSong(
                                    songId: target.id,
                                    kignit: target.kignit,
                                  );
                                  Navigator.of(context).pop();
                                  onTuneForSong(target);
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: c.ink,
                                  backgroundColor: c.card,
                                  side: BorderSide(color: c.line),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  minimumSize: const Size(0, 32),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                icon: const Icon(Icons.tune_rounded, size: 14),
                                label: Text(
                                  s.tuneShortBtn,
                                  style: KignitTheme.mono(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: c.ink,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      for (var i = 0; i < g.songs.length; i++)
                        _SetlistSongRow(
                          orderNumber: g.startIndex + i + 1,
                          song: g.songs[i],
                          isAmharic: s.isAmharic,
                          canMoveUp: g.startIndex + i > 0,
                          canMoveDown: g.startIndex + i < songs.length - 1,
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => SongDetailScreen(
                                  songId: g.songs[i].id,
                                  libraryStore: libraryStore,
                                  strings: s,
                                  onTuneForSong: (target) {
                                    Navigator.of(context).pop();
                                    onTuneForSong(target);
                                  },
                                ),
                              ),
                            );
                          },
                          onMoveUp: () => libraryStore.reorderSetlist(
                            sl.id,
                            g.startIndex + i,
                            g.startIndex + i - 1,
                          ),
                          onMoveDown: () => libraryStore.reorderSetlist(
                            sl.id,
                            g.startIndex + i,
                            g.startIndex + i + 2,
                          ),
                          onRemove: () => libraryStore.removeSongFromSetlist(
                            sl.id,
                            g.startIndex + i,
                          ),
                        ),
                    ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SetlistSongRow extends StatelessWidget {
  const _SetlistSongRow({
    required this.orderNumber,
    required this.song,
    required this.isAmharic,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onTap,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onRemove,
  });

  final int orderNumber;
  final BegenaSong song;
  final bool isAmharic;
  final bool canMoveUp;
  final bool canMoveDown;
  final VoidCallback onTap;
  final VoidCallback onMoveUp;
  final VoidCallback onMoveDown;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: c.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: c.line),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  child: Text(
                    '$orderNumber',
                    style: KignitTheme.mono(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: c.mute,
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        song.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KignitTheme.display(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: c.ink,
                        ),
                      ),
                      if (song.zemari.isNotEmpty)
                        Text(
                          song.displayZemari(isAmharic),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: KignitTheme.display(
                            fontSize: 12.5,
                            color: c.mute,
                          ),
                        ),
                    ],
                  ),
                ),
                if (canMoveUp)
                  IconButton(
                    icon: Icon(Icons.keyboard_arrow_up_rounded,
                        size: 20, color: c.mute),
                    visualDensity: VisualDensity.compact,
                    onPressed: onMoveUp,
                  ),
                if (canMoveDown)
                  IconButton(
                    icon: Icon(Icons.keyboard_arrow_down_rounded,
                        size: 20, color: c.mute),
                    visualDensity: VisualDensity.compact,
                    onPressed: onMoveDown,
                  ),
                IconButton(
                  icon: Icon(Icons.close_rounded, size: 18, color: c.dim),
                  visualDensity: VisualDensity.compact,
                  onPressed: onRemove,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
