/// Builds an ORDER BY clause that puts blanks last in both directions.
///
/// [expression] and [tieBreaker] must come from code, never from user input.
String orderByClause(
  String expression, {
  required String tieBreaker,
  bool ascending = true,
  bool numeric = false,
}) {
  final key = numeric
      ? 'CAST($expression AS REAL)'
      : '$expression COLLATE NOCASE';
  return "ORDER BY ($expression IS NULL OR $expression IN ('', '-')), "
      '$key ${ascending ? 'ASC' : 'DESC'}, $tieBreaker';
}
