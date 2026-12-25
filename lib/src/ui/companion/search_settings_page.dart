import 'package:material_ui/material_ui.dart';

import '../../data/companion_storage.dart';
import '../../domain/configuration.dart';
import '../../domain/specimen_field.dart';
import '../../domain/specimen_search.dart';

/// Chooses the search fields and the table columns, and loads a new copy of
/// the database.
class SearchSettingsPage extends StatefulWidget {
  const SearchSettingsPage({
    super.key,
    required this.storage,
    required this.configuration,
    required this.onCopyDatabase,
  });

  final CompanionStorage storage;
  final Configuration configuration;
  final VoidCallback onCopyDatabase;

  @override
  State<SearchSettingsPage> createState() => _SearchSettingsPageState();
}

class _SearchSettingsPageState extends State<SearchSettingsPage> {
  late var _settings = widget.storage.settings;

  void _save(SearchSettings settings) {
    widget.storage.settings = settings;
    setState(() => _settings = settings);
  }

  String _labels(List<SpecimenField> fields) =>
      fields.map(widget.configuration.labelOf).join(', ');

  Future<void> _choose(
    String title,
    List<SpecimenField> chosen,
    SearchSettings Function(List<SpecimenField>) apply,
  ) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => FieldChooserPage(
        title: title,
        chosen: chosen,
        configuration: widget.configuration,
        onChanged: (fields) => _save(apply(fields)),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final copiedAt = widget.storage.copiedAt;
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
            leading: const Icon(Icons.folder_open),
            title: const Text('Load a new copy of the database'),
            subtitle: copiedAt == null
                ? null
                : Text('This copy was loaded ${_date(copiedAt)}'),
            onTap: () {
              Navigator.of(context).pop();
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
