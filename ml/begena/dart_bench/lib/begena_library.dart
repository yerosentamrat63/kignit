// Stub of the Flutter-dependent library: only what the extractor needs.
class BegenaSong {
  const BegenaSong({required this.id, required this.title, required this.titleEn, required this.zemari,
      required this.zemariEn, required this.kignit, required this.level, required this.book,
      required this.page, required this.strings, required this.lyrics});
  final String id, title, titleEn, zemari, zemariEn, kignit, book;
  final int level, page;
  final List<List<String>> strings;
  final List<String> lyrics;
}
