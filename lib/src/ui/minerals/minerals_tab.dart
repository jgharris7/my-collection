import 'package:material_ui/material_ui.dart';

import '../../data/mineral_repository.dart';
import '../../domain/mineral.dart';
import '../../domain/rich_text.dart';
import '../common/data_grid.dart';
import '../common/dialogs.dart';
import '../common/form_inputs.dart';
import 'mineral_dialog.dart';

/// The mineral reference table.
class MineralsTab extends StatefulWidget {
  const MineralsTab({super.key, required this.repository, this.revision = 0});

  final MineralRepository repository;

  /// Changes when minerals were changed elsewhere, so the table reloads.
  final int revision;

  @override
  State<MineralsTab> createState() => _MineralsTabState();
}

class _MineralsTabState extends State<MineralsTab> {
  /// Null stands for the MinId column.
  static const List<MineralField?> _columns = [null, ...MineralField.values];

  final _find = TextEditingController();
  late List<Mineral> _minerals;
  MineralField? _sortBy = MineralField.name;
  var _ascending = true;
  int? _selected;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(MineralsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revision != oldWidget.revision) _reload();
  }

  @override
  void dispose() {
    _find.dispose();
    super.dispose();
  }

  void _reload() => _minerals = widget.repository.list(
    sortBy: _sortBy,
    ascending: _ascending,
    search: _find.text,
  );

  Mineral? get _selectedMineral =>
      _minerals.where((mineral) => mineral.id == _selected).firstOrNull;

  Future<void> _edit(Mineral mineral) async {
    final edited = await showMineralDialog(
      context,
      mineral: mineral,
      isNameTaken: (name) =>
          widget.repository.isNameTaken(name, exceptId: mineral.id),
    );
    if (edited == null || !mounted) return;
    setState(() {
      _selected = widget.repository.save(edited);
      _reload();
    });
  }

  Future<void> _delete(Mineral mineral) async {
    final name = mineral[MineralField.name];
    final uses = widget.repository.specimenCount(name);
    final confirmed = await confirm(
      context,
      title: 'Delete $name?',
      message:
          'It is removed from the reference table. This cannot be undone.'
          '${uses == 0 ? '' : '\n\n$uses specimens have this name; they are not changed.'}',
      action: 'Delete',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      widget.repository.delete(mineral.id!);
      _selected = null;
      _reload();
    });
  }

  String _cell(int row, int column) {
    final mineral = _minerals[row];
    return switch (_columns[column]) {
      null => '${mineral.id}',
      MineralField.formula => formulaToText(mineral[MineralField.formula]),
      MineralField.verified => mineral.verified ? 'Yes' : '',
      final field => mineral[field],
    };
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedMineral;
    final selectedRow = selected == null ? null : _minerals.indexOf(selected);
    return Column(
      children: [
        Expanded(
          child: DataGrid(
            columns: [
              for (final field in _columns)
                GridColumn(
                  label: field?.label ?? 'MinId',
                  width: switch (field) {
                    null => 70,
                    MineralField.name => 180,
                    MineralField.formula ||
                    MineralField.composition ||
                    MineralField.notes => 200,
                    MineralField.verified => 80,
                    _ => 120,
                  },
                ),
            ],
            rowCount: _minerals.length,
            cellText: _cell,
            sortColumn: _columns.indexOf(_sortBy),
            ascending: _ascending,
            onSort: (column) => setState(() {
              final chosen = _columns[column];
              _ascending = chosen != _sortBy || !_ascending;
              _sortBy = chosen;
              _reload();
            }),
            selectedRow: selectedRow,
            onSelect: (row, _) => setState(() => _selected = _minerals[row].id),
            onOpen: (row) => _edit(_minerals[row]),
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            spacing: 6,
            children: [
              Expanded(
                child: TextField(
                  controller: _find,
                  decoration: fieldDecoration('Find'),
                  onChanged: (_) => setState(_reload),
                ),
              ),
              Text('${_minerals.length} shown'),
              FilledButton.tonal(
                onPressed: () => _edit(const Mineral()),
                child: const Text('New'),
              ),
              FilledButton.tonal(
                onPressed: selected == null ? null : () => _delete(selected),
                child: const Text('Delete'),
              ),
              FilledButton.tonal(
                onPressed: selected == null ? null : () => _edit(selected),
                child: const Text('Edit'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
