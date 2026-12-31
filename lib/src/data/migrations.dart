import 'package:sqlite3/common.dart';

import '../domain/month_year.dart';
import '../domain/rich_text.dart';
import 'app_database.dart';
import 'sync/sync_schema.dart';

/// SASKlithic uses small `user_version` numbers (3 at the time of writing).
/// Ours start at 100, which is how the two kinds of file are told apart.
const firstAppSchemaVersion = 100;

/// Migrations by the version they produce. Never edit one after release; add
/// another.
final Map<int, void Function(CommonDatabase)> _migrations = {
  100: _createFromLegacy,
  101: _addSequence,
  102: _addSync,
};

int get currentSchemaVersion => _migrations.keys.last;

/// Brings [db] up to [currentSchemaVersion]. Each step is all-or-nothing.
void migrate(CommonDatabase db) {
  for (final MapEntry(key: version, value: apply) in _migrations.entries) {
    if (db.userVersion >= version) continue;
    runInTransaction(db, () {
      apply(db);
      db.userVersion = version;
    });
  }
}

const _legacyTables = [
  'config_data',
  'geologic_time',
  'location',
  'minerals',
  'nation',
  'specimens',
  'state',
  'taxonomy',
];

void _createFromLegacy(CommonDatabase db) {
  final tables = {
    for (final row in db.select(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    ))
      row['name'] as String,
  };
  final missing = _legacyTables.where((name) => !tables.contains(name));
  if (missing.isNotEmpty) {
    throw DatabaseException(
      'This is not a SASKlithic database (missing: ${missing.join(', ')}).',
    );
  }

  _cleanSpecimens(db);
  _cleanMinerals(db);
  _checkSpecimenNumbers(db);
  db.execute(_schema);
  db.execute(_seed);
}

/// Trims stray spaces, makes dates sortable and makes notes searchable. The
/// original formatted notes are kept in LegacyNotesHtml.
void _cleanSpecimens(CommonDatabase db) {
  final textColumns = [
    for (final row in db.select('PRAGMA table_info(specimens)'))
      if (row['type'] == 'TEXT') row['name'] as String,
  ];
  db
    ..execute('ALTER TABLE specimens ADD COLUMN LegacyNotesHtml TEXT')
    ..execute(
      'UPDATE specimens SET ${textColumns.map((c) => '"$c" = trim("$c")').join(', ')}',
    );
  for (final row in db.select(
    'SELECT SpecNum, AcqDate, ValueDate FROM specimens '
    "WHERE AcqDate LIKE '%/%' OR ValueDate LIKE '%/%'",
  )) {
    db.execute(
      'UPDATE specimens SET AcqDate = ?, ValueDate = ? WHERE SpecNum = ?',
      [
        normalizeLegacyDate(row['AcqDate'] as String? ?? ''),
        normalizeLegacyDate(row['ValueDate'] as String? ?? ''),
        row['SpecNum'],
      ],
    );
  }
  _convertNotes(db, 'specimens', 'SpecNum', 'Notes');
}

void _cleanMinerals(CommonDatabase db) {
  db
    ..execute('ALTER TABLE minerals ADD COLUMN LegacyNotesHtml TEXT')
    ..execute(
      'UPDATE minerals SET Verified = '
      "CASE WHEN lower(Verified) IN ('1', 'true') THEN 1 ELSE 0 END",
    );
  _convertNotes(db, 'minerals', 'MinId', 'Min_Notes');
}

void _convertNotes(CommonDatabase db, String table, String key, String column) {
  for (final row in db.select(
    "SELECT $key AS id, $column AS notes FROM $table WHERE $column LIKE '<%'",
  )) {
    final html = row['notes'] as String;
    final text = legacyHtmlToText(html);
    if (text == html) continue;
    db.execute(
      'UPDATE $table SET $column = ?, LegacyNotesHtml = ? WHERE $key = ?',
      [text, html, row['id']],
    );
  }
}

void _checkSpecimenNumbers(CommonDatabase db) {
  final duplicates = db.select(
    'SELECT SpecId FROM specimens GROUP BY SpecId COLLATE NOCASE '
    "HAVING count(*) > 1 OR SpecId IS NULL OR SpecId = ''",
  );
  if (duplicates.isNotEmpty) {
    final examples = duplicates
        .take(5)
        .map((row) => '"${row['SpecId'] ?? ''}"')
        .join(', ');
    throw DatabaseException(
      'Specimen numbers must be unique and not blank. Please correct these in '
      'SASKlithic first: $examples',
    );
  }
}

