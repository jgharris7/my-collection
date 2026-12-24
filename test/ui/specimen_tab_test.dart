import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_collection/src/domain/specimen_field.dart';
import 'package:my_collection/src/domain/specimen_type.dart';
import 'package:my_collection/src/ui/specimen/specimen_form_layout.dart';

import '../support/app_harness.dart';
import '../support/legacy_fixture.dart';

void main() {
  late TestCollection collection;

  setUp(() => collection = TestCollection.create());
  tearDown(() => collection.dispose());

  group('Specimen form layout', () {
    const shared = {
      SpecimenField.specId, SpecimenField.name, SpecimenField.nation, //
      SpecimenField.state, SpecimenField.city, SpecimenField.county,
      SpecimenField.place, SpecimenField.details, SpecimenField.sizeClass,
      SpecimenField.mass, SpecimenField.color, SpecimenField.locationCode,
      SpecimenField.miscIdNotes, SpecimenField.fluorescence,
      SpecimenField.chemTest, SpecimenField.properties, SpecimenField.c9,
      SpecimenField.mindatId, SpecimenField.acquiredBy, SpecimenField.status,
      SpecimenField.from, SpecimenField.cost, SpecimenField.value,
      SpecimenField.acquired, SpecimenField.valued, SpecimenField.placement,
    };
    const expected = {
      SpecimenType.mineral: {
        ...shared, SpecimenField.variety, SpecimenField.associations, //
        SpecimenField.crystalSize, SpecimenField.form, SpecimenField.hardness,
        // Not in the specification, but on the original screen.
        SpecimenField.condition, SpecimenField.numberAtLocation,
        SpecimenField.dimensions,
      },
      SpecimenType.rock: {
        ...shared, SpecimenField.variety, SpecimenField.formation, //
        SpecimenField.period,
      },
      SpecimenType.fossil: {
        ...shared, SpecimenField.genus, SpecimenField.species, //
        SpecimenField.period, SpecimenField.formation, SpecimenField.rock,
      },
    };

    for (final type in SpecimenType.values) {
      test('has every specified ${type.code} field once', () {
        final fields = [
          for (final section in formLayoutFor(type))
            for (final row in section.rows) ...row,
        ];
        expect(fields.toSet(), expected[type]);
        expect(fields.length, fields.toSet().length);
      });
    }
  });

  group('Browsing specimens', () {
    testWidgets('shows a record and moves between records', (tester) async {
      await pumpHome(tester, collection);
      expect(fieldText(tester, 'Mineral'), 'Calcite');
      expect(fieldText(tester, 'Associated mineral 3'), 'talc, mica');
      await tester.tap(find.byTooltip('Next'));
      await tester.pumpAndSettle();
      expect(fieldText(tester, 'Mineral'), 'Quartz');
      // A value that is no longer in the dropdown list is still shown.
      expect(find.text('Old Dealer'), findsWidgets);
    });

    testWidgets('finds a specimen number', (tester) async {
      await pumpHome(tester, collection);
      final find_ = field('Number to find');
      await tester.enterText(find_, 'b-10');
      await press(tester, 'Find Id');
      expect(find.text('3 of 3'), findsOneWidget);
      await tester.enterText(find_, 'zzz');
      await press(tester, 'Find Id');
      expect(find.textContaining('No specimen number'), findsOneWidget);
    });

    testWidgets('fields are read-only until Edit', (tester) async {
      await pumpHome(tester, collection);
      expect(tester.widget<TextField>(field('Mineral')).readOnly, isTrue);
      await press(tester, 'Edit');
      expect(tester.widget<TextField>(field('Mineral')).readOnly, isFalse);
    });

    testWidgets('also fits a small window', (tester) async {
      await pumpHome(tester, collection);
      tester.view.physicalSize = const Size(1000, 600);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('Editing specimens', () {
    testWidgets('adds a mineral using autocomplete', (tester) async {
      await pumpHome(tester, collection);
      await press(tester, 'New');
      await press(tester, 'New mineral');
      await enter(tester, 'Specimen number', 'C-1');
      await enter(tester, 'Mineral', 'cor');
      await press(tester, 'Corundum');
      await tester.tap(field('Variety'));
      await tester.pumpAndSettle();
      await press(tester, 'Ruby');
      await press(tester, 'Apply');
      final saved = collection.store.specimens.find(
        collection.store.specimens.findSpecNum('C-1')!,
      )!;
      expect(saved[SpecimenField.name], 'Corundum');
      expect(saved[SpecimenField.variety], 'Ruby');
      expect(find.text('4 of 4'), findsOneWidget);
    });

    testWidgets('adds a rock and a fossil with a period', (tester) async {
      await pumpHome(tester, collection);
      for (final (type, nameField, name) in [
        ('rock', 'Rock', 'Basalt'),
        ('fossil', 'Common name', 'Trilobite'),
      ]) {
        await press(tester, 'New');
        await press(tester, 'New $type');
        await enter(tester, 'Specimen number', '$type-1');
        await tester.enterText(
          find.widgetWithText(TextField, nameField).first,
          name,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(InputDecorator, 'Period').last);
        await tester.pumpAndSettle();
        await press(tester, 'Devonian (Period)');
        await press(tester, 'Apply');
        final saved = collection.store.specimens.find(
          collection.store.specimens.findSpecNum('$type-1')!,
        )!;
        expect(saved.type.code, type);
        expect(saved[SpecimenField.name], name);
        expect(saved[SpecimenField.period], '14');
      }
    });

    testWidgets('refuses a specimen number already in use', (tester) async {
      await pumpHome(tester, collection);
      await press(tester, 'Dup');
      await enter(tester, 'Specimen number', '');
      expect(fieldText(tester, 'Mineral'), 'Calcite');
      await press(tester, 'Apply');
      expect(find.text('Specimen number is required'), findsWidgets);
      await enter(tester, 'Specimen number', 'a-2');
      await press(tester, 'Apply');
      expect(find.textContaining('already in use'), findsWidgets);
      expect(collection.store.specimens.allSpecNums(), hasLength(3));
    });

    testWidgets('asks before discarding changes', (tester) async {
      await pumpHome(tester, collection);
      await press(tester, 'Edit');
      await enter(tester, 'Placement', 'Shelf');
      expect(find.text('Modified'), findsOneWidget);
      await press(tester, 'Cancel');
      expect(find.text('Discard changes?'), findsOneWidget);
      await press(tester, 'Discard');
      expect(fieldText(tester, 'Placement'), '');
      expect(collection.store.specimens.find(1)![SpecimenField.placement], '');
    });

    testWidgets('buttons respond while suggestions are open', (tester) async {
      await pumpHome(tester, collection);
      await press(tester, 'Edit');
      await enter(tester, 'Nation', 'uni');
      expect(find.text('United Kingdom'), findsOneWidget);
      await press(tester, 'Cancel');
      expect(find.text('Discard changes?'), findsOneWidget);
    });

    testWidgets('edits the month and year acquired', (tester) async {
      await pumpHome(tester, collection);
      await press(tester, 'Edit');
      await enter(tester, 'Acquired year', '2006');
      await press(tester, 'Apply');
      expect(
        collection.store.specimens.find(1)![SpecimenField.acquired],
        '2006-06-01',
      );
    });

    testWidgets('saves without disturbing untouched values', (tester) async {
      await pumpHome(tester, collection);
      final before = collection.store.specimens.find(1)!;
      await press(tester, 'Edit');
      await enter(tester, 'Placement', 'Shelf');
      await press(tester, 'Apply');
      expect(
        collection.store.specimens.find(1),
        before.withValue(SpecimenField.placement, 'Shelf'),
      );
    });

    testWidgets('deletes after confirmation', (tester) async {
      await pumpHome(tester, collection);
      await press(tester, 'Delete');
      expect(collection.store.specimens.allSpecNums(), hasLength(3));
      await press(tester, 'Delete');
      expect(collection.store.specimens.allSpecNums(), [2, 5]);
    });
  });

  group('Default specimen number', () {
    testWidgets('is the sequence number', (tester) async {
      await pumpHome(tester, collection);
      expect(find.text('Sequence no. 1'), findsOneWidget);
      await press(tester, 'New');
      await press(tester, 'New mineral');
      expect(find.text('Sequence no. 6'), findsOneWidget);
      expect(fieldText(tester, 'Specimen number'), '6');
      expect(find.text('Modified'), findsNothing);
      await press(tester, 'Rock');
      expect(fieldText(tester, 'Specimen number'), '6');
      expect(find.text('Modified'), findsNothing);

      await tester.enterText(field('Rock').first, 'Basalt');
      await press(tester, 'Apply');
      expect(collection.store.specimens.find(6)![SpecimenField.specId], '6');
      await press(tester, 'Dup');
      expect(fieldText(tester, 'Specimen number'), '7');
    });

    testWidgets('can be replaced', (tester) async {
      await pumpHome(tester, collection);
      await press(tester, 'Dup');
      await enter(tester, 'Specimen number', 'Z-1');
      await press(tester, 'Apply');
      expect(collection.store.specimens.find(6)![SpecimenField.specId], 'Z-1');
      expect(find.text('Sequence no. 6'), findsOneWidget);
    });
  });

  group('Entering localities', () {
    testWidgets('a known place fills in the rest', (tester) async {
      await pumpHome(tester, collection);
      await press(tester, 'New');
      await press(tester, 'New mineral');
      await enter(tester, 'Place', 'thin');
      await press(tester, 'Thin Mine');
      expect(fieldText(tester, 'Nation'), 'Canada');
      expect(fieldText(tester, 'State / Province'), 'Quebec');
      expect(fieldText(tester, 'City'), 'Tremble');
    });

    Future<void> enterNewPlace(WidgetTester tester) async {
      await pumpHome(tester, collection);
      await press(tester, 'New');
      await press(tester, 'New mineral');
      await enter(tester, 'Specimen number', 'N-1');
      await enter(tester, 'Mineral', 'Quartz');
      await enter(tester, 'Nation', 'Atlantis');
      await enter(tester, 'State / Province', 'North');
      await enter(tester, 'Place', 'Deep Pit');
      await press(tester, 'Apply');
    }

    bool placeExists() => collection.store.database.raw
        .select("SELECT 1 FROM location WHERE Mine = 'Deep Pit'")
        .isNotEmpty;

    testWidgets('a new nation and state are added if agreed', (tester) async {
      await enterNewPlace(tester);
      expect(find.text('New nation'), findsOneWidget);
      await press(tester, 'Add');
      expect(find.text('New state / province'), findsOneWidget);
      await press(tester, 'Add');
      final locations = collection.store.locations;
      expect(locations.stateExists('Atlantis', 'North'), isTrue);
      expect(placeExists(), isTrue);
    });

    testWidgets('a declined nation is saved with the specimen only', (
      tester,
    ) async {
      await enterNewPlace(tester);
      await press(tester, "Don't add");
      expect(collection.store.locations.nationExists('Atlantis'), isFalse);
      expect(placeExists(), isFalse);
      expect(collection.store.specimens.findSpecNum('N-1'), isNotNull);
    });

    testWidgets('cancelling the question saves nothing', (tester) async {
      await enterNewPlace(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(collection.store.specimens.findSpecNum('N-1'), isNull);
      expect(fieldText(tester, 'Nation'), 'Atlantis');
    });
  });

  group('Photos of a specimen', () {
    testWidgets('are linked, reported if missing, and unlinked', (
      tester,
    ) async {
      await pumpHome(tester, collection, photosToPick: ['/missing/photo.jpg']);
      await tester.tap(find.byTooltip('Link photos'));
      await tester.pumpAndSettle();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pumpAndSettle();
      expect(collection.store.photos.forSpecimen(1), hasLength(1));
      expect(find.text('Pictures (1)'), findsOneWidget);
      expect(find.textContaining('Photo not found'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.link_off));
      await tester.pumpAndSettle();
      expect(collection.store.photos.forSpecimen(1), isEmpty);
    });
  });

  group('Label data', () {
    testWidgets('lists name, locality and number', (tester) async {
      await pumpHome(tester, collection);
      await press(tester, 'Label data');
      expect(
        find.text(
          'Calcite\nwith Quartz, pyrite, talc, mica\nTest Quarry\n'
          'Testville, Alpha, Maryland, United States\nA-1',
        ),
        findsOneWidget,
      );
    });
  });
}
