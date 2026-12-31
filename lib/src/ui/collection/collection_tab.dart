import 'package:material_ui/material_ui.dart';

import '../../data/specimen_repository.dart';
import '../../domain/configuration.dart';
import '../../domain/specimen_type.dart';
import '../common/data_grid.dart';
import '../common/dialogs.dart';
import '../common/form_inputs.dart';
import '../common/toolbar.dart';

/// All specimens in a sortable, searchable table.
class CollectionTab extends StatefulWidget {
  const CollectionTab({
    super.key,
    required this.repository,
    required this.configuration,
    required this.revision,
    required this.onOpen,
    this.onFlagsChanged,
    this.onPrintLabels,
  });

  final SpecimenRepository repository;
  final Configuration configuration;

  /// Changes when specimens were changed elsewhere, so the table reloads.
  final int revision;
  final ValueChanged<int> onOpen;
  final VoidCallback? onFlagsChanged;

  /// Called with the sequence numbers of the selected specimens, in table order.
  final ValueChanged<List<int>>? onPrintLabels;

  @override
  State<CollectionTab> createState() => CollectionTabState();
}

class CollectionTabState extends State<CollectionTab> {
  final _search = TextEditingController();
  final _find = TextEditingController();
  late List<CollectionRow> _rows;
  var _sortBy = CollectionColumn.number;
  var _ascending = true;
  var _flaggedOnly = false;
  SpecimenType? _type;

  /// The row last clicked, where a range starts.
  int? _selected;

  /// The selected specimens. Searching or filtering does not change it, so that
  /// specimens can be gathered from several searches.
  var _selection = <int>{};

  /// The selection without the range being chosen.
  var _beforeRange = <int>{};

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(CollectionTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revision != oldWidget.revision ||
        widget.repository != oldWidget.repository) {
      _reload();
      if (_selection.isNotEmpty) {
        final existing = widget.repository.allSpecNums().toSet();
        _selection = _selection.intersection(existing);
        _beforeRange = _beforeRange.intersection(existing);
      }
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _find.dispose();
    super.dispose();
  }

  /// Keeps the same specimens selected after sync gave some another number.
  void renumber(Map<int, int> renumbered) {
    if (renumbered.isEmpty) return;
    Set<int> moved(Set<int> numbers) => {
      for (final number in numbers) renumbered[number] ?? number,
    };
    _selection = moved(_selection);
    _beforeRange = moved(_beforeRange);
    _selected = renumbered[_selected] ?? _selected;
  }

  List<CollectionColumn> get _columns => [
    for (final column in CollectionColumn.values)
      if (column.field == null || widget.configuration.isShown(column.field!))
        column,
  ];

  String _label(CollectionColumn column) =>
      widget.configuration.labels[column.field] ?? column.label;

  void _reload() => _rows = widget.repository.list(
    sortBy: _sortBy,
    ascending: _ascending,
    type: _type,
    search: _search.text,
    flaggedOnly: _flaggedOnly,
  );

  void _sort(int column) => setState(() {
    final chosen = _columns[column];
    _ascending = chosen != _sortBy || !_ascending;
    _sortBy = chosen;
    _reload();
  });

  void _findId() {
    final specNum = widget.repository.findSpecNum(_find.text);
    if (specNum == null) {
      showMessage(context, 'No specimen number starts with "${_find.text}"');
    } else if (!_rows.any((row) => row.specNum == specNum)) {
      showMessage(context, 'That specimen is hidden by the current filters');
    } else {
      setState(() => _select({specNum}, current: specNum));
    }
  }

  void _select(Set<int> selection, {int? current}) {
    _selection = selection;
    _beforeRange = selection;
    _selected = current;
  }

  void _click(int row, RowClick click) => setState(() {
    final specNum = _rows[row].specNum;
    final start = _rows.indexWhere((row) => row.specNum == _selected);
    switch (click) {
      case RowClick.range when start >= 0:
        final (first, last) = start < row ? (start, row) : (row, start);
        _selection = {
          ..._beforeRange,
          for (final row in _rows.getRange(first, last + 1)) row.specNum,
        };
      case RowClick.toggle when _selection.contains(specNum):
        _select({..._selection}..remove(specNum), current: specNum);
      case RowClick.toggle || RowClick.range:
        _select({..._selection, specNum}, current: specNum);
      case RowClick.only:
        _select({specNum}, current: specNum);
    }
  });

  /// The selected specimens in table order, also those not shown now.
  List<int> selectedSpecNums() => [
    for (final row in widget.repository.list(
      sortBy: _sortBy,
      ascending: _ascending,
    ))
      if (_selection.contains(row.specNum)) row.specNum,
  ];

