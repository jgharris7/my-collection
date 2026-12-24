import 'package:flutter_test/flutter_test.dart';
import 'package:my_collection/src/data/collection_store.dart';
import 'package:my_collection/src/data/full_text_query.dart';
import 'package:my_collection/src/data/settings_store.dart';
import 'package:my_collection/src/data/specimen_repository.dart';
import 'package:my_collection/src/domain/mineral.dart';
import 'package:my_collection/src/domain/specimen.dart';
import 'package:my_collection/src/domain/specimen_field.dart';
import 'package:my_collection/src/domain/specimen_type.dart';

import '../support/legacy_fixture.dart';

void main() {
  late TestCollection collection;
  late CollectionStore store;

  setUp(() {
    collection = TestCollection.create();
    store = collection.store;
  });
  tearDown(() => collection.dispose());

  /// A specimen with a distinct value in every field.
  Specimen fullSpecimen(SpecimenType type) => Specimen(
    type: type,
    values: {
      for (final field in SpecimenField.values)
        field: switch (field) {
          SpecimenField.period => '14',
          _ => 'test ${field.name}',
        },
    },
  );

  group('Specimen storage', () {
    for (final type in SpecimenType.values) {
      test('saves and reloads every field of a ${type.code}', () {
        final specimen = fullSpecimen(type);
        final specNum = store.specimens.save(specimen);
        final loaded = store.specimens.find(specNum)!;
        expect(loaded.type, type);
        expect(loaded.values, specimen.values);
      });
    }

    test('updates a specimen in place', () {
      final original = store.specimens.find(1)!;
      store.specimens.save(
        original.withValue(SpecimenField.placement, 'Drawer 4'),
      );
      expect(store.specimens.allSpecNums(), [1, 2, 5]);
      expect(store.specimens.find(1)![SpecimenField.placement], 'Drawer 4');
    });

    test('changing the type keeps values the new type does not show', () {
      final specNum = store.specimens.save(fullSpecimen(SpecimenType.fossil));
      final changed = store.specimens
          .find(specNum)!
          .withType(SpecimenType.mineral);
      store.specimens.save(changed);
      final loaded = store.specimens.find(specNum)!;
      expect(loaded.type, SpecimenType.mineral);
      expect(loaded[SpecimenField.genus], 'test genus');
    });

    test('deletes a specimen with its details and photo links', () {
      final specNum = store.specimens.save(fullSpecimen(SpecimenType.fossil));
      store.photos.link(specNum, ['x.jpg']);
      store.specimens.delete(specNum);
      expect(store.specimens.find(specNum), isNull);
      for (final table in [
        'specimen_geology',
        'fossil_details',
        'specimen_photos',
      ]) {
        expect(store.database.raw.select('SELECT * FROM $table'), isEmpty);
      }
      expect(store.specimens.list(search: 'genus'), isEmpty);
    });
  });

  group('Sequence number', () {
    Specimen named(String specId) => Specimen(
      type: SpecimenType.rock,
      values: {SpecimenField.specId: specId, SpecimenField.name: 'Basalt'},
    );

    test('goes up by one with each specimen added', () {
      expect(store.specimens.nextSequenceNumber(), 6);
      expect(store.specimens.save(named('X')), 6);
      expect(store.specimens.save(named('Y')), 7);
      expect(store.specimens.nextSequenceNumber(), 8);
    });

    test('does not change when a specimen is edited', () {
      store.specimens.save(store.specimens.find(1)!);
      expect(store.specimens.nextSequenceNumber(), 6);
    });

    test('is not reused after the newest specimen is deleted', () {
      final number = store.specimens.save(named('X'));
      store.specimens.delete(number);
      expect(store.specimens.nextSequenceNumber(), number + 1);
    });

    test('is not used up when saving fails', () {
      expect(
        () => store.database.transaction(() {
          store.specimens.save(named('X'));
          throw StateError('stop');
        }),
        throwsStateError,
      );
      expect(store.specimens.nextSequenceNumber(), 6);
    });
  });

  group('Unique specimen number', () {
    test('is enforced across all types, ignoring case', () {
      final rock = Specimen(
        type: SpecimenType.rock,
        values: const {
          SpecimenField.specId: ' a-1 ',
          SpecimenField.name: 'Basalt',
        },
      );
      expect(
        () => store.specimens.save(rock),
        throwsA(isA<DuplicateSpecimenNumberException>()),
      );
    });

    test('allows a specimen to keep its own number', () {
      expect(store.specimens.isSpecIdTaken('A-1'), isTrue);
      expect(store.specimens.isSpecIdTaken('A-1', exceptSpecNum: 1), isFalse);
    });

    test('finds by exact number first, then by prefix', () {
      expect(store.specimens.findSpecNum('a-2'), 2);
      expect(store.specimens.findSpecNum('b'), 5);
      expect(store.specimens.findSpecNum('%'), isNull);
      expect(store.specimens.findSpecNum(''), isNull);
    });
  });

  group('Collection table', () {
    List<int> ids(List<CollectionRow> rows) => [
      for (final row in rows) row.specNum,
    ];

    test('sorts by every column in both directions', () {
      for (final column in CollectionColumn.values) {
        for (final ascending in [true, false]) {
          expect(
            store.specimens.list(sortBy: column, ascending: ascending),
            hasLength(3),
            reason: column.name,
          );
        }
      }
    });

    test('sorts amounts as numbers', () {
      expect(ids(store.specimens.list(sortBy: CollectionColumn.cost)), [
        1,
        2,
        5,
      ]);
      expect(
        ids(
          store.specimens.list(sortBy: CollectionColumn.cost, ascending: false),
        ),
        [5, 2, 1],
      );
    });

    test('puts blanks last in both directions', () {
      expect(
        ids(store.specimens.list(sortBy: CollectionColumn.nation)).last,
        5,
      );
      expect(
        ids(
          store.specimens.list(
            sortBy: CollectionColumn.nation,
            ascending: false,
          ),
        ).last,
        5,
      );
    });

    test('filters by type and flag', () {
      final rock = store.specimens.save(
        Specimen(
          type: SpecimenType.rock,
          values: const {
            SpecimenField.specId: 'R',
            SpecimenField.name: 'Basalt',
          },
        ),
      );
      expect(ids(store.specimens.list(type: SpecimenType.rock)), [rock]);
      expect(ids(store.specimens.list(flaggedOnly: true)), [2]);
    });

    test('sets and clears flags', () {
      store.specimens.setFlag([1, 5], flagged: true);
      expect(ids(store.specimens.list(flaggedOnly: true)), [1, 2, 5]);
      store.specimens.setFlag([1, 2, 5], flagged: false);
      expect(store.specimens.list(flaggedOnly: true), isEmpty);
    });
  });

  group('Full-text search', () {
    test('matches all words, by prefix, in any field', () {
      expect(store.specimens.list(search: 'calc mary').single.specNum, 1);
      expect(store.specimens.list(search: 'spring').single.specNum, 1);
      expect(store.specimens.list(search: 'calcite'), hasLength(2));
      expect(store.specimens.list(search: 'calcite nowhere'), isEmpty);
    });

    test('finds specimen numbers containing punctuation', () {
      expect(store.specimens.list(search: 'B-10').single.specNum, 5);
    });

    test('follows edits, including rock and fossil details', () {
      final specimen = store.specimens.find(1)!;
      store.specimens.save(
        specimen.withValues(const {
          SpecimenField.formation: 'Morrison',
          SpecimenField.period: '10',
          SpecimenField.city: 'Elsewhere',
        }),
      );
      expect(
        store.specimens.list(search: 'morrison jurassic elsewhere'),
        hasLength(1),
      );
      expect(store.specimens.list(search: 'testville'), isEmpty);
    });

    test('treats query syntax as plain text', () {
      for (final text in ['"', 'a"b', 'NOT', '(x', 'a* OR', '-', 'SpecId:1']) {
        expect(
          () => store.specimens.list(search: text),
          returnsNormally,
          reason: text,
        );
      }
      expect(toFullTextQuery('  - '), isNull);
    });
  });

  group('Autocomplete', () {
    Specimen context(
      SpecimenType type, [
      Map<SpecimenField, String> values = const {},
    ]) => Specimen(type: type, values: values);
    final mineral = context(SpecimenType.mineral);

    test('mineral names start with matches at the beginning', () {
      expect(store.lookups.suggest(SpecimenField.name, 'CALC', mineral), [
        'Calcite',
        'Metacalciouranoite',
      ]);
      expect(store.lookups.suggest(SpecimenField.name, 'sphe', mineral), [
        'Sphene',
      ]);
    });

    test('associated minerals use the mineral table', () {
      expect(
        store.lookups.suggest(SpecimenField.associations, 'qua', mineral),
        ['Quartz'],
      );
    });

    test('varieties belong to the chosen mineral', () {
      final calcite = mineral.withValue(SpecimenField.name, 'Calcite');
      expect(store.lookups.suggest(SpecimenField.variety, '', calcite), [
        'Dogtooth',
        'Iceland spar',
      ]);
    });

    test('rock names use the rock table', () {
      expect(
        store.lookups.suggest(
          SpecimenField.name,
          '',
          context(SpecimenType.rock),
        ),
        ['Basalt', 'Marble'],
      );
      expect(
        store.lookups.suggest(
          SpecimenField.rock,
          'mar',
          context(SpecimenType.fossil),
        ),
        ['Marble'],
      );
    });

    test('fossil genus, species and formation learn from entries', () {
      store.specimens.save(
        Specimen(
          type: SpecimenType.fossil,
          values: const {
            SpecimenField.specId: 'F1',
            SpecimenField.genus: 'Phacops',
            SpecimenField.species: 'rana',
            SpecimenField.formation: 'Silica Shale',
          },
        ),
      );
      final fossil = context(SpecimenType.fossil);
      List<String> suggest(SpecimenField field, String query, Specimen c) =>
          store.lookups.suggest(field, query, c);
      expect(suggest(SpecimenField.genus, 'pha', fossil), ['Phacops']);
      expect(
        suggest(
          SpecimenField.species,
          '',
          fossil.withValue(SpecimenField.genus, 'Phacops'),
        ),
        ['rana'],
      );
      expect(
        suggest(
          SpecimenField.species,
          '',
          fossil.withValue(SpecimenField.genus, 'Olenellus'),
        ),
        isEmpty,
      );
      expect(suggest(SpecimenField.formation, 'sil', fossil), ['Silica Shale']);
      expect(suggest(SpecimenField.name, 'bra', fossil), ['Brachiopod']);
    });

    test('nations accept abbreviations', () {
      expect(store.lookups.suggest(SpecimenField.nation, 'USA', mineral), [
        'United States',
      ]);
      expect(store.lookups.suggest(SpecimenField.nation, 'united', mineral), [
        'United Kingdom',
        'United States',
      ]);
    });

    test('states, cities, counties and places are only from the nation', () {
      final canada = mineral.withValue(SpecimenField.nation, 'Canada');
      expect(store.lookups.suggest(SpecimenField.state, 'm', canada), [
        'Manitoba',
      ]);
      expect(store.lookups.suggest(SpecimenField.city, 't', canada), [
        'Tremble',
      ]);
      expect(store.lookups.suggest(SpecimenField.county, '', canada), [
        'Gamma',
      ]);
      expect(store.lookups.suggest(SpecimenField.place, 't', canada), [
        'Thin Mine',
      ]);
    });

    test('places in the chosen state come first', () {
      final maryland = mineral.withValues(const {
        SpecimenField.nation: 'United States',
        SpecimenField.state: 'Maryland',
      });
      expect(store.lookups.suggest(SpecimenField.place, 't', maryland), [
        'Test Quarry',
        'Tall Mine',
      ]);
    });

    test('treats wildcards as plain text', () {
      expect(store.lookups.suggest(SpecimenField.name, '%', mineral), isEmpty);
    });
  });

  group('Dropdown values', () {
    test('come from config_data in order, without size or placeholder', () {
      expect(store.lookups.configValues('SizeClass'), [
        'Thumbnail',
        'Miniature',
        'Cabinet',
      ]);
      expect(store.lookups.configValues('AcquiredBy'), [
        'Self Collected',
        'Purchase',
      ]);
    });

    test('periods come from geologic_time', () {
      expect(store.lookups.geologicTimes().map((t) => t.name), [
        'Phanerozoic',
        'Jurassic',
        'Devonian',
      ]);
    });

    test('the collection owner is remembered', () {
      expect(store.lookups.collectionTitle, 'My Collection');
      store.lookups.setCollectionOwner('Pat');
      expect(store.lookups.collectionTitle, 'Collection of Pat');
    });
  });

  group('New places', () {
    Specimen at(Map<SpecimenField, String> values) =>
        Specimen(type: SpecimenType.mineral, values: values);

    test('are added with nation, state, city and county', () {
      final specimen = at(const {
        SpecimenField.nation: 'Canada',
        SpecimenField.state: 'Manitoba',
        SpecimenField.city: 'Newtown',
        SpecimenField.county: 'Delta',
        SpecimenField.place: 'New Pit',
      });
      expect(store.locations.addPlaceIfNew(specimen), isTrue);
      final row = store.database.raw
          .select("SELECT * FROM location WHERE Mine = 'New Pit'")
          .single;
      expect(
        [row['Nation'], row['State'], row['City'], row['County']],
        ['Canada', 'Manitoba', 'Newtown', 'Delta'],
      );
      expect(store.locations.addPlaceIfNew(specimen), isFalse);
    });

    test('are not added when a known place already covers the entry', () {
      expect(
        store.locations.addPlaceIfNew(
          at(const {
            SpecimenField.nation: 'united states',
            SpecimenField.place: 'test quarry',
          }),
        ),
        isFalse,
      );
      expect(
        store.locations.addPlaceIfNew(
          at(const {SpecimenField.nation: 'Canada'}),
        ),
        isFalse,
      );
    });

    test('nations and states can be added', () {
      expect(store.locations.nationExists('Atlantis'), isFalse);
      store.locations
        ..addNation('Atlantis')
        ..addState('Atlantis', 'North');
      expect(store.locations.nationExists('atlantis'), isTrue);
      expect(store.locations.stateExists('Atlantis', 'north'), isTrue);
      expect(store.locations.stateExists('Canada', 'North'), isFalse);
    });

    test('a known place supplies its state, city and county', () {
      expect(store.locations.localityOf('Thin Mine'), {
        SpecimenField.nation: 'Canada',
        SpecimenField.state: 'Quebec',
        SpecimenField.city: 'Tremble',
        SpecimenField.county: 'Gamma',
      });
      expect(store.locations.localityOf('Unknown Mine'), isNull);
    });
  });

  group('Mineral table', () {
    test('sorts by every column', () {
      for (final field in [null, ...MineralField.values]) {
        expect(store.minerals.list(sortBy: field), hasLength(8));
      }
      expect(store.minerals.list().first[MineralField.name], 'Basalt');
      expect(store.minerals.list(sortBy: null, ascending: false).first.id, 12);
    });

    test('adds, edits, searches and deletes', () {
      final id = store.minerals.save(
        const Mineral(
          values: {
            MineralField.name: 'Testite',
            MineralField.group: 'Imaginary',
          },
        ),
      );
      expect(store.minerals.list(search: 'imag').single.id, id);
      expect(store.minerals.isNameTaken('TESTITE'), isTrue);
      store.minerals.save(
        Mineral(
          id: id,
          values: const {
            MineralField.name: 'Retestite',
            MineralField.verified: '1',
          },
        ),
      );
      expect(store.minerals.list(search: 'testite'), isEmpty);
      expect(store.minerals.list(search: 'retest').single.verified, isTrue);
      store.minerals.delete(id);
      expect(store.minerals.list(search: 'retest'), isEmpty);
    });

    test('search lists names that start with the text first', () {
      store.minerals.save(
        const Mineral(
          values: {
            MineralField.name: 'Actinolite',
            MineralField.composition: 'Calcium silicate',
          },
        ),
      );
      expect(
        store.minerals
            .list(search: 'calci')
            .map((mineral) => mineral[MineralField.name]),
        ['Calcite', 'Actinolite'],
      );
    });

    test('counts the specimens that use a name', () {
      expect(store.minerals.specimenCount('Calcite'), 2);
    });
  });

  group('Photo links', () {
    test('are added in order without repeats, and removed', () {
      store.photos
        ..link(1, ['b.jpg', 'a.jpg'])
        ..link(1, ['b.jpg', 'c.jpg']);
      final photos = store.photos.forSpecimen(1);
      expect(photos.map((photo) => photo.path), ['b.jpg', 'a.jpg', 'c.jpg']);
      store.photos.unlink(photos.first.id);
      expect(store.photos.forSpecimen(1), hasLength(2));
      expect(store.photos.forSpecimen(2), isEmpty);
    });
  });

  group('Settings', () {
    test('remember the last database and survive damage', () {
      final settings = SettingsStore('${collection.folder.path}/settings');
      expect(settings.lastDatabase, isNull);
      settings.lastDatabase = r'C:\x\é.db';
      expect(
        SettingsStore('${collection.folder.path}/settings').lastDatabase,
        r'C:\x\é.db',
      );
    });
  });
}
