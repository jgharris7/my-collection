import 'package:sqlite3/common.dart';

import '../domain/specimen.dart';
import '../domain/specimen_field.dart';
import '../domain/specimen_search.dart';
import '../domain/specimen_type.dart';
import 'app_database.dart';
import 'full_text_query.dart';
import 'sort_order.dart';

/// A column of the collection table.
enum CollectionColumn {
  flag('Flag', 'Flag', width: 60, numeric: true),
  number('SpecNum', 'Seq. no.', width: 80, numeric: true),
  specId('SpecId', 'SpecId', width: 130),
  type('SpecType', 'Type', width: 80),
  name('Name', 'Name', width: 160),
  variety('Variety', 'Variety'),
  associations('Assoc', 'Associations', width: 150),
  place('Mine', 'Place', width: 180),
  detail('MineLoc', 'Detail'),
  city('City', 'City'),
  county('County', 'County'),
  state('State', 'State'),
  nation('Nation', 'Nation', width: 130),
  genus('Genus', 'Genus'),
  species('Species', 'Species'),
  formation('Formation', 'Formation'),
  period('PeriodName', 'Period'),
  rock('Rock', 'Rock'),
  sizeClass('SizeClass', 'Size class'),
  mass('Dimension', 'Mass', width: 80, numeric: true),
  form('Form', 'Form'),
  acquiredBy('AcqMethod', 'Acquired by'),
  acquired('AcqDate', 'Acquired', width: 100),
  from('AcqLoc', 'From', width: 180),
  cost('Cost', 'Cost', width: 80, numeric: true),
  value('Value', 'Value', width: 80, numeric: true),
  valued('ValueDate', 'Valued', width: 100),
  status('Status', 'Status'),
  condition('Condition', 'Condition'),
  crystalSize('XtlSize', 'Xtl size', width: 90),
  placement('Placement', 'Placement'),
  color('Color', 'Color'),
  fluorescence('Cust5', 'Fluorescence', width: 150);

  const CollectionColumn(
    this.column,
    this.label, {
    this.width = 110,
    this.numeric = false,
  });

  final String column;
  final String label;
  final double width;
  final bool numeric;

  /// The specimen field shown in this column, if it is one.
  SpecimenField? get field => this == period
      ? SpecimenField.period
      : SpecimenField.values.where((f) => f.column == column).firstOrNull;
}

/// A row of the collection table.
class CollectionRow {
  const CollectionRow(this.specNum, this.flagged, this._cells);

  final int specNum;
  final bool flagged;
  final List<String> _cells;

  String operator [](CollectionColumn column) => _cells[column.index];
}

/// A row of a search: the values of the asked-for fields, in order.
class SearchRow {
  const SearchRow(this.specNum, this.values);

  final int specNum;
  final List<String> values;
}

/// Thrown when saving a specimen number that another specimen already has.
class DuplicateSpecimenNumberException implements Exception {
  const DuplicateSpecimenNumberException(this.specId);

  final String specId;

  @override
  String toString() => 'Specimen number "$specId" is already in use';
}

class SpecimenRepository {
  SpecimenRepository(this._database);

  final AppDatabase _database;

  CommonDatabase get _db => _database.raw;

  /// The sequence number the next new specimen will get: one more than the
  /// number of specimens ever entered, including any since deleted.
  int nextSequenceNumber() =>
      _db
              .select('SELECT LastNumber + 1 AS next FROM specimen_sequence')
              .single['next']
          as int;

  /// Sequence numbers of every specimen, in the order they were added.
  List<int> allSpecNums() => [
    for (final row in _db.select(
      'SELECT SpecNum FROM specimens ORDER BY SpecNum',
    ))
      row['SpecNum'] as int,
  ];

