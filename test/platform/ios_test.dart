import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('iPhone app', () {
    test('is named My Collection', () {
      final info = File('ios/Runner/Info.plist').readAsStringSync();
      expect(
        info.replaceAll(RegExp(r'\s'), ''),
        contains('<key>CFBundleDisplayName</key><string>MyCollection</string>'),
      );
    });

    test('has its own bundle identifier', () {
      final project = File('ios/Runner.xcodeproj/project.pbxproj')
          .readAsStringSync();
      expect(
        project,
        contains(
          'PRODUCT_BUNDLE_IDENTIFIER = io.github.mycollection.myCollection;',
        ),
      );
      expect(project, isNot(contains('com.example')));
    });
  });
}
