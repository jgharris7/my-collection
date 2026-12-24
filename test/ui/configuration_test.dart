import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_collection/src/domain/configuration.dart';
import 'package:my_collection/src/domain/specimen_field.dart';
import 'package:my_collection/src/ui/common/form_inputs.dart';
import 'package:my_collection/src/ui/configuration/value_list_editor.dart';

import '../support/app_harness.dart';
import '../support/legacy_fixture.dart';

void main() {
  late TestCollection collection;

  setUp(() => collection = TestCollection.create());
  tearDown(() => collection.dispose());

  Configuration saved() => collection.store.configuration.current;

  Future<void> open(WidgetTester tester) async {
    await press(tester, 'Settings');
    await press(tester, 'Configuration…');
  }

  Future<void> goToTop(WidgetTester tester) async {
    await tester.drag(
      find.byKey(const ValueKey('configuration tree')),
      const Offset(0, 5000),
    );
    await tester.pumpAndSettle();
  }

  Future<void> choose(
    WidgetTester tester,
    SpecimenField field, {
    bool list = false,
  }) async {
    await goToTop(tester);
    final item = find.byKey(ValueKey((list ? 'list' : 'field', field)));
    await tester.scrollUntilVisible(
      item,
      120,
      scrollable: find
          .descendant(
            of: find.byKey(const ValueKey('configuration tree')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(item);
    await tester.pumpAndSettle();
  }

  List<String> values(WidgetTester tester) =>
      tester.widget<ValueListEditor>(find.byType(ValueListEditor)).values;

  Finder dropdown(String label) => find.byWidgetPredicate(
    (widget) => widget is ValueDropdown && widget.label == label,
  );

  group('Configuration window', () {
    testWidgets('changes a label in the form and the table', (tester) async {
      await pumpHome(tester, collection);
      await open(tester);
      await choose(tester, SpecimenField.city);
      await enter(tester, 'Label', 'Town');
      await press(tester, 'OK');
      expect(fieldText(tester, 'Town'), 'Testville');
      expect(field('City'), findsNothing);
      await press(tester, 'Collection');
      expect(find.text('Town').hitTestable(), findsOneWidget);
      expect(find.text('City').hitTestable(), findsNothing);
    });

    testWidgets('one name label replaces those of each type', (tester) async {
      await pumpHome(tester, collection);
      await open(tester);
      await choose(tester, SpecimenField.name);
      await enter(tester, 'Label', 'Species name');
      await press(tester, 'OK');
      expect(fieldText(tester, 'Species name'), 'Calcite');
    });

    testWidgets('hides a field but keeps its values', (tester) async {
      await pumpHome(tester, collection);
      await open(tester);
      await choose(tester, SpecimenField.city);
      await press(tester, 'Show');
      await choose(tester, SpecimenField.notes);
      await press(tester, 'Show');
      await press(tester, 'OK');
      expect(field('City'), findsNothing);
      expect(field('Notes'), findsNothing);
      await press(tester, 'Edit');
      await enter(tester, 'Details', 'Level 2');
      await press(tester, 'Apply');
      final specimen = collection.store.specimens.find(1)!;
      expect(specimen[SpecimenField.details], 'Level 2');
      expect(specimen[SpecimenField.city], 'Testville');
      expect(specimen[SpecimenField.notes], contains('spring'));
      await press(tester, 'Collection');
      expect(find.text('City').hitTestable(), findsNothing);
    });

    testWidgets('cannot hide a field that every specimen needs', (
      tester,
    ) async {
      await pumpHome(tester, collection);
      await open(tester);
      await choose(tester, SpecimenField.specId);
      final show = tester.widget<CheckboxListTile>(
        find.byType(CheckboxListTile),
      );
      expect(show.onChanged, isNull);
      expect(show.value, isTrue);
    });

    testWidgets('resets a field to its default', (tester) async {
      collection.store.configuration.save(
        Configuration(
          labels: const {SpecimenField.city: 'Town'},
          hidden: const {SpecimenField.city},
          lists: saved().lists,
        ),
      );
      await pumpHome(tester, collection);
      await open(tester);
      await choose(tester, SpecimenField.city);
      await press(tester, 'Reset to default');
      await press(tester, 'OK');
      expect(fieldText(tester, 'City'), 'Testville');
    });

    testWidgets('labels a custom field and gives it a list', (tester) async {
      await pumpHome(tester, collection);
      expect(field('Hardness'), findsOneWidget);
      await open(tester);
      await choose(tester, SpecimenField.hardness, list: true);
      for (final value in ['Soft', 'Hard']) {
        await enter(tester, 'List value', value);
        await press(tester, 'Insert');
      }
      expect(values(tester), ['Soft', 'Hard']);
      await choose(tester, SpecimenField.hardness);
      await enter(tester, 'Label', 'Toughness');
      await press(tester, 'OK');

      await press(tester, 'Edit');
      await tester.ensureVisible(dropdown('Toughness'));
      await tester.pumpAndSettle();
      await tester.tap(dropdown('Toughness'));
      await tester.pumpAndSettle();
      await press(tester, 'Hard');
      await press(tester, 'Apply');
      expect(
        collection.store.specimens.find(1)![SpecimenField.hardness],
        'Hard',
      );
    });

    testWidgets('reorders, renames and deletes list values', (tester) async {
      await pumpHome(tester, collection);
      await open(tester);
      await choose(tester, SpecimenField.sizeClass, list: true);
      expect(values(tester), ['Thumbnail', 'Miniature', 'Cabinet']);
      await tester.tap(find.widgetWithText(ListTile, 'Cabinet').last);
      await tester.pumpAndSettle();
      await press(tester, 'Up');
      expect(values(tester), ['Thumbnail', 'Cabinet', 'Miniature']);
      await press(tester, 'Up');
      await press(tester, 'Down');
      await enter(tester, 'List value', 'Large');
      await press(tester, 'Rename');
      expect(values(tester), ['Thumbnail', 'Large', 'Miniature']);
      await enter(tester, 'List value', 'Medium');
      await press(tester, 'Insert');
      expect(values(tester), ['Thumbnail', 'Large', 'Medium', 'Miniature']);
      await press(tester, 'Delete');
      await press(tester, 'OK');
      expect(saved().listOf(SpecimenField.sizeClass), [
        'Thumbnail',
        'Large',
        'Miniature',
      ]);
      // The value removed from the list is still shown on the specimen.
      expect(find.text('Cabinet'), findsWidgets);
    });

    testWidgets('refuses repeated values and warns about unsaved ones', (
      tester,
    ) async {
      await pumpHome(tester, collection);
      await open(tester);
      await choose(tester, SpecimenField.sizeClass, list: true);
      await enter(tester, 'List value', 'cabinet');
      await press(tester, 'Insert');
      expect(find.textContaining('already in the list'), findsOneWidget);
      await enter(tester, 'List value', 'Huge');
      await press(tester, 'OK');
      expect(find.textContaining('Choose Insert or Rename'), findsOneWidget);
      await press(tester, 'Insert');
      await press(tester, 'OK');
      expect(saved().listOf(SpecimenField.sizeClass).last, 'Huge');
    });

    testWidgets('Cancel changes nothing', (tester) async {
      await pumpHome(tester, collection);
      await open(tester);
      await choose(tester, SpecimenField.city);
      await enter(tester, 'Label', 'Town');
      await press(tester, 'Show');
      await press(tester, 'Cancel');
      expect(fieldText(tester, 'City'), 'Testville');
      expect(saved().labels, isEmpty);
    });

    testWidgets('keeps an edit in progress, and fits a small window', (
      tester,
    ) async {
      await pumpHome(tester, collection);
      tester.view.physicalSize = const Size(1000, 600);
      await tester.pumpAndSettle();
      await press(tester, 'Edit');
      await enter(tester, 'Details', 'Level 3');
      await open(tester);
      await enter(tester, 'Label', 'Catalog no.');
      await press(tester, 'OK');
      expect(fieldText(tester, 'Details'), 'Level 3');
      expect(field('Catalog no.'), findsOneWidget);
    });

    testWidgets('Color takes any text again once its list is empty', (
      tester,
    ) async {
      await pumpHome(tester, collection);
      expect(dropdown('Color'), findsOneWidget);
      collection.store.configuration.save(const Configuration());
      await pumpHome(tester, collection);
      expect(dropdown('Color'), findsNothing);
      expect(field('Color'), findsOneWidget);
    });
  });
}
