import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import 'app_database.dart';

/// Opens a database file. It is first checked read-only, so that an original
/// SASKlithic database is never written to.
AppDatabase openAppDatabase(String path) {
  if (!File(path).existsSync()) {
    throw DatabaseException('Database not found: $path');
  }
  final Database probe;
  try {
    probe = sqlite3.open(path, mode: OpenMode.readOnly);
  } on SqliteException {
    throw DatabaseException('This is not a SQLite database: $path');
  }
  try {
    AppDatabase.checkVersion(probe, path);
  } finally {
    probe.close();
  }
  return AppDatabase.adopt(sqlite3.open(path, mode: OpenMode.readWrite), path);
}
