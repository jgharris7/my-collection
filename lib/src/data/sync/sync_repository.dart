import 'dart:convert';

import '../../domain/configuration.dart';
import '../../domain/specimen_field.dart';
import '../app_database.dart';
import '../configuration_repository.dart';
import 'sync_records.dart';
import 'sync_schema.dart';

enum SyncIssueType {
  /// The same field was changed on two devices. The other device's value is
  /// used until the user chooses.
  field,

  /// Deleted on another device but changed here: kept.
  keptDeletedElsewhere,

  /// Deleted here but changed on another device: brought back.
  restored,

  /// Another device already used the sequence number.
  renumbered,

  /// Another specimen already had the specimen number.
  renamed,
}

/// Something sync decided that the user should know of or choose.
typedef SyncIssue = ({
  int id,
  String recordId,
  SyncIssueType type,

  /// What it is about, such as "A-1 – Calcite".
  String title,

  /// The label of the field.
  String? field,
  String mine,
  String theirs,
});

/// What sync keeps in the collection itself.
class SyncRepository {
  SyncRepository(this._database);

  final AppDatabase _database;

  /// Which online collection this one is a copy of, or null.
  String? get collection =>
      _database.raw
              .select('SELECT Collection FROM sync_state')
              .single
              .values
              .single
          as String?;

  bool get isSetUp => collection != null;

  int _count(String sql, [List<Object?> parameters = const []]) =>
      _database.raw.select(sql, parameters).single.values.single as int;

  /// How many records have changes that were not sent yet.
  int get pending =>
      _count('SELECT count(*) FROM sync_record WHERE Changed > 0');

  /// When the oldest change that was not sent yet was made.
  DateTime? get pendingSince => DateTime.tryParse(
    _database.raw
                .select(
                  'SELECT min(ChangedAt) FROM sync_record WHERE Changed > 0',
                )
                .single
                .values
                .single
            as String? ??
        '',
  );

  int get issueCount => _count('SELECT count(*) FROM sync_issue');

  /// False until the first download of the collection has arrived.
  bool get hasContent =>
      !isSetUp || _count('SELECT count(*) FROM sync_record') > 0;

  /// Whether a specimen has changes that were not sent yet.
  bool isPending(int specNum) =>
      _count(
        "SELECT count(*) FROM sync_record WHERE Kind = 'specimen' "
        'AND LocalKey = ? AND Changed > 0',
        ['$specNum'],
      ) >
      0;

  /// Whether the sequence number of a saved specimen may still change.
  bool isProvisional(int specNum) =>
      isSetUp &&
      _count(
            "SELECT count(*) FROM sync_record WHERE Kind = 'specimen' "
            'AND LocalKey = ? AND Version = 0',
            ['$specNum'],
          ) >
          0;

  /// Makes every record known to sync, to be uploaded to [collection].
  void setUp(String collection) => _database.transaction(() {
    _reset();
    for (final (:kind, :table, :key) in [
      ...syncedTables,
      (kind: SyncRecords.specimen, table: 'specimens', key: 'SpecNum'),
    ]) {
      _database.raw.execute(
        'INSERT INTO sync_record (Kind, LocalKey, Id, Changed, ChangedAt) '
        "SELECT '$kind', CAST($key AS TEXT), $newRecordId, 1, "
        "strftime('%Y-%m-%dT%H:%M:%SZ', 'now') FROM $table",
      );
    }
    final key = settingKeySql('config_data');
    _database.raw.execute(
      'INSERT INTO sync_record (Kind, LocalKey, Id, Changed, ChangedAt) '
      "SELECT DISTINCT 'setting', $key, 'setting:' || $key, 1, "
      "strftime('%Y-%m-%dT%H:%M:%SZ', 'now') FROM config_data "
      'WHERE config_key <> ?',
      [unsyncedSetting],
    );
    _track(collection);
  });

  /// Empties this collection, which must be a new one, to receive
  /// [collection].
  void prepareToReceive(String collection) => _database.transaction(() {
    if (_count('SELECT count(*) FROM specimens') > 0) {
      throw const DatabaseException('This collection is not empty.');
    }
    _reset();
    for (final (:table, kind: _, key: _) in syncedTables) {
      _database.raw.execute('DELETE FROM $table');
    }
    _database.raw
      ..execute('DELETE FROM config_data')
      ..execute('UPDATE specimen_sequence SET LastNumber = 0');
    _track(collection);
  });

  /// Forgets about sync. The collection itself stays as it is.
  void remove() => _database.transaction(_reset);

  void _reset() => _database.raw.execute('''
    UPDATE sync_state SET Tracking = 0, Collection = NULL, Cursor = 0;
    DELETE FROM sync_record;
    DELETE FROM sync_issue;
  ''');