  Specimen? find(int specNum) {
    final rows = _db.select('SELECT * FROM specimen_view WHERE SpecNum = ?', [
      specNum,
    ]);
    if (rows.isEmpty) return null;
    final row = rows.single;
    return Specimen(
      specNum: specNum,
      type: SpecimenType.fromCode(row['SpecType'] as String),
      flagged: row['Flag'] == 1,
      values: {
        for (final field in SpecimenField.values)
          field: _text(row[field.column]),
      },
    );
  }

  /// Finds a specimen number exactly, or else the first one starting with
  /// [specId].
  int? findSpecNum(String specId) {
    final text = specId.trim();
    if (text.isEmpty) return null;
    final rows = _db.select(
      'SELECT SpecNum FROM specimens '
      'WHERE SpecId = ?1 COLLATE NOCASE '
      '  OR substr(SpecId, 1, length(?1)) = ?1 COLLATE NOCASE '
      'ORDER BY SpecId <> ?1 COLLATE NOCASE, SpecId COLLATE NOCASE LIMIT 1',
      [text],
    );
    return rows.isEmpty ? null : rows.single['SpecNum'] as int;
  }

  bool isSpecIdTaken(String specId, {int? exceptSpecNum}) => _db.select(
    'SELECT 1 FROM specimens '
    'WHERE SpecId = ? COLLATE NOCASE AND SpecNum IS NOT ?',
    [specId.trim(), exceptSpecNum],
  ).isNotEmpty;

  /// Inserts or updates [specimen] and returns its sequence number. Must be
  /// called inside a transaction if it is to be atomic with other changes.
  int save(Specimen specimen) {
    final specId = specimen[SpecimenField.specId].trim();
    if (isSpecIdTaken(specId, exceptSpecNum: specimen.specNum)) {
      throw DuplicateSpecimenNumberException(specId);
    }
    final columns = {
      'SpecType': specimen.type.code,
      'Flag': specimen.flagged ? 1 : 0,
      for (final field in SpecimenField.inTable(FieldTable.specimens))
        field.column: specimen[field].trim(),
    };
    final names = columns.keys.map((name) => '"$name"').toList();

    final int specNum;
    if (specimen.specNum case final existing?) {
      specNum = existing;
      _db.execute(
        'UPDATE specimens SET ${names.map((n) => '$n = ?').join(', ')} '
        'WHERE SpecNum = ?',
        [...columns.values, specNum],
      );
      if (_db.updatedRows == 0) {
        throw const DatabaseException('This specimen no longer exists.');
      }
    } else {
      specNum = nextSequenceNumber();
      _db.execute(
        'INSERT INTO specimens (SpecNum, ${names.join(', ')}) '
        'VALUES (?, ${names.map((_) => '?').join(', ')})',
        [specNum, ...columns.values],
      );
    }
    _saveSideTable('specimen_geology', FieldTable.geology, specNum, specimen);
    _saveSideTable('fossil_details', FieldTable.fossil, specNum, specimen);
    return specNum;
  }

  void _saveSideTable(
    String tableName,
    FieldTable table,
    int specNum,
    Specimen specimen,
  ) {
    final fields = SpecimenField.inTable(table).toList();
    _db.execute('DELETE FROM $tableName WHERE SpecNum = ?', [specNum]);
    if (fields.every((field) => specimen[field].trim().isEmpty)) return;
    _db.execute(
      'INSERT INTO $tableName (SpecNum, ${fields.map((f) => f.column).join(', ')}) '
      'VALUES (?, ${fields.map((_) => '?').join(', ')})',
      [
        specNum,
        for (final field in fields)
          field == SpecimenField.period
              ? int.tryParse(specimen[field])
              : specimen[field].trim(),
      ],
    );
  }

  /// Deletes a specimen and its photo links. Photo files are not touched.
  void delete(int specNum) =>
      _db.execute('DELETE FROM specimens WHERE SpecNum = ?', [specNum]);

