import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_collection/src/ui/home_page.dart';
import 'package:my_collection/src/ui/labels/label_output.dart';

import 'legacy_fixture.dart';

/// Shows the main window on a desktop-sized screen over [collection].
Future<void> pumpHome(
  WidgetTester tester,
  TestCollection collection, {
  List<String> photosToPick = const [],
  LabelOutput labelOutput = const SystemLabelOutput(),
}) async {
  tester.view
    ..physicalSize = const Size(1600, 1300)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: HomePage(
        store: collection.store,
        onNewDatabase: () {},
        onOpenDatabase: () {},
        onImportDatabase: () {},
        onExit: () {},
        photoPicker: () async => photosToPick,
        labelOutput: labelOutput,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder field(String label) => find.widgetWithText(TextField, label);

Future<void> enter(WidgetTester tester, String label, String text) async {
  await tester.ensureVisible(field(label));
  await tester.pumpAndSettle();
  await tester.tap(field(label));
  await tester.enterText(field(label), text);
  await tester.pumpAndSettle();
}

Future<void> press(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).hitTestable().last);
  await tester.pumpAndSettle();
}

String fieldText(WidgetTester tester, String label) =>
    tester.widget<TextField>(field(label)).controller!.text;
