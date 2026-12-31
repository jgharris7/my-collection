import 'dart:convert';

import 'package:sqlite3/common.dart';

import 'sync_schema.dart';

/// The values of a record by column. Blank ones are left out.
typedef RecordData = Map<String, Object?>;

/// Whether two values mean the same: null and blank text do.
bool sameValue(Object? a, Object? b) {
  if (a == '') a = null;
  if (b == '') b = null;
  if (a is List && b is List) return jsonEncode(a) == jsonEncode(b);
  return a == b;
}

bool sameData(RecordData a, RecordData b) =>
    {...a.keys, ...b.keys}.every((key) => sameValue(a[key], b[key]));

/// Reads and writes the collection as records: a specimen with its geology,
/// fossil details and photo links is one record, as is a list of values.
class SyncRecords {
  SyncRecords(this._db);

  final CommonDatabase _db;

  static const specimen = 'specimen';
  static const setting = 'setting';

  /// The photo links of a specimen, a list of paths.
  static const photos = 'Photos';

  static const _sideTables = {
    'specimen_geology': ['Formation', 'TimeIndex'],
    'fossil_details': ['Genus', 'Species', 'Rock'],
  };

  final _columns = <String, List<({String name, bool required})>>{};
  final _statements = <String, CommonPreparedStatement>{};

  void close() {
    for (final statement in _statements.values) {
      statement.close();
    }
    _statements.clear();
  }

  CommonPreparedStatement _prepared(String sql) =>
      _statements[sql] ??= _db.prepare(sql);

  List<({String name, bool required})> _columnsOf(String table, String key) =>
      _columns[table] ??= [
        for (final row in _db.select('PRAGMA table_info($table)'))
          if (row['name'] != key)
            (name: row['name'] as String, required: row['notnull'] == 1),
      ];

  static SyncedTable _tableOf(String kind) => kind == specimen
      ? (kind: specimen, table: 'specimens', key: 'SpecNum')
      : syncedTables.firstWhere((table) => table.kind == kind);

  /// Whether this version of the app knows [kind].
  static bool knows(String kind) =>
      kind == specimen ||
      kind == setting ||
      syncedTables.any((table) => table.kind == kind);

  /// Null if there is no such row.
  RecordData? read(String kind, String localKey) {
    if (kind == setting) return _readSetting(localKey);
    final (:table, :key, kind: _) = _tableOf(kind);
    final id = int.parse(localKey);
    final data = _readRow(table, key, id);
    if (data == null || kind != specimen) return data;
    for (final side in _sideTables.keys) {
      data.addAll(_readRow(side, 'SpecNum', id) ?? const {});
    }
    final paths = [
      for (final row in _prepared(
        'SELECT Path FROM specimen_photos WHERE SpecNum = ? '
        'ORDER BY SortOrder, PhotoId',
      ).select([id]))
        row['Path'] as String,
    ];
    if (paths.isNotEmpty) data[photos] = paths;
    return data;
  }

  RecordData? _readRow(String table, String key, int id) {
    final names = _columnsOf(table, key).map((c) => '"${c.name}"').join(', ');
    final rows = _prepared('SELECT $names FROM $table WHERE $key = ?')
        .select([id]);
    if (rows.isEmpty) return null;
    return {
      for (final MapEntry(:key, :value) in rows.first.entries)
        if (value != null && value != '') key: value,
    };
  }

  /// Writes [data], adding the row if [localKey] is new or null. Returns the
  /// local key.
  String write(String kind, String? localKey, RecordData data) {
    if (kind == setting) {
      _writeSetting(localKey!, data);
      return localKey;
    }
    final (:table, :key, kind: _) = _tableOf(kind);
    final id = _writeRow(
      table,
      key,
      localKey == null ? null : int.parse(localKey),
      data,
    );
    if (kind == specimen) {
      final current = read(specimen, '$id')!;
      for (final MapEntry(key: side, value: names) in _sideTables.entries) {
        if (names.every((name) => sameValue(current[name], data[name]))) {
          continue;
        }
        _db.execute('DELETE FROM $side WHERE SpecNum = ?', [id]);
        if (names.any((name) => !sameValue(data[name], null))) {
          _writeRow(side, 'SpecNum', id, data);
        }
      }
      if (!sameValue(current[photos], data[photos])) {
        _db.execute('DELETE FROM specimen_photos WHERE SpecNum = ?', [id]);
        for (final (index, path)
            in (data[photos] as List? ?? const []).indexed) {
          _db.execute(
            'INSERT OR IGNORE INTO specimen_photos (SpecNum, Path, SortOrder) '
            'VALUES (?, ?, ?)',
            [id, path, index],
          );
        }
      }
    }
    return '$id';
  }

  int _writeRow(String table, String key, int? id, RecordData data) {
    final columns = _columnsOf(table, key);
    final values = [
      for (final column in columns)
        data[column.name] ?? (column.required ? '' : null),
    ];
    if (id != null) {
      _prepared(
        'UPDATE $table SET ${columns.map((c) => '"${c.name}" = ?').join(', ')} '
        'WHERE $key = ?',
      ).execute([...values, id]);
      if (_db.updatedRows > 0) return id;
    }
    _prepared(
      'INSERT INTO $table ($key, ${columns.map((c) => '"${c.name}"').join(', ')}) '
      'VALUES (?${', ?' * columns.length})',
    ).execute([id, ...values]);
    return id ?? _db.lastInsertRowId;
  }

  void remove(String kind, String localKey) {
    if (kind == setting) {
      _removeSetting(localKey);
      return;
    }
    final (:table, :key, kind: _) = _tableOf(kind);
    _db.execute('DELETE FROM $table WHERE $key = ?', [int.parse(localKey)]);
  }

  // Settings have no key of their own. Their record has one value, the rows.
  static const _rows = 'Rows';

  RecordData? _readSetting(String localKey) {
    final rows = _prepared(
      'SELECT config_index, config_arg, config_value FROM config_data '
      'WHERE ${settingKeySql('config_data')} = ? '
      'ORDER BY config_index, config_arg, config_value',
    ).select([localKey]);
    if (rows.isEmpty) return null;
    return {
      _rows: [for (final row in rows) row.values.toList()],
    };
  }

  void _writeSetting(String localKey, RecordData data) {
    _removeSetting(localKey);
    for (final row in data[_rows] as List? ?? const []) {
      _db.execute('INSERT INTO config_data VALUES (?, ?, ?, ?)', [
        localKey.split('/').first,
        ...row as List,
      ]);
    }
  }

  void _removeSetting(String localKey) => _db.execute(
    'DELETE FROM config_data WHERE ${settingKeySql('config_data')} = ?',
    [localKey],
  );
}
