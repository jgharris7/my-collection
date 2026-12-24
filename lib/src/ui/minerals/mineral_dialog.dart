import 'package:material_ui/material_ui.dart';

import '../../domain/mineral.dart';
import '../common/form_inputs.dart';

/// Edits [mineral]. Returns the new version, or null if cancelled.
Future<Mineral?> showMineralDialog(
  BuildContext context, {
  required Mineral mineral,
  required bool Function(String name) isNameTaken,
}) => showDialog<Mineral>(
  context: context,
  barrierDismissible: false,
  builder: (context) =>
      _MineralDialog(mineral: mineral, isNameTaken: isNameTaken),
);

class _MineralDialog extends StatefulWidget {
  const _MineralDialog({required this.mineral, required this.isNameTaken});

  final Mineral mineral;
  final bool Function(String name) isNameTaken;

  @override
  State<_MineralDialog> createState() => _MineralDialogState();
}

class _MineralDialogState extends State<_MineralDialog> {
  late final _values = {...widget.mineral.values};
  String? _nameError;

  void _apply() {
    final name = (_values[MineralField.name] ?? '').trim();
    // An unchanged name is accepted: the original table has a few repeats.
    final unchanged =
        widget.mineral.id != null &&
        name == widget.mineral[MineralField.name].trim();
    final error = name.isEmpty
        ? 'Name is required'
        : !unchanged && widget.isNameTaken(name)
        ? '"$name" is already in the table'
        : null;
    if (error != null) {
      setState(() => _nameError = error);
      return;
    }
    Navigator.pop(context, Mineral(id: widget.mineral.id, values: _values));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.mineral.id == null
          ? 'New mineral'
          : 'Edit ${widget.mineral[MineralField.name]}',
    ),
    content: SizedBox(
      width: 560,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          spacing: 10,
          children: [
            for (final field in MineralField.values)
              if (field == MineralField.verified)
                CheckboxListTile(
                  dense: true,
                  title: Text(field.label),
                  value: _values[field] == '1',
                  onChanged: (value) =>
                      setState(() => _values[field] = value! ? '1' : '0'),
                )
              else
                ValueTextField(
                  label: field.label,
                  value: _values[field] ?? '',
                  revision: 0,
                  maxLines: field == MineralField.notes ? 5 : 1,
                  error: field == MineralField.name ? _nameError : null,
                  onChanged: (value) => _values[field] = value,
                ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _apply, child: const Text('Apply')),
    ],
  );
}
