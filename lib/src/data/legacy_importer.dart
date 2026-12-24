import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import 'app_database.dart';
import 'migrations.dart';

/// What an import brought in, for telling the user.
class ImportSummary {
  const ImportSummary({required this.specimens, required this.photos});

  final int specimens;
  final int photos;
}

const photoExtensions = ['jpg', 'jpeg', 'png', 'gif', 'bmp', 'webp'];

/// Copies the SASKlithic database at [source] to a new file at [destination]
/// and converts the copy.
///
/// The source is only ever read as a plain file and is never opened with
/// SQLite, so it cannot be modified. If anything fails, no destination is left.
ImportSummary importLegacyDatabase({
  required String source,
  required String destination,
}) {
  if (!File(source).existsSync()) {
    throw DatabaseException('Database not found: $source');
  }
  if (File(destination).existsSync()) {
    throw DatabaseException('A file already exists at $destination');
  }
  for (final suffix in const ['-wal', '-journal']) {
    final pending = File('$source$suffix');
    if (pending.existsSync() && pending.lengthSync() > 0) {
      throw const DatabaseException(
        'The database has unfinished changes. Close SASKlithic and try again.',
      );
    }
  }

  final partial = File('$destination.partial');
  Directory(p.dirname(destination)).createSync(recursive: true);
  if (partial.existsSync()) partial.deleteSync();
  try {
    // Written as bytes so a read-only attribute on the source isn't copied.
    partial.writeAsBytesSync(File(source).readAsBytesSync(), flush: true);
    final summary = _convert(partial.path, p.dirname(source));
    partial.renameSync(destination);
    return summary;
  } on SqliteException catch (error) {
    throw DatabaseException('Could not import $source: ${error.message}');
  } finally {
    if (partial.existsSync()) partial.deleteSync();
  }
}

ImportSummary _convert(String path, String sourceFolder) {
  final db = sqlite3.open(path, mode: OpenMode.readWrite);
  try {
    if (db.userVersion >= firstAppSchemaVersion) {
      throw const DatabaseException(
        'This is already a My Collection database. Use "Open" instead.',
      );
    }
    migrate(db);
    final photos = runInTransaction(
      db,
      () => _linkPhotos(
        db,
        Directory(p.join(sourceFolder, 'pictures', 'collection')),
      ),
    );
    final specimens =
        db.select('SELECT count(*) AS n FROM specimens').single['n'] as int;
    return ImportSummary(specimens: specimens, photos: photos);
  } finally {
    db.close();
  }
}

/// SASKlithic keeps photos in `pictures/collection/<SpecNum>/`. They are linked
/// where they are, not moved.
int _linkPhotos(Database db, Directory root) {
  if (!root.existsSync()) return 0;
  final specNums = {
    for (final row in db.select('SELECT SpecNum FROM specimens'))
      row['SpecNum'] as int,
  };
  var linked = 0;
  for (final folder in root.listSync().whereType<Directory>()) {
    final specNum = int.tryParse(p.basename(folder.path));
    if (!specNums.contains(specNum)) continue;

    final files =
        folder
            .listSync()
            .whereType<File>()
            .map((file) => file.path)
            .where(_isPhoto)
            .toList()
          ..sort();
    final names = files.map((file) => p.basename(file).toLowerCase()).toSet();
    var order = 0;
    for (final file in files) {
      // "X - Copy.jpg" beside "X.jpg" is a duplicate made by syncing.
      final name = p.basename(file).toLowerCase();
      final original = name.replaceFirst(' - copy.', '.');
      if (original != name && names.contains(original)) continue;
      db.execute(
        'INSERT INTO specimen_photos (SpecNum, Path, SortOrder) VALUES (?, ?, ?)',
        [specNum, p.normalize(file), order++],
      );
      linked++;
    }
  }
  return linked;
}

bool _isPhoto(String path) {
  final extension = p.extension(path).toLowerCase();
  return extension.isNotEmpty &&
      photoExtensions.contains(extension.substring(1));
}
