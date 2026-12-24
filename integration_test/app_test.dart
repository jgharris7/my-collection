import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_collection/src/data/settings_store.dart';
import 'package:my_collection/src/domain/specimen_field.dart';
import 'package:my_collection/src/ui/app.dart';

import '../test/support/app_harness.dart';
import '../test/support/legacy_fixture.dart';

/// Drives the real desktop app, on a temporary database:
///
///     flutter test integration_test -d windows
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('add, find, view and reopen a specimen', (tester) async {
    final collection = TestCollection.create();
    addTearDown(collection.dispose);
    final settings = SettingsStore('${collection.folder.path}/settings');
    final app = MyCollectionApp(
      settings: settings,
      databasePath: collection.databasePath,
    );
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();

    await press(tester, 'New');
    await press(tester, 'New rock');
    await enter(tester, 'Specimen number', 'IT-1');
    await tester.enterText(field('Rock').first, 'Basalt');
    await enter(tester, 'Nation', 'Canada');
    await press(tester, 'Apply');
    expect(find.text('4 of 4'), findsOneWidget);

    await press(tester, 'Collection');
    await enter(tester, 'Search all fields', 'basalt canada');
    expect(find.text('1 shown'), findsOneWidget);
    await press(tester, 'Minerals');
    expect(find.text('8 shown'), findsOneWidget);

    // Close and start again: the change must have been saved to disk.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    await tester.enterText(field('Number to find'), 'it-1');
    await press(tester, 'Find Id');
    expect(fieldText(tester, 'Nation'), 'Canada');
    expect(collection.store.specimens.find(6)![SpecimenField.name], 'Basalt');
  });
}