  void _setFlags(Iterable<int> specNums, {required bool flagged}) {
    widget.repository.setFlag(specNums, flagged: flagged);
    setState(_reload);
    widget.onFlagsChanged?.call();
  }

  void _toggleFlag() {
    final row = _rows.where((row) => row.specNum == _selected).firstOrNull;
    if (row != null) _setFlags([row.specNum], flagged: !row.flagged);
  }

  Future<void> _setAllFlags({required bool flagged}) async {
    final specNums = [for (final row in _rows) row.specNum];
    final confirmed = await confirm(
      context,
      title: flagged ? 'Set flags?' : 'Clear flags?',
      message:
          'This changes all ${specNums.length} specimens in the table '
          'as it is filtered now.',
      action: flagged ? 'Set flags' : 'Clear flags',
    );
    if (confirmed && mounted) _setFlags(specNums, flagged: flagged);
  }

  @override
  Widget build(BuildContext context) {
    final columns = _columns;
    final selectedRow = _rows.indexWhere((row) => row.specNum == _selected);
    return Column(
      children: [
        Expanded(
          child: DataGrid(
            columns: [
              for (final column in columns)
                GridColumn(label: _label(column), width: column.width),
            ],
            rowCount: _rows.length,
            cellText: (row, column) => _rows[row][columns[column]],
            cellBuilder: (row, column) =>
                columns[column] != CollectionColumn.flag
                ? null
                : _rows[row].flagged
                ? const Icon(Icons.flag, size: 16, color: Colors.green)
                : const SizedBox(),
            sortColumn: columns.indexOf(_sortBy),
            ascending: _ascending,
            onSort: _sort,
            selectedRow: selectedRow < 0 ? null : selectedRow,
            isMarked: (row) => _selection.contains(_rows[row].specNum),
            onSelect: _click,
            onOpen: (row) => widget.onOpen(_rows[row].specNum),
          ),
        ),
        const Divider(height: 1),
        _toolbar(),
      ],
    );
  }

  Widget _toolbar() => Toolbar(
    width: 1700,
    leading: [
      Expanded(
        flex: 2,
        child: TextField(
          controller: _search,
          decoration: fieldDecoration(
            'Search all fields',
            suffixIcon: IconButton(
              tooltip: 'Clear search',
              icon: const Icon(Icons.clear, size: 18),
              onPressed: () => setState(() {
                _search.clear();
                _reload();
              }),
            ),
          ),
          onChanged: (_) => setState(_reload),
        ),
      ),
      SizedBox(
        width: 130,
        child: ValueDropdown(
          label: 'Type',
          value: _type?.code ?? '',
          items: {
            for (final type in SpecimenType.values) type.code: type.label,
          },
          onChanged: (code) => setState(() {
            _type = code.isEmpty ? null : SpecimenType.fromCode(code);
            _reload();
          }),
        ),
      ),
      Text('${_rows.length} shown'),
      Expanded(
        child: TextField(
          controller: _find,
          decoration: fieldDecoration('Number to find'),
          onSubmitted: (_) => _findId(),
        ),
      ),
      OutlinedButton(onPressed: _findId, child: const Text('Find Id')),
    ],
    trailing: [
      Text('${_selection.length} selected'),
      OutlinedButton(
        onPressed: _rows.isEmpty
            ? null
            : () => setState(
                () => _select({
                  ..._selection,
                  for (final row in _rows) row.specNum,
                }, current: _selected),
              ),
        child: const Text('Select all'),
      ),
      OutlinedButton(
        onPressed: _selection.isEmpty
            ? null
            : () => setState(() => _select({})),
        child: const Text('Select none'),
      ),
      FilledButton.tonalIcon(
        onPressed: _selection.isEmpty
            ? null
            : () => widget.onPrintLabels?.call(selectedSpecNums()),
        icon: const Icon(Icons.print_outlined, size: 18),
        label: const Text('Print labels…'),
      ),
      FilterChip(
        label: const Text('Flagged only'),
        selected: _flaggedOnly,
        onSelected: (value) => setState(() {
          _flaggedOnly = value;
          _reload();
        }),
      ),
      OutlinedButton(
        onPressed: _selected == null ? null : _toggleFlag,
        child: const Text('Toggle flag'),
      ),
      OutlinedButton(
        onPressed: _rows.isEmpty ? null : () => _setAllFlags(flagged: false),
        child: const Text('Clear flags'),
      ),
      OutlinedButton(
        onPressed: _rows.isEmpty ? null : () => _setAllFlags(flagged: true),
        child: const Text('Set flags'),
      ),
    ],
  );
}