/// Remembers the highest sequence number (`SpecNum`) ever given out, so that
/// deleting the newest specimen does not make its number available again.
void _addSequence(CommonDatabase db) => db.execute('''
CREATE TABLE specimen_sequence (
  Id INTEGER PRIMARY KEY NOT NULL CHECK (Id = 1),
  LastNumber INTEGER NOT NULL
);
INSERT INTO specimen_sequence
  SELECT 1, coalesce(max(SpecNum), 0) FROM specimens;
CREATE TRIGGER specimens_sequence AFTER INSERT ON specimens BEGIN
  UPDATE specimen_sequence SET LastNumber = max(LastNumber, new.SpecNum);
END;
''');

void _addSync(CommonDatabase db) => db.execute(createSyncSchema());

/// `specimens` keeps the attributes common to all types. Attributes that only
/// some types have are in side tables, one row per specimen at most.
const _schema = '''
CREATE TABLE specimen_type (
  Code TEXT PRIMARY KEY NOT NULL,
  Label TEXT NOT NULL
);
INSERT INTO specimen_type VALUES
  ('mineral', 'Mineral'), ('rock', 'Rock'), ('fossil', 'Fossil');

ALTER TABLE specimens ADD COLUMN SpecType TEXT NOT NULL DEFAULT 'mineral'
  REFERENCES specimen_type (Code);
CREATE UNIQUE INDEX idx_specimens_spec_id ON specimens (SpecId COLLATE NOCASE);
CREATE INDEX idx_specimens_type ON specimens (SpecType);
CREATE INDEX idx_location_nation ON location (Nation COLLATE NOCASE);

CREATE TABLE rocks (
  RockId INTEGER PRIMARY KEY NOT NULL,
  Name TEXT NOT NULL COLLATE NOCASE UNIQUE,
  RockClass TEXT,
  Composition TEXT,
  Notes TEXT
);

CREATE TABLE specimen_geology (
  SpecNum INTEGER PRIMARY KEY NOT NULL
    REFERENCES specimens (SpecNum) ON DELETE CASCADE,
  Formation TEXT,
  TimeIndex INTEGER REFERENCES geologic_time (time_index)
);

CREATE TABLE fossil_details (
  SpecNum INTEGER PRIMARY KEY NOT NULL
    REFERENCES specimens (SpecNum) ON DELETE CASCADE,
  Genus TEXT,
  Species TEXT,
  Rock TEXT
);

CREATE TABLE specimen_photos (
  PhotoId INTEGER PRIMARY KEY NOT NULL,
  SpecNum INTEGER NOT NULL
    REFERENCES specimens (SpecNum) ON DELETE CASCADE,
  Path TEXT NOT NULL,
  SortOrder INTEGER NOT NULL DEFAULT 0,
  UNIQUE (SpecNum, Path)
);

CREATE VIEW specimen_view AS
SELECT s.*, g.Formation, g.TimeIndex, t.stratigraphy AS PeriodName,
  f.Genus, f.Species, f.Rock
FROM specimens s
LEFT JOIN specimen_geology g ON g.SpecNum = s.SpecNum
LEFT JOIN geologic_time t ON t.time_index = g.TimeIndex
LEFT JOIN fossil_details f ON f.SpecNum = s.SpecNum;

CREATE VIEW specimen_search_source AS
SELECT SpecNum,
  concat_ws(' ', SpecId, Name, Variety, Assoc, Genus, Species, Rock, Formation,
    PeriodName, Mine, MineLoc, City, County, State, Nation, Color, Form,
    SizeClass, Condition, Status, AcqMethod, AcqLoc, Placement, Cust1, Cust3,
    Cust4, Cust5, Cust6, Cust7, Cust8, Cust9, Cust10, Notes) AS Content
FROM specimen_view;

CREATE VIRTUAL TABLE specimen_fts USING fts5(
  Content, tokenize = 'unicode61 remove_diacritics 2');
CREATE VIRTUAL TABLE mineral_fts USING fts5(
  Content, tokenize = 'unicode61 remove_diacritics 2');

CREATE TRIGGER specimens_fts_insert AFTER INSERT ON specimens BEGIN
  INSERT INTO specimen_fts (rowid, Content)
    SELECT SpecNum, Content FROM specimen_search_source
    WHERE SpecNum = new.SpecNum;
END;
CREATE TRIGGER specimens_fts_update AFTER UPDATE OF SpecId, Name, Variety,
  Assoc, Mine, MineLoc, City, County, State, Nation, Color, Form, SizeClass,
  Condition, Status, AcqMethod, AcqLoc, Placement, Cust1, Cust3, Cust4, Cust5,
  Cust6, Cust7, Cust8, Cust9, Cust10, Notes ON specimens
BEGIN
  DELETE FROM specimen_fts WHERE rowid = new.SpecNum;
  INSERT INTO specimen_fts (rowid, Content)
    SELECT SpecNum, Content FROM specimen_search_source
    WHERE SpecNum = new.SpecNum;
END;
CREATE TRIGGER specimens_fts_delete AFTER DELETE ON specimens BEGIN
  DELETE FROM specimen_fts WHERE rowid = old.SpecNum;
END;

CREATE TRIGGER geology_fts_insert AFTER INSERT ON specimen_geology BEGIN
  DELETE FROM specimen_fts WHERE rowid = new.SpecNum;
  INSERT INTO specimen_fts (rowid, Content)
    SELECT SpecNum, Content FROM specimen_search_source
    WHERE SpecNum = new.SpecNum;
END;
CREATE TRIGGER geology_fts_delete AFTER DELETE ON specimen_geology BEGIN
  DELETE FROM specimen_fts WHERE rowid = old.SpecNum;
  INSERT INTO specimen_fts (rowid, Content)
    SELECT SpecNum, Content FROM specimen_search_source
    WHERE SpecNum = old.SpecNum;
END;
CREATE TRIGGER fossil_fts_insert AFTER INSERT ON fossil_details BEGIN
  DELETE FROM specimen_fts WHERE rowid = new.SpecNum;
  INSERT INTO specimen_fts (rowid, Content)
    SELECT SpecNum, Content FROM specimen_search_source
    WHERE SpecNum = new.SpecNum;
END;
CREATE TRIGGER fossil_fts_delete AFTER DELETE ON fossil_details BEGIN
  DELETE FROM specimen_fts WHERE rowid = old.SpecNum;
  INSERT INTO specimen_fts (rowid, Content)
    SELECT SpecNum, Content FROM specimen_search_source
    WHERE SpecNum = old.SpecNum;
END;

CREATE TRIGGER minerals_fts_insert AFTER INSERT ON minerals BEGIN
  INSERT INTO mineral_fts (rowid, Content) VALUES (new.MinId,
    concat_ws(' ', new.Name, new.AltName, new.Varieties, new."Group",
      new.Class, new.Composition, new.CrystalSystem, new.Dana, new.Strunz));
END;
CREATE TRIGGER minerals_fts_update AFTER UPDATE ON minerals BEGIN
  DELETE FROM mineral_fts WHERE rowid = old.MinId;
  INSERT INTO mineral_fts (rowid, Content) VALUES (new.MinId,
    concat_ws(' ', new.Name, new.AltName, new.Varieties, new."Group",
      new.Class, new.Composition, new.CrystalSystem, new.Dana, new.Strunz));
END;
CREATE TRIGGER minerals_fts_delete AFTER DELETE ON minerals BEGIN
  DELETE FROM mineral_fts WHERE rowid = old.MinId;
END;
''';

const _seed = '''
INSERT OR IGNORE INTO rocks (Name, RockClass, Composition, Notes)
  SELECT trim(Name), Class, Composition, Min_Notes FROM minerals
  WHERE MinStatus = 'Rock' ORDER BY Name;
INSERT INTO specimen_fts (rowid, Content)
  SELECT SpecNum, Content FROM specimen_search_source;
INSERT INTO mineral_fts (rowid, Content)
  SELECT MinId, concat_ws(' ', Name, AltName, Varieties, "Group", Class,
    Composition, CrystalSystem, Dana, Strunz) FROM minerals;
''';
