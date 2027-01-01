import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Windows release', () {
    // Windows keeps the settings, with the sync keys, in a folder with these
    // names: after a change the app would no longer find them.
    test('keeps the names that lead to its settings', () {
      final info = File('windows/runner/Runner.rc').readAsStringSync();
      expect(info, contains('"CompanyName", "io.github.mycollection"'));
      expect(info, contains('"ProductName", "my_collection"'));
    });

    test('shows the version of the build in About', () {
      final version = RegExp(
        r'^version: ([\d.]+)',
        multiLine: true,
      ).firstMatch(File('pubspec.yaml').readAsStringSync())![1];
      expect(
        File('lib/src/ui/home_page.dart').readAsStringSync(),
        contains("applicationVersion: '$version'"),
      );
    });
  });
}
