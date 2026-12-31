import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

const String _savedStorageKey = 'kignit-saved-hymns';
const String _setlistsStorageKey = 'kignit-setlists';
const String _customSongsStorageKey = 'kignit-custom-hymns';
const String _hymnsAssetPath = 'assets/data/begena_hymns.json';

enum LibrarySort { titleAsc, withStringsFirst }

class BegenaKignitMeta {
  const BegenaKignitMeta({
    required this.id,
    required this.nameEn,
    required this.nameAm,
    required this.intervals,
    required this.toneStyle,
  });

  final String id;
  final String nameEn;
  final String nameAm;

  /// Semitones above the home string, lowest string first.
  final List<int> intervals;

  /// Visual badge variant matching design (`0`: neutral, `1`: sage, `2`: warm).
  final int toneStyle;

  String label(bool isAmharic) => isAmharic ? nameAm : nameEn;
}

const List<BegenaKignitMeta> kBegenaKignits = [
  BegenaKignitMeta(
    id: 'selamta',
    nameEn: 'Selamta',
    nameAm: 'ሰላምታ',
    // Not the same as Tizita: the third string is a half step higher. Measured
    // on recordings by two players of hymns the books list as Selamta.
    intervals: [0, 2, 5, 7, 9],
    toneStyle: 0,
  ),
  BegenaKignitMeta(
    id: 'tizita',
    nameEn: 'Tizita · Wanen',
    nameAm: 'ትዝታ · ዋኔን',
    intervals: [0, 2, 4, 7, 9],
    toneStyle: 1,
  ),
  BegenaKignitMeta(
    id: 'anchihoye',
    nameEn: 'Anchihoye · Chernet',
    nameAm: 'አንቺሆዬ · ስለ ቸርነትህ',
    intervals: [0, 1, 5, 6, 9],
    toneStyle: 2,
  ),
  BegenaKignitMeta(
    id: 'ambassel',
    nameEn: 'Ambassel',
    nameAm: 'አምባሰል',
    intervals: [0, 1, 5, 7, 8],
    toneStyle: 0,
  ),
  BegenaKignitMeta(
    id: 'bati',
    nameEn: 'Bati',
    nameAm: 'ባቲ',
    intervals: [0, 4, 5, 7, 11],
    toneStyle: 1,
  ),
  // Books call these two ንዑስ.
  BegenaKignitMeta(
    id: 'tizitaMinor',
    nameEn: 'Tizita (Minor)',
    nameAm: 'ትዝታ (ደቂቅ)',
    intervals: [0, 2, 3, 7, 8],
    toneStyle: 1,
  ),
  BegenaKignitMeta(
    id: 'batiMinor',
    nameEn: 'Bati (Minor)',
    nameAm: 'ባቲ (ደቂቅ)',
    intervals: [0, 3, 5, 7, 10],
    toneStyle: 1,
  ),
];

/// For hymns whose book names no kignit. It has no notes: tuning to a guess
/// would be worse than saying so.
const BegenaKignitMeta kUnknownKignit = BegenaKignitMeta(
  id: 'unknown',
  nameEn: 'Kignit not known',
  nameAm: 'ቅኝቱ አልታወቀም',
  intervals: [],
  toneStyle: 0,
);

/// Hymn-book string numbers from the lowest string to the highest.
const List<int> kBegenaStringOrder = [2, 3, 1, 5, 4];

final Map<String, BegenaKignitMeta> kBegenaKignitById = {
  for (final k in kBegenaKignits) k.id: k,
};

String normalizeKignitId(String raw) => switch (raw) {
      'wanen' => 'tizita',
      'chernet' => 'anchihoye',
      _ => raw,
    };

BegenaKignitMeta kignitMetaOf(String id) =>
    kBegenaKignitById[normalizeKignitId(id)] ?? kUnknownKignit;

class BegenaBookInfo {
  const BegenaBookInfo({
    required this.id,
    required this.nameAm,
    required this.nameEn,
  });

