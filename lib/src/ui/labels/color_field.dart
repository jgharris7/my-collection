import 'package:material_ui/material_ui.dart';

import '../common/form_inputs.dart';

/// Colors that print well as text on white paper, as 0xRRGGBB.
const labelColors = {
  'Black': 0x000000,
  'Dark gray': 0x424242,
  'Gray': 0x757575,
  'Brown': 0x5D4037,
  'Dark red': 0x8B0000,
  'Red': 0xD32F2F,
  'Orange': 0xE65100,
  'Gold': 0xA67C00,
  'Green': 0x2E7D32,
  'Dark green': 0x1B4D1F,
  'Teal': 0x00695C,
  'Blue': 0x1565C0,
  'Navy': 0x0D1B5E,
  'Purple': 0x6A1B9A,
};

String _hex(int color) =>
    '#${color.toRadixString(16).padLeft(6, '0').toUpperCase()}';

String _nameOf(int color) =>
    labelColors.entries
        .where((entry) => entry.value == color)
        .firstOrNull
        ?.key ??
    _hex(color);

/// Shows a text color; a click chooses another.
class ColorField extends StatelessWidget {
  const ColorField({
    super.key,
    required this.label,
    required this.color,
    required this.onChanged,
    this.defaultColor,
    this.enabled = true,
  });

  final String label;

  /// As 0xRRGGBB. Null stands for [defaultColor].
  final int? color;

  /// If given, the choice to use this color, reported as null, is offered.
  final int? defaultColor;
  final ValueChanged<int?> onChanged;
  final bool enabled;

  Future<void> _choose(BuildContext context) async {
    final chosen = await showDialog<({int? color})>(
      context: context,
      builder: (_) => _ColorDialog(
        color: color ?? defaultColor ?? 0,
        offersDefault: defaultColor != null,
      ),
    );
    if (chosen != null) onChanged(chosen.color);
  }

  @override
  Widget build(BuildContext context) {
    final shown = color ?? defaultColor ?? 0;
    return InkWell(
      onTap: enabled ? () => _choose(context) : null,
      child: InputDecorator(
        decoration: fieldDecoration(label).copyWith(enabled: enabled),
        child: Row(
          spacing: 8,
          children: [
            _Swatch(shown, size: 18),
            Expanded(
              child: Text(
                color == null ? 'Default (${_nameOf(shown)})' : _nameOf(shown),
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.color, {required this.size});

  final int color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: Color(0xFF000000 | color),
      border: Border.all(color: Theme.of(context).colorScheme.outline),
      borderRadius: BorderRadius.circular(4),
    ),
  );
}

class _ColorDialog extends StatefulWidget {
  const _ColorDialog({required this.color, required this.offersDefault});

  final int color;
  final bool offersDefault;

  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  late final _code = TextEditingController(text: _hex(widget.color));
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _choose(int? color) => Navigator.pop(context, (color: color));

  void _acceptCode() {
    final match = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(_code.text.trim());
    if (match == null) {
      setState(() => _error = 'Enter six digits or letters A–F, as #1565C0');
    } else {
      _choose(int.parse(match[1]!, radix: 16));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Text color'),
    content: SizedBox(
      width: 320,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final MapEntry(:key, :value) in labelColors.entries)
                Tooltip(
                  message: key,
                  child: InkWell(
                    onTap: () => _choose(value),
                    child: _Swatch(value, size: 36),
                  ),
                ),
            ],
          ),
          TextField(
            controller: _code,
            decoration: fieldDecoration('Color code', error: _error),
            onSubmitted: (_) => _acceptCode(),
          ),
        ],
      ),
    ),
    actions: [
      if (widget.offersDefault)
        TextButton(
          onPressed: () => _choose(null),
          child: const Text('Use default'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _acceptCode, child: const Text('OK')),
    ],
  );
}
