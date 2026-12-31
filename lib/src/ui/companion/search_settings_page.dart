import 'package:material_ui/material_ui.dart';

import '../../domain/configuration.dart';
import '../../domain/specimen_field.dart';
import '../../domain/specimen_search.dart';
import '../sync/sync_panel.dart';
import 'companion_session.dart';

/// Chooses the search fields and the table columns, and where the collection
/// comes from.
class SearchSettingsPage extends StatefulWidget {
  const SearchSettingsPage({
    super.key,
    required this.session,
    required this.onCopyDatabase,
    required this.onOpenSync,
    this.onExport,
  });

  final CompanionSession session;
  final VoidCallback onCopyDatabase;
  final VoidCallback onOpenSync;

  /// Null where files cannot be saved.
  final VoidCallback? onExport;

  @override
  State<SearchSettingsPage> createState() => _SearchSettingsPageState();
}

class _SearchSettingsPageState extends State<SearchSettingsPage> {
  CompanionSession get _session => widget.session;
  Configuration get _configuration => _session.store.configuration.current;
  late var _settings = _session.storage.settings;

  void _save(SearchSettings settings) {
    _session.storage.settings = settings;
    setState(() => _settings = settings);
  }

  String _labels(List<SpecimenField> fields) =>
      fields.map(_configuration.labelOf).join(', ');

  Future<void> _choose(
    String title,
    List<SpecimenField> chosen,
    SearchSettings Function(List<SpecimenField>) apply,
  ) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => FieldChooserPage(
        title: title,
        chosen: chosen,
        configuration: _configuration,
        onChanged: (fields) => _save(apply(fields)),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final copiedAt = _session.storage.copiedAt;
    final isConnected = _session.sync.link != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          ListTile(
            title: const Text('Search fields'),
            subtitle: Text(_labels(_settings.searchFields)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _choose(
              'Search fields',
              _settings.searchFields,
              (fields) => _settings.copyWith(searchFields: fields),
            ),
          ),
          ListTile(
            title: const Text('Table columns'),
            subtitle: Text(_labels(_settings.tableFields)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _choose(
              'Table columns',
              _settings.tableFields,
              (fields) => _settings.copyWith(tableFields: fields),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.restore),
            title: const Text('Restore the default fields'),
            onTap: () => _save(const SearchSettings()),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.sync),
            title: Text(isConnected ? 'Sync' : 'Connect to my collection'),
            subtitle: Text(
              isConnected
                  ? syncStatusText(context, _session.sync)
                  : 'Gets changes by itself, and lets you add and edit',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: widget.onOpenSync,
          ),
          if (widget.onExport case final onExport?)
            ListTile(
              leading: const Icon(Icons.save_alt),
              title: const Text('Save a copy as a file'),
              subtitle: const Text('A database that the computer can open'),
              onTap: onExport,
            ),
          if (!isConnected)
            ListTile(
              leading: const Icon(Icons.folder_open),
              title: const Text('Load a new copy of the database'),
              subtitle: copiedAt == null
                  ? null
                  : Text('This copy was loaded ${_date(copiedAt)}'),
              onTap: () {
                widget.onCopyDatabase();
              },
            ),
        ],
      ),
    );
  }
}

String _date(DateTime time) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${time.year}-${two(time.month)}-${two(time.day)} '
      '${two(time.hour)}:${two(time.minute)}';
}

/// Every field with a checkbox; the chosen ones come first, in their order,
/// which can be changed by dragging.
class FieldChooserPage extends StatefulWidget {
  const FieldChooserPage({
    super.key,
    required this.title,
    required this.chosen,
    required this.configuration,
    required this.onChanged,
  });

  final String title;
  final List<SpecimenField> chosen;
  final Configuration configuration;
  final ValueChanged<List<SpecimenField>> onChanged;

  @override
  State<FieldChooserPage> createState() => _FieldChooserPageState();
}

class _FieldChooserPageState extends State<FieldChooserPage> {
  late final _chosen = [...widget.chosen];
  late final _order = [
    ..._chosen,
    ...SpecimenField.values.where((field) => !_chosen.contains(field)),
  ];

  void _changed() {
    widget.onChanged([
      for (final field in _order)
        if (_chosen.contains(field)) field,
    ]);
  }

  void _toggle(SpecimenField field, bool on) {
    if (!on && _chosen.length == 1) return; // Keep at least one.
    setState(() => on ? _chosen.add(field) : _chosen.remove(field));
    _changed();
  }

  void _move(int from, int to) {
    setState(() => _order.insert(to, _order.removeAt(from)));
    _changed();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: ReorderableListView(
      header: const Padding(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text('Tick the fields to use. Drag ≡ to change the order.'),
      ),
      buildDefaultDragHandles: false,
      onReorderItem: _move,
      children: [
        for (final (index, field) in _order.indexed)
          CheckboxListTile(
            key: ValueKey(field),
            value: _chosen.contains(field),
            onChanged: (on) => _toggle(field, on ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(widget.configuration.labelOf(field)),
            secondary: ReorderableDragStartListener(
              index: index,
              child: const Icon(Icons.drag_handle),
            ),
          ),
      ],
    ),
  );
}
