import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_database.dart';
import '../data/backup.dart';
import '../data/collection_store.dart';
import '../data/legacy_importer.dart';
import '../data/new_database.dart';
import '../data/settings_store.dart';
import '../data/sync/sync_controller.dart';
import '../data/sync/sync_engine.dart';
import '../data/sync/sync_server.dart';
import 'common/dialogs.dart';
import 'home_page.dart';
import 'sync/pair_form.dart';

const _databaseFiles = XTypeGroup(
  label: 'Databases',
  extensions: ['db', 'sqlite'],
);

/// Asks where to create a database file. Null if the user cancelled.
typedef NewFilePicker = Future<String?> Function(String confirmText);

Future<String?> pickNewDatabaseFile(String confirmText) async {
  final location = await getSaveLocation(
    acceptedTypeGroups: [_databaseFiles],
    suggestedName: 'my_collection.db',
    confirmButtonText: confirmText,
  );
  return location?.path;
}

class MyCollectionApp extends StatelessWidget {
  const MyCollectionApp({
    super.key,
    required this.settings,
    this.databasePath,
    this.newFilePicker = pickNewDatabaseFile,
    this.serverFactory = HttpSyncServer.new,
    this.pair = HttpSyncServer.pair,
  });

  final SettingsStore settings;

  /// Overrides the remembered database.
  final String? databasePath;
  final NewFilePicker newFilePicker;
  final SyncServerFactory serverFactory;
  final PairDevice pair;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'My Collection',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF5B5B8F)),
      visualDensity: VisualDensity.compact,
    ),
    home: _DatabaseGate(
      settings: settings,
      databasePath: databasePath,
      newFilePicker: newFilePicker,
      serverFactory: serverFactory,
      pair: pair,
    ),
  );
}

/// Shows the collection once a database is open, or else offers to choose one.
class _DatabaseGate extends StatefulWidget {
  const _DatabaseGate({
    required this.settings,
    required this.newFilePicker,
    required this.serverFactory,
    required this.pair,
    this.databasePath,
  });

  final SettingsStore settings;
  final String? databasePath;
  final NewFilePicker newFilePicker;
  final SyncServerFactory serverFactory;
  final PairDevice pair;

  @override
  State<_DatabaseGate> createState() => _DatabaseGateState();
}

class _DatabaseGateState extends State<_DatabaseGate> {
  var _home = GlobalKey<HomePageState>();
  late final AppLifecycleListener _lifecycle;
  CollectionStore? _store;
  String? _error;
  late final Timer _backupTimer;

  @override
  void initState() {
    super.initState();
    _backupTimer = Timer.periodic(const Duration(hours: 1), (_) => _backUp());
    _lifecycle = AppLifecycleListener(
      onExitRequested: () async =>
          await _home.currentState?.confirmLeaving() ?? true
          ? AppExitResponse.exit
          : AppExitResponse.cancel,
    );
    final path = widget.databasePath ?? widget.settings.lastDatabase;
    if (path == null) return;
    try {
      _store = CollectionStore(AppDatabase.open(path));
      // Also reports a failure, which needs the page to be there.
      WidgetsBinding.instance.addPostFrameCallback((_) => _backUp());
    } on Exception catch (error) {
      _error = '$error';
    }
  }

  @override
  void dispose() {
    _backupTimer.cancel();
    _lifecycle.dispose();
    _store?.close();
    super.dispose();
  }

  void _backUp() {
    final folder = widget.settings.backupFolder;
    final database = _store?.database;
    if (folder == null || database == null || !mounted) return;
    try {
      backUp(database, folder);
    } on DatabaseException catch (error) {
      showMessage(context, error.message);
    }
  }

  /// Downloads the online collection into a new file, and opens it.
  Future<void> _receiveCollection(Pairing pairing, Uri address) async {
    final server = widget.serverFactory(address, pairing.key);
    AppDatabase? database;
    var created = false;
    String? path;
    try {
      path = await _chooseNewFile('Save collection here');
      if (path == null) {
        await SyncController.cancelThisDevice(server);
        return;
      }
      createDatabase(template: await _template(), destination: path);
      created = true;
      database = AppDatabase.open(path);
      CollectionStore(database).sync.prepareToReceive(pairing.collection);
      if (mounted) showMessage(context, 'Downloading the collection…');
      await SyncEngine(database, server).run();
      database.close();
      database = null;
      widget.settings.setLink(pairing.collection, (
        address: '$address',
        key: pairing.key,
        paused: false,
      ));
      created = false;
      _open(path);
      if (mounted) showMessage(context, 'Downloaded the collection to $path');
    } on Exception catch (error) {
      database?.close();
      // Half a collection is of no use.
      if (created) File(path!).deleteSync();
      try {
        await SyncController.cancelThisDevice(server);
      } on SyncException {
        // Another device can cancel it.
      }
      if (mounted) showMessage(context, '$error');
    } finally {
      server.close();
    }
  }

