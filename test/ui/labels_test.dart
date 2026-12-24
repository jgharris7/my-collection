import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_collection/src/domain/configuration.dart';
import 'package:my_collection/src/domain/label_design.dart';
import 'package:my_collection/src/domain/label_sheet.dart';
import 'package:my_collection/src/domain/specimen_field.dart';
import 'package:my_collection/src/labels/label_fonts.dart';
import 'package:my_collection/src/ui/common/data_grid.dart';
import 'package:my_collection/src/ui/labels/color_field.dart';
import 'package:my_collection/src/ui/labels/label_canvas.dart';
import 'package:my_collection/src/ui/labels/label_output.dart';

import '../support/app_harness.dart';
import '../support/legacy_fixture.dart';

class FakeOutput extends LabelOutput {
  final printed = <({int bytes, double width, double height})>[];
  int saved = 0;

  @override
  Widget preview(Uint8List pdf) => const Text('preview');

  @override
  Future<bool> print(
    Uint8List pdf, {
    required double width,
    required double height,
  }) async {
    printed.add((bytes: pdf.length, width: width, height: height));
    return true;
  }

  @override
  Future<String?> save(Uint8List pdf) async {
    saved++;
    return 'labels.pdf';
  }
}

void main() {
  late TestCollection collection;
  late FakeOutput output;

  // Fonts are loaded outside the control of the test clock.
  setUpAll(LabelFonts.load);
  setUp(() {
    collection = TestCollection.create();
    output = FakeOutput();
  });
  tearDown(() => collection.dispose());

  Finder cell(String text) => find
      .descendant(of: find.byType(DataGrid), matching: find.text(text))
      .hitTestable();

  Future<void> click(
    WidgetTester tester,
    String text, [
    LogicalKeyboardKey? held,
  ]) async {
    if (held != null) await tester.sendKeyDownEvent(held);
    await tester.tap(cell(text));
    if (held != null) await tester.sendKeyUpEvent(held);
    // Longer than a double-click.
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
  }

  Future<void> openCollection(WidgetTester tester) async {
    await pumpHome(tester, collection, labelOutput: output);
    await press(tester, 'Collection');
  }

  Future<void> fill(WidgetTester tester, String label, String text) async {
    await enter(tester, label, text);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
  }

  Future<void> pick(WidgetTester tester, String label, String value) async {
    final dropdown = find.ancestor(
      of: find.text(label),
      matching: find.byType(InputDecorator),
    );
    await tester.ensureVisible(dropdown.last);
    await tester.pumpAndSettle();
    await tester.tap(dropdown.last);
    await tester.pumpAndSettle();
    await press(tester, value);
  }

  group('Selecting specimens', () {
    testWidgets('one, several, and a range', (tester) async {
      await openCollection(tester);
      expect(find.text('0 selected'), findsOneWidget);
      await click(tester, 'A-1');
      await click(tester, 'B-10');
      expect(find.text('1 selected'), findsOneWidget);
      await click(tester, 'A-1', LogicalKeyboardKey.controlLeft);
      expect(find.text('2 selected'), findsOneWidget);
      await click(tester, 'A-1');
      await click(tester, 'B-10', LogicalKeyboardKey.shiftLeft);
      expect(find.text('3 selected'), findsOneWidget);
      await click(tester, 'A-2', LogicalKeyboardKey.shiftLeft);
      expect(find.text('2 selected'), findsOneWidget);
    });

    testWidgets('with checkboxes, and all or none', (tester) async {
      await openCollection(tester);
      await tester.tap(find.byType(Checkbox).at(0));
      await tester.tap(find.byType(Checkbox).at(2));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);
      await tester.tap(find.byType(Checkbox).at(0));
      await tester.pumpAndSettle();
      expect(find.text('1 selected'), findsOneWidget);
      await press(tester, 'Select all');
      expect(find.text('3 selected'), findsOneWidget);
      await press(tester, 'Select none');
      expect(find.text('0 selected'), findsOneWidget);
    });

    testWidgets('is kept while searching for more', (tester) async {
      await openCollection(tester);
      await enter(tester, 'Search all fields', 'maryland');
      await tester.tap(find.byType(Checkbox).first);
      await enter(tester, 'Search all fields', 'smoky');
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);
      await press(tester, 'Print labels…');
      expect(find.textContaining('2 labels'), findsOneWidget);
    });

    testWidgets('columns stay right when a field is shown again', (
      tester,
    ) async {
      collection.store.configuration.save(
        Configuration(
          hidden: const {SpecimenField.city},
          lists: collection.store.configuration.current.lists,
        ),
      );
      await openCollection(tester);
      await press(tester, 'Settings');
      await press(tester, 'Configuration…');
      await tester.tap(
        find.byKey(const ValueKey(('field', SpecimenField.city))),
      );
      await tester.pumpAndSettle();
      await press(tester, 'Show');
      await press(tester, 'OK');
      expect(tester.takeException(), isNull);
      expect(find.text('City'), findsWidgets);
    });
  });

  group('Printing labels', () {
    Future<void> openPrint(WidgetTester tester) async {
      await openCollection(tester);
      await press(tester, 'Select all');
      await press(tester, 'Print labels…');
    }

    LabelSheet sheet() => collection.store.labels.settings.sheet;

    testWidgets('prints the page size that was chosen', (tester) async {
      await openPrint(tester);
      expect(find.text('preview'), findsOneWidget);
      expect(find.text('3 labels, 2 across × 5 down, 1 page'), findsOneWidget);
      await pick(tester, 'Page size', 'A4 (210 × 297 mm)');
      await press(tester, 'Print…');
      expect(output.printed.single.width, 210);
      expect(output.printed.single.height, 297);
      expect(output.printed.single.bytes, greaterThan(1000));
      expect(find.text('Sent to the printer'), findsWidgets);
      await press(tester, 'Save PDF…');
      expect(output.saved, 1);
    });

    testWidgets('takes standard and custom margins, and remembers them', (
      tester,
    ) async {
      await openPrint(tester);
      await pick(tester, 'Margins', 'Normal (1 in)');
      expect(sheet().left, 25.4);
      await fill(tester, 'Left', '0.75');
      expect(sheet().left, closeTo(19.05, 1e-9));
      expect(sheet().top, 25.4);
      expect(find.text('Custom'), findsOneWidget);
      await press(tester, 'mm');
      await fill(tester, 'Page width', '150');
      expect(sheet().pageWidth, 150);
      await fill(tester, 'Page width', 'rubbish');
      expect(sheet().pageWidth, 150);
      await press(tester, 'Close');
      await press(tester, 'Print labels…');
      expect(fieldText(tester, 'Page width'), '150');
      expect(fieldText(tester, 'Left'), '19.05');
    });

    testWidgets('refuses a sheet whose labels are too small', (tester) async {
      await openPrint(tester);
      await pick(tester, 'Label sheet', preCutSheets.keys.first);
      expect(find.textContaining('larger than the labels'), findsOneWidget);
      await press(tester, 'Print…');
      expect(output.printed, isEmpty);
      await pick(tester, 'Label sheet', preCutSheets.keys.elementAt(1));
      expect(find.textContaining('2 across × 5 down'), findsOneWidget);
    });

    testWidgets('from the menu asks for a selection first', (tester) async {
      await pumpHome(tester, collection, labelOutput: output);
      await press(tester, 'Labels');
      await press(tester, 'Print labels for selected specimens…');
      expect(find.textContaining('Select the specimens first'), findsOneWidget);
      expect(find.byType(DataGrid).hitTestable(), findsOneWidget);
    });
  });

  group('Label designer', () {
    Future<void> openDesigner(WidgetTester tester) async {
      await pumpHome(tester, collection, labelOutput: output);
      await press(tester, 'Labels');
      await press(tester, 'Design labels…');
    }

    LabelDesign shown(WidgetTester tester) =>
        tester.widget<LabelCanvas>(find.byType(LabelCanvas)).design;

    Finder box(int index) => find.byKey(ValueKey('label element $index'));

    testWidgets('places a field where it is dropped', (tester) async {
      await openDesigner(tester);
      final count = shown(tester).elements.length;
      final from = tester.getCenter(find.byKey(const ValueKey('add Variety')));
      final to = tester.getTopLeft(box(4)) + const Offset(0, -30);
      final drag = await tester.startGesture(from);
      await drag.moveBy(const Offset(40, 0));
      await tester.pump();
      await drag.moveTo(to);
      await tester.pump();
      await drag.up();
      await tester.pumpAndSettle();
      final design = shown(tester);
      expect(design.elements, hasLength(count + 1));
      expect(design.elements.last.content, 'Variety');
      expect(design.elements.last.x, closeTo(design.elements[4].x, 0.5));
      expect(design.elements.last.y, lessThan(design.elements[4].y));
    });

    testWidgets('moves and resizes, but not off the label', (tester) async {
      await openDesigner(tester);
      final before = shown(tester).elements[4];
      await tester.drag(box(4), const Offset(60, -60));
      await tester.pumpAndSettle();
      final moved = shown(tester).elements[4];
      expect(moved.x, greaterThan(before.x));
      expect(moved.y, lessThan(before.y));
      await tester.drag(
        find.byKey(const ValueKey('resize handle')),
        const Offset(5000, 5000),
      );
      await tester.pumpAndSettle();
      final design = shown(tester);
      final resized = design.elements[4];
      expect(resized.x + resized.width, lessThanOrEqualTo(design.width + 1e-9));
      expect(
        resized.y + resized.height,
        lessThanOrEqualTo(design.height + 1e-9),
      );
      expect(resized.width, greaterThan(moved.width));
      await tester.drag(box(4), const Offset(-5000, -5000));
      await tester.pumpAndSettle();
      expect(shown(tester).elements[4].x, 0);
    });

    testWidgets('has a default font that a field can replace', (tester) async {
      await openDesigner(tester);
      await pick(tester, 'Default font', 'Roboto Condensed');
      expect(shown(tester).font, LabelFont.condensed);
      await tester.tap(box(4));
      await tester.pumpAndSettle();
      expect(shown(tester).elements[4].font, isNull);
      await pick(tester, 'Font', 'Roboto');
      expect(shown(tester).elements[4].font, LabelFont.roboto);
      expect(shown(tester).elements[0].font, isNull);
      await pick(tester, 'Font', 'Default (Roboto Condensed)');
      expect(shown(tester).elements[4].font, isNull);
    });

    testWidgets('allows very small type for one field', (tester) async {
      await openDesigner(tester);
      await tester.tap(box(4));
      await tester.pumpAndSettle();
      await fill(tester, 'Type size', '3');
      expect(shown(tester).elements[4].fontSize, 3);
      expect(shown(tester).elements[0].fontSize, 16);
      await fill(tester, 'Type size', '1');
      expect(shown(tester).elements[4].fontSize, 3);
    });

    testWidgets('joins fields into one line', (tester) async {
      await openDesigner(tester);
      await tester.tap(find.byKey(const ValueKey('add city line')));
      await tester.pumpAndSettle();
      String text() {
        final canvas = tester.widget<LabelCanvas>(find.byType(LabelCanvas));
        return canvas.textOf(canvas.design.elements.last);
      }

      expect(text(), 'Testville, Maryland US');
      await tester.tap(find.byTooltip('Take off this line').last);
      await tester.pumpAndSettle();
      expect(text(), 'Testville, Maryland');
      await pick(tester, 'Then', 'State / Province, as PA');
      expect(text(), 'Testville, MD');
      await enter(tester, 'Between', ' / ');
      expect(text(), 'Testville / MD');
      await press(tester, 'Add a field to this line');
      expect(text(), 'Testville / MD, Maryland');
    });

    testWidgets('colors the text, all of it or one field', (tester) async {
      await openDesigner(tester);
      Future<void> color(String label, Finder choice) async {
        final colorField = find.ancestor(
          of: find.text(label),
          matching: find.byType(ColorField),
        );
        await tester.ensureVisible(colorField);
        await tester.pumpAndSettle();
        await tester.tap(colorField);
        await tester.pumpAndSettle();
        await tester.tap(choice);
        await tester.pumpAndSettle();
      }

      await color('Default text color', find.byTooltip('Navy'));
      expect(shown(tester).color, labelColors['Navy']);
      await tester.tap(box(4));
      await tester.pumpAndSettle();
      await color('Text color', find.byTooltip('Red'));
      expect(shown(tester).elements[4].color, labelColors['Red']);
      expect(shown(tester).elements[0].color, isNull);
      await color('Text color', find.text('Use default'));
      expect(shown(tester).elements[4].color, isNull);

      await color('Text color', find.text('Cancel').last);
      await color('Default text color', field('Color code'));
      await tester.enterText(field('Color code'), 'nonsense');
      await press(tester, 'OK');
      expect(find.textContaining('Enter six digits'), findsOneWidget);
      await tester.enterText(field('Color code'), '#12ab34');
      await press(tester, 'OK');
      expect(shown(tester).color, 0x12AB34);
    });

    testWidgets('black for fluorescent paper is saved', (tester) async {
      await openDesigner(tester);
      await press(tester, 'Black background for fluorescent paper');
      expect(shown(tester).glows, isTrue);
      await press(tester, 'Save');
      expect(collection.store.labels.designs().single.glows, isTrue);
    });

    testWidgets('sets the label size, standard or custom', (tester) async {
      await openDesigner(tester);
      await pick(tester, 'Label size', preCutSheets.keys.first);
      expect(shown(tester).width, closeTo(66.675, 1e-9));
      await fill(tester, 'Label width', '3.5');
      expect(shown(tester).width, closeTo(88.9, 1e-9));
      expect(find.text('Custom'), findsOneWidget);
    });

    testWidgets('saves a design, also one still being typed in', (
      tester,
    ) async {
      await openDesigner(tester);
      await tester.tap(find.byKey(const ValueKey('add City')));
      await tester.pumpAndSettle();
      await enter(tester, 'Text before', 'Town: ');
      await enter(tester, 'Type size', '4');
      await press(tester, 'Save as…');
      await tester.enterText(field('Design name'), 'Tiny');
      await press(tester, 'OK');
      await press(tester, 'Close');
      final saved = collection.store.labels.designs().single;
      expect(saved.name, 'Tiny');
      expect(saved.elements.last.text, 'Town: ');
      expect(saved.elements.last.fontSize, 4);
    });

    testWidgets('asks before losing changes', (tester) async {
      await openDesigner(tester);
      await tester.tap(box(0));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Remove from label'));
      await press(tester, 'Remove from label');
      expect(find.text('Modified'), findsOneWidget);
      await press(tester, 'Close');
      expect(find.text('Discard changes?'), findsOneWidget);
      await press(tester, 'Discard');
      expect(find.byType(LabelCanvas), findsNothing);
      expect(collection.store.labels.designs(), [LabelDesign.standard]);
    });
  });
}
