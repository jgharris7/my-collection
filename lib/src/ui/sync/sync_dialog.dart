import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/app_database.dart';
import '../../data/backup.dart';
import '../../data/settings_store.dart';
import 'sync_panel.dart';

/// Asks for a folder. Null if the user cancelled.
typedef FolderPicker = Future<String?> Function();

Future<String?> pickFolder() =>
    getDirectoryPath(confirmButtonText: 'Keep backups here');

/// The Sync and backups window of the desktop app.
class SyncDialog extends StatelessWidget {
  const SyncDialog({
    super.key,
    required this.panel,
    required this.database,
    required this.settings,
    this.folderPicker = pickFolder,
  });

  final SyncPanel panel;
  final AppDatabase database;
  final SettingsStore settings;
  final FolderPicker folderPicker;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Sync and backups'),
    content: SizedBox(
      width: 560,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            panel,
            const Divider(height: 32),
            _Backups(
              database: database,
              settings: settings,
              folderPicker: folderPicker,
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  );
}

class _Backups extends StatefulWidget {
  const _Backups({
    required this.database,
    required this.settings,
    required this.folderPicker,
  });

  final AppDatabase database;
  final SettingsStore settings;
  final FolderPicker folderPicker;

  @override
  State<_Backups> createState() => _BackupsState();
}

class _BackupsState extends State<_Backups> {
  String? _message;

  void _backUp({bool again = false}) {
    final folder = widget.settings.backupFolder;
    if (folder == null) return;
    try {
      final file = backUp(widget.database, folder, again: again);
      if (file != null) _message = 'Saved ${file.path}';
    } on DatabaseException catch (error) {
      _message = error.message;
    }
  }

  Future<void> _choose() async {
    final folder = await widget.folderPicker();
    if (folder == null || !mounted) return;
    widget.settings.backupFolder = folder;
    setState(_backUp);
  }

  @override
  Widget build(BuildContext context) {
    final folder = widget.settings.backupFolder;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        Text('Backups', style: Theme.of(context).textTheme.titleMedium),
        Text(
          folder == null
              ? 'No backups are made. Choose a folder, for example in '
                    'OneDrive, to save a copy there every day the app is used.'
              : 'A copy is saved every day the app is used, and the last '
                    '$backupsKept are kept in:\n$folder',
        ),
        if (_message case final message?) Text(message),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              onPressed: _choose,
              child: Text(
                folder == null ? 'Choose a folder…' : 'Change folder…',
              ),
            ),
            if (folder != null) ...[
              OutlinedButton(
                onPressed: () => setState(() => _backUp(again: true)),
                child: const Text('Back up now'),
              ),
              TextButton(
                onPressed: () => setState(() {
                  widget.settings.backupFolder = null;
                  _message = null;
                }),
                child: const Text('Stop backups'),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
