import 'package:flutter_test/flutter_test.dart';
import 'package:my_collection/src/data/app_database.dart';
import 'package:my_collection/src/data/configuration_repository.dart';
import 'package:my_collection/src/domain/configuration.dart';
import 'package:my_collection/src/domain/specimen_field.dart';
import 'package:my_collection/src/domain/specimen_type.dart';

import '../support/legacy_fixture.dart';

void main() {
  late TestCollection collection;
  late ConfigurationRepository repository;

  setUp(() {
    collection = TestCollection.create();
    repository = collection.store.configuration;
  });
  tearDown(() => collection.dispose());

  /// What a restarted app would read.
  Configuration reopened() {
    final database = AppDatabase.open(collection.databasePath);
    addTearDown(database.close);
    return ConfigurationRepository(database).current;
  }

  group('Configuration storage', () {
    test('reads the original lists in order, without the placeholder', () {
      final configuration = repository.current;
      expect(configuration.listOf(SpecimenField.sizeClass), [
        'Thumbnail',
        'Miniature',
        'Cabinet',
      ]);
      expect(configuration.listOf(SpecimenField.acquiredBy), [
        'Self Collected',
        'Purchase',
      ]);
      expect(configuration.listOf(SpecimenField.hardness), isEmpty);
    });

    test('has default labels and shows every field at first', () {
      final configuration = repository.current;
      for (final field in SpecimenField.values) {
        expect(configuration.labelOf(field), field.label);
        expect(configuration.isShown(field), isTrue);
      }
      expect(
        configuration.labelOf(SpecimenField.name, SpecimenType.fossil),
        'Common name',
      );
    });

    test('has the ten custom fields in order', () {
      expect(Configuration.customFields.map((field) => field.column), [
        for (var i = 1; i <= 10; i++) 'Cust$i',
      ]);
    });

    test('keeps labels, hidden fields and lists', () {
      repository.save(
        Configuration(
          labels: {
            SpecimenField.c9: ' Cabinet drawer ',
            SpecimenField.city: 'City', // The default is not stored.
            SpecimenField.color: ' ',
          },
          hidden: {SpecimenField.hardness, SpecimenField.specId},
          lists: {
            ...repository.current.lists,
            SpecimenField.c9: ['B', ' A ', '', '-', 'B'],
            SpecimenField.sizeClass: [],
          },
        ),
      );
      final configuration = reopened();
      expect(configuration.labels, {SpecimenField.c9: 'Cabinet drawer'});
      expect(configuration.hidden, {SpecimenField.hardness});
      expect(configuration.listOf(SpecimenField.c9), ['B', 'A']);
      expect(configuration.listOf(SpecimenField.sizeClass), isEmpty);
      expect(configuration.listOf(SpecimenField.status), ['Display']);
    });

    test('keeps the original format of lists, and other settings', () {
      final db = collection.store.database.raw;
      List<List<Object?>> rows(String key) => db.select(
        'SELECT config_arg, config_index, config_value FROM config_data '
        'WHERE config_key = ? ORDER BY 1, 2',
        [key],
      ).rows;
      final general = rows('GENERAL');
      repository.save(
        const Configuration(
          lists: {
            SpecimenField.locationCode: ['x', 'y'],
          },
        ),
      );
      expect(rows('ListCustom[0]'), [
        ['size', 1, '3'],
        ['value', 0, '-'],
        ['value', 1, 'x'],
        ['value', 2, 'y'],
      ]);
      expect(rows('GENERAL'), general);
    });

    test('does not change specimens', () {
      repository.save(const Configuration());
      expect(
        collection.store.specimens.find(1)![SpecimenField.sizeClass],
        'Cabinet',
      );
    });
  });
}
