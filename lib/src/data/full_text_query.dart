/// Turns what the user typed into an FTS5 query that matches rows containing
/// every word, treating each as a prefix. Returns null if there is nothing to
/// search for.
String? toFullTextQuery(String input) {
  final searchable = RegExp(r'[\p{L}\p{N}]', unicode: true);
  final words = input.split(RegExp(r'\s+')).where(searchable.hasMatch);
  if (words.isEmpty) return null;
  return words.map((word) => '"${word.replaceAll('"', '""')}"*').join(' ');
}
