import 'dart:convert';
import 'dart:typed_data';

import 'package:sqlite3/common.dart';

import '../domain/specimen_search.dart';
import 'app_database.dart';
import 'collection_store.dart';
import 'companion_storage.dart';
import 'sync/sync_links.dart';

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
    this._flush,
  });

  final CommonSqlite3 sqlite;
  final VirtualFileSystem fileSystem;
  final KeyValueStore values;

  final Future<void> Function()? _flush;

  static const _path = '/collection.db';
  static const _incoming = '/incoming.db';
  static const _copiedAtKey = 'copiedAt';
  static const _linkKey = 'sync.';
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
    await flush();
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
  Uint8List read() {
    final file = fileSystem
        .xOpen(Sqlite3Filename(_path), SqlFlag.SQLITE_OPEN_READWRITE)
        .file;
    try {
      final bytes = Uint8List(file.xFileSize());
      file.xRead(bytes, 0);
      return bytes;
    } finally {
      file.xClose();
    }
  }

  @override
  Future<void> flush() async => _flush?.call();

  @override
  SyncLink? linkOf(String collection) {
    final text = values.read('$_linkKey$collection') ?? '';
    return text.isEmpty ? null : readSyncLink(jsonDecode(text));
  }

  @override
  void setLink(String collection, SyncLink? link) => values.write(
    '$_linkKey$collection',
    link == null ? '' : jsonEncode(writeSyncLink(link)),
  );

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
