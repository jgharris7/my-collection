import 'package:flutter_test/flutter_test.dart';
import 'package:my_collection/src/domain/associations.dart';
import 'package:my_collection/src/domain/month_year.dart';
import 'package:my_collection/src/domain/rich_text.dart';
import 'package:my_collection/src/domain/specimen.dart';
import 'package:my_collection/src/domain/specimen_field.dart';
import 'package:my_collection/src/domain/specimen_type.dart';
import 'package:my_collection/src/domain/specimen_validator.dart';

import '../support/legacy_fixture.dart';

void main() {
  group('Month and year dates', () {
    test('reads and shows an ISO date', () {
      expect(MonthYear.tryParse('2004-05-17').toString(), 'May 2004');
    });

    test('rejects anything that is not a full valid date', () {
      for (final text in ['', '2004', '2004-13-01', '5/7/2017', '2004-']) {
        expect(MonthYear.tryParse(text), isNull, reason: text);
      }
    });

    test('keeps the original day when the month has not changed', () {
      const may = MonthYear(2004, 5);
      expect(may.toStorage(previous: '2004-05-17'), '2004-05-17');
      expect(may.toStorage(previous: '2004-06-17'), '2004-05-01');
    });

    test('converts old M/D/YYYY dates', () {
      expect(normalizeLegacyDate('5/7/2017'), '2017-05-07');
      expect(normalizeLegacyDate('unknown'), 'unknown');
    });
  });

  group('Associated minerals', () {
    test('splits into three fields', () {
      expect(splitAssociations('Calcite, Pyrite'), ['Calcite', 'Pyrite', '']);
      expect(splitAssociations(''), ['', '', '']);
    });

    test('keeps every entry when there are more than three', () {
      const text = 'a, b, c, d';
      expect(splitAssociations(text), ['a', 'b', 'c, d']);
      expect(joinAssociations(splitAssociations(text)), text);
    });
  });

  group('Legacy formatted text', () {
    test('converts HTML notes to plain text', () {
      expect(legacyHtmlToText(legacyNote('a &lt; b<br />c')), 'a < b\nc');
    });

    test('leaves plain text alone', () {
      expect(legacyHtmlToText('<Unknown> 3 < 4'), '<Unknown> 3 < 4');
    });

    test('shows formulas with real subscripts', () {
      expect(formulaToText('Ca<sub>2</sub>Fe<sup>3+</sup>'), 'Ca₂Fe³⁺');
    });
  });

  group('Validation', () {
    Specimen specimen(SpecimenType type, Map<SpecimenField, String> values) =>
        Specimen(type: type, values: values);

    test('requires a specimen number and a name', () {
      expect(validateSpecimen(specimen(SpecimenType.mineral, {})).keys, [
        SpecimenField.specId,
        SpecimenField.name,
      ]);
    });

    test('a fossil may have a genus instead of a common name', () {
      final fossil = specimen(SpecimenType.fossil, {
        SpecimenField.specId: 'F1',
        SpecimenField.genus: 'Olenellus',
      });
      expect(validateSpecimen(fossil), isEmpty);
      expect(fossil.displayName, 'Olenellus');
    });

    test('checks amounts and dates', () {
      final base = specimen(SpecimenType.rock, {
        SpecimenField.specId: 'R1',
        SpecimenField.name: 'Basalt',
      });
      expect(
        validateSpecimen(
          base.withValues({
            SpecimenField.cost: 'cheap',
            SpecimenField.acquired: '2004-',
          }),
        ).keys,
        [SpecimenField.cost, SpecimenField.acquired],
      );
      expect(
        validateSpecimen(
          base.withValues({
            SpecimenField.cost: r'$1,250.50',
            SpecimenField.acquired: '2004-05-01',
          }),
        ),
        isEmpty,
      );
    });

    test('does not object to an irregular value that was already there', () {
      final old = specimen(SpecimenType.mineral, {
        SpecimenField.specId: 'M1',
        SpecimenField.name: 'Quartz',
        SpecimenField.cost: 'about 5',
      });
      expect(validateSpecimen(old, original: old), isEmpty);
    });
  });
}
