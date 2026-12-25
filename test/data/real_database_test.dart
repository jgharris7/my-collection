import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_collection/src/data/app_database.dart';
import 'package:my_collection/src/data/collection_store.dart';
import 'package:my_collection/src/data/legacy_importer.dart';
import 'package:my_collection/src/domain/specimen_field.dart';
import 'package:sqlite3/common.dart' show CommonDatabase;
import 'package:sqlite3/sqlite3.dart';

/// Checks the import against a real SASKlithic file, on a temporary copy.
/// Set LEGACY_DB to its path to run this; otherwise it is skipped.
void main() {
  final source = Platform.environment['LEGACY_DB'];

  group('Import of the real database', () {
    test('keeps every specimen and every value', () {
      final before = File(source!).readAsBytesSync();
      final folder = Directory.systemTemp.createTempSync('real_import');
      final plain = File('${folder.path}/plain.db')..writeAsBytesSync(before);
      final copy = '${folder.path}/copy.db';
      importLegacyDatabase(source: source, destination: copy);
      expect(File(source).readAsBytesSync(), before);

      final original = sqlite3.open(plain.path);
      final store = CollectionStore(AppDatabase.open(copy));
      addTearDown(() {
        original.close();
        store.close();
        folder.deleteSync(recursive: true);
      });
      const converted = {
        SpecimenField.notes,
        SpecimenField.acquired,
        SpecimenField.valued,
      };
      final rows = original.select('SELECT * FROM specimens');
      expect(store.specimens.list(), hasLength(rows.length));
      for (final row in rows) {
        final specimen = store.specimens.find(row['SpecNum'] as int)!;
        for (final field in SpecimenField.inTable(FieldTable.specimens)) {
          if (converted.contains(field)) continue;
          expect(
            specimen[field],
            '${row[field.column] ?? ''}'.replaceAll(RegExp(r'^ +| +$'), ''),
            reason: '${row['SpecId']} ${field.name}',
          );
        }
      }
      for (final table in ['minerals', 'location', 'nation', 'state']) {
        int count(CommonDatabase db) =>
            db.select('SELECT count(*) AS n FROM $table').single['n'] as int;
        expect(count(store.database.raw), count(original), reason: table);
      }
    });
  }, skip: source == null ? 'LEGACY_DB is not set' : false);
}
