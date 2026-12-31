import 'dart:io';

import 'package:path/path.dart' as p;

import 'app_database.dart';

/// How many backups of a collection are kept.
const backupsKept = 30;

/// Backups are named "my_collection backup 2026-12-31.db".
String _nameOf(String databasePath, DateTime day) =>
    '${p.basenameWithoutExtension(databasePath)} backup '
    '${day.toIso8601String().substring(0, 10)}.db';

/// The backups of [databasePath] in [folder], oldest first.
List<File> backupsIn(String folder, String databasePath) {
  final pattern = RegExp(
    '^${RegExp.escape(p.basenameWithoutExtension(databasePath))}'
    r' backup \d{4}-\d{2}-\d{2}\.db$',
  );
  final directory = Directory(folder);
  if (!directory.existsSync()) return const [];
  return [
    for (final file in directory.listSync().whereType<File>())
      if (pattern.hasMatch(p.basename(file.path))) file,
  ]..sort((a, b) => a.path.compareTo(b.path));
}

/// Saves a copy of the open [database] in [folder], unless today's is there
/// already or [again] is set. Deletes the oldest beyond [backupsKept].
/// Returns the new file, or null if none was needed.
File? backUp(
  AppDatabase database,
  String folder, {
  DateTime? now,
  bool again = false,
}) {
  final target = File(
    p.join(folder, _nameOf(database.path, now ?? DateTime.now())),
  );
  if (target.existsSync() && !again) return null;
  final partial = File('${target.path}.partial');
  try {
    Directory(folder).createSync(recursive: true);
    if (partial.existsSync()) partial.deleteSync();
    // A complete and sound copy, also while the collection is in use.
    database.raw.execute('VACUUM INTO ?', [partial.path]);
    partial.renameSync(target.path);
  } on FileSystemException catch (error) {
    throw DatabaseException('Could not make a backup: ${error.message}');
  } on Exception catch (error) {
    throw DatabaseException('Could not make a backup in $folder: $error');
  }
  final backups = backupsIn(folder, database.path);
  for (final old in backups.take(
    (backups.length - backupsKept).clamp(0, backups.length),
  )) {
    old.deleteSync();
  }
  return target;
}
