import 'dart:convert';
import 'dart:typed_data';

import 'package:sqlite3/common.dart';

import '../domain/specimen_search.dart';
import 'app_database.dart';
import 'collection_store.dart';
import 'companion_storage.dart';

/// Text kept between runs, such as a browser's local storage.
abstract interface class KeyValueStore {
  String? read(String key);
  void write(String key, String value);
}

/// The phone app's copy in an SQLite virtual file system, as in a browser,
/// where there are no files.
class VfsCompanionStorage implements CompanionStorage {
  VfsCompanionStorage({
    required this.sqlite,
    required this.fileSystem,
    required this.values,
    this.flush,
  });

  final CommonSqlite3 sqlite;
  final VirtualFileSystem fileSystem;
  final KeyValueStore values;

  /// Makes sure what was written is kept.
  final Future<void> Function()? flush;

  static const _path = '/collection.db';
  static const _incoming = '/incoming.db';
  static const _copiedAtKey = 'copiedAt';
  static const _settingsKey = 'searchSettings';

  bool _exists(String path) => fileSystem.xAccess(path, 0) != 0;

  @override
  bool get hasDatabase => _exists(_path);

  @override
  DateTime? get copiedAt =>
      DateTime.tryParse(values.read(_copiedAtKey) ?? '')?.toLocal();

  @override
  CollectionStore open() => CollectionStore(_adopt(_path, 'collection.db'));

  AppDatabase _adopt(String path, String name) =>
      AppDatabase.adopt(sqlite.open(path, vfs: fileSystem.name), name);

  @override
  Future<CollectionStore> load(Uint8List bytes, {required String name}) async {
    _write(_incoming, bytes);
    try {
      _adopt(_incoming, name).close(); // Checks it.
    } finally {
      fileSystem.xDelete(_incoming, 0);
    }
    _write(_path, bytes);
    values.write(_copiedAtKey, DateTime.now().toUtc().toIso8601String());
    await flush?.call();
    return open();
  }

  void _write(String path, Uint8List bytes) {
    if (_exists(path)) fileSystem.xDelete(path, 0);
    final file = fileSystem
        .xOpen(
          Sqlite3Filename(path),
          SqlFlag.SQLITE_OPEN_CREATE | SqlFlag.SQLITE_OPEN_READWRITE,
        )
        .file;
    try {
      file.xWrite(bytes, 0);
    } finally {
      file.xClose();
    }
  }

  @override
  SearchSettings get settings {
    try {
      return SearchSettings.fromJson(jsonDecode(values.read(_settingsKey)!));
    } on Object {
      return const SearchSettings(); // Missing or damaged: the defaults.
    }
  }

  @override
  set settings(SearchSettings settings) =>
      values.write(_settingsKey, jsonEncode(settings.toJson()));
}
