import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'sync/sync_links.dart';

/// What this computer remembers between runs: which database was open, the
/// keys of synced collections, and where backups go.
///
/// Keys are kept here and not in the collection, so that a copy or a backup
/// of the collection does not contain them.
class SettingsStore implements SyncLinks {
  SettingsStore(String folder) : _file = File(p.join(folder, 'settings.json'));

  final File _file;

  Map<String, dynamic> _read() {
    try {
      final settings = jsonDecode(_file.readAsStringSync());
      return settings is Map<String, dynamic> ? settings : {};
    } on Object {
      return {}; // Missing or damaged settings just mean a fresh start.
    }
  }

  void _write(String name, Object? value) {
    final settings = _read();
    if (value == null) {
      settings.remove(name);
    } else {
      settings[name] = value;
    }
    _file.parent.createSync(recursive: true);
    // Never half a file, which would lose the keys.
    File('${_file.path}.partial')
      ..writeAsStringSync(jsonEncode(settings), flush: true)
      ..renameSync(_file.path);
  }

  String? _text(String name) =>
      _read()[name] is String ? _read()[name] as String : null;

  String? get lastDatabase => _text('lastDatabase');
  set lastDatabase(String? path) => _write('lastDatabase', path);

  /// Null if no backups are made.
  String? get backupFolder => _text('backupFolder');
  set backupFolder(String? path) => _write('backupFolder', path);

  @override
  SyncLink? linkOf(String collection) =>
      readSyncLink((_read()['sync'] as Map?)?[collection]);

  @override
  void setLink(String collection, SyncLink? link) => _write(
    'sync',
    {
      ...?_read()['sync'] as Map<String, dynamic>?,
      collection: writeSyncLink(link),
    }..removeWhere((_, value) => value == null),
  );
}