  void _track(String collection) => _database.raw.execute(
    'UPDATE sync_state SET Tracking = 1, Collection = ?',
    [collection],
  );

  // ---- Issues --------------------------------------------------------------

  List<SyncIssue> issues(Configuration configuration) {
    final records = SyncRecords(_database.raw);
    try {
      return [
        for (final row in _database.raw.select(
          'SELECT i.*, r.Kind, r.LocalKey FROM sync_issue i '
          'LEFT JOIN sync_record r ON r.Id = i.RecordId ORDER BY IssueId',
        ))
          (
            id: row['IssueId'] as int,
            recordId: row['RecordId'] as String,
            type: SyncIssueType.values.byName(row['Type'] as String),
            title: _titleOf(
              records,
              row['Kind'] as String?,
              row['LocalKey'] as String?,
              configuration,
            ),
            field: switch (row['Field'] as String?) {
              null || 'Rows' => null,
              SyncRecords.photos => 'Photos',
              final column => switch (SpecimenField.values
                  .where((field) => field.column == column)
                  .firstOrNull) {
                final field? when row['Kind'] == SyncRecords.specimen =>
                  configuration.labelOf(field),
                _ => column.replaceAll('_', ' '),
              },
            },
            mine: _show(row['Field'], row['Mine'] as String?),
            theirs: _show(row['Field'], row['Theirs'] as String?),
          ),
      ];
    } finally {
      records.close();
    }
  }

  static String _titleOf(
    SyncRecords records,
    String? kind,
    String? localKey,
    Configuration configuration,
  ) {
    if (kind == null || localKey == null) return 'Deleted since';
    if (kind == SyncRecords.setting) {
      final list = ConfigurationRepository.listKeys.entries
          .where((entry) => entry.value == localKey)
          .firstOrNull;
      if (list != null) return 'List of ${configuration.labelOf(list.key)}';
      final [key, ...rest] = localKey.split('/');
      return switch (key) {
        'LabelDesign' => 'Label design ${rest.join('/')}',
        'FieldLabel' || 'FieldHidden' => 'Configuration of ${rest.join('/')}',
        _ => 'Setting $key',
      };
    }
    final data = records.read(kind, localKey) ?? const {};
    return [
      if (kind != SyncRecords.specimen)
        '${kind[0].toUpperCase()}${kind.substring(1)}',
      ?data['SpecId'],
      ?switch (kind) {
        'location' => data['Mine'] ?? data['City'] ?? data['County'],
        'nation' => data['Nation'],
        'state' => data['State'],
        _ => data['Name'] ?? data['Genus'],
      },
    ].join(' – ');
  }

  String _show(Object? field, String? json) {
    final value = json == null ? null : jsonDecode(json);
    if (field == SpecimenField.period.column && value is int) {
      final names = _database.raw.select(
        'SELECT stratigraphy FROM geologic_time WHERE time_index = ?',
        [value],
      );
      if (names.isNotEmpty) return names.single.values.single as String;
    }
    return switch (value) {
      null => '',
      final List<Object?> rows => [
        for (final row in rows)
          if (row is List) row.last else row,
      ].join(', '),
      _ => '$value',
    };
  }

  /// Closes an issue. With [useMine], this device's choice is applied: its
  /// value of the field, or that the record should be deleted.
  void settle(int issueId, {bool useMine = false}) => _database.transaction(() {
    final issue = _database.raw.select(
      'SELECT i.*, r.Kind, r.LocalKey FROM sync_issue i '
      'LEFT JOIN sync_record r ON r.Id = i.RecordId WHERE IssueId = ?',
      [issueId],
    ).firstOrNull;
    if (issue == null) return;
    final kind = issue['Kind'] as String?;
    final localKey = issue['LocalKey'] as String?;
    if (useMine && kind != null && localKey != null) {
      final records = SyncRecords(_database.raw);
      try {
        final data = records.read(kind, localKey);
        if (issue['Type'] != SyncIssueType.field.name) {
          records.remove(kind, localKey);
        } else if (data != null) {
          final field = issue['Field'] as String;
          final value = jsonDecode(issue['Mine'] as String? ?? 'null');
          if (field == SpecimenField.specId.column &&
              _count(
                    'SELECT count(*) FROM specimens WHERE SpecId = ? '
                    'COLLATE NOCASE AND SpecNum <> ?',
                    [value, int.parse(localKey)],
                  ) >
                  0) {
            throw DatabaseException(
              'Specimen number "$value" is already in use',
            );
          }
          records.write(kind, localKey, {...data, field: value});
        }
      } finally {
        records.close();
      }
    }
    _database.raw.execute('DELETE FROM sync_issue WHERE IssueId = ?', [
      issueId,
    ]);
  });
}
