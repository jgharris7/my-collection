import 'package:material_ui/material_ui.dart';

import '../../domain/configuration.dart';
import '../../domain/specimen_field.dart';
import '../../domain/specimen_type.dart';
import '../specimen/specimen_form_layout.dart';
import 'value_list_editor.dart';

/// Lets the user change [configuration]. Null if cancelled.
Future<Configuration?> showConfigurationDialog(
  BuildContext context,
  Configuration configuration,
) => showDialog<Configuration>(
  context: context,
  barrierDismissible: false,
  builder: (_) => ConfigurationDialog(configuration: configuration),
);

/// Field labels and lists of values, chosen from a tree on the left. Nothing
/// is changed until OK.
class ConfigurationDialog extends StatefulWidget {
  const ConfigurationDialog({super.key, required this.configuration});

  final Configuration configuration;

  @override
  State<ConfigurationDialog> createState() => _ConfigurationDialogState();
}

class _ConfigurationDialogState extends State<ConfigurationDialog> {
  late final _labels = {...widget.configuration.labels};
  late final _hidden = {...widget.configuration.hidden};
  late final _lists = {...widget.configuration.lists};

  final _label = TextEditingController();
  final _list = GlobalKey<ValueListEditorState>();
  var _field = SpecimenField.specId;
  var _showsList = false;

  Configuration get _draft =>
      Configuration(labels: _labels, hidden: _hidden, lists: _lists);

  static final _standardFields = [
    for (final field in SpecimenField.values)
      if (!Configuration.customFields.contains(field)) field,
  ];

  @override
  void initState() {
    super.initState();
    _label.text = _draft.labelOf(_field);
  }

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  /// Whether the list shown has no typed value that is about to be lost.
  bool _canLeave() => _list.currentState?.checkNothingPending() ?? true;

  void _open(SpecimenField field, {required bool list}) {
    if (!_canLeave()) return;
    setState(() {
      _field = field;
      _showsList = list;
      _label.text = _draft.labelOf(field);
    });
  }

  void _setLabel(String text) => setState(() {
    final label = text.trim();
    if (label.isEmpty || label == _field.label) {
      _labels.remove(_field);
    } else {
      _labels[_field] = label;
    }
  });

  void _reset() => setState(() {
    _labels.remove(_field);
    _hidden.remove(_field);
    _label.text = _field.label;
  });

  @override
  Widget build(BuildContext context) => Dialog(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 860, maxHeight: 680),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Configuration',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 270,
                    child: Card.outlined(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: _tree(),
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(child: _showsList ? _listPage() : _fieldPage()),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () {
                    if (_canLeave()) Navigator.pop(context, _draft);
                  },
                  child: const Text('OK'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Widget _tree() => Material(
    type: MaterialType.transparency,
    child: ListView(
      key: const ValueKey('configuration tree'),
      children: [
        _group('Specimen fields', _standardFields, list: false),
        _group('Custom fields', Configuration.customFields, list: false),
        _group('Lists', Configuration.listFields, list: true),
      ],
    ),
  );

  Widget _group(
    String title,
    List<SpecimenField> fields, {
    required bool list,
  }) => ExpansionTile(
    title: Text(title),
    dense: true,
    initiallyExpanded: true,
    shape: const Border(),
    children: [
      for (final field in fields)
        ListTile(
          key: ValueKey((list ? 'list' : 'field', field)),
          dense: true,
          visualDensity: VisualDensity.compact,
          contentPadding: const EdgeInsets.only(left: 28, right: 8),
          selected: field == _field && list == _showsList,
          selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
          title: Text(_name(field), overflow: TextOverflow.ellipsis),
          onTap: () => _open(field, list: list),
        ),
    ],
  );

  /// The label, with the number of a custom field.
  String _name(SpecimenField field) {
    final number = Configuration.customFields.indexOf(field) + 1;
    final label = _draft.labelOf(field);
    return number == 0 ? label : 'Custom $number: $label';
  }

  Widget _fieldPage() {
    final small = Theme.of(context).textTheme.bodySmall;
    final fixed = Configuration.alwaysShown.contains(_field);
    final number = Configuration.customFields.indexOf(_field) + 1;
    final types = [
      for (final type in SpecimenType.values)
        if (_field == SpecimenField.notes ||
            formLayoutFor(
              type,
            ).any((section) => section.rows.any((row) => row.contains(_field))))
          type.label,
    ];
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            number == 0 ? _field.label : 'Custom field $number',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _label,
            decoration: InputDecoration(
              labelText: 'Label',
              isDense: true,
              border: const OutlineInputBorder(),
              helperMaxLines: 2,
              helperText:
                  _field == SpecimenField.name &&
                      !_labels.containsKey(SpecimenField.name)
                  ? 'Shown as Mineral, Rock or Common name, depending on the '
                        'type, until you change it'
                  : 'Default: ${_field.label}',
            ),
            onChanged: _setLabel,
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Show'),
            subtitle: Text(
              fixed
                  ? 'Every specimen needs this field, so it is always shown'
                  : 'Hiding a field keeps the values already in it',
            ),
            value: _draft.isShown(_field),
            onChanged: fixed
                ? null
                : (shown) => setState(
                    () => shown! ? _hidden.remove(_field) : _hidden.add(_field),
                  ),
          ),
          const SizedBox(height: 8),
          Text('Used for: ${types.join(', ')}', style: small),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (Configuration.listFields.contains(_field))
                OutlinedButton(
                  onPressed: () => _open(_field, list: true),
                  child: const Text('List of values…'),
                ),
              OutlinedButton(
                onPressed: _reset,
                child: const Text('Reset to default'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _listPage() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(_name(_field), style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 4),
      Text(
        'Only these values can be chosen. With no values, any text can be '
        'typed. Specimens keep the values they already have.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 12),
      Expanded(
        child: ValueListEditor(
          key: _list,
          listId: _field,
          values: _draft.listOf(_field),
          onChanged: (values) => setState(() => _lists[_field] = values),
        ),
      ),
    ],
  );
}