  final String id;
  final String nameAm;
  final String nameEn;

  String label(bool isAmharic) => isAmharic ? nameAm : nameEn;

  factory BegenaBookInfo.fromJson(Map<String, dynamic> json) => BegenaBookInfo(
        id: json['id'] as String? ?? '',
        nameAm: json['nameAm'] as String? ?? '',
        nameEn: json['nameEn'] as String? ?? '',
      );
}

class BegenaSong {
  BegenaSong({
    required this.id,
    required this.title,
    required this.titleEn,
    required this.zemari,
    required this.zemariEn,
    required String kignit,
    required this.level,
    required this.book,
    required this.page,
    required this.strings,
    required this.lyrics,
    this.stringNotes,
  })  : kignit = normalizeKignitId(kignit),
        _searchKeyAm = _foldAmharic(
            '$title $zemari ${kignitMetaOf(kignit).nameAm} ${lyrics.join(' ')}'
                .toLowerCase()),
        _searchKeyAmCompact = _foldAmharic(
            '$title$zemari${kignitMetaOf(kignit).nameAm}${lyrics.join('')}'
                .toLowerCase())
            .replaceAll(RegExp(r'[\s.,:;!?\-–—/\\()]+'), ''),
        _searchKeyEn =
            '${titleEn.toLowerCase()} ${zemariEn.toLowerCase()} ${kignitMetaOf(kignit).nameEn.toLowerCase()} ${normalizeKignitId(kignit)} $kignit',
        _searchKeyEnPhonetic = _foldPhoneticEn(
            '$titleEn $zemariEn ${kignitMetaOf(kignit).nameEn} $kignit');

  final String id;
  final String title;
  final String titleEn;
  final String zemari;
  final String zemariEn;
  final String kignit;
  final int level;
  final String book;
  final int page;
  final List<List<String>> strings;
  final List<String> lyrics;

  /// Notes the strings were heard at (`0..11` from C, lowest string first), for
  /// songs extracted from audio. Null for hymns from the books.
  final List<int>? stringNotes;

  /// Notes to tune to: the recording's own, or the kignit's from C.
  /// Empty when the kignit is not known.
  List<int> get tuningNotes => stringNotes ?? kignitMetaOf(kignit).intervals;

  bool get canTune => tuningNotes.isNotEmpty;

  final String _searchKeyAm;
  final String _searchKeyAmCompact;
  final String _searchKeyEn;
  final String _searchKeyEnPhonetic;

  bool get hasStrings => strings.isNotEmpty;

  /// True for songs the user added, which can be renamed and deleted.
  bool get isCustom => id.startsWith('custom-') || id.startsWith('yt-');

  String displayTitle(bool isAmharic) =>
      isAmharic ? title : (titleEn.isNotEmpty ? '$title · $titleEn' : title);

  String shortTitle(bool isAmharic) => title;

  String subtitleTitle(bool isAmharic) => isAmharic ? titleEn : titleEn;

  String displayZemari(bool isAmharic) {
    if (zemari.isEmpty) return '';
    return isAmharic ? zemari : (zemariEn.isNotEmpty ? zemariEn : zemari);
  }

  /// Section header letter (`A`–`Z` in EN or base Ethiopic Fidel in AM).
  String indexLetter(bool isAmharic) {
    if (!isAmharic && titleEn.isNotEmpty) {
      final first = titleEn.trim()[0].toUpperCase();
      if (RegExp(r'[A-Z]').hasMatch(first)) return first;
    }
    final t = title.trim();
    if (t.isEmpty) return '#';
    final cp = t.codeUnitAt(0);
    if (cp >= 0x1200 && cp <= 0x1357) {
      // Group vowel orders under the base 1st-order Fidel character.
      final base = cp & ~0x7;
      return String.fromCharCode(base);
    }
    return t[0].toUpperCase();
  }

