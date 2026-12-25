import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_collection/src/data/companion_files.dart';
import 'package:my_collection/src/domain/specimen_field.dart';
import 'package:my_collection/src/ui/companion/companion_app.dart';
import 'package:path/path.dart' as p;

import '../support/app_harness.dart';
import '../support/legacy_fixture.dart';

void main() {
  late TestCollection collection;
  late Directory folder;
  late CompanionFiles files;

  setUp(() {
    collection = TestCollection.create();
    folder = Directory.systemTemp.createTempSync('companion_ui_test');
    files = CompanionFiles(p.join(folder.path, 'app'));
  });
  tearDown(() {
    collection.dispose();
    folder.deleteSync(recursive: true);
  });

  /// Starts the phone app on a phone-sized screen.
  Future<void> pumpPhone(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      CompanionApp(
        storage: files,
        pickDatabase: () async => XFile.fromData(
          File(collection.databasePath).readAsBytesSync(),
          name: 'my_collection.db',
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> loadCollection(WidgetTester tester) async {
    await pumpPhone(tester);
    await press(tester, 'Choose database file');
  }

  group('Phone app', () {
    testWidgets('loads a copy of the database, then reopens it', (
      tester,
    ) async {
      await pumpPhone(tester);
      expect(find.text('Choose database file'), findsOneWidget);
      await press(tester, 'Choose database file');
      expect(files.hasDatabase, isTrue);
      for (final label in ['Specimen number', 'Name', 'Nation', 'Place']) {
        expect(field(label), findsOneWidget, reason: label);
      }
      expect(field('Mass min'), findsOneWidget);
      expect(field('Mass max'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await pumpPhone(tester);
      expect(find.text('Choose database file'), findsNothing);
      expect(field('Name'), findsOneWidget);
    });

    testWidgets('searches with a wildcard and shows a specimen', (
      tester,
    ) async {
      await loadCollection(tester);
      await enter(tester, 'Name', 'quar*');
      await press(tester, 'Search');
      expect(find.text('1 specimen'), findsOneWidget);
      expect(find.text('Associations'), findsOneWidget);
      await press(tester, 'A-2');
      expect(find.text('Smoky'), findsOneWidget);
      expect(find.text('Quebec'), findsOneWidget);
    });

    testWidgets('searches by mass and by several fields', (tester) async {
      await loadCollection(tester);
      await enter(tester, 'Mass min', '50');
      await press(tester, 'Search');
      expect(find.text('1 specimen'), findsOneWidget);
      expect(find.text('A-1'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await press(tester, 'Clear');
      await enter(tester, 'Name', 'calcite');
      await press(tester, 'Search');
      expect(find.text('2 specimens'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await enter(tester, 'Nation', 'canada');
      await press(tester, 'Search');
      expect(find.text('No specimens match.'), findsOneWidget);
    });

    testWidgets('search fields and table columns can be chosen', (
      tester,
    ) async {
      await loadCollection(tester);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();

      await press(tester, 'Table columns');
      await press(tester, 'Associations');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await press(tester, 'Search fields');
      await tester.scrollUntilVisible(
        find.text('Color'),
        100,
        scrollable: find
            .descendant(
              of: find.byType(ReorderableListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await press(tester, 'Color');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();

      expect(field('Color'), findsOneWidget);
      await press(tester, 'Search');
      expect(find.text('3 specimens'), findsOneWidget);
      expect(find.text('Associations'), findsNothing);
      expect(
        files.settings.tableFields,
        isNot(contains(SpecimenField.associations)),
      );
    });
  });
}