  Future<Uint8List> _template() async => Uint8List.sublistView(
    await rootBundle.load('assets/empty_collection.db'),
  );

  void _open(String path) {
    final store = CollectionStore(AppDatabase.open(path));
    final previous = _store;
    widget.settings.lastDatabase = path;
    setState(() {
      _store = store;
      _home = GlobalKey();
      _error = null;
    });
    // After the old page has gone.
    WidgetsBinding.instance.addPostFrameCallback((_) => previous?.close());
  }

  Future<void> _chooseDatabase() async {
    final file = await openFile(acceptedTypeGroups: [_databaseFiles]);
    if (file == null) return;
    try {
      _open(file.path);
    } on Exception catch (error) {
      if (mounted) showMessage(context, '$error');
    }
  }

  Future<String?> _chooseNewFile(String confirmText) async {
    final path = await widget.newFilePicker(confirmText);
    return path == null || path.toLowerCase().endsWith('.db')
        ? path
        : '$path.db';
  }

  Future<void> _newDatabase() async {
    final path = await _chooseNewFile('Create database here');
    if (path == null) return;
    try {
      createDatabase(template: await _template(), destination: path);
      _open(path);
      if (mounted) showMessage(context, 'Created $path');
    } on Exception catch (error) {
      if (mounted) showMessage(context, '$error');
    }
  }

  /// For a second computer, which has no collection yet.
  Future<void> _connect() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Connect to my collection'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            spacing: 16,
            children: [
              const Text(
                'On the computer that has your collection choose Settings > '
                'Sync and backups…, then Add a device. Enter what it shows '
                'here. You then choose where to keep the copy.',
              ),
              PairForm(pair: widget.pair, onPaired: _connected),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    ),
  );

  Future<void> _connected(Pairing pairing, Uri address) async {
    if (pairing.empty) {
      final server = widget.serverFactory(address, pairing.key);
      try {
        await SyncController.cancelThisDevice(server);
      } finally {
        server.close();
      }
      throw const DatabaseException(
        'There is no collection online yet. Set up sync on the computer that '
        'has it first.',
      );
    }
    if (mounted) Navigator.pop(context);
    await _receiveCollection(pairing, address);
  }

  Future<void> _importDatabase() async {
    final source = await openFile(
      acceptedTypeGroups: [_databaseFiles],
      confirmButtonText: 'Copy this database',
    );
    if (source == null) return;
    final path = await _chooseNewFile('Create copy here');
    if (path == null) return;
    try {
      final summary = importLegacyDatabase(
        source: source.path,
        destination: path,
      );
      _open(path);
      if (mounted) {
        showMessage(
          context,
          'Copied ${summary.specimens} specimens and linked '
          '${summary.photos} photos. The original was not changed.',
        );
      }
    } on Exception catch (error) {
      if (mounted) showMessage(context, '$error');
    }
  }

  @override
  Widget build(BuildContext context) => _store == null
      ? _welcome(context)
      : HomePage(
          key: _home,
          store: _store!,
          onNewDatabase: _newDatabase,
          onOpenDatabase: _chooseDatabase,
          onImportDatabase: _importDatabase,
          onExit: () => exit(0),
          settings: widget.settings,
          onReceiveCollection: _receiveCollection,
          serverFactory: widget.serverFactory,
          pair: widget.pair,
        );

  Widget _welcome(BuildContext context) => Scaffold(
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 14,
        children: [
          Text(
            'My Collection',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          if (_error case final error?)
            Text(
              error,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const Text(
            'Importing makes a new copy of your SASKlithic database. '
            'The original is never changed.',
          ),
          FilledButton(
            onPressed: _importDatabase,
            child: const Text('Import SASKlithic database…'),
          ),
          OutlinedButton(
            onPressed: _chooseDatabase,
            child: const Text('Open a My Collection database…'),
          ),
          OutlinedButton(
            onPressed: _newDatabase,
            child: const Text('Create a new, empty database…'),
          ),
          TextButton(
            onPressed: _connect,
            child: const Text('Connect to my collection on another device…'),
          ),
        ],
      ),
    ),
  );
}
