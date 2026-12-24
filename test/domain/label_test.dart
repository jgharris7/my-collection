import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_collection/src/domain/configuration.dart';
import 'package:my_collection/src/domain/label_content.dart';
import 'package:my_collection/src/domain/label_design.dart';
import 'package:my_collection/src/domain/label_sheet.dart';
import 'package:my_collection/src/domain/specimen.dart';
import 'package:my_collection/src/domain/specimen_field.dart';
import 'package:my_collection/src/domain/specimen_type.dart';
import 'package:my_collection/src/labels/label_text_layout.dart';

LabelElement element(String content, {String text = ''}) => LabelElement(
  content: content,
  text: text,
  x: 0,
  y: 0,
  width: 30,
  height: 5,
);

LabelDesign blank(double width, double height) =>
    LabelDesign(name: 'x', width: width, height: height);

void main() {
  group('Label sheets', () {
    test('pre-cut sheets have the number of labels on the package', () {
      final counts = [
        for (final sheet in preCutSheets.values)
          LabelGrid(
            sheet,
            blank(sheet.labelWidth!, sheet.labelHeight!),
          ).perPage,
      ];
      expect(counts, [30, 10, 6, 80, 10, 21, 14, 65]);
      for (final MapEntry(:key, :value) in preCutSheets.entries) {
        expect(value.left, greaterThan(0), reason: key);
        expect(value.top, greaterThan(0), reason: key);
      }
    });

    test('labels on Avery 5160 start where the sheet is cut', () {
      final sheet = preCutSheets.values.first;
      final grid = LabelGrid(sheet, blank(2.625 * 25.4, 25.4));
      final first = grid.origin(0);
      expect(first.x / 25.4, closeTo(0.1875, 1e-6));
      expect(first.y / 25.4, closeTo(0.5, 1e-6));
      final last = grid.origin(29);
      expect(last.x / 25.4, closeTo(0.1875 + 2 * 2.75, 1e-6));
      expect(last.y / 25.4, closeTo(9.5, 1e-6));
    });

    test('plain paper is divided to suit the design, margins and gaps', () {
      const sheet = LabelSheet(
        pageWidth: 100,
        pageHeight: 200,
        top: 10,
        bottom: 20,
        left: 5,
        right: 15,
        gapX: 2,
        gapY: 3,
      );
      final grid = LabelGrid(sheet, blank(39, 40));
      expect((grid.columns, grid.rows), (2, 4));
      expect(grid.origin(3), (x: 46.0, y: 53.0));
      expect(LabelGrid(sheet, blank(90, 40)).isUsable, isFalse);
    });

    test('counts pages, also from a partly used sheet', () {
      final grid = LabelGrid(preCutSheets.values.first, blank(60, 25));
      expect(grid.pagesFor(30), 1);
      expect(grid.pagesFor(30, startAt: 2), 2);
      expect(grid.pagesFor(31), 2);
    });

    test('a smaller design is centred, a larger one refused', () {
      final sheet = preCutSheets.values.first;
      final small = LabelGrid(sheet, blank(sheet.labelWidth! - 10, 25.4));
      expect(small.origin(0).x, closeTo(sheet.left + 5, 1e-6));
      expect(small.cell(0).x, closeTo(sheet.left, 1e-6));
      expect(LabelGrid(sheet, blank(80, 25)).designTooLarge, isTrue);
    });

    test('are kept exactly as JSON', () {
      for (final sheet in [const LabelSheet(), ...preCutSheets.values]) {
        final json = jsonDecode(jsonEncode(sheet)) as Map<String, dynamic>;
        expect(LabelSheet.fromJson(json), sheet);
      }
    });
  });

  group('Label content', () {
    final names = LabelNames(
      periods: const {'10': 'Jurassic'},
      nations: {
        LabelNames.nationKey('United States'): (medium: 'USA', short: 'US'),
        LabelNames.nationKey('Congo'): (medium: '', short: ''),
      },
      states: {
        LabelNames.stateKey('United States', 'Pennsylvania'): (
          medium: 'Pa.',
          short: 'PA',
        ),
      },
    );
    final specimen = Specimen(
      specNum: 7,
      type: SpecimenType.mineral,
      values: {
        SpecimenField.name: 'Calcite',
        SpecimenField.city: 'Testville',
        SpecimenField.nation: 'Canada',
        SpecimenField.acquired: '2005-06-19',
        SpecimenField.sizeClass: '-',
        SpecimenField.period: '10',
      },
    );
    String text(String content, {String before = ''}) => LabelContent.textOf(
      element(content, text: before),
      specimen,
      names: names,
    );

    test('has the values of the specimen', () {
      expect(text('Name'), 'Calcite');
      expect(text('SpecNum'), '7');
      expect(text('AcqDate', before: 'Acquired '), 'Acquired Jun 2005');
      expect(text('TimeIndex'), 'Jurassic');
      expect(text(LabelContent.text, before: 'My minerals'), 'My minerals');
    });

    test('is blank for a missing value, with the text before it too', () {
      expect(text('Variety'), '');
      expect(text('Variety', before: 'var. '), '');
      expect(text('SizeClass', before: 'Size '), '');
      expect(text('NoSuchField', before: 'x'), '');
    });

    test('the full locality leaves out missing parts', () {
      expect(text(LabelContent.locality), 'Testville, Canada');
    });

    // City, state nation.
    String line(
      String city,
      String state,
      String nation, [
      String short = '',
    ]) => LabelContent.textOf(
      element('City').copyWith(
        joined: [
          (separator: ', ', content: short.isEmpty ? 'State' : short),
          (separator: ' ', content: LabelContent.nationShort),
        ],
      ),
      Specimen(
        type: SpecimenType.mineral,
        values: {
          SpecimenField.city: city,
          SpecimenField.state: state,
          SpecimenField.nation: nation,
        },
      ),
      names: names,
    );

    test('joined fields follow each other without gaps', () {
      expect(
        line('Middleburg', 'Pennsylvania', 'United States'),
        'Middleburg, Pennsylvania US',
      );
    });

    test('a missing joined field goes with its separator', () {
      expect(line('Middleburg', '', 'United States'), 'Middleburg, US');
      expect(line('', 'Pennsylvania', 'United States'), 'Pennsylvania US');
      expect(line('Middleburg', '', ''), 'Middleburg');
      expect(line('', '', ''), '');
    });

    test('abbreviates states and nations, or gives the full name', () {
      String state(String kind) =>
          line('', 'pennsylvania', 'United States', kind);
      expect(state(LabelContent.stateShort), 'PA US');
      expect(state(LabelContent.stateMedium), 'Pa. US');
      expect(
        line('X', 'Kivu', 'Congo', LabelContent.stateShort),
        'X, Kivu Congo',
      );
    });

    test('offers shown fields under their configured labels', () {
      final choices = LabelContent.choices(
        const Configuration(
          labels: {SpecimenField.c9: 'Drawer'},
          hidden: {SpecimenField.city},
        ),
      );
      expect(choices['Cust9'], 'Drawer');
      expect(choices, isNot(contains('City')));
    });
  });

  group('Label design', () {
    test('is kept exactly as JSON, with its fonts', () {
      final design = LabelDesign.standard.copyWith(
        font: LabelFont.condensed,
        color: 0x8B0000,
        glows: true,
        elements: [
          ...LabelDesign.standard.elements,
          element('City').copyWith(
            font: () => LabelFont.roboto,
            color: () => 0x1565C0,
            fontSize: 3,
            joined: [(separator: ' – ', content: 'State')],
          ),
        ],
      );
      final json = jsonDecode(jsonEncode(design)) as Map<String, dynamic>;
      expect(LabelDesign.fromJson(design.name, json), design);
    });

    test('saved before there were colors is black on white', () {
      final json =
          jsonDecode(jsonEncode(LabelDesign.standard)) as Map<String, dynamic>
            ..remove('color')
            ..remove('glows');
      for (final element in json['elements'] as List) {
        (element as Map)
          ..remove('color')
          ..remove('joined');
      }
      expect(
        LabelDesign.fromJson(LabelDesign.standard.name, json),
        LabelDesign.standard,
      );
    });

    test('text has its own color or the default, and none if it glows', () {
      final design = LabelDesign.standard.copyWith(color: 0x8B0000);
      final own = element('City').copyWith(color: () => 0x1565C0);
      expect(design.colorOf(element('City')), 0x8B0000);
      expect(design.colorOf(own), 0x1565C0);
      expect(design.copyWith(glows: true).colorOf(own), 0xFFFFFF);
    });

    test('keeps its proportions on another size', () {
      final design = LabelDesign.standard;
      final half = design.resized(design.width / 2, design.height / 2);
      expect(
        half.elements.first.width,
        closeTo(design.elements.first.width / 2, 1e-9),
      );
    });

    test('the standard design lies within its label', () {
      final design = LabelDesign.standard;
      for (final element in design.elements) {
        expect(element.within(design.width, design.height), element);
      }
    });
  });

  group('Label text', () {
    // Every character is as wide as the font size.
    FittedText fit(String text, double width, double height, double size) =>
        fitText(
          text,
          width: width,
          height: height,
          fontSize: size,
          lineHeight: 1,
          measure: (text) => text.length.toDouble(),
        );

    test('keeps its size if it fits, and wraps between words', () {
      expect(fit('ab cd', 50, 10, 10).lines, ['ab cd']);
      final wrapped = fit('ab cd', 30, 20, 10);
      expect(wrapped.lines, ['ab', 'cd']);
      expect(wrapped.fontSize, 10);
    });

    test('shrinks to fit', () {
      final fitted = fit('abcdefghij', 50, 10, 10);
      expect(fitted.lines, ['abcdefghij']);
      expect(fitted.fontSize, 5);
    });

    test('ends in an ellipsis if it cannot fit', () {
      final fitted = fit('a' * 100, 40, 9, 10);
      expect(fitted.fontSize, minFontSize);
      expect(fitted.lines, hasLength(2));
      expect(fitted.lines.last, endsWith('…'));
      expect(fitted.lines.every((line) => line.length <= 10), isTrue);
    });

    test('may be chosen smaller than the size it shrinks to', () {
      expect(fit('ab', 50, 10, 3).fontSize, 3);
    });

    test('keeps the lines of notes', () {
      expect(fit('a\nb', 50, 50, 10).lines, ['a', 'b']);
    });
  });
}
