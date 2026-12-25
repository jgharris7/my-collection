import 'package:material_ui/material_ui.dart';

import '../../data/collection_store.dart';
import '../../data/companion_storage.dart';
import '../../domain/specimen_field.dart';
import '../../domain/specimen_search.dart';
import 'results_page.dart';
import 'search_settings_page.dart';

/// One box per search field, or two (min, max) for a number field.
class SearchPage extends StatefulWidget {
  const SearchPage({
    super.key,
    required this.store,
    required this.storage,
    required this.onCopyDatabase,
  });

  final CollectionStore store;
  final CompanionStorage storage;
  final VoidCallback onCopyDatabase;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late var _settings = widget.storage.settings;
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
          store: widget.store,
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
          storage: widget.storage,
          configuration: widget.store.configuration.current,
          onCopyDatabase: widget.onCopyDatabase,
        ),
      ),
    );
    if (mounted) setState(() => _settings = widget.storage.settings);
  }

  @override
  Widget build(BuildContext context) {
    final configuration = widget.store.configuration.current;
    final title = widget.store.lookups.collectionTitle;
    return Scaffold(
      appBar: AppBar(
        title: Text(title.isEmpty ? 'My Collection' : title),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings),
            onPressed: _openSettings,
          ),
        ],
      ),
      body: ListView(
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
