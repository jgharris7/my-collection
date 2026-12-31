/// The tables that sync keeps in the collection, and the triggers that note
/// every change. They do nothing until sync is set up (`Tracking`).
library;

/// A table whose rows are synced as they are.
typedef SyncedTable = ({String kind, String table, String key});

const syncedTables = <SyncedTable>[
  (kind: 'mineral', table: 'minerals', key: 'MinId'),
  (kind: 'rock', table: 'rocks', key: 'RockId'),
  (kind: 'location', table: 'location', key: 'Loc_ID'),
  (kind: 'nation', table: 'nation', key: 'Nation_ID'),
  (kind: 'state', table: 'state', key: 'State_ID'),
  (kind: 'contact', table: 'contacts', key: 'contact_id'),
  (kind: 'taxon', table: 'taxonomy', key: 'taxon_index'),
];

/// Settings that are synced one by one; of others, all rows with the same key
/// belong together, such as a list of values.
const separateSettings = ['LabelDesign', 'FieldLabel', 'FieldHidden'];

/// The last used label sheet depends on the printer of each computer.
const unsyncedSetting = 'LabelSettings';

/// The local key of the setting in [row]: `old`, `new` or a table name.
String settingKeySql(String row) =>
    '$row.config_key || CASE WHEN $row.config_key IN '
    "(${separateSettings.map((key) => "'$key'").join(', ')}) "
    "THEN '/' || lower($row.config_arg) ELSE '' END";

String createSyncSchema() => [
  _tables,
  for (final (:kind, :table, :key) in syncedTables)
    for (final (event, row) in _events)
      _trigger(table, event, kind, 'CAST($row.$key AS TEXT)'),
  for (final table in const [
    'specimens',
    'specimen_geology',
    'fossil_details',
    'specimen_photos',
  ])
    for (final (event, row) in _events)
      _trigger(table, event, 'specimen', 'CAST($row.SpecNum AS TEXT)'),
  for (final (event, row) in _events)
    _trigger(
      'config_data',
      event,
      'setting',
      settingKeySql(row),
      condition: "AND $row.config_key <> '$unsyncedSetting'",
      id: "'setting:' || ${settingKeySql(row)}",
    ),
].join('\n');

const _events = [('INSERT', 'new'), ('UPDATE', 'new'), ('DELETE', 'old')];

const newRecordId = 'lower(hex(randomblob(16)))';

// Not INSERT ... ON CONFLICT: the conflict rule of the statement that fires a
// trigger would replace it.
String _trigger(
  String table,
  String event,
  String kind,
  String key, {
  String condition = '',
  String id = newRecordId,
}) =>
    '''
CREATE TRIGGER sync_${table}_${event.toLowerCase()} AFTER $event ON $table
WHEN (SELECT Tracking FROM sync_state) = 1 $condition
BEGIN
  INSERT INTO sync_record (Kind, LocalKey, Id)
    SELECT '$kind', $key, $id WHERE NOT EXISTS (
      SELECT 1 FROM sync_record WHERE Kind = '$kind' AND LocalKey = $key);
  UPDATE sync_record SET Changed = Changed + 1,
    ChangedAt = ifnull(ChangedAt, strftime('%Y-%m-%dT%H:%M:%SZ', 'now'))
    WHERE Kind = '$kind' AND LocalKey = $key;
END;''';

const _tables = '''
CREATE TABLE sync_state (
  Id INTEGER PRIMARY KEY NOT NULL CHECK (Id = 1),
  Tracking INTEGER NOT NULL DEFAULT 0,
  Collection TEXT,
  Cursor INTEGER NOT NULL DEFAULT 0
);
INSERT INTO sync_state (Id) VALUES (1);

CREATE TABLE sync_record (
  Kind TEXT NOT NULL,
  LocalKey TEXT NOT NULL,
  Id TEXT NOT NULL UNIQUE,
  Version INTEGER NOT NULL DEFAULT 0,
  Base BLOB,
  Sent BLOB,
  Changed INTEGER NOT NULL DEFAULT 0,
  ChangedAt TEXT,
  PRIMARY KEY (Kind, LocalKey)
);
CREATE INDEX idx_sync_record_changed ON sync_record (Changed)
  WHERE Changed > 0;

CREATE TABLE sync_issue (
  IssueId INTEGER PRIMARY KEY NOT NULL,
  RecordId TEXT NOT NULL,
  Type TEXT NOT NULL,
  Field TEXT,
  Mine TEXT,
  Theirs TEXT
);
''';
