import 'dart:js_interop';

import 'package:sqlite3/wasm.dart';
import 'package:web/web.dart' as web;

import 'vfs_companion_storage.dart';

/// The phone app's storage in a browser: the copy in IndexedDB, the settings
/// in local storage. `web/sqlite3.wasm` must match the `sqlite3` package.
Future<VfsCompanionStorage> openWebStorage() async {
  final sqlite = await WasmSqlite3.loadFromUrl(Uri.parse('sqlite3.wasm'));
  final fileSystem = await IndexedDbFileSystem.open(dbName: 'my_collection');
  // So that the browser does not clear it when space is short. It may refuse.
  try {
    await web.window.navigator.storage.persist().toDart;
  } on Object {
    // Old browsers cannot be asked.
  }
  sqlite.registerVirtualFileSystem(fileSystem, makeDefault: true);
  return VfsCompanionStorage(
    sqlite: sqlite,
    fileSystem: fileSystem,
    values: _LocalStorage(),
    flush: fileSystem.flush,
  );
}

class _LocalStorage implements KeyValueStore {
  static const _prefix = 'my_collection.';

  @override
  String? read(String key) => web.window.localStorage.getItem('$_prefix$key');

  @override
  void write(String key, String value) =>
      web.window.localStorage.setItem('$_prefix$key', value);
}