  bool matchesQuery(
    String foldedQuery,
    String compactFoldedQuery,
    String rawLower,
    String phoneticEnQuery,
  ) {
    if (foldedQuery.isEmpty) return true;
    return _searchKeyAm.contains(foldedQuery) ||
        (compactFoldedQuery.isNotEmpty &&
            _searchKeyAmCompact.contains(compactFoldedQuery)) ||
        _searchKeyEn.contains(rawLower) ||
        (phoneticEnQuery.length >= 2 &&
            _searchKeyEnPhonetic.contains(phoneticEnQuery));
  }

  factory BegenaSong.fromJson(Map<String, dynamic> json) {
    final rawStrings = json['strings'] as List? ?? const [];
    final parsedStrings = rawStrings
        .map((row) => (row as List).map((e) => e.toString()).toList())
        .toList();
    final rawLyrics = json['lyrics'] as List? ?? const [];
    final rawNotes = json['stringNotes'] as List?;
    return BegenaSong(
      id: json['id'] as String,
      title: json['title'] as String? ?? '',
      titleEn: json['titleEn'] as String? ?? '',
      zemari: json['zemari'] as String? ?? '',
      zemariEn: json['zemariEn'] as String? ?? '',
      kignit: json['kignit'] as String? ?? kUnknownKignit.id,
      level: ((json['level'] as num?) ?? 1).toInt().clamp(1, 3),
      book: json['book'] as String? ?? '',
      page: ((json['page'] as num?) ?? 1).toInt(),
      strings: parsedStrings,
      lyrics: rawLyrics.map((e) => e.toString()).toList(),
      stringNotes: rawNotes?.length == 5
          ? rawNotes!.map((e) => (e as num).toInt() % 12).toList()
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'titleEn': titleEn,
        'zemari': zemari,
        'zemariEn': zemariEn,
        'kignit': kignit,
        'level': level,
        'book': book,
        'page': page,
        'strings': strings,
        'lyrics': lyrics,
        if (stringNotes != null) 'stringNotes': stringNotes,
      };
}

class BegenaSetlist {
  const BegenaSetlist({
    required this.id,
    required this.name,
    required this.songIds,
    required this.createdAt,
  });

  final String id;
  final String name;
  final List<String> songIds;
  final int createdAt;

  BegenaSetlist copyWith({
    String? name,
    List<String>? songIds,
  }) =>
      BegenaSetlist(
        id: id,
        name: name ?? this.name,
        songIds: songIds ?? this.songIds,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'songIds': songIds,
        'createdAt': createdAt,
      };

  factory BegenaSetlist.fromJson(Map<String, dynamic> json) => BegenaSetlist(
        id: json['id'] as String,
        name: json['name'] as String? ?? '',
        songIds:
            (json['songIds'] as List? ?? const []).map((e) => '$e').toList(),
        createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      );
}

class SetlistKignitGroup {
  const SetlistKignitGroup({
    required this.kignit,
    required this.songs,
    required this.startIndex,
    required this.previousKignit,
  });

  final String kignit;
  final List<BegenaSong> songs;
  final int startIndex;

  /// What the begena is tuned to before this group; null if nothing yet.
  final String? previousKignit;

  bool get canTune => songs.first.canTune;
  bool get needsRetune => previousKignit != null && previousKignit != kignit;
}

String _foldPhoneticEn(String input) {
  var s = input
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z]'), '')
      .replaceAll('ph', 'f')
      .replaceAll('q', 'k')
      .replaceAll('ay', 'ai')
      .replaceAll('yi', 'e')
      .replaceAll('i', 'e')
      .replaceAll('y', 'e');
  // Collapse adjacent duplicate consonants/vowels (e.g. ss -> s, ll -> l)
  return s.replaceAllMapped(RegExp(r'(.)\1+'), (m) => m.group(1)!);
}

String _foldAmharic(String input) {
  final buf = StringBuffer();
  for (var i = 0; i < input.length; i++) {
    final ch = input[i];
    buf.write(_homophoneFold[ch] ?? ch);
  }
  return buf.toString();
}

