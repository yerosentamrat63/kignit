import 'package:flutter/material.dart';

import '../core/begena_library.dart';
import '../l10n/app_strings.dart';
import '../services/analytics_service.dart';
import '../theme/kignit_theme.dart';
import '../widgets/begena_badges.dart';
import '../widgets/grain_overlay.dart';
import '../widgets/kignit_dialogs.dart';
import '../widgets/strings_scope.dart';

class SongDetailScreen extends StatelessWidget {
  const SongDetailScreen({
    super.key,
    required this.songId,
    required this.libraryStore,
    required this.strings,
    required this.onTuneForSong,
  });

  final String songId;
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
        final song = libraryStore.songById(songId);
        if (song == null) {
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

        final isSaved = libraryStore.isSaved(song.id);
        final meta = kignitMetaOf(song.kignit);
        final noteNames = song.tuningNotes
            .map((i) => s.pitchNames[i % 12])
            .join(' ');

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
                  // Top Bar
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      KignitCircleBtn(
                        icon: Icons.arrow_back_rounded,
                        semanticLabel: s.backLabel,
                        onTap: () => Navigator.of(context).pop(),
                      ),
                      Row(
                        children: [
                          if (song.isCustom) ...[
                            KignitCircleBtn(
                              icon: Icons.edit_outlined,
                              semanticLabel: s.renameSongLabel,
                              onTap: () => _renameSong(context, song, s),
                            ),
                            const SizedBox(width: 8),
                            KignitCircleBtn(
                              icon: Icons.delete_outline_rounded,
                              semanticLabel: s.deleteBtn,
                              onTap: () => _deleteSong(context, song, s),
                            ),
                            const SizedBox(width: 8),
                          ],
                          KignitCircleBtn(
                            icon: isSaved
                                ? Icons.bookmark_rounded
                                : Icons.bookmark_border_rounded,
                            active: isSaved,
                            semanticLabel: s.savedTab,
                            onTap: () {
                              libraryStore.toggleSaved(song.id);
                              AnalyticsService.instance.logToggleSaved(
                                songId: song.id,
                                saved: !isSaved,
                              );
                            },
                          ),
                          const SizedBox(width: 8),
                          KignitCircleBtn(
                            icon: Icons.add_rounded,
                            semanticLabel: s.addToSetlistTitle,
                            onTap: () => _openAddToSetlistSheet(
                              context,
                              song,
                              libraryStore,
                              s,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Title + Zemari
                  Text(
                    song.title,
                    style: KignitTheme.display(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      color: c.ink,
                      height: 1.15,
                      letterSpacing: s.isAmharic ? -0.2 : -0.9,
                    ),
                  ),
                  if (!s.isAmharic && song.titleEn.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      song.titleEn,
                      style: KignitTheme.display(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: c.mute,
                      ),
                    ),
                  ],
                  if (song.zemari.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      song.displayZemari(s.isAmharic),
                      style: KignitTheme.display(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        color: c.mute,
                      ),
                    ),
                  ],

                  // Metadata row
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      KignitTag(kignitId: song.kignit, isAmharic: s.isAmharic),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // Tune CTA
                  if (song.canTune) ...[
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          AnalyticsService.instance.logTuneForSong(
                            songId: song.id,
                            kignit: song.kignit,
                          );
                          Navigator.of(context).pop();
                          onTuneForSong(song);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: c.acc,
                          foregroundColor: c.onAcc,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(27),
                          ),
                        ),
                        icon: const Icon(Icons.tune_rounded, size: 19),
                        label: Text(
                          s.tuneForSongBtn,
                          style: KignitTheme.display(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: c.onAcc,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: Text(
                        '${s.filterKignitHeading} · ${meta.label(s.isAmharic)} · $noteNames',
                        style: KignitTheme.mono(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: c.mute,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ] else
                    Text(
                      s.kignitUnknownNote,
                      style: KignitTheme.display(
                        fontSize: 13.5,
                        color: c.mute,
                        height: 1.45,
                      ),
                    ),

                  const SizedBox(height: 18),

                  // String numbers card
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: c.card,
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(color: c.line, width: 1),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              s.stringNumbersHeading,
                              style: KignitTheme.display(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                color: c.ink,
                              ),
                            ),
                            if (song.hasStrings)
                              Text(
                                '1–5',
                                style: KignitTheme.mono(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: c.mute,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (song.hasStrings)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (var i = 0; i < song.strings.length; i++)
                                Padding(
                                  padding: EdgeInsets.only(
                                      bottom:
                                          i < song.strings.length - 1 ? 8 : 0),
                                  child: Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: song.strings[i]
                                        .map(
                                          (tok) => Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 6,
                                            ),
                                            decoration: BoxDecoration(
                                              color: c.chip,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: Border.all(
                                                color: c.chipBorder,
                                                width: 1,
                                              ),
                                            ),
                                            child: Text(
                                              tok,
                                              style: KignitTheme.mono(
                                                fontSize: 16,
                                                fontWeight: FontWeight.w700,
                                                color: c.ink,
                                                letterSpacing: 1.4,
                                              ),
                                            ),
                                          ),
                                        )
                                        .toList(),
                                  ),
                                ),
                            ],
                          )
                        else
                          Text(
                            song.canTune
                                ? s.noStringTabNote
                                : s.noStringTabShort,
                            style: KignitTheme.display(
                              fontSize: 13.5,
                              color: c.mute,
                              height: 1.45,
                            ),
                          ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Lyrics card
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: c.card,
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(color: c.line, width: 1),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.lyricsHeading,
                          style: KignitTheme.display(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: c.ink,
                          ),
                        ),
                        const SizedBox(height: 12),
                        for (final line in song.lyrics)
                          Padding(
                            padding: EdgeInsets.only(
                              left: _isRefrainLine(line) ? 16 : 0,
                              bottom: 7,
                            ),
                            child: Text(
                              line,
                              style: TextStyle(
                                fontFamily: 'NotoSansEthiopic',
                                fontSize: 15.5,
                                height: 1.75,
                                color: _isRefrainLine(line) ? c.mute : c.ink,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  static bool _isRefrainLine(String line) {
    final t = line.trim();
    return t.startsWith('አዝ') || t.endsWith('/2/') || t.endsWith('(2x)');
  }

  Future<void> _renameSong(
    BuildContext context,
    BegenaSong song,
    AppStrings s,
  ) async {
    final name = await askSongName(context, strings: s, initial: song.title);
    if (name != null) await libraryStore.renameCustomSong(song.id, name);
  }

  Future<void> _deleteSong(
    BuildContext context,
    BegenaSong song,
    AppStrings s,
  ) async {
    final ok = await confirmDelete(
      context,
      strings: s,
      title: s.deleteSongTitle,
      body: s.deleteSongBody,
    );
    if (!ok || !context.mounted) return;
    Navigator.of(context).pop();
    await libraryStore.deleteCustomSong(song.id);
  }

  Future<void> _openAddToSetlistSheet(
    BuildContext context,
    BegenaSong song,
    LibraryStore store,
    AppStrings s,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SongAddSheet(
        song: song,
        libraryStore: store,
        strings: s,
      ),
    );
  }
}

class SongAddSheet extends StatelessWidget {
  const SongAddSheet({
    super.key,
    required this.song,
    required this.libraryStore,
    required this.strings,
  });

  final BegenaSong song;
  final LibraryStore libraryStore;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: libraryStore,
      builder: (context, _) {
        final c = context.kignit;
        final s = strings;
        final bottom = MediaQuery.viewPaddingOf(context).bottom;
        final setlists = libraryStore.setlists;

        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.72,
          ),
          padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + bottom),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
            border: Border(top: BorderSide(color: c.line)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: c.line,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                s.addToSetlistTitle,
                style: KignitTheme.display(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: c.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                song.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KignitTheme.display(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: c.mute,
                ),
              ),
              const SizedBox(height: 16),
              if (setlists.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    s.noSetlistsSub,
                    style: KignitTheme.display(
                      fontSize: 13.5,
                      color: c.mute,
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: setlists.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final sl = setlists[idx];
                      final hasSong = sl.songIds.contains(song.id);
                      final count = sl.songIds.length;
                      return Material(
                        color: c.card2,
                        borderRadius: BorderRadius.circular(18),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () {
                            libraryStore.toggleSongInSetlist(sl.id, song.id);
                            AnalyticsService.instance.logAddToSetlist(
                              setlistId: sl.id,
                              songId: song.id,
                              added: !hasSong,
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 28,
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: hasSong ? c.sage : c.chip,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: hasSong ? c.sage : c.chipBorder,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: hasSong
                                      ? const Icon(
                                          Icons.check_rounded,
                                          size: 16,
                                          color: Colors.white,
                                        )
                                      : null,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        sl.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: KignitTheme.display(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: c.ink,
                                        ),
                                      ),
                                      Text(
                                        s.hymnCountLabel(count),
                                        style: KignitTheme.mono(
                                          fontSize: 11,
                                          color: c.mute,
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
                    },
                  ),
                ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final name = await showNewSetlistDialog(context, s);
                    if (name != null) {
                      final created = await libraryStore.createSetlist(
                        name,
                        initialSongId: song.id,
                      );
                      AnalyticsService.instance.logCreateSetlist(
                        setlistId: created.id,
                      );
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: c.ink,
                    side: BorderSide(color: c.acc, width: 1.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(
                    s.newSetlistBtn,
                    style: KignitTheme.display(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: c.ink,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.acc,
                    foregroundColor: c.onAcc,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(25),
                    ),
                  ),
                  child: Text(
                    s.doneBtn,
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
      },
    );
  }
}
