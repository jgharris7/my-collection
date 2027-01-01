import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  group('Mac release', () {
    test('is named My Collection', () {
      final info = File('macos/Runner/Configs/AppInfo.xcconfig')
          .readAsStringSync();
      expect(info, contains('PRODUCT_NAME = My Collection\n'));
      expect(info, isNot(contains('com.example')));
    });

    test('has an open source license', () {
      expect(File('LICENSE').readAsStringSync(), startsWith('MIT License'));
    });

    test('ships a database without anyone\'s records', () {
      final folder = Directory.systemTemp.createTempSync('template');
      addTearDown(() => folder.deleteSync(recursive: true));
      final copy = File('assets/empty_collection.db')
          .copySync('${folder.path}/copy.db');
      final database = sqlite3.open(copy.path);
      addTearDown(database.close);
      for (final table in [
        'specimens',
        'location',
        'contacts',
        'specimen_photos',
      ]) {
        expect(database.select('SELECT * FROM $table'), isEmpty, reason: table);
      }
    });

    // The app reopens the last database and photos by path, which a sandboxed
    // app may not do after a restart.
    test('is not sandboxed', () {
      for (final name in ['Release', 'DebugProfile']) {
        final entitlements = File('macos/Runner/$name.entitlements')
            .readAsStringSync()
            .replaceAll(RegExp(r'\s'), '');
        expect(
          entitlements,
          contains('<key>com.apple.security.app-sandbox</key><false/>'),
          reason: name,
        );
      }
    });
  });
}
