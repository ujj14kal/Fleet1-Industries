/// True when every word of [search] is somewhere in [texts].
bool matchesSearch(String search, Iterable<String?> texts) {
  final all = texts.whereType<String>().join(' ').toLowerCase();
  return search
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .every((word) => all.contains(word));
}
