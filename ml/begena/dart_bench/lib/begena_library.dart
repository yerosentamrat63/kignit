// Stub of the Flutter-dependent library: only what the extractor needs.
class BegenaSong {
  const BegenaSong({required this.id, required this.title, required this.titleEn, required this.zemari,
      required this.zemariEn, required this.kignit, this.stringNotes = const [], required this.level,
      required this.book, required this.page, required this.strings, required this.lyrics});
  final String id, title, titleEn, zemari, zemariEn, kignit, book;
  final List<int> stringNotes;
  final int level, page;
  final List<List<String>> strings;
  final List<String> lyrics;
}

const List<int> kBegenaStringOrder = [2, 3, 1, 5, 4];
