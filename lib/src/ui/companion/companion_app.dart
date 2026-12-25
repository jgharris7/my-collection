import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../data/collection_store.dart';
import '../../data/companion_storage.dart';
import '../common/dialogs.dart';
import 'search_page.dart';

/// Asks for a database file to copy. Null if the user cancelled.
typedef DatabasePicker = Future<XFile?> Function();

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

/// The phone app: searches a copy of the collection.
class CompanionApp extends StatelessWidget {
  const CompanionApp({
    super.key,
    required this.storage,
    this.pickDatabase = pickDatabaseFile,
  });

  final CompanionStorage storage;
  final DatabasePicker pickDatabase;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'My Collection',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF5B5B8F)),
    ),
    home: _CompanionGate(storage: storage, pickDatabase: pickDatabase),
  );
}

class _CompanionGate extends StatefulWidget {
  const _CompanionGate({required this.storage, required this.pickDatabase});

  final CompanionStorage storage;
  final DatabasePicker pickDatabase;

  @override
  State<_CompanionGate> createState() => _CompanionGateState();
}

class _CompanionGateState extends State<_CompanionGate> {
  CollectionStore? _store;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.storage.hasDatabase) {
      try {
        _store = widget.storage.open();
      } on Exception catch (error) {
        _error = '$error';
      }
    }
  }

  @override
  void dispose() {
    _store?.close();
    super.dispose();
  }

  Future<void> _copyDatabase() async {
    final file = await widget.pickDatabase();
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    try {
      _store?.close();
      _store = null;
      final store = await widget.storage.load(bytes, name: file.name);
      setState(() {
        _store = store;
        _error = null;
      });
      if (mounted) showMessage(context, 'Loaded the collection');
    } on Exception catch (error) {
      if (widget.storage.hasDatabase) _store = widget.storage.open();
      setState(() {});
      if (mounted) showMessage(context, '$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = _store;
    if (store != null) {
      return SearchPage(
        key: ObjectKey(store),
        store: store,
        storage: widget.storage,
        onCopyDatabase: _copyDatabase,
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
            'Search your collection on this phone.\n\n'
            'Choose your My Collection database file, for example in OneDrive '
            'or iCloud Drive. The app keeps its own copy: the file you choose '
            'is not changed. Load it again to see newer changes.',
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _copyDatabase,
            icon: const Icon(Icons.folder_open),
            label: const Text('Choose database file'),
          ),
        ],
      ),
    );
  }
}
