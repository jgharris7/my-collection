import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_collection/src/data/app_database.dart';
import 'package:my_collection/src/data/collection_store.dart';
import 'package:my_collection/src/data/companion_files.dart';
import 'package:my_collection/src/data/settings_store.dart';
import 'package:my_collection/src/data/sync/sync_server.dart';
import 'package:my_collection/src/domain/specimen_field.dart';
import 'package:my_collection/src/ui/app.dart';
import 'package:my_collection/src/ui/companion/companion_app.dart';
import 'package:path/path.dart' as p;

import '../support/app_harness.dart';
import '../support/legacy_fixture.dart';
import '../support/sync_fixture.dart';

/// The widget tests of sync: the windows and phone pages with the real sync,
/// and a service in memory.
void main() {
  late TestCollection collection;
  late SettingsStore settings;
  late MemorySyncServer server;
  late CompanionFiles files;
  String? newFile;

  setUp(() {
    collection = TestCollection.create();
    settings = SettingsStore(p.join(collection.folder.path, 'settings'));
    files = CompanionFiles(p.join(collection.folder.path, 'phone'));
    server = MemorySyncServer();
    newFile = null;
  });
  tearDown(() => collection.dispose());

  Future<Pairing> pair(
    Uri address, {
    required String code,
    required String deviceName,
  }) async {
    if (code != 'GOOD') {
      throw const SyncException(SyncProblem.other, 'This code is wrong.');
    }
    return (key: 'secret', collection: testCollectionId, empty: server.isEmpty);
  }

  /// Lets the sync that runs by itself happen.
  Future<void> wait(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }

  Future<void> pumpDesktop(WidgetTester tester, [String? database]) async {
    tester.view
      ..physicalSize = const Size(1600, 1300)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MyCollectionApp(
        settings: settings,
        databasePath: database ?? collection.databasePath,
        newFilePicker: (_) async => newFile,
        serverFactory: (_, _) => server,
        pair: pair,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openSyncWindow(WidgetTester tester) async {
    await press(tester, 'Settings');
    await press(tester, 'Sync and backups…');
  }

  Future<void> connect(WidgetTester tester, {String code = 'GOOD'}) async {
    await enter(tester, 'Address of the sync service', 'sync.example.dev');
    await enter(tester, 'Pairing code', code);
    await press(tester, 'Connect');
  }

  Future<void> upload(WidgetTester tester) async {
    await pumpDesktop(tester);
    await openSyncWindow(tester);
    await press(tester, 'Connect to my collection');
    await connect(tester);
    await press(tester, 'Upload');
    await wait(tester);
  }

  /// Another device that has everything.
  Future<CollectionStore> otherDevice() async {
    final store = receivingStore(collection.folder, 'other');
    addTearDown(store.close);
    await store.syncWith(server);
    return store;
  }

  void change(CollectionStore store, int specNum, SpecimenField f, String to) =>
      store.specimens.save(store.specimens.find(specNum)!.withValue(f, to));

  group('Sync on the desktop', () {
    testWidgets('is set up by uploading the collection', (tester) async {
      await pumpDesktop(tester);
      expect(find.textContaining('Synced'), findsNothing);
      await openSyncWindow(tester);
      await press(tester, 'Connect to my collection');
      await connect(tester, code: 'BAD');
      expect(find.text('This code is wrong.'), findsOneWidget);
      await connect(tester);
      expect(find.textContaining('with 3 specimens'), findsOneWidget);
      await press(tester, 'Upload');
      await wait(tester);
      expect(find.textContaining('Synced at'), findsWidgets);
      final other = await otherDevice();
      expect(other.specimens.allSpecNums(), [1, 2, 5]);
      // The key must not be in the collection, which is copied around.
      expect(settings.linkOf(testCollectionId)!.key, 'secret');
      await tester.pumpWidget(const SizedBox());
      expect(
        String.fromCharCodes(File(collection.databasePath).readAsBytesSync())
            .contains('secret'),
        isFalse,
      );
    });

    testWidgets('sends an edit, and shows one from elsewhere', (tester) async {
      await upload(tester);
      final other = await otherDevice();
      await press(tester, 'Close');
      await press(tester, 'Edit');
      await enter(tester, 'Specimen number', 'B-1');
      // Not during an edit: it would replace what the user sees.
      change(other, 1, SpecimenField.color, 'pink');
      await other.syncWith(server);
      await wait(tester);
      expect(fieldText(tester, 'Specimen number'), 'B-1');
      await press(tester, 'Apply');
      await wait(tester);
      await other.syncWith(server);
      expect(other.specimens.find(1)![SpecimenField.specId], 'B-1');
      expect(collection.store.specimens.find(1)![SpecimenField.color], 'pink');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('downloads into a new file, leaving the open one', (
      tester,
    ) async {
      collection.store.sync.setUp(testCollectionId);
      await collection.store.syncWith(server);
      collection.store.sync.remove();
      final mine = p.join(collection.folder.path, 'mine.db');
      await pumpDesktop(tester);
      newFile = mine;
      await press(tester, 'New');
      await press(tester, 'New mineral');
      await press(tester, 'Cancel');
      await openSyncWindow(tester);
      await press(tester, 'Connect to my collection');
      await connect(tester);
      expect(find.textContaining('is not changed'), findsOneWidget);
      await press(tester, 'Download');
      await wait(tester);
      expect(settings.lastDatabase, mine);
      expect(find.text('1 of 3'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      final received = CollectionStore(AppDatabase.open(mine));
      expect(received.specimens.allSpecNums(), [1, 2, 5]);
      expect(received.sync.isSetUp, isTrue);
      received.close();
      expect(collection.store.sync.isSetUp, isFalse);
    });

    testWidgets('a failed download leaves no file', (tester) async {
      collection.store.sync.setUp(testCollectionId);
      await collection.store.syncWith(server);
      collection.store.sync.remove();
      final mine = p.join(collection.folder.path, 'mine.db');
      newFile = mine;
      await pumpDesktop(tester);
      await openSyncWindow(tester);
      await press(tester, 'Connect to my collection');
      await connect(tester);
      server.failure = const SyncException(SyncProblem.offline, 'Offline now');
      await press(tester, 'Download');
      expect(find.text('Offline now'), findsOneWidget);
      expect(File(mine).existsSync(), isFalse);
      expect(settings.lastDatabase, isNot(mine));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('shows a conflict, and uses the chosen value', (tester) async {
      await upload(tester);
      final other = await otherDevice();
      await press(tester, 'Close');
      server.failure = const SyncException(SyncProblem.offline, 'Offline now');
      change(collection.store, 1, SpecimenField.color, 'red');
      change(other, 1, SpecimenField.color, 'pink');
      await wait(tester);
      expect(find.textContaining('No connection'), findsOneWidget);
      server.failure = null;
      await other.syncWith(server);
      await press(tester, 'No connection · 1 change to send');
      await press(tester, 'Sync now');
      expect(find.textContaining('Here: red'), findsOneWidget);
      expect(find.textContaining('used now: pink'), findsOneWidget);
      await tester.ensureVisible(find.text('Use the one from here'));
      await press(tester, 'Use the one from here');
      expect(find.textContaining('Here: red'), findsNothing);
      await wait(tester);
      await other.syncWith(server);
      expect(other.specimens.find(1)![SpecimenField.color], 'red');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('devices can be added and cancelled, sync paused and ended', (
      tester,
    ) async {
      await upload(tester);
      await press(tester, 'Add a device');
      expect(find.text('Pairing code: ABCD-2345'), findsOneWidget);
      await press(tester, 'Show devices');
      expect(find.text('PC (this device)'), findsOneWidget);
      await tester.ensureVisible(find.byTooltip('Cancel Phone'));
      await tester.tap(find.byTooltip('Cancel Phone'));
      await tester.pumpAndSettle();
      await press(tester, 'Cancel device');
      expect(find.text('Phone'), findsNothing);

      await tester.ensureVisible(find.text('Pause sync'));
      await press(tester, 'Pause sync');
      change(collection.store, 1, SpecimenField.color, 'red');
      await wait(tester);
      expect(collection.store.sync.pending, 1);
      await press(tester, 'Resume sync');
      await wait(tester);
      expect(collection.store.sync.pending, 0);

      await press(tester, 'Turn sync off…');
      await press(tester, 'Turn off');
      expect(collection.store.sync.isSetUp, isFalse);
      expect(settings.linkOf(testCollectionId), isNull);
      expect(find.text('Set up sync…'), findsOneWidget);
      expect(collection.store.specimens.allSpecNums(), hasLength(3));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a device that was cancelled is told so', (tester) async {
      await upload(tester);
      server.failure = const SyncException(SyncProblem.unpaired, 'Not paired');
      await press(tester, 'Sync now');
      expect(find.text('Not paired'), findsOneWidget);
      server.failure = null;
      await press(tester, 'Pair this device again');
      await enter(tester, 'Pairing code', 'GOOD');
      await press(tester, 'Connect');
      await wait(tester);
      expect(find.textContaining('Synced at'), findsWidgets);
      expect(collection.store.specimens.allSpecNums(), hasLength(3));
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('makes a backup when the app starts', (tester) async {
      final folder = p.join(collection.folder.path, 'backups');
      settings.backupFolder = folder;
      await pumpDesktop(tester);
      expect(Directory(folder).listSync(), hasLength(1));
      await openSyncWindow(tester);
      await press(tester, 'Back up now');
      expect(find.textContaining('Saved '), findsOneWidget);
      await press(tester, 'Stop backups');
      expect(settings.backupFolder, isNull);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('Sync on the phone', () {
    List<int>? exported;

    Future<void> pumpPhone(WidgetTester tester) async {
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        CompanionApp(
          storage: files,
          pickDatabase: () async => null,
          exportDatabase: (bytes) async => exported = bytes,
          serverFactory: (_, _) => server,
          pair: pair,
        ),
      );
      await tester.pumpAndSettle();
    }

    /// A PC that uploaded the collection, and a phone connected to it.
    Future<void> connectPhone(WidgetTester tester) async {
      collection.store.sync.setUp(testCollectionId);
      await collection.store.syncWith(server);
      await pumpPhone(tester);
      await press(tester, 'Connect to my collection');
      await connect(tester);
      await wait(tester);
    }

    testWidgets('needs a collection to download', (tester) async {
      await pumpPhone(tester);
      await press(tester, 'Connect to my collection');
      await connect(tester);
      expect(find.textContaining('has no collection yet'), findsOneWidget);
      expect(files.hasDatabase, isFalse);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('downloads, and shows a change without any step', (
      tester,
    ) async {
      await connectPhone(tester);
      expect(find.textContaining('Synced at'), findsOneWidget);
      await enter(tester, 'Name', 'calcite');
      await press(tester, 'Search');
      expect(find.text('2 specimens'), findsOneWidget);

      collection.store.specimens.delete(1);
      await collection.store.syncWith(server);
      // As when the app is opened again.
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('1 specimen'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());

      await pumpPhone(tester);
      await tester.pumpAndSettle();
      expect(find.textContaining('Synced at'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('adds, edits and deletes specimens', (tester) async {
      await connectPhone(tester);
      await tester.tap(find.byTooltip('Add specimen'));
      await tester.pumpAndSettle();
      await press(tester, 'New mineral');
      expect(fieldText(tester, 'Specimen number'), '6');
      expect(find.textContaining('(provisional)'), findsOneWidget);
      await enter(tester, 'Mineral', 'Fluorite');
      await press(tester, 'Save');
      await wait(tester);
      expect(find.text('Fluorite'), findsOneWidget);
      expect(find.textContaining('Not sent yet'), findsNothing);
      await collection.store.syncWith(server);
      expect(
        collection.store.specimens.find(6)![SpecimenField.name],
        'Fluorite',
      );

      await tester.tap(find.byTooltip('Edit'));
      await tester.pumpAndSettle();
      await enter(tester, 'Mineral', 'Galena');
      await tester.tap(find.byTooltip('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
      await press(tester, 'Cancel');
      await press(tester, 'Save');
      expect(find.text('Galena'), findsOneWidget);

      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      await press(tester, 'Delete');
      await wait(tester);
      await collection.store.syncWith(server);
      expect(collection.store.specimens.allSpecNums(), [1, 2, 5]);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('keeps offline additions, and shows their new number', (
      tester,
    ) async {
      await connectPhone(tester);
      server.failure = const SyncException(SyncProblem.offline, 'Offline now');
      await tester.tap(find.byTooltip('Add specimen'));
      await tester.pumpAndSettle();
      await press(tester, 'New mineral');
      await enter(tester, 'Mineral', 'Fluorite');
      await press(tester, 'Save');
      expect(find.textContaining('number may still change'), findsOneWidget);

      server.failure = null;
      final pc = collection.store;
      pc.specimens.save(
        pc.specimens.find(1)!.duplicate().withValue(SpecimenField.specId, '6'),
      );
      await pc.syncWith(server);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      // The page that was open follows the specimen.
      expect(find.text('Fluorite'), findsOneWidget);
      expect(find.text('7'), findsWidgets);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('1 to check'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('warns of changes that wait for long, and can export them', (
      tester,
    ) async {
      await connectPhone(tester);
      await tester.pumpWidget(const SizedBox());
      final copy = files.open();
      change(copy, 1, SpecimenField.color, 'red');
      copy.database.raw.execute(
        "UPDATE sync_record SET ChangedAt = '2020-01-01T00:00:00Z' "
        'WHERE Changed > 0',
      );
      copy.close();
      server.failure = const SyncException(SyncProblem.offline, 'Offline now');
      await pumpPhone(tester);
      expect(find.textContaining('more than a day'), findsOneWidget);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await press(tester, 'Save a copy as a file');
      final file = File(p.join(collection.folder.path, 'exported.db'))
        ..writeAsBytesSync(exported!);
      final opened = CollectionStore(AppDatabase.open(file.path));
      expect(opened.specimens.find(1)![SpecimenField.color], 'red');
      opened.close();
      await tester.pumpWidget(const SizedBox());
    });
  });
}
