import 'package:material_ui/material_ui.dart';

import '../data/collection_store.dart';
import 'collection/collection_tab.dart';
import 'common/dialogs.dart';
import 'minerals/minerals_tab.dart';
import 'specimen/photo_panel.dart';
import 'specimen/specimen_controller.dart';
import 'specimen/specimen_tab.dart';

/// The main window: menu bar and the Specimen, Collection and Minerals tabs.
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.store,
    required this.onNewDatabase,
    required this.onOpenDatabase,
    required this.onImportDatabase,
    required this.onExit,
    this.photoPicker = pickPhotos,
  });

  final CollectionStore store;
  final VoidCallback onNewDatabase;
  final VoidCallback onOpenDatabase;
  final VoidCallback onImportDatabase;
  final VoidCallback onExit;
  final PhotoPicker photoPicker;

  @override
  State<HomePage> createState() => HomePageState();
}

class HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  static const _tabs = ['Specimen', 'Collection', 'Minerals'];

  late final _tabController = TabController(length: _tabs.length, vsync: this);
  late final _specimen = SpecimenController(
    widget.store,
    onChanged: () => setState(() => _revision++),
  );
  int _revision = 0;

  @override
  void dispose() {
    _tabController.dispose();
    _specimen.dispose();
    super.dispose();
  }

  /// Asks before losing an edit. Returns whether it is safe to go on.
  Future<bool> confirmLeaving() async =>
      !_specimen.isModified ||
      await confirm(
        context,
        title: 'Discard changes?',
        message: 'The specimen being edited has not been saved.',
        action: 'Discard',
      );

  Future<void> _ifSafe(VoidCallback action) async {
    if (await confirmLeaving()) action();
  }

  void _open(int specNum) {
    if (_specimen.show(specNum)) {
      _tabController.animateTo(0);
    } else {
      showMessage(context, 'Apply or cancel the edit in progress first');
    }
  }

  Future<void> _nameCollection() async {
    var owner = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Name the collection'),
        content: TextField(
          autofocus: true,
          decoration: const InputDecoration(prefixText: 'Collection of '),
          onChanged: (value) => owner = value,
          onSubmitted: (_) => Navigator.pop(context, true),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    if (confirmed != true || owner.trim().isEmpty || !mounted) return;
    setState(() => widget.store.lookups.setCollectionOwner(owner));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        Row(
          children: [
            _menuBar(),
            Expanded(
              child: Text(
                widget.store.lookups.collectionTitle,
                textAlign: TextAlign.end,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(width: 16),
          ],
        ),
        TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [for (final name in _tabs) Tab(text: name, height: 36)],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _KeepAlive(
                child: SpecimenTab(
                  controller: _specimen,
                  photoPicker: widget.photoPicker,
                ),
              ),
              _KeepAlive(
                child: CollectionTab(
                  repository: widget.store.specimens,
                  revision: _revision,
                  onOpen: _open,
                  onFlagsChanged: _specimen.refresh,
                ),
              ),
              _KeepAlive(child: MineralsTab(repository: widget.store.minerals)),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _menuBar() => MenuBar(
    style: const MenuStyle(
      elevation: WidgetStatePropertyAll(0),
      backgroundColor: WidgetStatePropertyAll(Colors.transparent),
    ),
    children: [
      SubmenuButton(
        menuChildren: [
          MenuItemButton(
            onPressed: () => _ifSafe(widget.onNewDatabase),
            child: const Text('New database…'),
          ),
          MenuItemButton(
            onPressed: () => _ifSafe(widget.onOpenDatabase),
            child: const Text('Open database…'),
          ),
          MenuItemButton(
            onPressed: () => _ifSafe(widget.onImportDatabase),
            child: const Text('Import SASKlithic database…'),
          ),
          MenuItemButton(
            onPressed: () => _ifSafe(widget.onExit),
            child: const Text('Exit'),
          ),
        ],
        child: const Text('File'),
      ),
      SubmenuButton(
        menuChildren: [
          for (final (index, name) in _tabs.indexed)
            MenuItemButton(
              onPressed: () => _tabController.animateTo(index),
              child: Text(name),
            ),
        ],
        child: const Text('View'),
      ),
      SubmenuButton(
        menuChildren: [
          MenuItemButton(
            onPressed: _nameCollection,
            child: const Text('Name the collection…'),
          ),
        ],
        child: const Text('Settings'),
      ),
      SubmenuButton(
        menuChildren: [
          MenuItemButton(
            onPressed: () => showAboutDialog(
              context: context,
              applicationName: 'My Collection',
              applicationVersion: '1.0.0',
              children: [
                SelectableText('Database: ${widget.store.database.path}'),
              ],
            ),
            child: const Text('About'),
          ),
        ],
        child: const Text('Help'),
      ),
    ],
  );
}

/// Keeps a tab's state, such as scroll position, while another is shown.
class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});

  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
