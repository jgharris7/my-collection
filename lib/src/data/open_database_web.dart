import 'app_database.dart';

/// A browser has no files: open a database with `AppDatabase.adopt`.
AppDatabase openAppDatabase(String path) =>
    throw UnsupportedError('Database files cannot be opened in a browser');
