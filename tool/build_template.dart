import 'dart:io';

import 'package:my_collection/src/data/app_database.dart';

/// Makes `assets/empty_collection.db`, the starting point of a new database,
/// from the reference tables of a My Collection database, which is only read:
///
///     dart run tool/build_template.dart <my_collection.db>
///
/// Only needed to ship different reference data. Schema changes reach new
/// databases through migrations.
void main(List<String> arguments) {
  if (arguments.length != 1) {
    stderr.writeln('Usage: dart run tool/build_template.dart <database>');
    exitCode = 64;
    return;
  }
  final template = File('assets/empty_collection.db')
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(File(arguments.single).readAsBytesSync(), flush: true);
  final database = AppDatabase.open(template.path);
  database.raw
    ..execute('''
DELETE FROM specimens;
DELETE FROM location;
DELETE FROM contacts;
DELETE FROM config_data WHERE config_key NOT IN
  ('SizeClass', 'Condition', 'AcquiredBy', 'Status', 'MinStatus', 'Color',
   'Form');
UPDATE specimen_sequence SET LastNumber = 0;
INSERT INTO specimen_fts (specimen_fts) VALUES ('rebuild');
INSERT INTO mineral_fts (mineral_fts) VALUES ('optimize');
''')
    // Also erases what was deleted from the file.
    ..execute('VACUUM');
  database.close();
  stdout.writeln('${template.path}: ${template.lengthSync()} bytes');
}
