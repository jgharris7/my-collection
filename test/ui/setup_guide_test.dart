import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_collection/src/data/companion_files.dart';
import 'package:my_collection/src/data/settings_store.dart';
import 'package:my_collection/src/data/sync/cloudflare_setup.dart';
import 'package:my_collection/src/data/sync/connect_link.dart';
import 'package:my_collection/src/data/sync/sync_server.dart';
import 'package:my_collection/src/ui/app.dart';
import 'package:my_collection/src/ui/companion/companion_app.dart';
import 'package:my_collection/src/ui/home_page.dart';
import 'package:my_collection/src/ui/sync/qr_code.dart';
import 'package:path/path.dart' as p;

import '../support/app_harness.dart';
import '../support/legacy_fixture.dart';
import '../support/sync_fixture.dart';

const _link = (address: 'https://sync.example.dev', code: 'GOOD');

/// Cloudflare without the network.
class _FakeSetup extends CloudflareSetup {
  _FakeSetup(super.key, this.test)
    : super(client: MockClient((_) async => http.Response('', 500)));

  final _Cloudflare test;

  @override
  Future<List<CloudflareAccount>> accounts() async {
    test.keys.add('key');
    if (test.failure case final failure?) throw failure;
    return test.accounts;
  }

  @override
  Future<ConnectLink> install(
    String accountId,
    ServiceFiles files, {
    required void Function(SetupStep) onStep,
  }) async {
    expect(files.service, contains('export async function handle'));
    expect(files.worker, contains('handle'));
    expect(files.schema, contains('CREATE TABLE'));
    test.installed = accountId;
    SetupStep.values.forEach(onStep);
    return _link;
  }
}

class _Cloudflare {
  final keys = <String>[];
  var accounts = <CloudflareAccount>[(id: 'acc', name: 'Mine')];
  SetupException? failure;
  String? installed;
}

