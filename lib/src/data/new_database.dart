import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'app_database.dart';

/// Creates a database at [destination] with no specimens or places, but with
/// the reference tables (minerals, rocks, nations, states, periods, dropdowns).
///
/// [template] is the content of `assets/empty_collection.db`, which
/// `tool/build_template.dart` makes. It may have an older schema version; it is
/// upgraded here. An existing file is never replaced, and if anything fails, no
/// destination is left.
void createDatabase({
  required Uint8List template,
  required String destination,
}) {
  if (File(destination).existsSync()) {
    throw DatabaseException('A file already exists at $destination');
  }
  final partial = File('$destination.partial');
  try {
    Directory(p.dirname(destination)).createSync(recursive: true);
    partial.writeAsBytesSync(template, flush: true);
    AppDatabase.open(partial.path).close();
    partial.renameSync(destination);
  } on FileSystemException catch (error) {
    throw DatabaseException('Could not create $destination: ${error.message}');
  } finally {
    if (partial.existsSync()) partial.deleteSync();
  }
}
