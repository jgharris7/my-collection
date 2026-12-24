import '../domain/mineral.dart';
import 'app_database.dart';
import 'full_text_query.dart';
import 'sort_order.dart';

/// Reads and writes the mineral reference table.
class MineralRepository {
  MineralRepository(this._database);

  final AppDatabase _database;

  static final _columns = MineralField.values
      .map((f) => '"${f.column}"')
      .join(', ');

  /// All minerals matching [search], a full-text search. A null [sortBy] sorts
  /// by id.
  List<Mineral> list({
    MineralField? sortBy = MineralField.name,
    bool ascending = true,
    String search = '',
  }) {
    final match = toFullTextQuery(search);
    if (match == null && search.trim().isNotEmpty) return const [];
    final rows = _database.raw.select(
      'SELECT MinId, $_columns FROM minerals '
      '${match == null ? '' : 'WHERE MinId IN (SELECT rowid FROM mineral_fts WHERE mineral_fts MATCH ?) '}'
      '${orderByClause(sortBy == null ? 'MinId' : '"${sortBy.column}"', tieBreaker: 'MinId', ascending: ascending, numeric: sortBy == null || sortBy == MineralField.verified)}',
      [?match],
    );
    final minerals = [
      for (final row in rows)
        Mineral(
          id: row['MinId'] as int,
          values: {
            for (final field in MineralField.values)
              field: row[field.column]?.toString() ?? '',
          },
        ),
    ];
    if (match == null || sortBy != MineralField.name) return minerals;

    // Searching by name is the usual case: "calci" should show Calcite before
    // the many minerals that merely contain calcium.
    final start = search.trim().toLowerCase();
    bool named(Mineral mineral) =>
        mineral[MineralField.name].toLowerCase().startsWith(start);
    return [
      ...minerals.where(named),
      ...minerals.where((mineral) => !named(mineral)),
    ];
  }

  bool isNameTaken(String name, {int? exceptId}) => _database.raw.select(
    'SELECT 1 FROM minerals WHERE Name = ? COLLATE NOCASE AND MinId IS NOT ?',
    [name.trim(), exceptId],
  ).isNotEmpty;

  int save(Mineral mineral) {
    final values = [
      for (final field in MineralField.values)
        field == MineralField.verified
            ? (mineral.verified ? 1 : 0)
            : mineral[field].trim(),
    ];
    if (mineral.id case final id?) {
      final assignments = MineralField.values
          .map((f) => '"${f.column}" = ?')
          .join(', ');
      _database.raw.execute(
        'UPDATE minerals SET $assignments WHERE MinId = ?',
        [...values, id],
      );
      return id;
    }
    _database.raw.execute(
      'INSERT INTO minerals ($_columns) '
      'VALUES (${values.map((_) => '?').join(', ')})',
      values,
    );
    return _database.raw.lastInsertRowId;
  }

  void delete(int id) =>
      _database.raw.execute('DELETE FROM minerals WHERE MinId = ?', [id]);

  /// How many specimens carry this mineral's name.
  int specimenCount(String name) =>
      _database.raw.select(
            'SELECT count(*) AS n FROM specimens WHERE Name = ? COLLATE NOCASE',
            [name],
          ).single['n']
          as int;
}
