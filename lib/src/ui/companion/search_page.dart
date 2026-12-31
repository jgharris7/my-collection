import 'package:material_ui/material_ui.dart';

import '../../domain/specimen_field.dart';
import '../../domain/specimen_search.dart';
import '../../domain/specimen_type.dart';
import '../sync/sync_panel.dart';
import 'companion_session.dart';
import 'results_page.dart';
import 'search_settings_page.dart';
import 'specimen_edit_page.dart';

/// One box per search field, or two (min, max) for a number field.
class SearchPage extends StatefulWidget {
  const SearchPage({
    super.key,
    required this.session,
    required this.onCopyDatabase,
    required this.onOpenSync,
    this.onExport,
  });

  final CompanionSession session;
  final VoidCallback onCopyDatabase;
  final VoidCallback onOpenSync;
  final VoidCallback? onExport;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  CompanionSession get _session => widget.session;
  late var _settings = _session.storage.settings;
  final _text = <SpecimenField, TextEditingController>{};
  final _min = <SpecimenField, TextEditingController>{};
  final _max = <SpecimenField, TextEditingController>{};

  TextEditingController _controller(
    Map<SpecimenField, TextEditingController> map,
    SpecimenField field,
  ) => map.putIfAbsent(field, TextEditingController.new);

  @override
  void dispose() {
    for (final controller in [
      ..._text.values,
      ..._min.values,
      ..._max.values,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  SpecimenSearch get _search => SpecimenSearch(
    patterns: {
      for (final field in _settings.searchFields)
        if (!field.numeric) field: _controller(_text, field).text,
    },
    ranges: {
      for (final field in _settings.searchFields)
        if (field.numeric)
          field: NumberRange.parse(
            _controller(_min, field).text,
            _controller(_max, field).text,
          ),
    },
  );

  void _clear() {
    for (final controller in [
      ..._text.values,
      ..._min.values,
      ..._max.values,
    ]) {
      controller.clear();
    }
  }

  void _find() {
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ResultsPage(
          session: _session,
          search: _search,
          fields: _settings.tableFields,
        ),
      ),
    );
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SearchSettingsPage(
          session: _session,
          onCopyDatabase: widget.onCopyDatabase,
          onOpenSync: widget.onOpenSync,
          onExport: widget.onExport,
        ),
      ),
    );
    if (mounted) setState(() => _settings = _session.storage.settings);
  }

  Future<void> _add(SpecimenType type) async {
    _session.specimen.startNew(type);
    final specNum = await SpecimenEditPage.open(context, _session);
    if (specNum == null || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SpecimenDetailPage(session: _session, specNum: specNum),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_session, _session.sync]),
    builder: (context, _) => _page(context),
  );

  /// How sync is doing. Changes that wait for long are at risk: a phone may be
  /// lost, and a browser may clear its storage.
  Widget _syncStatus(BuildContext context) {
    final sync = _session.sync;
    final colors = Theme.of(context).colorScheme;
    final since = sync.store.sync.pendingSince;
    final isLate =
        since != null &&
        DateTime.now().difference(since) > const Duration(days: 1);
    final issues = sync.issueCount;
    return Material(
      color: isLate || issues > 0
          ? colors.errorContainer
          : colors.surfaceContainer,
      child: ListTile(
        dense: true,
        leading: Icon(syncStatusIcon(sync.status)),
        title: Text(
          _session.store.sync.hasContent
              ? syncStatusText(context, sync)
              : sync.message ?? 'Downloading your collection…',
        ),
        subtitle: switch ((isLate, issues)) {
          (true, _) => const Text(
            'Changes have been waiting for more than a day.',
          ),
          (_, > 0) => Text('$issues to check'),
          _ => null,
        },
        trailing: const Icon(Icons.chevron_right),
        onTap: widget.onOpenSync,
      ),
    );
  }

  Widget _page(BuildContext context) {
    final configuration = _session.store.configuration.current;
    final title = _session.store.lookups.collectionTitle;
    return Scaffold(
      appBar: AppBar(
        title: Text(title.isEmpty ? 'My Collection' : title),
        actions: [
          if (_session.canEdit)
            PopupMenuButton<SpecimenType>(
              tooltip: 'Add specimen',
              icon: const Icon(Icons.add),
              onSelected: _add,
              itemBuilder: (_) => [
                for (final type in SpecimenType.values)
                  PopupMenuItem(
                    value: type,
                    child: Text('New ${type.label.toLowerCase()}'),
                  ),
              ],
            ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings),
            onPressed: _openSettings,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_session.sync.link != null) _syncStatus(context),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              children: [
                Text(
                  'Fill in one field or several. Use * for any letters: quar* finds '
                  'Quartz and Quartzite.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                for (final field in _settings.searchFields)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: field.numeric
                        ? _rangeInput(field, configuration.labelOf(field))
                        : _textInput(field, configuration.labelOf(field)),
                  ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _clear,
                  child: const Text('Clear'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _find,
                  icon: const Icon(Icons.search),
                  label: const Text('Search'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _textInput(SpecimenField field, String label) => TextField(
    controller: _controller(_text, field),
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
    textInputAction: TextInputAction.search,
    autocorrect: false,
    onSubmitted: (_) => _find(),
  );

  Widget _rangeInput(SpecimenField field, String label) => Row(
    children: [
      for (final (index, (map, end)) in [
        (_min, 'min'),
        (_max, 'max'),
      ].indexed) ...[
        if (index > 0) const SizedBox(width: 12),
        Expanded(
          child: TextField(
            controller: _controller(map, field),
            decoration: InputDecoration(
              labelText: '$label $end',
              border: const OutlineInputBorder(),
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _find(),
          ),
        ),
      ],
    ],
  );
}
