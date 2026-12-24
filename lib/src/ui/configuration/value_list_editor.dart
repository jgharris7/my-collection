import 'package:material_ui/material_ui.dart';

/// Edits an ordered list of distinct values.
class ValueListEditor extends StatefulWidget {
  const ValueListEditor({
    super.key,
    required this.listId,
    required this.values,
    required this.onChanged,
  });

  /// Which list this is. The selection is cleared when it changes.
  final Object listId;
  final List<String> values;
  final ValueChanged<List<String>> onChanged;

  @override
  State<ValueListEditor> createState() => ValueListEditorState();
}

class ValueListEditorState extends State<ValueListEditor> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  int? _selected;
  String? _error;

  List<String> get _values => widget.values;
  String get _selectedValue => _selected == null ? '' : _values[_selected!];

  @override
  void didUpdateWidget(ValueListEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.listId != oldWidget.listId) {
      _selected = null;
      _error = null;
      _text.clear();
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// False, with a message, if a value was typed but not inserted or renamed.
  bool checkNothingPending() {
    final text = _text.text.trim();
    if (text.isEmpty || text == _selectedValue) return true;
    setState(() => _error = 'Choose Insert or Rename, or clear this value');
    return false;
  }

  void _select(int? index) => setState(() {
    _selected = index;
    _error = null;
    _text.text = index == null ? '' : _values[index];
  });

  /// The typed value, or null with a message if it cannot be used.
  String? _entered({int? replacing}) {
    final text = _text.text.trim();
    final error = text.isEmpty
        ? 'Type a value first'
        // SASKlithic stores this for "nothing chosen".
        : text == '-'
        ? 'A blank choice is always offered; "-" is not needed'
        : _values.indexed.any(
            (entry) =>
                entry.$1 != replacing &&
                entry.$2.toLowerCase() == text.toLowerCase(),
          )
        ? '"$text" is already in the list'
        : null;
    setState(() => _error = error);
    return error == null ? text : null;
  }

  /// Adds the typed value after the selected one, or at the end.
  void _insert() {
    if (_entered() case final value?) {
      final index = _selected == null ? _values.length : _selected! + 1;
      widget.onChanged([..._values]..insert(index, value));
      setState(() {
        _selected = _selected == null ? null : index;
        _text.text = '';
      });
    }
    _focus.requestFocus();
  }

  void _rename() {
    if (_entered(replacing: _selected) case final value?) {
      widget.onChanged([..._values]..[_selected!] = value);
    }
  }

  void _delete() {
    widget.onChanged([..._values]..removeAt(_selected!));
    setState(() {
      _selected = null;
      _error = null;
      _text.clear();
    });
  }

  void _move(int distance) {
    final from = _selected!;
    final values = [..._values];
    values.insert(from + distance, values.removeAt(from));
    widget.onChanged(values);
    setState(() => _selected = from + distance);
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Column(
            children: [
              TextField(
                controller: _text,
                focusNode: _focus,
                decoration: InputDecoration(
                  labelText: 'List value',
                  errorText: _error,
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) => _insert(),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: Card.outlined(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: _values.isEmpty
                      ? const Center(child: Text('No values'))
                      : ListView.builder(
                          itemCount: _values.length,
                          itemBuilder: (context, index) => ListTile(
                            dense: true,
                            visualDensity: VisualDensity.compact,
                            selected: index == selected,
                            selectedTileColor: Theme.of(context)
                                .colorScheme
                                .secondaryContainer,
                            title: Text(_values[index]),
                            onTap: () =>
                                _select(index == selected ? null : index),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 110,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (label, action) in [
                  ('Insert', _insert),
                  ('Rename', selected == null ? null : _rename),
                  ('Delete', selected == null ? null : _delete),
                  (
                    'Up',
                    selected == null || selected == 0 ? null : () => _move(-1),
                  ),
                  (
                    'Down',
                    selected == null || selected == _values.length - 1
                        ? null
                        : () => _move(1),
                  ),
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OutlinedButton(
                      onPressed: action,
                      child: Text(label),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