const Map<String, String> _homophoneFold = {
  'ሃ': 'ሀ',
  'ሐ': 'ሀ', 'ሑ': 'ሁ', 'ሒ': 'ሂ', 'ሓ': 'ሀ', 'ሔ': 'ሄ', 'ሕ': 'ህ', 'ሖ': 'ሆ',
  'ኀ': 'ሀ', 'ኁ': 'ሁ', 'ኂ': 'ሂ', 'ኃ': 'ሀ', 'ኄ': 'ሄ', 'ኅ': 'ህ', 'ኾ': 'ሆ',
  'ሠ': 'ሰ', 'ሡ': 'ሱ', 'ሢ': 'ሲ', 'ሣ': 'ሳ', 'ሤ': 'ሴ', 'ሥ': 'ስ', 'ሦ': 'ሶ',
  'ዐ': 'አ', 'ዑ': 'ኡ', 'ዒ': 'ኢ', 'ዓ': 'አ', 'ዔ': 'ኤ', 'ዕ': 'እ', 'ዖ': 'ኦ',
  'ኣ': 'አ',
  'ፀ': 'ጸ', 'ፁ': 'ጹ', 'ፂ': 'ጺ', 'ጻ': 'ጻ', 'ፄ': 'ጼ', 'ፅ': 'ጽ', 'ጾ': 'ጾ',
};

class LibraryStore extends ChangeNotifier {
  LibraryStore({this.initialAssetJson});

  final String? initialAssetJson;

  bool _loaded = false;
  List<BegenaSong> _songs = const [];
  Map<String, BegenaSong> _songById = const {};
  Map<String, BegenaBookInfo> _bookById = const {};
  final Set<String> _savedIds = <String>{};
  final List<BegenaSetlist> _setlists = <BegenaSetlist>[];

  String _query = '';
  String? _filterKignit;
  String? _filterZemari;
  bool _onlyWithStrings = false;
  LibrarySort _sort = LibrarySort.titleAsc;

  bool get loaded => _loaded;
  List<BegenaSong> get allSongs => _songs;
  Set<String> get savedIds => Set.unmodifiable(_savedIds);
  List<BegenaSetlist> get setlists => List.unmodifiable(_setlists);

  String get query => _query;
  String? get filterKignit => _filterKignit;
  String? get filterZemari => _filterZemari;
  bool get onlyWithStrings => _onlyWithStrings;
  LibrarySort get sort => _sort;

  int get activeFilterCount {
    var count = 0;
    if (_filterKignit != null) count++;
    if (_filterZemari != null) count++;
    if (_onlyWithStrings) count++;
    return count;
  }

  BegenaSong? songById(String id) => _songById[id];
  BegenaBookInfo? bookOf(String id) => _bookById[id];

  bool isSaved(String songId) => _savedIds.contains(songId);

  List<BegenaSong> get savedSongs =>
      _songs.where((s) => _savedIds.contains(s.id)).toList();

  /// Kignit IDs that exist in the loaded catalog, ordered canonically.
  List<BegenaKignitMeta> get availableKignits {
    final present = {for (final s in _songs) s.kignit};
    return [...kBegenaKignits, kUnknownKignit]
        .where((k) => present.contains(k.id))
        .toList();
  }

  /// Singers ordered by hymn count descending.
  List<({String nameAm, String nameEn, int count})> get availableZemaris {
    final counts = <String, int>{};
    final enMap = <String, String>{};
    for (final s in _songs) {
      if (s.zemari.isEmpty) continue;
      counts[s.zemari] = (counts[s.zemari] ?? 0) + 1;
      if (s.zemariEn.isNotEmpty) enMap[s.zemari] = s.zemariEn;
    }
    final list = counts.entries
        .map((e) => (
              nameAm: e.key,
              nameEn: enMap[e.key] ?? e.key,
              count: e.value,
            ))
        .toList()
      ..sort((a, b) => b.count.compareTo(a.count));
    return list;
  }

