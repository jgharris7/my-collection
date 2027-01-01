import 'package:material_ui/material_ui.dart';

import '../data/collection_store.dart';
import '../data/settings_store.dart';
import '../data/sync/cloudflare_setup.dart';
import '../data/sync/sync_controller.dart';
import '../data/sync/sync_server.dart';
import '../labels/label_fonts.dart';
import 'collection/collection_tab.dart';
import 'common/dialogs.dart';
import 'common/open_link.dart';
import 'configuration/configuration_dialog.dart';
import 'labels/label_designer.dart';
import 'labels/label_output.dart';
import 'labels/label_print_dialog.dart';
import 'minerals/minerals_tab.dart';
import 'specimen/photo_panel.dart';
import 'specimen/specimen_controller.dart';
import 'specimen/specimen_tab.dart';
import 'sync/pair_form.dart';
import 'sync/setup_guide.dart';
import 'sync/sync_dialog.dart';
import 'sync/sync_panel.dart';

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
    this.settings,
    this.onReceiveCollection,
    this.serverFactory = HttpSyncServer.new,
    this.pair = HttpSyncServer.pair,
    this.folderPicker = pickFolder,
    this.openLink = openInBrowser,
    this.setup = CloudflareSetup.new,
  });

  final CollectionStore store;
  final VoidCallback onNewDatabase;
  final VoidCallback onOpenDatabase;
  final VoidCallback onImportDatabase;
  final VoidCallback onExit;
  final PhotoPicker photoPicker;
  final LabelOutput labelOutput;

  /// Where the keys for sync and the backup folder are kept. Without it there
  /// is no sync.
  final SettingsStore? settings;

  /// Makes a new collection from the online one, and opens it.
  final Future<void> Function(Pairing pairing, Uri address)?
  onReceiveCollection;
  final SyncServerFactory serverFactory;
  final PairDevice pair;
  final FolderPicker folderPicker;
  final LinkOpener openLink;
  final SetupFactory setup;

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
  SyncController? _sync;
  ModalRoute<Object?>? _route;
  var _syncDialogOpen = false;

  @override
  void initState() {
    super.initState();
    if (widget.settings case final settings?) {
      _sync = SyncController(
        store: widget.store,
        links: settings,
        serverFactory: widget.serverFactory,
        // An open window may show, and would save, what sync has changed.
        canSync: () =>
            !_specimen.isEditing &&
            (_syncDialogOpen || (_route?.isCurrent ?? true)),
        onReceived: (outcome) => _showSynced(outcome.renumbered),
      )..start();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  void _showSynced([Map<int, int> renumbered = const {}]) {
    if (!mounted) return;
    _collection.currentState?.renumber(renumbered);
    setState(() => _revision++);
    _specimen.refresh(renumbered: renumbered);
  }

  @override
  void dispose() {
    _sync?.dispose();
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

  Future<void> _showSync() async {
    final sync = _sync;
    if (sync == null) return;
    _syncDialogOpen = true;
    await showDialog<void>(
      context: context,
      builder: (_) => SyncDialog(
        panel: SyncPanel(
          sync: sync,
          pair: widget.pair,
          onPaired: _paired,
          onSettled: _showSynced,
          onSetUp: _showSetupGuide,
        ),
        database: widget.store.database,
        settings: widget.settings!,
        folderPicker: widget.folderPicker,
      ),
    );
    _syncDialogOpen = false;
    if (mounted) setState(() {});
  }

  Future<void> _showSetupGuide() async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => SetupGuide(
        sync: _sync!,
        pair: widget.pair,
        openLink: widget.openLink,
        setup: widget.setup,
        // The guide has already said what an upload means.
        onPaired: (pairing, address) => pairing.empty
            ? _sync!.upload(pairing, address)
            : _paired(pairing, address),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _paired(Pairing pairing, Uri address) async {
    final sync = _sync!;
    if (pairing.collection == widget.store.sync.collection) {
      sync.setLink((address: '$address', key: pairing.key, paused: false));
      return;
    }
    final count = widget.store.specimens.allSpecNums().length;
    final confirmed = await confirm(
      context,
      title: pairing.empty
          ? 'Upload this collection?'
          : 'Download the online collection?',
      message: pairing.empty
          ? 'The sync service has no collection yet. This one, with $count '
                'specimens, will be uploaded, and your other devices will '
                'receive it.'
          : 'It will be saved in a new file, which you choose now. The '
                'collection that is open is not changed, and is not mixed with '
                'the online one.',
      action: pairing.empty ? 'Upload' : 'Download',
    );
    if (confirmed && pairing.empty) {
      await sync.upload(pairing, address);
    } else if (confirmed && widget.onReceiveCollection != null) {
      if (mounted) Navigator.popUntil(context, (route) => route.isFirst);
      await widget.onReceiveCollection!(pairing, address);
    } else {
      final server = widget.serverFactory(address, pairing.key);
      try {
        await SyncController.cancelThisDevice(server);
      } finally {
        server.close();
      }
    }
  }

  Future<void> _printLabels(List<int> specNums) async {
    if (specNums.any(widget.store.sync.isProvisional) &&
        !await confirm(
          context,
          title: 'Print provisional numbers?',
          message:
              'Some of these specimens have not been synced yet, so their '
              'sequence numbers may still change.',
          action: 'Print anyway',
        )) {
      return;
    }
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
            if (_sync case final sync?) _syncButton(sync),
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
              _KeepAlive(
                child: MineralsTab(
                  repository: widget.store.minerals,
                  revision: _revision,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  /// Shown once sync is set up.
  Widget _syncButton(SyncController sync) => ListenableBuilder(
    listenable: sync,
    builder: (context, _) {
      if (sync.status == SyncStatus.off) return const SizedBox();
      final issues = sync.issueCount;
      return TextButton.icon(
        onPressed: _showSync,
        icon: Icon(syncStatusIcon(sync.status), size: 18),
        label: Text(
          issues == 0 ? syncStatusText(context, sync) : '$issues to check',
        ),
      );
    },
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
          if (_sync != null)
            MenuItemButton(
              onPressed: _showSync,
              child: const Text('Sync and backups…'),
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
