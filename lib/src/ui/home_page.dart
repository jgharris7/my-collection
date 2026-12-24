import 'package:material_ui/material_ui.dart';

import '../data/collection_store.dart';
import '../labels/label_fonts.dart';
import 'collection/collection_tab.dart';
import 'common/dialogs.dart';
import 'configuration/configuration_dialog.dart';
import 'labels/label_designer.dart';
import 'labels/label_output.dart';
import 'labels/label_print_dialog.dart';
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
    this.labelOutput = const SystemLabelOutput(),
  });

  final CollectionStore store;
  final VoidCallback onNewDatabase;
  final VoidCallback onOpenDatabase;
  final VoidCallback onImportDatabase;
  final VoidCallback onExit;
  final PhotoPicker photoPicker;
  final LabelOutput labelOutput;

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
  final _collection = GlobalKey<CollectionTabState>();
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

  Future<void> _designLabels() async {
    final fonts = await LabelFonts.load();
    if (!mounted) return;
    await showLabelDesigner(
      context,
      store: widget.store,
      fonts: fonts,
      sample: _specimen.shown,
      name: widget.store.labels.settings.design,
    );
  }

  Future<void> _printLabels(List<int> specNums) async {
    final specimens = [
      for (final specNum in specNums) ?widget.store.specimens.find(specNum),
    ];
    if (specimens.isEmpty) return;
    final fonts = await LabelFonts.load();
    if (!mounted) return;
    await showLabelPrintDialog(
      context,
      store: widget.store,
      fonts: fonts,
      specimens: specimens,
      output: widget.labelOutput,
    );
  }

  void _printSelected() {
    final selected = _collection.currentState?.selectedSpecNums() ?? const [];
    if (selected.isNotEmpty) {
      _printLabels(selected);
      return;
    }
    _tabController.animateTo(1);
    showMessage(context, 'Select the specimens first, then print labels');
  }

  Future<void> _configure() async {
    final changed = await showConfigurationDialog(
      context,
      widget.store.configuration.current,
    );
    if (changed == null || !mounted) return;
    setState(() => widget.store.configuration.save(changed));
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
                  key: _collection,
                  onPrintLabels: _printLabels,
                  repository: widget.store.specimens,
                  configuration: widget.store.configuration.current,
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
            onPressed: _designLabels,
            child: const Text('Design labels…'),
          ),
          MenuItemButton(
            onPressed: _printSelected,
            child: const Text('Print labels for selected specimens…'),
          ),
        ],
        child: const Text('Labels'),
      ),
      SubmenuButton(
        menuChildren: [
          MenuItemButton(
            onPressed: _configure,
            child: const Text('Configuration…'),
          ),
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
