import 'package:flutter_test/flutter_test.dart';
import 'package:my_collection/src/domain/specimen_field.dart';
import 'package:my_collection/src/domain/specimen_search.dart';

void main() {
  group('Wildcard search', () {
    test('* is any text and ? one character', () {
      expect(toLikePattern(' quar* '), 'quar%');
      expect(toLikePattern('qu?rtz'), 'qu_rtz');
      expect(toLikePattern('*spar*'), '%spar%');
    });

    test('% _ and \\ are taken literally', () {
      expect(toLikePattern(r'100%_a\b'), r'100\%\_a\\b');
    });

    test('blank text searches nothing', () {
      expect(toLikePattern('   '), isNull);
      expect(
        const SpecimenSearch(patterns: {SpecimenField.name: ' '}).isEmpty,
        isTrue,
      );
    });

    test('a range reads amounts and ignores the rest', () {
      final range = NumberRange.parse('1,000', 'abc');
      expect(range.min, 1000);
      expect(range.max, isNull);
      expect(NumberRange.parse('', '').isEmpty, isTrue);
    });
  });

  group('Search settings', () {
    test('default to number, name, location and mass', () {
      const settings = SearchSettings();
      expect(settings.searchFields, [
        SpecimenField.specId,
        SpecimenField.name,
        ...locationFields,
        SpecimenField.mass,
      ]);
      expect(settings.tableFields, contains(SpecimenField.associations));
      expect(settings.tableFields.last, SpecimenField.mass);
    });

    test('are kept as JSON, skipping unknown fields', () {
      final settings = SearchSettings.fromJson(
        const SearchSettings(
          searchFields: [SpecimenField.color, SpecimenField.name],
        ).toJson(),
      );
      expect(settings.searchFields, [SpecimenField.color, SpecimenField.name]);
      expect(settings.tableFields, SearchSettings.defaultTableFields);
      expect(
        SearchSettings.fromJson({
          'search': ['nope'],
        }).searchFields,
        SearchSettings.defaultSearchFields,
      );
      expect(SearchSettings.fromJson('damaged').tableFields, isNotEmpty);
    });
  });
}
