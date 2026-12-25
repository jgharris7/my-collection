import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Web app', () {
    test('is named My Collection and opens like an app', () {
      final manifest =
          jsonDecode(File('web/manifest.json').readAsStringSync()) as Map;
      expect(manifest['name'], 'My Collection');
      expect(manifest['display'], 'standalone');
    });

    test('works offline with its own service worker', () {
      expect(
        File('web/flutter_bootstrap.js').readAsStringSync(),
        contains("register('sw.js')"),
      );
      expect(File('web/sw.js').existsSync(), isTrue);
    });

    // The published sqlite3.wasm leaves out UTF-16; collections are UTF-16.
    test('has an SQLite that reads UTF-16 (tool/build_sqlite_wasm.sh)', () {
      final wasm = File('web/sqlite3.wasm').readAsBytesSync();
      expect(latin1.decode(wasm).contains('UTF-16le'), isTrue);
    });
  });
}