  /// Rows for the collection table. [search] is a full-text search.
  List<CollectionRow> list({
    CollectionColumn sortBy = CollectionColumn.number,
    bool ascending = true,
    SpecimenType? type,
    String search = '',
    bool flaggedOnly = false,
  }) {
    final match = toFullTextQuery(search);
    if (match == null && search.trim().isNotEmpty) return const [];
    final conditions = [
      if (type != null) 'SpecType = ?',
      if (flaggedOnly) 'Flag = 1',
      if (match != null) 'SpecNum IN (SELECT rowid FROM specimen_fts WHERE specimen_fts MATCH ?)',
    ];
    final columns = CollectionColumn.values.map((c) => c.column).join(', ');
    final rows = _db.select(
      'SELECT $columns FROM specimen_view '
      '${conditions.isEmpty ? '' : 'WHERE ${conditions.join(' AND ')} '}'
      '${orderByClause(sortBy.column, tieBreaker: 'SpecNum', ascending: ascending, numeric: sortBy.numeric)}',
      [if (type != null) type.code, ?match],
    );
    return [
      for (final row in rows)
        CollectionRow(row['SpecNum'] as int, row['Flag'] == 1, [
          for (final column in CollectionColumn.values)
            switch (column) {
              CollectionColumn.type => SpecimenType.fromCode(
                row['SpecType'] as String,
              ).label,
              _ => _text(row[column.column]),
            },
        ]),
    ];
  }

  /// The [fields] of the specimens matching [search], sorted by [sortBy];
  /// with [only], of that specimen if it matches. The period is shown by name.
  List<SearchRow> search(
    SpecimenSearch search, {
    required List<SpecimenField> fields,
    SpecimenField sortBy = SpecimenField.specId,
    bool ascending = true,
    int? only,
  }) {
    final conditions = <String>[if (only != null) 'SpecNum = ?'];
    final arguments = <Object>[?only];
    for (final MapEntry(key: field, value: text) in search.patterns.entries) {
      final pattern = toLikePattern(text);
      if (pattern == null) continue;
      conditions.add(
        "TRIM(COALESCE(${_searchColumn(field)}, '')) LIKE ? ESCAPE '\\'",
      );
      arguments.add(pattern);
    }
    for (final MapEntry(key: field, value: range) in search.ranges.entries) {
      if (range.isEmpty) continue;
      final number = _numberOf(field.column);
      conditions.add("${field.column} GLOB '*[0-9]*'");
      if (range.min case final min?) {
        conditions.add('$number >= ?');
        arguments.add(min);
      }
      if (range.max case final max?) {
        conditions.add('$number <= ?');
        arguments.add(max);
      }
    }
    final sortColumn = _searchColumn(sortBy);
    final rows = _db.select(
      'SELECT SpecNum, ${fields.map(_searchColumn).join(', ')} '
      'FROM specimen_view '
      '${conditions.isEmpty ? '' : 'WHERE ${conditions.join(' AND ')} '}'
      '${orderByClause(sortColumn, tieBreaker: 'SpecNum', ascending: ascending, numeric: sortBy.numeric)}',
      arguments,
    );
    return [
      for (final row in rows)
        SearchRow(row['SpecNum'] as int, [
          for (final field in fields) _text(row[_searchColumn(field)]).trim(),
        ]),
    ];
  }

  void setFlag(Iterable<int> specNums, {required bool flagged}) {
    final statement = _db.prepare(
      'UPDATE specimens SET Flag = ? WHERE SpecNum = ?',
    );
    try {
      _database.transaction(() {
        for (final specNum in specNums) {
          statement.execute([flagged ? 1 : 0, specNum]);
        }
      });
    } finally {
      statement.close();
    }
  }
}

String _text(Object? value) => value?.toString() ?? '';

/// The column of [field] in `specimen_view`, showing the period by name.
String _searchColumn(SpecimenField field) =>
    field == SpecimenField.period ? 'PeriodName' : field.column;

/// [column] as a number, ignoring `$` and thousands separators.
String _numberOf(String column) =>
    "CAST(REPLACE(REPLACE($column, '\$', ''), ',', '') AS REAL)";
