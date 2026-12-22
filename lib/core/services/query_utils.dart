// Helpers for queries that can return more rows than one request allows.

/// Supabase returns at most 1,000 rows per request by default, and silently
/// drops the rest. Keep this below that limit.
const int kBatchSize = 500;

/// Calls [fetch] for one batch after another until a batch comes back short.
/// [fetch] receives the first and last row index, as used by `.range()`.
/// The query must have a stable order, or rows can repeat or go missing.
Future<List<T>> fetchAllRows<T>(
  Future<List<T>> Function(int from, int to) fetch, {
  int batchSize = kBatchSize,
}) async {
  final rows = <T>[];
  while (true) {
    final batch = await fetch(rows.length, rows.length + batchSize - 1);
    rows.addAll(batch);
    if (batch.length < batchSize) return rows;
  }
}

/// An `ilike` pattern that finds [text] anywhere, treating `%` and `_` in it
/// as ordinary characters.
String containsPattern(String text) {
  final escaped = text.replaceAllMapped(RegExp(r'[\\%_]'), (m) => '\\${m[0]}');
  return '%$escaped%';
}

/// A pattern that finds a phone number however it was typed: "+91 98765-43210"
/// matches "9876543210". Returns null when [text] has no digits.
String? phonePattern(String text) {
  var digits = text.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return null;
  // Drop a country code so numbers saved without one still match.
  if (digits.length > 10) digits = digits.substring(digits.length - 10);
  return '%${digits.split('').join('%')}%';
}

/// An `or` filter matching [term] in any of [columns]. Characters that would
/// break the filter syntax are replaced by the single-character wildcard.
String anyColumnContains(List<String> columns, String term) {
  final safe = term.replaceAll(RegExp(r'[,()"\\%*]'), '_');
  return columns.map((c) => '$c.ilike."%$safe%"').join(',');
}
