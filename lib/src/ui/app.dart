import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_database.dart';
import '../data/collection_store.dart';
import '../data/legacy_importer.dart';
import '../data/new_database.dart';
import '../data/settings_store.dart';
import 'common/dialogs.dart';
import 'home_page.dart';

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
  });

  final SettingsStore settings;

  /// Overrides the remembered database.
  final String? databasePath;
  final NewFilePicker newFilePicker;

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
    ),
  );
}

/// Shows the collection once a database is open, or else offers to choose one.
class _DatabaseGate extends StatefulWidget {
  const _DatabaseGate({
    required this.settings,
    required this.newFilePicker,
    this.databasePath,
  });

  final SettingsStore settings;
  final String? databasePath;
  final NewFilePicker newFilePicker;

  @override
  State<_DatabaseGate> createState() => _DatabaseGateState();
}

class _DatabaseGateState extends State<_DatabaseGate> {
  var _home = GlobalKey<HomePageState>();
  late final AppLifecycleListener _lifecycle;
  CollectionStore? _store;
  String? _error;

  @override
  void initState() {
    super.initState();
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
    } on Exception catch (error) {
      _error = '$error';
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _store?.close();
    super.dispose();
  }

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
      final template = await rootBundle.load('assets/empty_collection.db');
      createDatabase(
        template: Uint8List.sublistView(template),
        destination: path,
      );
      _open(path);
      if (mounted) showMessage(context, 'Created $path');
    } on Exception catch (error) {
      if (mounted) showMessage(context, '$error');
    }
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
        ],
      ),
    ),
  );
}
