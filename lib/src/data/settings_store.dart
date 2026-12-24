import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Remembers, between runs, which database was open.
class SettingsStore {
  SettingsStore(String folder) : _file = File(p.join(folder, 'settings.json'));

  final File _file;

  String? get lastDatabase {
    try {
      final settings = jsonDecode(_file.readAsStringSync());
      return settings is Map ? settings['lastDatabase'] as String? : null;
    } on Object {
      return null; // Missing or damaged settings just mean a fresh start.
    }
  }

  set lastDatabase(String? path) {
    _file.parent.createSync(recursive: true);
    _file.writeAsStringSync(jsonEncode({'lastDatabase': path}));
  }
}
