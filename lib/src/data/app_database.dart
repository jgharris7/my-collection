import 'package:sqlite3/common.dart';

import 'migrations.dart';
import 'open_database_native.dart'
    if (dart.library.js_interop) 'open_database_web.dart'
    as platform;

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
  final CommonDatabase raw;

  /// Opens [path], upgrading it if it was made by an older version of the app.
  ///
  /// An original SASKlithic database is refused, before anything is written to
  /// it. Use `importLegacyDatabase` to make a My Collection copy of one.
  static AppDatabase open(String path) => platform.openAppDatabase(path);

  /// Takes over [db], opened from [path], upgrading it if it was made by an
  /// older version of the app. Closes it and throws [DatabaseException] if it
  /// cannot be used.
  static AppDatabase adopt(CommonDatabase db, String path) {
    try {
      checkVersion(db, path);
      migrate(db);
      db.execute('PRAGMA foreign_keys = ON');
    } catch (_) {
      db.close();
      rethrow;
    }
    return AppDatabase._(path, db);
  }

  /// Throws [DatabaseException] unless [db] is a My Collection database this
  /// version of the app can open.
  static void checkVersion(CommonDatabase db, String path) {
    final int version;
    try {
      version = db.userVersion;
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
  }

  /// Runs [action] in a transaction, rolling back if it throws.
  T transaction<T>(T Function() action) => runInTransaction(raw, action);

  void close() => raw.close();
}

T runInTransaction<T>(CommonDatabase db, T Function() action) {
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