  Future<void> load() async {
    if (_loaded) return;
    try {
      final rawJson =
          initialAssetJson ?? await rootBundle.loadString(_hymnsAssetPath);
      final parsed = rawJson.length > 32768
          ? await compute(_decodeLibraryPayload, rawJson)
          : _decodeLibraryPayload(rawJson);
      _songs = parsed.songs;
      _songById = {for (final s in _songs) s.id: s};
      _bookById = {for (final b in parsed.books) b.id: b};
    } catch (_) {
      _songs = const [];
      _songById = const {};
      _bookById = const {};
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final customRaw = prefs.getString(_customSongsStorageKey);
      if (customRaw != null && customRaw.isNotEmpty) {
        final decodedCustom = jsonDecode(customRaw) as List;
        final customSongs = decodedCustom
            .map(
              (e) => BegenaSong.fromJson(Map<String, dynamic>.from(e as Map)),
            )
            .toList();
        if (customSongs.isNotEmpty) {
          final existingIds = {for (final s in _songs) s.id};
          final newOnes = customSongs.where((c) => !existingIds.contains(c.id));
          _songs = [...newOnes, ..._songs];
          _songById = {for (final s in _songs) s.id: s};
        }
      }

      final savedRaw = prefs.getStringList(_savedStorageKey) ?? const [];
      _savedIds
        ..clear()
        ..addAll(savedRaw.where(_songById.containsKey));

      final setRaw = prefs.getString(_setlistsStorageKey);
      if (setRaw != null && setRaw.isNotEmpty) {
        final decoded = jsonDecode(setRaw) as List;
        _setlists
          ..clear()
          ..addAll(decoded
              .map((e) =>
                  BegenaSetlist.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList());
      }
    } catch (_) {
      // Keep empty persisted collections if unreadable.
    }

    _loaded = true;
    notifyListeners();
  }

  List<BegenaSong> filteredSongs({required bool isAmharic}) {
    final rawLower = _query.trim().toLowerCase();
    final foldedQ = _foldAmharic(rawLower);
    final compactFoldedQ =
        foldedQ.replaceAll(RegExp(r'[\s.,:;!?\-–—/\\()]+'), '');
    final phoneticQ = _foldPhoneticEn(rawLower);

    final out = _songs.where((s) {
      if (_filterKignit != null && s.kignit != _filterKignit) return false;
      if (_filterZemari != null && s.zemari != _filterZemari) return false;
      if (_onlyWithStrings && !s.hasStrings) return false;
      if (!s.matchesQuery(foldedQ, compactFoldedQ, rawLower, phoneticQ)) {
        return false;
      }
      return true;
    }).toList();

    switch (_sort) {
      case LibrarySort.titleAsc:
        out.sort((a, b) => isAmharic
            ? a.title.compareTo(b.title)
            : a.titleEn.compareTo(b.titleEn));
      case LibrarySort.withStringsFirst:
        out.sort((a, b) {
          final cmp = (b.hasStrings ? 1 : 0).compareTo(a.hasStrings ? 1 : 0);
          if (cmp != 0) return cmp;
          return isAmharic
              ? a.title.compareTo(b.title)
              : a.titleEn.compareTo(b.titleEn);
        });
    }
    return out;
  }

  void setQuery(String value) {
    if (_query == value) return;
    _query = value;
    notifyListeners();
  }

  void setFilterKignit(String? kignit) {
    if (_filterKignit == kignit) return;
    _filterKignit = kignit;
    notifyListeners();
  }

  void setFilterZemari(String? zemari) {
    if (_filterZemari == zemari) return;
    _filterZemari = zemari;
    notifyListeners();
  }

  void setOnlyWithStrings(bool value) {
    if (_onlyWithStrings == value) return;
    _onlyWithStrings = value;
    notifyListeners();
  }

  void applyFilters({
    String? kignit,
    String? zemari,
    bool? onlyWithStrings,
  }) {
    _filterKignit = kignit;
    _filterZemari = zemari;
    if (onlyWithStrings != null) _onlyWithStrings = onlyWithStrings;
    notifyListeners();
  }

  void resetFilters() {
    _filterKignit = null;
    _filterZemari = null;
    _onlyWithStrings = false;
    notifyListeners();
  }

  void cycleSort() {
    _sort = switch (_sort) {
      LibrarySort.titleAsc => LibrarySort.withStringsFirst,
      LibrarySort.withStringsFirst => LibrarySort.titleAsc,
    };
    notifyListeners();
  }

  Future<bool> toggleSaved(String songId) async {
    final added = !_savedIds.contains(songId);
    if (added) {
      _savedIds.add(songId);
    } else {
      _savedIds.remove(songId);
    }
    notifyListeners();
    await _persistSaved();
    return added;
  }

  Future<BegenaSetlist> createSetlist(String name,
      {String? initialSongId}) async {
    final trimmed = name.trim();
    final setlist = BegenaSetlist(
      id: 'sl-${DateTime.now().microsecondsSinceEpoch}',
      name: trimmed,
      songIds: initialSongId != null ? [initialSongId] : const [],
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    _setlists.insert(0, setlist);
    notifyListeners();
    await _persistSetlists();
    return setlist;
  }

  Future<void> deleteSetlist(String setlistId) async {
    _setlists.removeWhere((s) => s.id == setlistId);
    notifyListeners();
    await _persistSetlists();
  }

  Future<bool> toggleSongInSetlist(String setlistId, String songId) async {
    final idx = _setlists.indexWhere((s) => s.id == setlistId);
    if (idx < 0) return false;
    final current = _setlists[idx];
    final ids = [...current.songIds];
    final added = !ids.contains(songId);
    if (added) {
      ids.add(songId);
    } else {
      ids.remove(songId);
    }
    _setlists[idx] = current.copyWith(songIds: ids);
    notifyListeners();
    await _persistSetlists();
    return added;
  }

  Future<void> reorderSetlist(
      String setlistId, int oldIndex, int newIndex) async {
    final idx = _setlists.indexWhere((s) => s.id == setlistId);
    if (idx < 0) return;
    final current = _setlists[idx];
    final ids = [...current.songIds];
    if (oldIndex < 0 ||
        oldIndex >= ids.length ||
        newIndex < 0 ||
        newIndex > ids.length) {
      return;
    }
    if (newIndex > oldIndex) newIndex--;
    final item = ids.removeAt(oldIndex);
    ids.insert(newIndex, item);
    _setlists[idx] = current.copyWith(songIds: ids);
    notifyListeners();
    await _persistSetlists();
  }

  Future<void> removeSongFromSetlist(String setlistId, int index) async {
    final idx = _setlists.indexWhere((s) => s.id == setlistId);
    if (idx < 0) return;
    final current = _setlists[idx];
    if (index < 0 || index >= current.songIds.length) return;
    final ids = [...current.songIds]..removeAt(index);
    _setlists[idx] = current.copyWith(songIds: ids);
    notifyListeners();
    await _persistSetlists();
  }

  List<BegenaSong> songsForSetlist(BegenaSetlist setlist) {
    final out = <BegenaSong>[];
    for (final id in setlist.songIds) {
      final song = _songById[id];
      if (song != null) out.add(song);
    }
    return out;
  }

  int setlistRetuneCount(BegenaSetlist setlist) {
    // A hymn with no known kignit cannot be counted as a retune.
    final songs = [for (final s in songsForSetlist(setlist)) if (s.canTune) s];
    if (songs.length <= 1) return 0;
    var retunes = 0;
    for (var i = 1; i < songs.length; i++) {
      if (songs[i].kignit != songs[i - 1].kignit) retunes++;
    }
    return retunes;
  }

  List<String> setlistDistinctKignits(BegenaSetlist setlist) {
    final seen = <String>{};
    final out = <String>[];
    for (final s in songsForSetlist(setlist)) {
      if (seen.add(s.kignit)) out.add(s.kignit);
    }
    return out;
  }

  List<SetlistKignitGroup> groupSetlistByKignit(BegenaSetlist setlist) {
    final songs = songsForSetlist(setlist);
    if (songs.isEmpty) return const [];
    final groups = <SetlistKignitGroup>[];
    var curKignit = songs.first.kignit;
    var curList = <BegenaSong>[songs.first];
    var startIdx = 0;
    String? tunedTo;
    for (var i = 1; i < songs.length; i++) {
      if (songs[i].kignit == curKignit) {
        curList.add(songs[i]);
      } else {
        groups.add(SetlistKignitGroup(
          kignit: curKignit,
          songs: curList,
          startIndex: startIdx,
          previousKignit: tunedTo,
        ));
        if (curList.first.canTune) tunedTo = curKignit;
        curKignit = songs[i].kignit;
        curList = <BegenaSong>[songs[i]];
        startIdx = i;
      }
    }
    groups.add(SetlistKignitGroup(
      kignit: curKignit,
      songs: curList,
      startIndex: startIdx,
      previousKignit: tunedTo,
    ));
    return groups;
  }

  Future<void> addCustomSong(BegenaSong song, {bool markSaved = true}) async {
    _songs = [song, ..._songs.where((s) => s.id != song.id)];
    _songById = {for (final s in _songs) s.id: s};
    if (markSaved) {
      _savedIds.add(song.id);
    }
    notifyListeners();
    await _persistCustomSongs();
    if (markSaved) {
      await _persistSaved();
    }
  }

  Future<void> renameCustomSong(String songId, String title) async {
    final song = _songById[songId];
    final trimmed = title.trim();
    if (song == null || !song.isCustom || trimmed.isEmpty) return;
    final renamed = BegenaSong.fromJson({
      ...song.toJson(),
      'title': trimmed,
      'titleEn': trimmed,
    });
    _songs = [for (final s in _songs) s.id == songId ? renamed : s];
    _songById = {for (final s in _songs) s.id: s};
    notifyListeners();
    await _persistCustomSongs();
  }

  /// Deletes a song the user added, also from saved songs and setlists.
  Future<void> deleteCustomSong(String songId) async {
    final song = _songById[songId];
    if (song == null || !song.isCustom) return;
    _songs = [for (final s in _songs) if (s.id != songId) s];
    _songById = {for (final s in _songs) s.id: s};
    _savedIds.remove(songId);
    for (var i = 0; i < _setlists.length; i++) {
      final ids = _setlists[i].songIds;
      if (ids.contains(songId)) {
        _setlists[i] = _setlists[i]
            .copyWith(songIds: ids.where((id) => id != songId).toList());
      }
    }
    notifyListeners();
    await _persistCustomSongs();
    await _persistSaved();
    await _persistSetlists();
  }

  Future<void> _persistCustomSongs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final customOnes = _songs.where((s) => s.isCustom).toList();
      await prefs.setString(
        _customSongsStorageKey,
        jsonEncode(customOnes.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> _persistSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_savedStorageKey, _savedIds.toList());
    } catch (_) {}
  }

  Future<void> _persistSetlists() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _setlistsStorageKey,
        jsonEncode(_setlists.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }
}

({List<BegenaBookInfo> books, List<BegenaSong> songs}) _decodeLibraryPayload(
    String rawJson) {
  final root = jsonDecode(rawJson) as Map<String, dynamic>;
  final books = (root['books'] as List? ?? const [])
      .map((e) => BegenaBookInfo.fromJson(Map<String, dynamic>.from(e as Map)))
      .toList();
  final songs = (root['songs'] as List? ?? const [])
      .map((e) => BegenaSong.fromJson(Map<String, dynamic>.from(e as Map)))
      .toList();
  return (books: books, songs: songs);
}
