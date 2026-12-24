import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_collection/src/data/app_database.dart';
import 'package:my_collection/src/data/collection_store.dart';
import 'package:my_collection/src/data/legacy_importer.dart';
import 'package:my_collection/src/data/migrations.dart';
import 'package:my_collection/src/domain/mineral.dart';
import 'package:my_collection/src/domain/specimen_field.dart';
import 'package:my_collection/src/domain/specimen_type.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../support/legacy_fixture.dart';

void main() {
  late Directory folder;
  late String legacy;
  late String copy;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('import_test');
    legacy = p.join(folder.path, 'legacy.db');
    copy = p.join(folder.path, 'new', 'copy.db');
    createLegacyDatabase(legacy);
  });
  tearDown(() => folder.deleteSync(recursive: true));

  group('Import into a new copy', () {
    test('never changes the original database', () {
      final before = File(legacy).readAsBytesSync();
      importLegacyDatabase(source: legacy, destination: copy);
      expect(File(legacy).readAsBytesSync(), before);
      expect(folder.listSync().map((e) => p.basename(e.path)).toSet(), {
        'legacy.db',
        'new',
      });
    });

    test('refuses to open an original database directly', () {
      final before = File(legacy).readAsBytesSync();
      expect(() => AppDatabase.open(legacy), throwsA(isA<DatabaseException>()));
      expect(File(legacy).readAsBytesSync(), before);
    });

    test('refuses to overwrite an existing file', () {
      importLegacyDatabase(source: legacy, destination: copy);
      expect(
        () => importLegacyDatabase(source: legacy, destination: copy),
        throwsA(isA<DatabaseException>()),
      );
      expect(
        () => importLegacyDatabase(source: legacy, destination: legacy),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('refuses while the original has unfinished changes', () {
      File('$legacy-journal').writeAsStringSync('pending');
      expect(
        () => importLegacyDatabase(source: legacy, destination: copy),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('leaves nothing behind when the import fails', () {
      final other = p.join(folder.path, 'other.db');
      sqlite3.open(other)
        ..execute('CREATE TABLE unrelated (x)')
        ..close();
      final text = p.join(folder.path, 'text.db');
      File(text).writeAsStringSync('not a database at all ' * 50);
      for (final source in [other, text]) {
        expect(
          () => importLegacyDatabase(source: source, destination: copy),
          throwsA(isA<DatabaseException>()),
        );
        expect(Directory(p.dirname(copy)).listSync(), isEmpty);
      }
    });

    test('explains duplicate specimen numbers', () {
      sqlite3.open(legacy)
        ..execute("UPDATE specimens SET SpecId = 'a-1 ' WHERE SpecNum = 2")
        ..close();
      expect(
        () => importLegacyDatabase(source: legacy, destination: copy),
        throwsA(
          isA<DatabaseException>().having(
            (e) => e.message.toLowerCase(),
            'message',
            contains('"a-1"'),
          ),
        ),
      );
    });

    test('converts existing data', () {
      final summary = importLegacyDatabase(source: legacy, destination: copy);
      expect(summary.specimens, 3);
      final store = CollectionStore(AppDatabase.open(copy));
      addTearDown(store.close);
      expect(store.database.raw.userVersion, currentSchemaVersion);

      final specimen = store.specimens.find(1)!;
      expect(specimen.type, SpecimenType.mineral);
      expect(specimen[SpecimenField.nation], 'United States');
      expect(specimen[SpecimenField.valued], '2017-05-07');
      expect(specimen[SpecimenField.notes], 'Bought at the "spring" show');
      expect(
        store.database.raw
            .select(
              'SELECT LegacyNotesHtml AS h FROM specimens '
              'WHERE SpecNum = 1',
            )
            .single['h'],
        startsWith('<!DOCTYPE'),
      );
      expect(store.minerals.list().first.verified, isFalse);
      expect(
        store.minerals.list().firstWhere((m) => m.id == 1),
        isA<Mineral>()
            .having((m) => m.verified, 'verified', isTrue)
            .having((m) => m[MineralField.notes], 'notes', 'Fizzes in acid'),
      );
    });
  });

  group('Existing photos', () {
    test('are linked by record number, skipping sync duplicates', () {
      final photos = Directory(p.join(folder.path, 'pictures', 'collection'));
      for (final name in [
        '1/b.JPG',
        '1/a.jpg',
        '1/a - Copy.jpg',
        '1/c - Copy.jpg',
        '1/ZbThumbnail.info',
        '1/thumbnails/a.jpg.png',
        '999/x.jpg',
      ]) {
        File(p.join(photos.path, name))
          ..createSync(recursive: true)
          ..writeAsStringSync('x');
      }
      final summary = importLegacyDatabase(source: legacy, destination: copy);
      expect(summary.photos, 3);
      final store = CollectionStore(AppDatabase.open(copy));
      addTearDown(store.close);
      expect(
        store.photos.forSpecimen(1).map((photo) => p.basename(photo.path)),
        ['a.jpg', 'b.JPG', 'c - Copy.jpg'],
      );
    });
  });
}