/// The setup guide, the QR code, and connecting a phone with it.
void main() {
  late TestCollection collection;
  late SettingsStore settings;
  late MemorySyncServer server;
  late _Cloudflare cloudflare;
  late List<String> opened;

  setUp(() {
    collection = TestCollection.create();
    settings = SettingsStore(p.join(collection.folder.path, 'settings'));
    server = MemorySyncServer();
    cloudflare = _Cloudflare();
    opened = [];
  });
  tearDown(() => collection.dispose());

  Future<Pairing> pair(
    Uri address, {
    required String code,
    required String deviceName,
  }) async {
    expect('$address', _link.address);
    expect(code, 'GOOD');
    return (key: 'secret', collection: testCollectionId, empty: server.isEmpty);
  }

  Future<void> wait(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }

  Future<void> openGuide(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(1600, 1300)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: HomePage(
          store: collection.store,
          onNewDatabase: () {},
          onOpenDatabase: () {},
          onImportDatabase: () {},
          onExit: () {},
          settings: settings,
          serverFactory: (_, _) => server,
          pair: pair,
          openLink: (url) async => opened.add(url),
          setup: (key) => _FakeSetup(key, cloudflare),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await press(tester, 'Settings');
    await press(tester, 'Sync and backups…');
    await press(tester, 'Set up sync…');
  }

  Future<void> toKeyPage(WidgetTester tester) async {
    await press(tester, 'Start');
    await press(tester, 'Open the sign-up page');
    await press(tester, 'I have an account');
    await press(tester, 'Open the page for the key');
  }

  testWidgets('the guide puts the collection online and adds a phone', (
    tester,
  ) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async =>
          call.method == 'Clipboard.getData' ? {'text': ' a-key \n'} : null,
    );
    await openGuide(tester);
    expect(find.textContaining('collection of 3 specimens'), findsOneWidget);
    await toKeyPage(tester);
    expect(opened, [CloudflareSetup.signUpPage, CloudflareSetup.newKeyPage]);
    await press(tester, 'Paste');
    expect(fieldText(tester, 'Key from Cloudflare'), 'a-key');
    // Loading the files of the service is real work.
    await tester.runAsync(() async {
      await tester.tap(find.text('Set up and upload'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await wait(tester);
    expect(find.text('Your collection is online'), findsOneWidget);
    expect(cloudflare.installed, 'acc');
    expect(server.isEmpty, isFalse);
    expect(settings.linkOf(testCollectionId)!.address, _link.address);

    await press(tester, 'Connect my phone');
    final code = tester.widget<QrCode>(find.byType(QrCode));
    expect(readConnectLink(code.text), (
      address: _link.address,
      code: 'ABCD-2345',
    ));
    server.paired.add((
      id: 'new',
      name: 'iPhone',
      lastSeen: DateTime(2026, 12, 31),
      current: false,
    ));
    await wait(tester);
    expect(find.text('iPhone is connected'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the guide explains a problem and lets the user go on', (
    tester,
  ) async {
    cloudflare
      ..failure = const SetupException('Wrong key.', isKeyProblem: true)
      ..accounts = [(id: 'a', name: 'First'), (id: 'b', name: 'Second')];
    await openGuide(tester);
    await toKeyPage(tester);
    await enter(tester, 'Key from Cloudflare', 'a-key');
    await press(tester, 'Set up and upload');
    expect(find.text('Wrong key.'), findsOneWidget);
    expect(fieldText(tester, 'Key from Cloudflare'), 'a-key');
    cloudflare.failure = null;
    await press(tester, 'Set up and upload');
    expect(find.text('Which account?'), findsOneWidget);
    expect(cloudflare.installed, isNull);
    expect(collection.store.sync.isSetUp, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a second computer connects from the welcome page', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1600, 1300)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final mine = p.join(collection.folder.path, 'mine.db');
    await tester.pumpWidget(
      MyCollectionApp(
        settings: settings,
        newFilePicker: (_) async => mine,
        serverFactory: (_, _) => server,
        pair: pair,
      ),
    );
    await tester.pumpAndSettle();
    await press(tester, 'Connect to my collection on another device…');
    await enter(tester, 'Address of the sync service', 'sync.example.dev');
    await enter(tester, 'Pairing code', 'GOOD');
    await press(tester, 'Connect');
    expect(find.textContaining('no collection online yet'), findsOneWidget);

    collection.store.sync.setUp(testCollectionId);
    await collection.store.syncWith(server);
    await press(tester, 'Connect');
    await wait(tester);
    expect(settings.lastDatabase, mine);
    expect(find.text('1 of 3'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  /// A picture of a QR code on a larger grey page, a bit turned.
  Future<Uint8List> photo(WidgetTester tester, String text) async {
    tester.view
      ..physicalSize = const Size(1200, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: const Color(0xFF999999),
            child: Center(
              child: Transform.rotate(
                angle: 0.1,
                child: QrCode(text, size: 700),
              ),
            ),
          ),
        ),
      ),
    );
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    return (await tester.runAsync(() async {
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      return bytes!.buffer.asUint8List();
    }))!;
  }

  testWidgets('a photo of the QR code can be read', (tester) async {
    final text = writeConnectLink((
      address: 'https://my-collection-sync.collection-abcd2345.workers.dev',
      code: 'ABCD-2345',
    ), webApp: 'https://somebody.github.io/my-collection/');
    final picture = await photo(tester, text);
    expect(await tester.runAsync(() => readQrCode(picture)), text);
    final empty = await photo(tester, 'x');
    expect(
      await tester.runAsync(() => readQrCode(empty.sublist(0, 100))),
      isNull,
    );
  });

  group('A phone', () {
    late CompanionFiles files;
    setUp(() async {
      files = CompanionFiles(p.join(collection.folder.path, 'phone'));
      collection.store.sync.setUp(testCollectionId);
      await collection.store.syncWith(server);
    });

    Future<void> pumpPhone(
      WidgetTester tester, {
      ConnectLink? link,
      bool needsHomeScreen = false,
      Uint8List? picture,
    }) async {
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        CompanionApp(
          storage: files,
          serverFactory: (_, _) => server,
          pair: pair,
          link: link,
          needsHomeScreen: needsHomeScreen,
          takePicture: () async => picture,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('opened by the QR code only has to confirm', (tester) async {
      await pumpPhone(tester, link: _link);
      expect(fieldText(tester, 'Pairing code'), 'GOOD');
      await press(tester, 'Connect');
      await wait(tester);
      expect(files.hasDatabase, isTrue);
      expect(find.textContaining('Synced at'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('scans the code in the app', (tester) async {
      final picture = await photo(tester, writeConnectLink(_link));
      await pumpPhone(tester, picture: picture);
      await press(tester, 'Connect to my collection');
      await tester.tap(find.text('Scan the code'));
      // Reading a picture is real work.
      for (var i = 0; i < 50 && !files.hasDatabase; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
      }
      await wait(tester);
      expect(find.textContaining('Synced at'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('says so if a picture has no code', (tester) async {
      await pumpPhone(tester, picture: Uint8List(10));
      await press(tester, 'Connect to my collection');
      await tester.runAsync(() async {
        await tester.tap(find.text('Scan the code'));
        await Future<void>.delayed(const Duration(milliseconds: 500));
      });
      await tester.pumpAndSettle();
      expect(find.textContaining('No code was found'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('an iPhone is first told to use the Home Screen', (
      tester,
    ) async {
      await pumpPhone(tester, link: _link, needsHomeScreen: true);
      expect(find.textContaining('Add to Home Screen'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Go on in Safari instead'));
      await press(tester, 'Go on in Safari instead');
      expect(fieldText(tester, 'Pairing code'), 'GOOD');
      await tester.pumpWidget(const SizedBox());
    });
  });
}
