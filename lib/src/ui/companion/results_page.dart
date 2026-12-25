import 'package:material_ui/material_ui.dart';

import '../../data/collection_store.dart';
import '../../data/specimen_repository.dart';
import '../../domain/specimen_field.dart';
import '../../domain/specimen_search.dart';
import '../common/data_grid.dart';

/// The specimens that match a search, in a table. Tap a header to sort and a
/// row to see the whole specimen.
class ResultsPage extends StatefulWidget {
  const ResultsPage({
    super.key,
    required this.store,
    required this.search,
    required this.fields,
  });

  final CollectionStore store;
  final SpecimenSearch search;
  final List<SpecimenField> fields;

  @override
  State<ResultsPage> createState() => _ResultsPageState();
}

class _ResultsPageState extends State<ResultsPage> {
  var _sortColumn = 0;
  var _ascending = true;
  late var _rows = _load();

  List<SearchRow> _load() => widget.store.specimens.search(
    widget.search,
    fields: widget.fields,
    sortBy: widget.fields[_sortColumn],
    ascending: _ascending,
  );

  void _sort(int column) => setState(() {
    _ascending = column == _sortColumn ? !_ascending : true;
    _sortColumn = column;
    _rows = _load();
  });

  void _open(int row) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          SpecimenDetailPage(store: widget.store, specNum: _rows[row].specNum),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final configuration = widget.store.configuration.current;
    final count = _rows.length;
    return Scaffold(
      appBar: AppBar(title: Text('$count specimen${count == 1 ? '' : 's'}')),
      body: count == 0
          ? const Center(child: Text('No specimens match.'))
          : DataGrid(
              columns: [
                for (final field in widget.fields)
                  GridColumn(
                    label: configuration.labelOf(field),
                    width: _widthOf(field),
                  ),
              ],
              rowCount: count,
              cellText: (row, column) => _rows[row].values[column],
              sortColumn: _sortColumn,
              ascending: _ascending,
              onSort: _sort,
              onSelect: (row, _) => _open(row),
            ),
    );
  }
}

double _widthOf(SpecimenField field) =>
    CollectionColumn.values.where((c) => c.field == field).firstOrNull?.width ??
    110;

/// Every field of one specimen that has a value.
class SpecimenDetailPage extends StatelessWidget {
  const SpecimenDetailPage({
    super.key,
    required this.store,
    required this.specNum,
  });

  final CollectionStore store;
  final int specNum;

  @override
  Widget build(BuildContext context) {
    final configuration = store.configuration.current;
    final row = store.specimens
        .search(
          const SpecimenSearch(),
          fields: SpecimenField.values,
          only: specNum,
        )
        .firstOrNull;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(row?.values.first ?? '')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (row != null)
            for (final (index, field) in SpecimenField.values.indexed)
              if (row.values[index].isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        configuration.labelOf(field),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      SelectableText(row.values[index]),
                    ],
                  ),
                ),
        ],
      ),
    );
  }
}
