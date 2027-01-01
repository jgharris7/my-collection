import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_database.dart';
import '../../data/companion_storage.dart';
import '../../data/sync/connect_link.dart';
import '../../data/sync/sync_controller.dart';
import '../../data/sync/sync_server.dart';
import '../common/dialogs.dart';
import '../sync/pair_form.dart';
import 'companion_session.dart';
import 'companion_sync_page.dart';
import 'home_screen_page.dart';
import 'search_page.dart';

/// Asks for a database file to copy. Null if the user cancelled.
typedef DatabasePicker = Future<XFile?> Function();

/// Lets the user save a copy of the collection as a file.
typedef DatabaseExporter = Future<void> Function(Uint8List bytes);

Future<XFile?> pickDatabaseFile() => openFile(
  // Phones know no type for .db files, so any file may be chosen; it is
  // checked when loaded.
  acceptedTypeGroups: [
    if (!kIsWeb)
      const XTypeGroup(
        label: 'Databases',
        extensions: ['db', 'sqlite'],
        uniformTypeIdentifiers: ['public.data'],
      ),
  ],
);

/// Downloads the file, as browsers do.
Future<void> downloadDatabase(Uint8List bytes) => XFile.fromData(
  bytes,
  name: 'my_collection_phone.db',
  mimeType: 'application/vnd.sqlite3',
).saveTo('my_collection_phone.db');

/// The phone app: a copy of the collection, kept in sync with the others, or
/// loaded from a file to search it.
class CompanionApp extends StatelessWidget {
  const CompanionApp({
    super.key,
    required this.storage,
    this.pickDatabase = pickDatabaseFile,
    this.exportDatabase = kIsWeb ? downloadDatabase : null,
    this.serverFactory = HttpSyncServer.new,
    this.pair = HttpSyncServer.pair,
    this.link,
    this.needsHomeScreen = false,
    this.takePicture,
  });

  final CompanionStorage storage;
  final DatabasePicker pickDatabase;

  /// Null where files cannot be saved.
  final DatabaseExporter? exportDatabase;
  final SyncServerFactory serverFactory;
  final PairDevice pair;

  /// What to connect to, if the app was opened by scanning a QR code.
  final ConnectLink? link;

  /// Whether the app still has to be put on the Home Screen of an iPhone.
  final bool needsHomeScreen;

  /// Null where there is no camera.
  final PictureTaker? takePicture;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'My Collection',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF5B5B8F)),
    ),
    home: _CompanionGate(app: this),
  );
}

class _CompanionGate extends StatefulWidget {
  const _CompanionGate({required this.app});

  final CompanionApp app;

  @override
  State<_CompanionGate> createState() => _CompanionGateState();
}

class _CompanionGateState extends State<_CompanionGate> {
  CompanionSession? _session;
  late var _showHomeScreen =
      widget.app.needsHomeScreen && !_storage.hasDatabase;
  late var _link = widget.app.link;
  String? _error;
  late final AppLifecycleListener _lifecycle;

  CompanionStorage get _storage => widget.app.storage;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => _session?.sync.syncNow(),
      onHide: () => _storage.flush(),
    );
    if (_storage.hasDatabase) {
      try {
        _session = _start();
      } on Exception catch (error) {
        _error = '$error';
      }
    }
    if (_link != null && !_showHomeScreen) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openSync());
    }
  }

  CompanionSession _start() => CompanionSession(
    _storage,
    _storage.open(),
    serverFactory: widget.app.serverFactory,
  );

  @override
  void dispose() {
    _lifecycle.dispose();
    _session?.dispose();
    super.dispose();
  }

  /// Replaces the copy, after closing every page that shows it.
  Future<void> _replace(
    Uint8List bytes,
    String name, [
    void Function(CompanionSession session)? prepare,
  ]) async {
    Navigator.of(context).popUntil((route) => route.isFirst);
    final old = _session;
    setState(() => _session = null);
    await WidgetsBinding.instance.endOfFrame;
    old?.dispose();
    try {
      (await _storage.load(bytes, name: name)).close();
      final session = _start();
      prepare?.call(session);
      await _storage.flush();
      _error = null;
      _session = session;
    } on Exception {
      if (_storage.hasDatabase) _session = _start();
      rethrow;
    } finally {
      if (mounted) setState(() {});
    }
  }

  Future<void> _copyDatabase() async {
    final file = await widget.app.pickDatabase();
    if (file == null || !mounted) return;
    try {
      await _replace(await file.readAsBytes(), file.name);
      if (mounted) showMessage(context, 'Loaded the collection');
    } on Exception catch (error) {
      if (mounted) showMessage(context, '$error');
    }
  }

  Future<void> _paired(Pairing pairing, Uri address) async {
    final link = (address: '$address', key: pairing.key, paused: false);
    final session = _session;
    if (session != null &&
        session.store.sync.collection == pairing.collection &&
        session.store.sync.hasContent) {
      session.sync.setLink(link);
      session.changed();
      return;
    }
    final pending = session?.sync.link == null ? 0 : session!.sync.pending;
    if (pairing.empty ||
        (pending > 0 &&
            !await confirm(
              context,
              title: 'Replace the collection here?',
              message:
                  'This is another online collection. $pending changes made '
                  'here have not been sent, and will be lost.',
              action: 'Replace',
            ))) {
      final server = widget.app.serverFactory(address, pairing.key);
      try {
        await SyncController.cancelThisDevice(server);
      } finally {
        server.close();
      }
      if (!pairing.empty) return;
      throw const DatabaseException(
        'The sync service has no collection yet. Set up sync on your computer '
        'first. Then add this phone with a new code.',
      );
    }
    final template = await rootBundle.load('assets/empty_collection.db');
    await _replace(Uint8List.sublistView(template), 'collection', (session) {
      session.store.sync.prepareToReceive(pairing.collection);
      session.store.configuration.reload();
      session.specimen.refresh();
      session.sync.setLink(link);
    });
  }

  void _openSync() {
    final link = _link;
    _link = null; // Its code works only once.
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CompanionSyncPage(
          link: link,
          takePicture: widget.app.takePicture,
          session: _session,
          onPaired: _paired,
          pair: widget.app.pair,
        ),
      ),
    );
  }

  Future<void> _export() async {
    try {
      await _storage.flush();
      await widget.app.exportDatabase!(_storage.read());
    } on Exception catch (error) {
      if (mounted) showMessage(context, 'Could not save a copy: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    if (session != null) {
      return SearchPage(
        key: ObjectKey(session),
        session: session,
        onCopyDatabase: _copyDatabase,
        onOpenSync: _openSync,
        onExport: widget.app.exportDatabase == null ? null : _export,
      );
    }
    if (_showHomeScreen) {
      return HomeScreenPage(
        onContinue: () {
          setState(() => _showHomeScreen = false);
          if (_link != null) _openSync();
        },
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('My Collection')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (_error case final error?) ...[
            Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 16),
          ],
          const Text(
            'Search your collection on this phone, and add to it.\n\n'
            'Connect to your online collection to keep this phone the same as '
            'your computer. It also works without a connection.',
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _openSync,
            icon: const Icon(Icons.link),
            label: const Text('Connect to my collection'),
          ),
          const SizedBox(height: 32),
          const Text(
            'Or choose your My Collection database file, for example in '
            'OneDrive or iCloud Drive, only to search it. The app keeps its own '
            'copy: the file you choose is not changed. Load it again to see '
            'newer changes.',
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _copyDatabase,
            icon: const Icon(Icons.folder_open),
            label: const Text('Choose database file'),
          ),
        ],
      ),
    );
  }
}
