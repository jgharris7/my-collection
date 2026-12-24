import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_collection/src/data/settings_store.dart';
import 'package:my_collection/src/domain/mineral.dart';
import 'package:my_collection/src/ui/app.dart';
import 'package:my_collection/src/ui/common/data_grid.dart';

import '../support/app_harness.dart';
import '../support/legacy_fixture.dart';

void main() {
  late TestCollection collection;

  setUp(() => collection = TestCollection.create());
  tearDown(() => collection.dispose());

  DataGrid grid(WidgetTester tester) =>
      tester.widget(find.byType(DataGrid).hitTestable());

  List<String> column(WidgetTester tester, String label) {
    final table = grid(tester);
    final index = table.columns.indexWhere((column) => column.label == label);
    return [
      for (var row = 0; row < table.rowCount; row++) table.cellText(row, index),
    ];
  }

  Future<void> doubleClick(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  group('Collection tab', () {
    testWidgets('sorts when a header is clicked, and reverses', (tester) async {
      await pumpHome(tester, collection);
      await press(tester, 'Collection');
      await press(tester, 'SpecId');
      expect(column(tester, 'SpecId'), ['A-1', 'A-2', 'B-10']);
      await press(tester, 'SpecId');
      expect(column(tester, 'SpecId'), ['B-10', 'A-2', 'A-1']);
    });

    testWidgets('searches as you type, and clears', (tester) async {
      await pumpHome(tester, collection);
      await press(tester, 'Collection');
      await enter(tester, 'Search all fields', 'maryland');
      expect(column(tester, 'SpecId'), ['A-1']);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(grid(tester).rowCount, 3);
    });

    testWidgets('scrolls sideways to the last column', (tester) async {
      await pumpHome(tester, collection);
      await press(tester, 'Collection');
      expect(find.text('Fluorescence').hitTestable(), findsNothing);
      await tester.drag(
        find.text('A-1').hitTestable(),
        const Offset(-5000, 0),
        kind: PointerDeviceKind.touch,
      );
      await tester.pumpAndSettle();
      expect(find.text('Fluorescence').hitTestable(), findsOneWidget);
    });

    testWidgets('double-click opens the specimen', (tester) async {
      await pumpHome(tester, collection);
      await press(tester, 'Collection');
      await doubleClick(tester, find.text('A-2').hitTestable());
      expect(find.text('2 of 3').hitTestable(), findsOneWidget);
      expect(fieldText(tester, 'Mineral'), 'Quartz');
    });

    testWidgets('shows an edit made in the Specimen tab', (tester) async {
      await pumpHome(tester, collection);
      await press(tester, 'Collection');
      await press(tester, 'Specimen');
      await press(tester, 'Edit');
      await enter(tester, 'Placement', 'Shelf 9');
      await press(tester, 'Apply');
      await press(tester, 'Collection');
      expect(column(tester, 'Placement').first, 'Shelf 9');
    });

    testWidgets('toggles, sets and clears flags', (tester) async {
      await pumpHome(tester, collection);
      await press(tester, 'Collection');
      await tester.tap(find.text('A-1').hitTestable());
      await tester.pumpAndSettle();
      await press(tester, 'Toggle flag');
      expect(column(tester, 'Flag'), ['1', '1', '0']);
      await press(tester, 'Clear flags');
      await press(tester, 'Clear flags');
      expect(column(tester, 'Flag'), ['0', '0', '0']);
    });

    testWidgets('a flag survives a later edit', (tester) async {
      await pumpHome(tester, collection);
      await press(tester, 'Collection');
      await tester.tap(find.text('A-1').hitTestable());
      await tester.pumpAndSettle();
      await press(tester, 'Toggle flag');
      await press(tester, 'Specimen');
      await press(tester, 'Edit');
      await enter(tester, 'Placement', 'X');
      await press(tester, 'Apply');
      expect(collection.store.specimens.find(1)!.flagged, isTrue);
    });
  });

  group('Minerals tab', () {
    testWidgets('sorts, finds and shows formulas', (tester) async {
      await pumpHome(tester, collection);
      await press(tester, 'Minerals');
      expect(column(tester, 'Name').first, 'Basalt');
      await press(tester, 'MinId');
      expect(column(tester, 'MinId').first, '1');
      expect(column(tester, 'Formula').first, 'CaCO₃');
      await enter(tester, 'Find', 'sphene');
      expect(column(tester, 'Name'), ['Titanite']);
    });

    testWidgets('adds a mineral, refusing a repeated name', (tester) async {
      await pumpHome(tester, collection);
      await press(tester, 'Minerals');
      await press(tester, 'New');
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'QUARTZ');
      await press(tester, 'Apply');
      expect(find.textContaining('already in the table'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Testite');
      await press(tester, 'Apply');
      expect(collection.store.minerals.isNameTaken('Testite'), isTrue);
      expect(column(tester, 'Name'), contains('Testite'));
    });

    testWidgets('edits and deletes', (tester) async {
      await pumpHome(tester, collection);
      await press(tester, 'Minerals');
      await doubleClick(tester, find.text('Basalt').hitTestable());
      await tester.enterText(find.widgetWithText(TextField, 'Group'), 'Mafic');
      await press(tester, 'Apply');
      expect(
        collection.store.minerals
            .list(search: 'mafic')
            .single[MineralField.name],
        'Basalt',
      );
      await press(tester, 'Delete');
      await press(tester, 'Delete');
      expect(collection.store.minerals.isNameTaken('Basalt'), isFalse);
    });
  });

  group('Starting the app', () {
    SettingsStore settings() => SettingsStore('${collection.folder.path}/s');

    testWidgets('offers to import when there is no database', (tester) async {
      await tester.pumpWidget(MyCollectionApp(settings: settings()));
      expect(find.text('Import SASKlithic database…'), findsOneWidget);
    });

    testWidgets('reopens the last database', (tester) async {
      tester.view.physicalSize = const Size(1600, 1300);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final saved = settings()..lastDatabase = collection.databasePath;
      await tester.pumpWidget(MyCollectionApp(settings: saved));
      await tester.pumpAndSettle();
      expect(find.text('1 of 3'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('explains why an original database is not opened', (
      tester,
    ) async {
      await tester.pumpWidget(
        MyCollectionApp(
          settings: settings(),
          databasePath: '${collection.folder.path}/legacy.db',
        ),
      );
      expect(find.textContaining('original SASKlithic'), findsOneWidget);
    });
  });
}
