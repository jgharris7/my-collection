import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/month_year.dart';

InputDecoration fieldDecoration(
  String label, {
  String? error,
  Widget? suffixIcon,
}) => InputDecoration(
  labelText: label,
  errorText: error,
  suffixIcon: suffixIcon,
  isDense: true,
  border: const OutlineInputBorder(),
);

/// A text field that reloads its text when [revision] changes. With
/// [suggestions] it offers autocomplete; any other text may still be entered.
class ValueTextField extends StatefulWidget {
  const ValueTextField({
    super.key,
    required this.label,
    required this.value,
    required this.revision,
    required this.onChanged,
    this.suggestions,
    this.onSelected,
    this.enabled = true,
    this.error,
    this.maxLines = 1,
    this.expands = false,
  });

  final String label;
  final String value;
  final int revision;
  final ValueChanged<String> onChanged;
  final Iterable<String> Function(String query)? suggestions;
  final ValueChanged<String>? onSelected;
  final bool enabled;
  final String? error;
  final int? maxLines;
  final bool expands;

  @override
  State<ValueTextField> createState() => _ValueTextFieldState();
}

class _ValueTextFieldState extends State<ValueTextField> {
  late final _controller = TextEditingController(text: widget.value);
  final _focusNode = FocusNode();

  @override
  void didUpdateWidget(ValueTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revision != oldWidget.revision &&
        _controller.text != widget.value) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Widget _textField({bool dropdownIcon = false}) => TextField(
    controller: _controller,
    focusNode: _focusNode,
    readOnly: !widget.enabled,
    maxLines: widget.expands ? null : widget.maxLines,
    expands: widget.expands,
    textAlignVertical: widget.expands ? TextAlignVertical.top : null,
    onChanged: widget.onChanged,
    style: Theme.of(context).textTheme.bodyMedium,
    decoration: fieldDecoration(
      widget.label,
      error: widget.error,
      suffixIcon: dropdownIcon
          ? const Icon(Icons.arrow_drop_down, size: 20)
          : null,
    ).copyWith(alignLabelWithHint: widget.expands),
  );

  @override
  Widget build(BuildContext context) {
    final suggestions = widget.suggestions;
    if (suggestions == null || !widget.enabled) return _textField();
    return LayoutBuilder(
      builder: (context, constraints) => RawAutocomplete<String>(
        textEditingController: _controller,
        focusNode: _focusNode,
        optionsBuilder: (value) {
          final options = suggestions(value.text);
          // Nothing left to offer once the text is the only match.
          return options.length == 1 && options.single == value.text
              ? const []
              : options;
        },
        onSelected: (option) => (widget.onSelected ?? widget.onChanged)(option),
        fieldViewBuilder: (_, _, _, _) => _textField(dropdownIcon: true),
        optionsViewBuilder: (context, onSelected, options) => _OptionsList(
          width: constraints.maxWidth,
          options: options.toList(),
          onSelected: onSelected,
        ),
      ),
    );
  }
}

class _OptionsList extends StatelessWidget {
  const _OptionsList({
    required this.width,
    required this.options,
    required this.onSelected,
  });

  final double width;
  final List<String> options;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.topStart,
    child: Material(
      elevation: 4,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: 240, maxWidth: width),
        child: ListView.builder(
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          itemCount: options.length,
          itemBuilder: (context, index) => InkWell(
            onTap: () => onSelected(options[index]),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(options[index]),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A dropdown over [items], a map of stored value to label. A stored value that
/// is not among them is still shown, so old data is never hidden or lost.
class ValueDropdown extends StatelessWidget {
  const ValueDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.enabled = true,
    this.error,
    this.allowBlank = true,
  });

  final String label;
  final String value;
  final Map<String, String> items;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final String? error;

  /// Whether nothing may be chosen.
  final bool allowBlank;

  @override
  Widget build(BuildContext context) {
    // SASKlithic stored "-" when nothing was chosen.
    final selected = value == '-' ? '' : value;
    final entries = {
      if (allowBlank || selected.isEmpty) '': '',
      ...items,
      if (selected.isNotEmpty && !items.containsKey(selected))
        selected: selected,
    };
    return InputDecorator(
      isEmpty: selected.isEmpty,
      decoration: fieldDecoration(label, error: error),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: selected,
          isDense: true,
          isExpanded: true,
          style: Theme.of(context).textTheme.bodyMedium,
          disabledHint: Text(
            entries[selected]!,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          onChanged: enabled ? (value) => onChanged(value ?? '') : null,
          items: [
            for (final MapEntry(:key, :value) in entries.entries)
              DropdownMenuItem(
                value: key,
                child: Text(value, overflow: TextOverflow.ellipsis),
              ),
          ],
        ),
      ),
    );
  }
}

/// Edits a date as a month and a year. While only one of them is filled in it
/// reports text that is not a date, which validation then rejects.
class MonthYearField extends StatefulWidget {
  const MonthYearField({
    super.key,
    required this.label,
    required this.value,
    required this.revision,
    required this.onChanged,
    this.enabled = true,
    this.error,
  });

  final String label;
  final String value;
  final int revision;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final String? error;

  @override
  State<MonthYearField> createState() => _MonthYearFieldState();
}

class _MonthYearFieldState extends State<MonthYearField> {
  final _year = TextEditingController();
  int? _month;
  late String _original;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _original = widget.value;
    final date = MonthYear.tryParse(widget.value);
    _month = date?.month;
    _year.text = date?.year.toString() ?? '';
  }

  @override
  void didUpdateWidget(MonthYearField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revision != oldWidget.revision) _load();
  }

  @override
  void dispose() {
    _year.dispose();
    super.dispose();
  }

  void _report() {
    final month = _month;
    final year = _year.text.length == 4 ? int.tryParse(_year.text) : null;
    if (month == null && _year.text.isEmpty) {
      widget.onChanged('');
    } else if (month != null && year != null) {
      widget.onChanged(MonthYear(year, month).toStorage(previous: _original));
    } else {
      widget.onChanged('${_year.text}-${month ?? ''}');
    }
  }

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: ValueDropdown(
          label: '${widget.label} month',
          value: _month?.toString() ?? '',
          enabled: widget.enabled,
          error: widget.error,
          items: {
            for (final (index, name) in MonthYear.monthNames.indexed)
              '${index + 1}': name,
          },
          onChanged: (value) {
            setState(() => _month = int.tryParse(value));
            _report();
          },
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: TextField(
          controller: _year,
          readOnly: !widget.enabled,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(4),
          ],
          style: Theme.of(context).textTheme.bodyMedium,
          decoration: fieldDecoration('${widget.label} year'),
          onChanged: (_) => _report(),
        ),
      ),
    ],
  );
}
