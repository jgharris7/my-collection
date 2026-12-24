import 'package:flutter_test/flutter_test.dart';
import 'package:my_collection/src/data/label_repository.dart';
import 'package:my_collection/src/domain/configuration.dart';
import 'package:my_collection/src/domain/label_design.dart';
import 'package:my_collection/src/domain/label_sheet.dart';
import 'package:my_collection/src/labels/label_fonts.dart';
import 'package:my_collection/src/labels/label_pdf.dart';

import '../support/legacy_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TestCollection collection;
  late LabelRepository repository;

  setUp(() {
    collection = TestCollection.create();
    repository = collection.store.labels;
  });
  tearDown(() => collection.dispose());

  group('Label storage', () {
    test('starts with the standard design', () {
      expect(repository.designs(), [LabelDesign.standard]);
    });

    test('saves, replaces and deletes designs by name', () {
      final small = LabelDesign.standard.resized(50, 30).copyWith(name: 'B');
      repository
        ..saveDesign(small)
        ..saveDesign(small.copyWith(name: 'a'))
        ..saveDesign(small.copyWith(font: LabelFont.condensed));
      expect(repository.designs().map((design) => design.name), ['a', 'B']);
      expect(repository.designs().last.font, LabelFont.condensed);
      repository.deleteDesign('B');
      expect(repository.designs().single.name, 'a');
    });

    test('remembers how labels were last printed', () {
      final sheet = preCutSheets.values.last;
      repository.settings = LabelSettings(
        unit: LengthUnit.mm,
        sheet: sheet,
        outline: false,
        design: 'B',
      );
      final settings = LabelRepository(collection.store.database).settings;
      expect(settings.sheet, sheet);
      expect(
        (settings.unit, settings.outline, settings.design),
        (LengthUnit.mm, false, 'B'),
      );
    });

    test('survives damage, and changes of the configuration', () {
      repository.saveDesign(LabelDesign.standard);
      collection.store.configuration.save(const Configuration());
      expect(repository.designs().single, LabelDesign.standard);
      collection.store.database.raw.execute(
        "UPDATE config_data SET config_value = '{' "
        "WHERE config_key LIKE 'Label%'",
      );
      expect(repository.designs(), [LabelDesign.standard]);
      expect(repository.settings.unit, LengthUnit.inch);
    });
  });

  group('Label PDF', () {
    test('has pages of the exact size, as many as needed', () async {
      final fonts = await LabelFonts.load();
      final specimens = [
        for (final id in [1, 2, 5]) collection.store.specimens.find(id)!,
      ];
      Future<String> pdf(int startAt) async => String.fromCharCodes(
        await buildLabelPdf(
          design: LabelDesign.standard.resized(80, 40),
          sheet: const LabelSheet(
            pageWidth: 100,
            pageHeight: 254,
            top: 10,
            left: 10,
            right: 10,
          ),
          specimens: specimens,
          fonts: fonts,
          startAt: startAt,
          outline: true,
        ),
      );
      final page = RegExp(r'/Type\s*/Page\b(?!s)');
      final one = await pdf(1);
      expect(page.allMatches(one), hasLength(1));
      final box = RegExp(r'/MediaBox\s*\[([^\]]*)\]').firstMatch(one)![1]!;
      final sides = box.trim().split(RegExp(r'\s+')).map(double.parse).toList();
      expect(sides[2], closeTo(100 / 25.4 * 72, 0.01));
      expect(sides[3], closeTo(720, 0.01));
      // Five fit; starting at the fourth leaves one for a second page.
      expect(page.allMatches(await pdf(4)), hasLength(2));
    });

    test('replaces characters the font lacks', () async {
      final fonts = await LabelFonts.load();
      final element = LabelDesign.standard.elements.first;
      expect(fonts.fit(element, LabelDesign.standard, 'H₂O 石').lines, [
        'H2O ?',
      ]);
    });

    test('every style of every font can be measured and has accents', () async {
      final fonts = await LabelFonts.load();
      for (final font in LabelFont.values) {
        for (final bold in [false, true]) {
          for (final italic in [false, true]) {
            final face = fonts.faceOf(
              LabelDesign.standard.elements.first.copyWith(
                font: () => font,
                bold: bold,
                italic: italic,
              ),
              LabelDesign.standard,
            );
            expect(face.lineHeight, inInclusiveRange(1.1, 1.25));
            for (final character in 'aéüñ°²…'.split('')) {
              expect(
                face.measure(character),
                greaterThan(0),
                reason: '$font $bold $italic $character',
              );
            }
          }
        }
      }
    });
  });
}
