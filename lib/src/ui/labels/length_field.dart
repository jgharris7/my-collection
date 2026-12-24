import 'package:material_ui/material_ui.dart';

import '../../data/label_repository.dart';
import '../common/form_inputs.dart';

/// Edits a number. Reports it on Enter or on leaving the field; anything that
/// is not a number in range is put back.
class NumberField extends StatefulWidget {
  const NumberField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    required this.min,
    required this.max,
    this.decimals = 2,
    this.suffix = '',
  });

  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final double min;
  final double max;
  final int decimals;
  final String suffix;

  /// Makes a field being typed in report its value.
  static Future<void> finishEditing() async {
    FocusManager.instance.primaryFocus?.unfocus();
    // Focus changes are reported after the current event.
    await Future<void>.delayed(Duration.zero);
  }

  @override
  State<NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<NumberField> {
  late final _text = TextEditingController(text: _format());
  late final _focus = FocusNode()..addListener(_focusChanged);

  /// Without trailing zeros.
  String _format() {
    final text = widget.value.toStringAsFixed(widget.decimals);
    return text.contains('.') ? text.replaceFirst(RegExp(r'\.?0+$'), '') : text;
  }

  @override
  void didUpdateWidget(NumberField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value || widget.suffix != oldWidget.suffix) {
      _text.text = _format();
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  void _focusChanged() {
    if (!_focus.hasFocus) _commit();
  }

  void _commit() {
    // Unchanged text must not round the stored value.
    if (!mounted || _text.text == _format()) return;
    final value = double.tryParse(_text.text.trim().replaceAll(',', '.'));
    if (value != null &&
        value.isFinite &&
        value >= widget.min &&
        value <= widget.max) {
      widget.onChanged(value);
    }
    _text.text = _format();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _text,
    focusNode: _focus,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: fieldDecoration(widget.label)
        .copyWith(suffixText: widget.suffix),
    onSubmitted: (_) => _commit(),
  );
}

/// Edits a length, kept in millimetres, in the unit the user chose.
class LengthField extends StatelessWidget {
  const LengthField({
    super.key,
    required this.label,
    required this.value,
    required this.unit,
    required this.onChanged,
    this.min = 0,
    this.max = 1200,
  });

  final String label;
  final double value;
  final LengthUnit unit;
  final ValueChanged<double> onChanged;
  final double min;
  final double max;

  @override
  Widget build(BuildContext context) => NumberField(
    label: label,
    value: value / unit.millimetres,
    min: min / unit.millimetres,
    max: max / unit.millimetres,
    decimals: unit.decimals,
    suffix: unit.label,
    onChanged: (value) => onChanged(value * unit.millimetres),
  );
}

/// Chooses inches or millimetres.
class UnitSelector extends StatelessWidget {
  const UnitSelector({super.key, required this.unit, required this.onChanged});

  final LengthUnit unit;
  final ValueChanged<LengthUnit> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<LengthUnit>(
    showSelectedIcon: false,
    segments: [
      for (final unit in LengthUnit.values)
        ButtonSegment(value: unit, label: Text(unit.label)),
    ],
    selected: {unit},
    onSelectionChanged: (selection) => onChanged(selection.single),
  );
}
