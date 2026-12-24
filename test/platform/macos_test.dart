import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Mac release', () {
    test('is named My Collection', () {
      final info = File('macos/Runner/Configs/AppInfo.xcconfig')
          .readAsStringSync();
      expect(info, contains('PRODUCT_NAME = My Collection\n'));
      expect(info, isNot(contains('com.example')));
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
