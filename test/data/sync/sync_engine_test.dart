import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_collection/src/data/collection_store.dart';
import 'package:my_collection/src/data/sync/sync_engine.dart';
import 'package:my_collection/src/data/sync/sync_repository.dart';
import 'package:my_collection/src/data/sync/sync_server.dart';
import 'package:my_collection/src/domain/configuration.dart';
import 'package:my_collection/src/domain/label_design.dart';
import 'package:my_collection/src/domain/mineral.dart';
import 'package:my_collection/src/domain/specimen.dart';
import 'package:my_collection/src/domain/specimen_field.dart';
import 'package:my_collection/src/domain/specimen_type.dart';

import '../../support/legacy_fixture.dart';
import '../../support/sync_fixture.dart';

/// More, for a thorough check: flutter test --dart-define=SEEDS=100 test/data/sync
const seeds = int.fromEnvironment('SEEDS', defaultValue: 6);

void main() {
  late LocalService? service;
  setUpAll(() async => service = await LocalService.start());
  tearDownAll(() => service?.stop());

  late TestCollection collection;
  late CollectionStore pc;
  late MemorySyncServer server;
  final others = <CollectionStore>[];

  setUp(() {
    collection = TestCollection.create();
    pc = collection.store..sync.setUp(testCollectionId);
    server = MemorySyncServer();
  });
  tearDown(() {
    for (final store in others) {
      store.close();
    }
    others.clear();
    collection.dispose();
  });

  CollectionStore newDevice([String name = 'phone']) {
    final store = receivingStore(collection.folder, name);
    others.add(store);
    return store;
  }

  Specimen specimen(String name, [String? specId]) => Specimen(
    type: SpecimenType.mineral,
    values: {SpecimenField.name: name, SpecimenField.specId: ?specId},
  );

  int add(CollectionStore store, String name, [String? specId]) =>
      store.specimens.save(
        specimen(name, specId ?? '${store.specimens.nextSequenceNumber()}'),
      );

  void change(
    CollectionStore store,
    int specNum,
    Map<SpecimenField, String> values,
  ) => store.specimens.save(store.specimens.find(specNum)!.withValues(values));

  String valueOf(CollectionStore store, int specNum, SpecimenField field) =>
      store.specimens.find(specNum)![field];

  void expectSame(List<CollectionStore> stores) {
    for (final store in stores) {
      store.checkSyncRecords();
      expect(store.sync.pending, 0);
      expect(store.snapshot(), stores.first.snapshot());
    }
  }

  /// Two devices with the same collection.
  Future<CollectionStore> pairPhone() async {
    await pc.syncWith(server);
    final phone = newDevice();
    await phone.syncWith(server);
    expectSame([pc, phone]);
    return phone;
  }

  group('Sync', () {
    test('a new device gets the whole collection', () async {
      final fossil = pc.specimens.save(
        Specimen(
          type: SpecimenType.fossil,
          flagged: true,
          values: const {
            SpecimenField.specId: 'F-1',
            SpecimenField.genus: 'Mucrospirifer',
            SpecimenField.rock: 'Shale',
            SpecimenField.period: '14',
            SpecimenField.notes: 'Línea 1\nline "2"',
          },
        ),
      );
      pc.photos.link(fossil, [r'C:\photos\b.jpg', r'C:\photos\a.jpg']);
      pc.lookups.setCollectionOwner('Test');
      final phone = await pairPhone();
      expect(phone.specimens.allSpecNums(), pc.specimens.allSpecNums());
      expect(phone.specimens.find(fossil), pc.specimens.find(fossil));
      expect(phone.photos.forSpecimen(fossil).map((photo) => photo.path), [
        r'C:\photos\b.jpg',
        r'C:\photos\a.jpg',
      ]);
      expect(phone.minerals.list(), pc.minerals.list().map(_sameMineral));
      expect(phone.lookups.collectionTitle, 'Collection of Test');
      expect(phone.specimens.list(search: 'mucro'), hasLength(1));
    });

    test('nothing is noted or sent until sync is set up', () async {
      pc.sync.remove();
      add(pc, 'Quartz');
      expect(pc.sync.pending, 0);
      expect(pc.sync.isSetUp, isFalse);
      expect(
        pc.database.raw.select('SELECT count(*) AS n FROM sync_record').single,
        {'n': 0},
      );
    });

    test('additions, changes and deletions go both ways', () async {
      final phone = await pairPhone();
      final added = add(phone, 'Fluorite');
      change(phone, 1, {SpecimenField.color: 'green'});
      phone.specimens.delete(2);
      pc.specimens.setFlag([5], flagged: true);
      pc.minerals.save(Mineral(values: const {MineralField.name: 'Newite'}));
      pc.locations.addNation('Atlantis');
      await phone.syncWith(server);
      await pc.syncWith(server);
      await phone.syncWith(server);
      expectSame([pc, phone]);
      expect(pc.specimens.allSpecNums(), [1, 5, added]);
      expect(valueOf(pc, 1, SpecimenField.color), 'green');
      expect(phone.specimens.find(5)!.flagged, isTrue);
      expect(phone.minerals.isNameTaken('Newite'), isTrue);
      expect(phone.locations.nationExists('Atlantis'), isTrue);
      expect(pc.sync.issueCount + phone.sync.issueCount, 0);
    });

    test(
      'settings and label designs are synced, print settings are not',
      () async {
        final phone = await pairPhone();
        final configuration = pc.configuration.current;
        pc.configuration.save(
          Configuration(
            labels: {SpecimenField.c9: 'Drawer'},
            hidden: {SpecimenField.chemTest},
            lists: {
              for (final field in Configuration.listFields)
                field: configuration.listOf(field),
              SpecimenField.color: ['red', 'blue'],
            },
          ),
        );
        pc.labels
          ..saveDesign(LabelDesign.standard.copyWith(name: 'Mine', color: 255))
          ..settings = pc.labels.settings.copyWith(design: 'Mine');
        await pc.syncWith(server);
        await phone.syncWith(server);
        expectSame([pc, phone]);
        final received = CollectionStore(phone.database);
        expect(
          received.configuration.current.labelOf(SpecimenField.c9),
          'Drawer',
        );
        expect(
          received.configuration.current.isShown(SpecimenField.chemTest),
          isFalse,
        );
        expect(received.configuration.current.listOf(SpecimenField.color), [
          'red',
          'blue',
        ]);
        expect(received.labels.designs().single.color, 255);
        expect(received.labels.settings.design, isEmpty);

        phone.labels.deleteDesign('mine');
        await phone.syncWith(server);
        await pc.syncWith(server);
        expect(pc.labels.designs().single, LabelDesign.standard);
      },
    );

    test('saving without a change sends nothing', () async {
      // The first time completes lists that the original app left unfinished.
      pc.configuration.save(pc.configuration.current);
      final phone = await pairPhone();
      change(phone, 1, const {});
      phone.configuration.save(phone.configuration.current);
      expect(phone.sync.pending, greaterThan(0));
      expect((await phone.syncWith(server)).sent, 0);
      expect(phone.sync.pending, 0);
    });
  });

  group('Sync conflicts', () {
    test('changes to different fields are both kept', () async {
      final phone = await pairPhone();
      change(pc, 1, {SpecimenField.color: 'white'});
      change(phone, 1, {SpecimenField.city: 'Elsewhere'});
      await pc.syncWith(server);
      await phone.syncWith(server);
      await pc.syncWith(server);
      expectSame([pc, phone]);
      expect(valueOf(pc, 1, SpecimenField.color), 'white');
      expect(valueOf(pc, 1, SpecimenField.city), 'Elsewhere');
      expect(phone.sync.issueCount, 0);
    });

    test('of two values for a field the user chooses', () async {
      final phone = await pairPhone();
      change(pc, 1, {SpecimenField.color: 'white', SpecimenField.cost: '1'});
      change(phone, 1, {SpecimenField.color: 'pink', SpecimenField.cost: '2'});
      await pc.syncWith(server);
      await phone.syncWith(server);
      expect(valueOf(phone, 1, SpecimenField.color), 'white');
      final issues = phone.sync.issues(phone.configuration.current);
      expect(issues, hasLength(2));
      final color = issues.firstWhere((issue) => issue.field == 'Color');
      expect(color.type, SyncIssueType.field);
      expect(color.title, 'A-1 – Calcite');
      expect((color.mine, color.theirs), ('pink', 'white'));

      phone.sync.settle(color.id, useMine: true);
      phone.sync.settle(issues.firstWhere((i) => i.id != color.id).id);
      expect(phone.sync.issueCount, 0);
      await phone.syncWith(server);
      await pc.syncWith(server);
      expectSame([pc, phone]);
      expect(valueOf(pc, 1, SpecimenField.color), 'pink');
      expect(valueOf(pc, 1, SpecimenField.cost), '1');
    });

    test('photo links from both devices are kept', () async {
      final phone = await pairPhone();
      pc.photos.link(1, ['a.jpg']);
      phone.photos.link(1, ['b.jpg']);
      await pc.syncWith(server);
      await phone.syncWith(server);
      await pc.syncWith(server);
      expectSame([pc, phone]);
      expect(pc.photos.forSpecimen(1), hasLength(2));
    });

    test(
      'a specimen deleted on one device and changed on another is kept',
      () async {
        final phone = await pairPhone();
        pc.specimens.delete(1);
        change(phone, 1, {SpecimenField.color: 'pink'});
        await pc.syncWith(server);
        await phone.syncWith(server);
        await pc.syncWith(server);
        expectSame([pc, phone]);
        expect(valueOf(pc, 1, SpecimenField.color), 'pink');
        final issue = phone.sync.issues(phone.configuration.current).single;
        expect(issue.type, SyncIssueType.keptDeletedElsewhere);
        phone.sync.settle(issue.id, useMine: true);
        await phone.syncWith(server);
        await pc.syncWith(server);
        expect(pc.specimens.find(1), isNull);

        phone.specimens.delete(2);
        change(pc, 2, {SpecimenField.color: 'gray'});
        await pc.syncWith(server);
        await phone.syncWith(server);
        expectSame([pc, phone]);
        expect(valueOf(phone, 2, SpecimenField.color), 'gray');
        expect(
          phone.sync.issues(phone.configuration.current).single.type,
          SyncIssueType.restored,
        );
      },
    );

    test('specimens added offline get different numbers', () async {
      final phone = await pairPhone();
      expect(add(pc, 'Pyrite'), 6);
      expect(add(phone, 'Galena'), 6);
      expect(add(phone, 'Barite', 'Mine-7'), 7);
      expect(phone.sync.isProvisional(6), isTrue);
      await pc.syncWith(server);
      expect(pc.sync.isProvisional(6), isFalse);
      final outcome = await phone.syncWith(server);
      expect(outcome.renumbered, {6: 8});
      await pc.syncWith(server);
      expectSame([pc, phone]);
      expect(valueOf(pc, 6, SpecimenField.name), 'Pyrite');
      expect(valueOf(pc, 7, SpecimenField.name), 'Barite');
      expect(valueOf(pc, 7, SpecimenField.specId), 'Mine-7');
      expect(valueOf(pc, 8, SpecimenField.name), 'Galena');
      expect(valueOf(pc, 8, SpecimenField.specId), '8');
      expect(phone.sync.isProvisional(8), isFalse);
      expect(add(pc, 'Next'), 9);
      final issue = phone.sync.issues(phone.configuration.current).single;
      expect(issue.type, SyncIssueType.renumbered);
      expect((issue.mine, issue.theirs), ('6', '8'));
    });

    test('a number is not used again after its specimen was deleted', () async {
      final phone = await pairPhone();
      final number = add(pc, 'Pyrite');
      await pc.syncWith(server);
      pc.specimens.delete(number);
      await pc.syncWith(server);
      await phone.syncWith(server);
      expect(phone.specimens.nextSequenceNumber(), number + 1);
    });

    test('the same specimen number typed twice is told apart', () async {
      final phone = await pairPhone();
      add(pc, 'Pyrite', 'X-1');
      add(phone, 'Galena', 'x-1');
      await pc.syncWith(server);
      await phone.syncWith(server);
      await pc.syncWith(server);
      expectSame([pc, phone]);
      final issues = phone.sync.issues(phone.configuration.current);
      final renamed = issues.firstWhere(
        (issue) => issue.type == SyncIssueType.renamed,
      );
      expect((renamed.mine, renamed.theirs), ('x-1', 'x-1-2'));
      expect(pc.specimens.findSpecNum('x-1-2'), isNotNull);
    });

    test('specimen numbers can be exchanged', () async {
      final phone = await pairPhone();
      change(pc, 1, {SpecimenField.specId: 'temporary'});
      change(pc, 2, {SpecimenField.specId: 'A-1'});
      change(pc, 1, {SpecimenField.specId: 'A-2'});
      await pc.syncWith(server);
      await phone.syncWith(server);
      expectSame([pc, phone]);
      expect(valueOf(phone, 1, SpecimenField.specId), 'A-2');
      expect(phone.sync.issueCount, 0);
    });

    test('a mineral received does not take the place of one deleted', () async {
      final phone = await pairPhone();
      final last = phone.minerals.list(sortBy: null).last;
      phone.minerals.delete(last.id!);
      pc.minerals.save(Mineral(values: const {MineralField.name: 'Newite'}));
      await pc.syncWith(server);
      await phone.syncWith(server);
      await pc.syncWith(server);
      expectSame([pc, phone]);
      expect(pc.minerals.isNameTaken('Newite'), isTrue);
      expect(pc.minerals.isNameTaken(last[MineralField.name]), isFalse);
    });
  });

  group('Sync with failures', () {
    test('changes wait while there is no connection', () async {
      final phone = await pairPhone();
      server.failure = const SyncException(SyncProblem.offline, 'offline');
      add(phone, 'Galena');
      await expectLater(phone.syncWith(server), throwsA(isA<SyncException>()));
      expect(phone.sync.pending, 1);
      expect(phone.sync.pendingSince, isNotNull);
      server.failure = null;
      await phone.syncWith(server);
      expect(phone.sync.pending, 0);
      expect(phone.sync.pendingSince, isNull);
    });

    test('nothing is changed during an edit', () async {
      final phone = await pairPhone();
      change(pc, 1, {SpecimenField.color: 'white'});
      await pc.syncWith(server);
      final before = phone.snapshot();
      await expectLater(
        SyncEngine(phone.database, server, canApply: () => false).run(),
        throwsA(
          isA<SyncException>().having(
            (e) => e.problem,
            'problem',
            SyncProblem.postponed,
          ),
        ),
      );
      expect(phone.snapshot(), before);
    });

    test('records of a newer version of the app are refused', () async {
      final phone = await pairPhone();
      await server.push([
        (
          id: 'z', kind: 'meteorite', base: 0, deleted: false, //
          number: null, code: null, data: '{}',
        ),
      ]);
      await expectLater(
        phone.syncWith(server),
        throwsA(
          isA<SyncException>().having(
            (e) => e.problem,
            'problem',
            SyncProblem.outdated,
          ),
        ),
      );
    });

    for (final kind in ['memory', 'service']) {
      for (var seed = 1; seed <= seeds; seed++) {
        test('random changes on four devices end the same ($kind, $seed)', () async {
          final SyncServer real;
          if (kind == 'service') {
            final running = service;
            if (running == null) {
              markTestSkipped('Node is not installed');
              return;
            }
            // Each seed is another collection for the devices, but the service
            // holds one: start afresh.
            final own = (await LocalService.start())!;
            addTearDown(own.stop);
            final paired = await HttpSyncServer.pair(
              own.address,
              code: await own.code(),
              deviceName: 'Test',
            );
            real = HttpSyncServer(own.address, paired.key);
            addTearDown(real.close);
            await real.start();
          } else {
            real = server;
          }
          final random = Random(seed);
          final flaky = UnreliableServer(real, random, rate: 0);
          await pc.syncWith(flaky);
          final stores = [pc, newDevice('b'), newDevice('c'), newDevice('d')];
          for (final store in stores.skip(1)) {
            await store.syncWith(flaky);
          }
          flaky.rate = 0.15;
          final written = <String>{};

          for (var step = 0; step < 220; step++) {
            final store = stores[random.nextInt(stores.length)];
            if (random.nextInt(4) == 0) {
              try {
                await store.syncWith(flaky);
              } on SyncException catch (error) {
                expect(error.problem, SyncProblem.offline);
              }
              continue;
            }
            _randomChange(store, random, 'v$seed-$step', written);
          }

          flaky.rate = 0;
          for (var round = 0; round < 3; round++) {
            for (final store in stores) {
              await store.syncWith(flaky);
            }
          }
          expectSame(stores);
          // Every value written reached the service or was put to the user.
          final told = [
            for (final store in stores)
              for (final issue in store.sync.issues(
                store.configuration.current,
              ))
                issue.mine,
          ].join('\n');
          final sent = flaky.accepted.join('\n');
          for (final value in written) {
            expect(
              sent.contains('"$value"') || told.contains(value),
              isTrue,
              reason: '$value was lost',
            );
          }
        }, timeout: const Timeout(Duration(minutes: 2)));
      }
    }
  });

  group('Sync service address', () {
    test('is completed, and must be encrypted unless local', () {
      expect(
        '${parseServerAddress(' sync.example.workers.dev/ ')}',
        'https://sync.example.workers.dev',
      );
      expect(
        '${parseServerAddress('http://127.0.0.1:8787')}',
        'http://127.0.0.1:8787',
      );
      for (final wrong in ['', 'word', 'http://example.com', 'ftp://a.b']) {
        expect(() => parseServerAddress(wrong), throwsFormatException);
      }
    });

    test('works with the real service', () async {
      final running = service;
      if (running == null) {
        markTestSkipped('Node is not installed');
        return;
      }
      Future<Pairing> pair(String code) =>
          HttpSyncServer.pair(running.address, code: code, deviceName: 'PC');
      await expectLater(pair('wrong'), throwsA(isA<SyncException>()));
      final first = await pair(await running.code());
      expect(first.empty, isTrue);
      final server = HttpSyncServer(running.address, first.key);
      addTearDown(server.close);
      final second = await pair(await server.createCode());
      expect(second.collection, first.collection);
      final devices = await server.devices();
      expect(devices, hasLength(2));
      await server.cancelDevice(devices.firstWhere((d) => !d.current).id);
      await expectLater(
        HttpSyncServer(running.address, second.key).changes(0),
        throwsA(
          isA<SyncException>().having(
            (e) => e.problem,
            'problem',
            SyncProblem.unpaired,
          ),
        ),
      );
    });
  });
}

