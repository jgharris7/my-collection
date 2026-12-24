import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_collection/src/data/settings_store.dart';
import 'package:my_collection/src/ui/app.dart';
import 'package:path/path.dart' as p;

import '../support/app_harness.dart';
import '../support/legacy_fixture.dart';

void main() {
  group('Creating a database in the app', () {
    late TestCollection collection;
    late SettingsStore settings;
    late String target;

    setUp(() {
      collection = TestCollection.create();
      settings = SettingsStore(p.join(collection.folder.path, 'settings'));
      target = p.join(collection.folder.path, 'mine');
    });
    tearDown(() => collection.dispose());

    Future<void> start(
      WidgetTester tester, {
      String? database,
      required String? pick,
    }) async {
      tester.view
        ..physicalSize = const Size(1600, 1300)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MyCollectionApp(
          settings: settings,
          databasePath: database,
          newFilePicker: (_) async => pick,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('works from the welcome page, and is remembered', (
      tester,
    ) async {
      await start(tester, pick: target);
      await press(tester, 'Create a new, empty database…');
      expect(find.textContaining('The collection is empty'), findsOneWidget);
      expect(settings.lastDatabase, '$target.db');
      await press(tester, 'New');
      await press(tester, 'New mineral');
      expect(fieldText(tester, 'Specimen number'), '1');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('works from the File menu', (tester) async {
      await start(tester, database: collection.databasePath, pick: target);
      await press(tester, 'File');
      await press(tester, 'New database…');
      expect(find.textContaining('The collection is empty'), findsOneWidget);
      expect(collection.store.specimens.allSpecNums(), hasLength(3));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('does nothing if cancelled, and explains a failure', (
      tester,
    ) async {
      await start(tester, database: collection.databasePath, pick: null);
      await press(tester, 'File');
      await press(tester, 'New database…');
      expect(find.text('1 of 3'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      File('$target.db').writeAsStringSync('precious');
      await start(tester, database: collection.databasePath, pick: target);
      await press(tester, 'File');
      await press(tester, 'New database…');
      expect(find.textContaining('already exists'), findsOneWidget);
      expect(find.text('1 of 3'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
