import 'dart:io';

import 'package:my_collection/src/data/app_database.dart';
import 'package:my_collection/src/data/legacy_importer.dart';

/// Makes a My Collection copy of a SASKlithic database from the command line:
///
///     dart run tool/import_legacy.dart <SASKlithic_MCC.db> <new file>
void main(List<String> arguments) {
  if (arguments.length != 2) {
    stderr.writeln('Usage: import_legacy <SASKlithic database> <new file>');
    exitCode = 64;
    return;
  }
  try {
    final summary = importLegacyDatabase(
      source: arguments[0],
      destination: arguments[1],
    );
    stdout.writeln(
      'Copied ${summary.specimens} specimens and linked '
      '${summary.photos} photos to ${arguments[1]}',
    );
  } on DatabaseException catch (error) {
    stderr.writeln(error.message);
    exitCode = 1;
  }
}
