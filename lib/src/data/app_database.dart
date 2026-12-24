import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import 'migrations.dart';

/// A problem with a database file, with a message suitable for the user.
class DatabaseException implements Exception {
  const DatabaseException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// An open My Collection database.
class AppDatabase {
  AppDatabase._(this.path, this.raw);

  final String path;
  final Database raw;

  /// Opens [path], upgrading it if it was made by an older version of the app.
  ///
  /// An original SASKlithic database is refused, before anything is written to
  /// it. Use `importLegacyDatabase` to make a My Collection copy of one.
  static AppDatabase open(String path) {
    if (!File(path).existsSync()) {
      throw DatabaseException('Database not found: $path');
    }
    final int version;
    try {
      final probe = sqlite3.open(path, mode: OpenMode.readOnly);
      try {
        version = probe.userVersion;
      } finally {
        probe.close();
      }
    } on SqliteException {
      throw DatabaseException('This is not a SQLite database: $path');
    }
    if (version < firstAppSchemaVersion) {
      throw const DatabaseException(
        'This is an original SASKlithic database. Use "Import SASKlithic '
        'database" to make a new copy; the original is left unchanged.',
      );
    }
    if (version > currentSchemaVersion) {
      throw const DatabaseException(
        'This database was made by a newer version of My Collection.',
      );
    }
    final db = sqlite3.open(path, mode: OpenMode.readWrite);
    try {
      migrate(db);
      db.execute('PRAGMA foreign_keys = ON');
    } catch (_) {
      db.close();
      rethrow;
    }
    return AppDatabase._(path, db);
  }

  /// Runs [action] in a transaction, rolling back if it throws.
  T transaction<T>(T Function() action) => runInTransaction(raw, action);

  void close() => raw.close();
}

T runInTransaction<T>(Database db, T Function() action) {
  db.execute('BEGIN IMMEDIATE');
  try {
    final result = action();
    db.execute('COMMIT');
    return result;
  } catch (_) {
    if (!db.autocommit) db.execute('ROLLBACK');
    rethrow;
  }
}