/// Minerals compare by identity; their values are what matters.
Matcher _sameMineral(Mineral mineral) => isA<Mineral>().having(
  (other) =>
      jsonEncode([for (final field in MineralField.values) other[field]]),
  'values',
  jsonEncode([for (final field in MineralField.values) mineral[field]]),
);

/// Changes something at random. Values of specimens that stay are noted.
void _randomChange(
  CollectionStore store,
  Random random,
  String value,
  Set<String> written,
) {
  final numbers = store.specimens.allSpecNums();
  T pick<T>(List<T> list) => list[random.nextInt(list.length)];
  switch (random.nextInt(12)) {
    case 0 || 1:
      store.specimens.save(
        Specimen(
          type: pick(SpecimenType.values),
          values: {
            SpecimenField.specId: random.nextBool()
                ? '${store.specimens.nextSequenceNumber()}'
                : value,
            SpecimenField.name: value,
          },
        ),
      );
    case 2 when numbers.length > 2:
      final number = pick(numbers);
      written.removeAll(store.specimens.find(number)!.values.values);
      store.specimens.delete(number);
    case 3:
      final minerals = store.minerals.list();
      if (random.nextBool() || minerals.isEmpty) {
        store.minerals.save(Mineral(values: {MineralField.name: value}));
      } else {
        store.minerals.delete(pick(minerals).id!);
      }
    case 4 when numbers.isNotEmpty:
      store.photos.link(pick(numbers), ['$value.jpg']);
    case 5 when numbers.isNotEmpty:
      // Few different ones, so that devices choose the same.
      final specId = 'S-${random.nextInt(12)}';
      final number = pick(numbers);
      if (!store.specimens.isSpecIdTaken(specId, exceptSpecNum: number)) {
        store.specimens.save(
          store.specimens.find(number)!.withValue(SpecimenField.specId, specId),
        );
      }
    case 6:
      store.labels.saveDesign(
        LabelDesign.standard.copyWith(
          name: 'Design ${random.nextInt(3)}',
          color: random.nextInt(0xFFFFFF),
        ),
      );
    default:
      if (numbers.isEmpty) return;
      final number = pick(numbers);
      final field = pick(const [
        SpecimenField.color,
        SpecimenField.city,
        SpecimenField.notes,
        SpecimenField.formation,
        SpecimenField.genus,
      ]);
      final before = store.specimens.find(number)!;
      store.specimens.save(before.withValue(field, value));
      // One value is followed here, not those overwritten on the same device
      // before they were sent.
      written
        ..remove(before[field])
        ..add(value);
  }
}
