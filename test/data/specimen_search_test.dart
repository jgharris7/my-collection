import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_collection/src/data/app_database.dart';
import 'package:my_collection/src/data/collection_store.dart';
import 'package:my_collection/src/data/companion_files.dart';
import 'package:my_collection/src/data/companion_storage.dart';
import 'package:my_collection/src/data/vfs_companion_storage.dart';
import 'package:my_collection/src/domain/specimen_field.dart';
import 'package:my_collection/src/domain/specimen_search.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../support/legacy_fixture.dart';

void main() {
  late TestCollection collection;

  setUp(() => collection = TestCollection.create());
  tearDown(() => collection.dispose());

  List<String> ids(SpecimenSearch search, {bool ascending = true}) => [
    for (final row in collection.store.specimens.search(
      search,
      fields: const [SpecimenField.specId],
      ascending: ascending,
    ))
      row.values.single,
  ];

  group('Specimen search', () {
    test('without criteria finds everything', () {
      expect(ids(const SpecimenSearch()), ['A-1', 'A-2', 'B-10']);
    });

    test('plain text matches the whole value, ignoring case', () {
      expect(
        ids(const SpecimenSearch(patterns: {SpecimenField.name: 'CALCITE'})),
        ['A-1', 'B-10'],
      );
      expect(
        ids(const SpecimenSearch(patterns: {SpecimenField.name: 'calc'})),
        isEmpty,
      );
    });

    test('* matches any text', () {
      expect(
        ids(const SpecimenSearch(patterns: {SpecimenField.name: 'quar*'})),
        ['A-2'],
      );
      expect(
        ids(const SpecimenSearch(patterns: {SpecimenField.place: '*quarry'})),
        ['A-1'],
      );
    });

    test('several fields must all match', () {
      const search = SpecimenSearch(
        patterns: {
          SpecimenField.name: 'calcite',
          SpecimenField.nation: 'united*',
        },
      );
      expect(ids(search), ['A-1']);
    });

    test('mass between a min and a max, skipping blanks', () {
      SpecimenSearch mass(double? min, double? max) => SpecimenSearch(
        ranges: {SpecimenField.mass: NumberRange(min: min, max: max)},
      );
      expect(ids(mass(50, null)), ['A-1']);
      expect(ids(mass(null, 50)), ['A-2']);
      expect(ids(mass(20, 100.5)), ['A-1', 'A-2']);
      expect(ids(mass(200, 300)), isEmpty);
    });

    test('returns the asked-for fields, sorted', () {
      final rows = collection.store.specimens.search(
        const SpecimenSearch(),
        fields: const [SpecimenField.name, SpecimenField.mass],
        sortBy: SpecimenField.mass,
        ascending: false,
      );
      expect(rows.map((row) => row.values), [
        ['Calcite', '100.5'],
        ['Quartz', '20'],
        ['calcite', ''],
      ]);
      expect(ids(const SpecimenSearch(), ascending: false).first, 'B-10');
    });
  });

  for (final kind in ['files', 'browser']) {
    group('Phone database copy', () {
      late Directory folder;
      late CompanionStorage storage;

      /// The same storage, as after the app is started again.
      late CompanionStorage Function() reopen;

      setUp(() {
        folder = Directory.systemTemp.createTempSync('companion_test');
        if (kind == 'files') {
          final app = p.join(folder.path, 'app');
          reopen = () => CompanionFiles(app);
        } else {
          final fileSystem = InMemoryFileSystem(name: 'test');
          sqlite3.registerVirtualFileSystem(fileSystem);
          addTearDown(() => sqlite3.unregisterVirtualFileSystem(fileSystem));
          final values = _MapStore();
          reopen = () => VfsCompanionStorage(
            sqlite: sqlite3,
            fileSystem: fileSystem,
            values: values,
          );
        }
        storage = reopen();
      });
      tearDown(() => folder.deleteSync(recursive: true));

      Future<CollectionStore> loadCollection() => storage.load(
        File(collection.databasePath).readAsBytesSync(),
        name: 'x.db',
      );

      test(
        '($kind) copies the database, leaving the original unchanged',
        () async {
          final original = File(collection.databasePath).readAsBytesSync();
          expect(storage.hasDatabase, isFalse);
          final store = await loadCollection();
          store.close();
          expect(File(collection.databasePath).readAsBytesSync(), original);

          final again = reopen();
          expect(again.hasDatabase, isTrue);
          expect(again.copiedAt, isNotNull);
          final reopened = again.open();
          addTearDown(reopened.close);
          expect(reopened.specimens.allSpecNums(), [1, 2, 5]);
        },
      );

      test('($kind) keeps the old copy if the new file is unusable', () async {
        (await loadCollection()).close();
        await expectLater(
          storage.load(
            Uint8List.fromList(utf8.encode('junk')),
            name: 'junk.db',
          ),
          throwsA(
            isA<DatabaseException>().having(
              (e) => e.message,
              'message',
              'This is not a SQLite database: junk.db',
            ),
          ),
        );
        final store = storage.open();
        addTearDown(store.close);
        expect(store.specimens.allSpecNums(), [1, 2, 5]);
      });

      test(
        '($kind) keeps edits and the sync key, and can be exported',
        () async {
          final store = await loadCollection();
          const link = (
            address: 'https://a.example',
            key: 'secret',
            paused: true,
          );
          storage.setLink('one', link);
          store.specimens.delete(1);
          await storage.flush();
          store.close();
          final again = reopen();
          expect(again.linkOf('one'), link);
          final file = File(p.join(folder.path, 'exported.db'))
            ..writeAsBytesSync(again.read());
          final exported = CollectionStore(AppDatabase.open(file.path));
          expect(exported.specimens.allSpecNums(), [2, 5]);
          exported.close();
          again.setLink('one', null);
          expect(reopen().linkOf('one'), isNull);
        },
      );

      test('($kind) refuses an original SASKlithic database', () async {
        final legacy = p.join(folder.path, 'legacy.db');
        createLegacyDatabase(legacy);
        await expectLater(
          storage.load(File(legacy).readAsBytesSync(), name: 'legacy.db'),
          throwsA(isA<DatabaseException>()),
        );
        expect(storage.hasDatabase, isFalse);
      });

      test('($kind) remembers the search settings', () {
        expect(
          storage.settings.searchFields,
          SearchSettings.defaultSearchFields,
        );
        storage.settings = const SearchSettings(
          tableFields: [SpecimenField.color],
        );
        expect(reopen().settings.tableFields, [SpecimenField.color]);
      });
    });
  }
}

class _MapStore implements KeyValueStore {
  final _values = <String, String>{};

  @override
  String? read(String key) => _values[key];

  @override
  void write(String key, String value) => _values[key] = value;
}
