import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_collection/src/data/app_database.dart';
import 'package:my_collection/src/data/collection_store.dart';
import 'package:my_collection/src/data/migrations.dart';
import 'package:my_collection/src/data/new_database.dart';
import 'package:my_collection/src/domain/specimen.dart';
import 'package:my_collection/src/domain/specimen_field.dart';
import 'package:my_collection/src/domain/specimen_type.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../support/legacy_fixture.dart';

void main() {
  final template = File('assets/empty_collection.db').readAsBytesSync();
  late Directory folder;
  late String path;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('new_database_test');
    path = p.join(folder.path, 'new', 'mine.db');
  });
  tearDown(() => folder.deleteSync(recursive: true));

  group('New database', () {
    test('has no specimens or places, but has the reference tables', () {
      createDatabase(template: template, destination: path);
      final store = CollectionStore(AppDatabase.open(path));
      addTearDown(store.close);
      int count(String table) =>
          store.database.raw
                  .select('SELECT count(*) AS n FROM $table')
                  .single['n']
              as int;
      for (final table in [
        'specimens', 'specimen_photos', 'specimen_geology', //
        'fossil_details', 'specimen_fts', 'location', 'contacts',
      ]) {
        expect(count(table), 0, reason: table);
      }
      expect(count('minerals'), greaterThan(5000));
      expect(count('mineral_fts'), count('minerals'));
      for (final table in ['rocks', 'nation', 'state', 'geologic_time']) {
        expect(count(table), greaterThan(0), reason: table);
      }
      expect(store.lookups.collectionTitle, 'My Collection');
      expect(
        store.database.raw.select('PRAGMA integrity_check').single.values,
        ['ok'],
      );
    });

    test('numbers specimens from 1', () {
      createDatabase(template: template, destination: path);
      final store = CollectionStore(AppDatabase.open(path));
      addTearDown(store.close);
      final specimen = Specimen(
        type: SpecimenType.rock,
        values: const {SpecimenField.specId: '1', SpecimenField.name: 'Chert'},
      );
      expect(store.specimens.save(specimen), 1);
      expect(store.specimens.nextSequenceNumber(), 2);
      expect(store.specimens.list(search: 'chert'), hasLength(1));
    });

    test('never replaces an existing file', () {
      final existing = File(p.join(folder.path, 'x.db'))
        ..writeAsStringSync('precious');
      expect(
        () => createDatabase(template: template, destination: existing.path),
        throwsA(isA<DatabaseException>()),
      );
      expect(existing.readAsStringSync(), 'precious');
    });
  });

  group('Database upgrade', () {
    test('from version 100 adds sequence numbers and keeps specimens', () {
      final collection = TestCollection.create();
      addTearDown(() => collection.folder.deleteSync(recursive: true));
      final before = collection.store.specimens.find(1);
      collection.store.close();
      // Put the file back as version 100 left it.
      final db = sqlite3.open(collection.databasePath);
      for (final row in db.select(
        "SELECT type, name FROM sqlite_master WHERE name GLOB 'sync_*' "
        "OR name IN ('specimens_sequence', 'specimen_sequence') "
        "ORDER BY type = 'table'",
      )) {
        db.execute('DROP ${row['type']} ${row['name']}');
      }
      db
        ..userVersion = 100
        ..close();

      final store = CollectionStore(AppDatabase.open(collection.databasePath));
      expect(store.database.raw.userVersion, currentSchemaVersion);
      expect(store.specimens.allSpecNums(), [1, 2, 5]);
      expect(store.specimens.find(1), before);
      expect(store.specimens.nextSequenceNumber(), 6);
      store.close();
    });
  });
}
