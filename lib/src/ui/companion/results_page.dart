import 'package:material_ui/material_ui.dart';

import '../../data/specimen_repository.dart';
import '../../domain/specimen_field.dart';
import '../../domain/specimen_search.dart';
import '../common/data_grid.dart';
import '../common/dialogs.dart';
import 'companion_session.dart';
import 'specimen_edit_page.dart';

/// The specimens that match a search, in a table. Tap a header to sort and a
/// row to see the whole specimen.
class ResultsPage extends StatefulWidget {
  const ResultsPage({
    super.key,
    required this.session,
    required this.search,
    required this.fields,
  });

  final CompanionSession session;
  final SpecimenSearch search;
  final List<SpecimenField> fields;

  @override
  State<ResultsPage> createState() => _ResultsPageState();
}

class _ResultsPageState extends State<ResultsPage> {
  var _sortColumn = 0;
  var _ascending = true;
  late var _rows = _load();

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_reload);
  }

  @override
  void dispose() {
    widget.session.removeListener(_reload);
    super.dispose();
  }

  void _reload() => setState(() => _rows = _load());

  List<SearchRow> _load() => widget.session.store.specimens.search(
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
      builder: (_) => SpecimenDetailPage(
        session: widget.session,
        specNum: _rows[row].specNum,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final configuration = widget.session.store.configuration.current;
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
class SpecimenDetailPage extends StatefulWidget {
  const SpecimenDetailPage({
    super.key,
    required this.session,
    required this.specNum,
  });

  final CompanionSession session;
  final int specNum;

  @override
  State<SpecimenDetailPage> createState() => _SpecimenDetailPageState();
}

class _SpecimenDetailPageState extends State<SpecimenDetailPage> {
  late var _specNum = widget.specNum;

  CompanionSession get _session => widget.session;

  @override
  void initState() {
    super.initState();
    _session.addListener(_changed);
  }

  @override
  void dispose() {
    _session.removeListener(_changed);
    super.dispose();
  }

  void _changed() =>
      setState(() => _specNum = _session.renumbered[_specNum] ?? _specNum);

  void _edit() {
    if (!_session.specimen.show(_specNum)) return;
    _session.specimen.startEdit();
    SpecimenEditPage.open(context, _session);
  }

  Future<void> _delete(String title) async {
    if (!await confirm(
      context,
      title: 'Delete specimen?',
      message: '$title\n\nIt is deleted on all your devices.',
      action: 'Delete',
    )) {
      return;
    }
    if (!mounted || !_session.specimen.show(_specNum)) return;
    Navigator.pop(context);
    _session.specimen.delete();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _session.sync,
    builder: (context, _) => _page(context),
  );

  Widget _page(BuildContext context) {
    final store = _session.store;
    final configuration = store.configuration.current;
    final row = store.specimens
        .search(
          const SpecimenSearch(),
          fields: SpecimenField.values,
          only: _specNum,
        )
        .firstOrNull;
    final theme = Theme.of(context);
    final title = row?.values.first ?? '';
    final canEdit = row != null && _session.canEdit;
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (canEdit) ...[
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(Icons.edit),
              onPressed: _edit,
            ),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(title),
            ),
          ],
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (row == null) const Text('This specimen has been deleted.'),
          if (canEdit && store.sync.isPending(_specNum))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                store.sync.isProvisional(_specNum)
                    ? 'Not sent yet: its sequence number may still change.'
                    : 'Not sent yet.',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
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
