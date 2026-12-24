import 'package:material_ui/material_ui.dart';

import '../../data/collection_store.dart';
import '../../data/label_repository.dart';
import '../../domain/label_content.dart';
import '../../domain/label_design.dart';
import '../../domain/label_sheet.dart';
import '../../domain/specimen.dart';
import '../../domain/specimen_field.dart';
import '../../labels/label_fonts.dart';
import '../common/dialogs.dart';
import '../common/form_inputs.dart';
import 'color_field.dart';
import 'label_canvas.dart';
import 'length_field.dart';

/// Opens the designer, on the design called [name] if there is one. Returns the
/// name of the design last shown, so the caller can go on with it.
Future<String?> showLabelDesigner(
  BuildContext context, {
  required CollectionStore store,
  required LabelFonts fonts,
  Specimen? sample,
  String? name,
}) => showDialog<String>(
  context: context,
  barrierDismissible: false,
  builder: (_) => Dialog.fullscreen(
    child: LabelDesigner(
      store: store,
      fonts: fonts,
      sample: sample,
      name: name,
    ),
  ),
);

/// Label sizes to choose from, apart from those of pre-cut sheets.
const Map<String, ({double width, double height})> _plainSizes = {
  '3 × 2 in': (width: 3 * mmPerInch, height: 2 * mmPerInch),
  '3 × 1.5 in': (width: 3 * mmPerInch, height: 1.5 * mmPerInch),
  '2.5 × 1.5 in': (width: 2.5 * mmPerInch, height: 1.5 * mmPerInch),
  '2 × 1 in': (width: 2 * mmPerInch, height: mmPerInch),
  '5 × 3 in': (width: 5 * mmPerInch, height: 3 * mmPerInch),
  '70 × 40 mm': (width: 70, height: 40),
  '50 × 30 mm': (width: 50, height: 30),
};

final Map<String, ({double width, double height})> labelSizes = {
  ..._plainSizes,
  for (final MapEntry(:key, :value) in preCutSheets.entries)
    key: (width: value.labelWidth!, height: value.labelHeight!),
};

/// Places fields on a label by dragging, and saves designs by name.
class LabelDesigner extends StatefulWidget {
  const LabelDesigner({
    super.key,
    required this.store,
    required this.fonts,
    this.sample,
    this.name,
  });

  final CollectionStore store;
  final LabelFonts fonts;

  /// The specimen whose values are shown while designing.
  final Specimen? sample;
  final String? name;

  @override
  State<LabelDesigner> createState() => _LabelDesignerState();
}

class _LabelDesignerState extends State<LabelDesigner> {
  LabelRepository get _repository => widget.store.labels;

  late var _designs = _repository.designs();
  late var _saved =
      _designs.where((design) => design.name == widget.name).firstOrNull ??
      _designs.first;
  late var _design = _saved;
  late var _unit = _repository.settings.unit;
  late final _names = widget.store.lookups.labelNames();
  int? _selected;

  LabelElement? get _element =>
      _selected == null ? null : _design.elements[_selected!];

  String _nameOf(LabelElement element) =>
      LabelContent.describe(element, widget.store.configuration.current);

  void _show(LabelDesign design) => setState(() {
    _saved = _design = design;
    _selected = null;
  });

  Future<bool> _mayDiscard() async =>
      _design == _saved ||
      await confirm(
        context,
        title: 'Discard changes?',
        message: 'The changes to "${_design.name}" have not been saved.',
        action: 'Discard',
      );

  void _change(int index, LabelElement element) => setState(() {
    _design = _design.copyWith(
      elements: [..._design.elements]..[index] = element,
    );
  });

  void _changeSelected(LabelElement element) =>
      _change(_selected!, element.within(_design.width, _design.height));

  /// In the list of fields, for a line that is made of several.
  static const _cityLine = 'city line';

  void _add(String choice, [double x = 2, double y = 2]) => setState(() {
    final isLine = choice == _cityLine;
    final content = isLine ? SpecimenField.city.column : choice;
    final element = LabelElement(
      content: content,
      joined: [
        if (isLine) ...[
          (separator: ', ', content: SpecimenField.state.column),
          (separator: ' ', content: LabelContent.nationShort),
        ],
      ],
      text: content == LabelContent.text ? 'Text' : '',
      x: x,
      y: y,
      width: _design.width * (isLine ? 0.8 : 0.4),
      height: 5,
    ).within(_design.width, _design.height);
    _design = _design.copyWith(elements: [..._design.elements, element]);
    _selected = _design.elements.length - 1;
  });

  void _remove() => setState(() {
    _design = _design.copyWith(
      elements: [..._design.elements]..removeAt(_selected!),
    );
    _selected = null;
  });

  Future<String?> _askName(String title, String initial) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(title: title, initial: initial),
    );
    if (name == null || !mounted) return null;
    final exists = _designs.any(
      (design) => design.name.toLowerCase() == name.toLowerCase(),
    );
    if (exists &&
        !await confirm(
          context,
          title: 'Replace design?',
          message: 'There is already a design called "$name".',
          action: 'Replace',
        )) {
      return null;
    }
    return mounted ? name : null;
  }

  Future<void> _new() async {
    await NumberField.finishEditing();
    if (!mounted || !await _mayDiscard()) return;
    final name = await _askName('New label design', '');
    if (name == null) return;
    _store(
      LabelDesign(
        name: name,
        width: _design.width,
        height: _design.height,
        font: _design.font,
        color: _design.color,
        glows: _design.glows,
      ),
    );
  }

  Future<void> _save() async {
    await NumberField.finishEditing();
    if (mounted) _store(_design);
  }

  Future<void> _saveAs() async {
    await NumberField.finishEditing();
    if (!mounted) return;
    final name = await _askName('Save design as', _design.name);
    if (name != null) _store(_design.copyWith(name: name));
  }

  void _store(LabelDesign design) {
    _repository.saveDesign(design);
    _designs = _repository.designs();
    _show(design);
    showMessage(context, 'Saved "${design.name}"');
  }

  Future<void> _delete() async {
    final confirmed = await confirm(
      context,
      title: 'Delete design?',
      message: '"${_saved.name}" will be deleted. This cannot be undone.',
      action: 'Delete',
    );
    if (!confirmed || !mounted) return;
    _repository.deleteDesign(_saved.name);
    _designs = _repository.designs();
    _show(_designs.first);
  }

  Future<void> _choose(String name) async {
    if (name.isEmpty || name == _saved.name || !await _mayDiscard()) return;
    _show(_designs.firstWhere((design) => design.name == name));
  }

  Future<void> _close() async {
    await NumberField.finishEditing();
    if (!mounted || !await _mayDiscard() || !mounted) return;
    Navigator.pop(context, _saved.name);
  }

  void _setUnit(LengthUnit unit) {
    _repository.settings = _repository.settings.copyWith(unit: unit);
    setState(() => _unit = unit);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    child: Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _toolbar(),
          const Divider(height: 1),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 210, child: _palette()),
                const VerticalDivider(width: 1),
                Expanded(
                  child: ColoredBox(
                    color: Theme.of(context).colorScheme.surfaceContainerHigh,
                    child: LabelCanvas(
                      design: _design,
                      fonts: widget.fonts,
                      textOf: (element) => widget.sample == null
                          ? (element.content == LabelContent.text
                                ? element.text
                                : '')
                          : LabelContent.textOf(
                              element,
                              widget.sample!,
                              names: _names,
                            ),
                      nameOf: _nameOf,
                      selected: _selected,
                      onSelect: (index) => setState(() => _selected = index),
                      onChanged: _change,
                      onDropped: _add,
                    ),
                  ),
                ),
                const VerticalDivider(width: 1),
                SizedBox(width: 270, child: _properties()),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _toolbar() => Padding(
    padding: const EdgeInsets.all(10),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Label designer', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(width: 8),
        SizedBox(
          width: 240,
          child: ValueDropdown(
            allowBlank: false,
            label: 'Design',
            value: _saved.name,
            items: {for (final design in _designs) design.name: design.name},
            onChanged: _choose,
          ),
        ),
        OutlinedButton(onPressed: _new, child: const Text('New design…')),
        FilledButton(onPressed: _save, child: const Text('Save')),
        OutlinedButton(onPressed: _saveAs, child: const Text('Save as…')),
        OutlinedButton(onPressed: _delete, child: const Text('Delete design')),
        OutlinedButton(onPressed: _close, child: const Text('Close')),
        if (_design != _saved) const Text('Modified'),
      ],
    ),
  );

  Widget _palette() {
    final choices = {
      _cityLine: 'City, state nation',
      ...LabelContent.choices(widget.store.configuration.current),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: Text(
            'Drag a field onto the label, or click it',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        Expanded(
          child: Material(
            type: MaterialType.transparency,
            child: ListView(
              key: const ValueKey('label fields'),
              children: [
                for (final MapEntry(:key, :value) in choices.entries)
                  Draggable<String>(
                    data: key,
                    dragAnchorStrategy: pointerDragAnchorStrategy,
                    // The list scrolls vertically on a touch screen.
                    affinity: Axis.horizontal,
                    feedback: Material(
                      elevation: 4,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(value),
                      ),
                    ),
                    child: ListTile(
                      key: ValueKey('add $key'),
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      leading: const Icon(Icons.drag_indicator, size: 18),
                      horizontalTitleGap: 4,
                      title: Text(value),
                      onTap: () => _add(key),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _properties() => SingleChildScrollView(
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Whole label',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            UnitSelector(unit: _unit, onChanged: _setUnit),
          ],
        ),
        ValueDropdown(
          allowBlank: false,
          label: 'Label size',
          value:
              labelSizes.entries
                  .where(
                    (size) =>
                        (size.value.width - _design.width).abs() < 0.05 &&
                        (size.value.height - _design.height).abs() < 0.05,
                  )
                  .firstOrNull
                  ?.key ??
              'Custom',
          items: {for (final name in labelSizes.keys) name: name},
          onChanged: (name) {
            if (labelSizes[name] case final size?) {
              _resize(size.width, size.height);
            }
          },
        ),
        _pair(
          _length(
            'Label width',
            _design.width,
            (value) => _resize(value, _design.height),
            min: 10,
            max: 450,
          ),
          _length(
            'Label height',
            _design.height,
            (value) => _resize(_design.width, value),
            min: 5,
            max: 450,
          ),
        ),
        ValueDropdown(
          allowBlank: false,
          label: 'Default font',
          value: _design.font.name,
          items: {for (final font in LabelFont.values) font.name: font.label},
          onChanged: (name) => setState(
            () => _design = _design.copyWith(
              font: LabelFont.values.asNameMap()[name],
            ),
          ),
        ),
        ColorField(
          label: 'Default text color',
          color: _design.color,
          enabled: !_design.glows,
          onChanged: (color) =>
              setState(() => _design = _design.copyWith(color: color)),
        ),
        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('Black background for fluorescent paper'),
          subtitle: const Text('Text is left unprinted, so the paper glows'),
          value: _design.glows,
          onChanged: (value) =>
              setState(() => _design = _design.copyWith(glows: value)),
        ),
        const Divider(),
        if (_element case final element?)
          ..._elementProperties(element)
        else
          const Text('Click a field on the label to change it.'),
      ],
    ),
  );

  void _resize(double width, double height) =>
      setState(() => _design = _design.resized(width, height));

  Widget _pair(Widget first, Widget second) => Row(
    spacing: 8,
    children: [
      Expanded(child: first),
      Expanded(child: second),
    ],
  );

  Widget _length(
    String label,
    double value,
    ValueChanged<double> onChanged, {
    double min = 0,
    double max = 450,
  }) => LengthField(
    label: label,
    value: value,
    unit: _unit,
    min: min,
    max: max,
    onChanged: onChanged,
  );

  /// A likely field to come after those already on the line.
  String _nextField(LabelElement element) {
    final used = {
      element.content,
      for (final field in element.joined) field.content,
    };
    return [
      SpecimenField.city.column,
      SpecimenField.state.column,
      LabelContent.nationShort,
    ].firstWhere(
      (content) => !used.contains(content),
      orElse: () => SpecimenField.nation.column,
    );
  }

  Widget _joinedField(LabelElement element, int index, JoinedField field) {
    void change(List<JoinedField> replacement) => _changeSelected(
      element.copyWith(
        joined: [...element.joined]
          ..replaceRange(index, index + 1, replacement),
      ),
    );
    final configuration = widget.store.configuration.current;
    // Two rows, so that the whole name of the field can be read.
    return Column(
      spacing: 8,
      children: [
        Row(
          children: [
            Expanded(
              child: ValueTextField(
                key: ValueKey(('separator', _selected, index)),
                label: 'Between',
                value: field.separator,
                revision: element.joined.length,
                onChanged: (text) =>
                    change([(separator: text, content: field.content)]),
              ),
            ),
            IconButton(
              tooltip: 'Take off this line',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close, size: 18),
              onPressed: () => change(const []),
            ),
          ],
        ),
        ValueDropdown(
          allowBlank: false,
          label: 'Then',
          value: field.content,
          items: {
            ...LabelContent.choices(configuration)..remove(LabelContent.text),
            field.content: LabelContent.labelOf(field.content, configuration),
          },
          onChanged: (content) =>
              change([(separator: field.separator, content: content)]),
        ),
      ],
    );
  }

  List<Widget> _elementProperties(LabelElement element) => [
    Text(_nameOf(element), style: Theme.of(context).textTheme.titleMedium),
    ValueTextField(
      key: ValueKey(('text', _selected)),
      label: element.content == LabelContent.text ? 'Text' : 'Text before',
      value: element.text,
      revision: 0,
      onChanged: (text) => _changeSelected(element.copyWith(text: text)),
    ),
    for (final (index, field) in element.joined.indexed)
      _joinedField(element, index, field),
    Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        onPressed: () => _changeSelected(
          element.copyWith(
            joined: [
              ...element.joined,
              (separator: ', ', content: _nextField(element)),
            ],
          ),
        ),
        icon: const Icon(Icons.add, size: 18),
        label: const Text('Add a field to this line'),
      ),
    ),
    ValueDropdown(
      allowBlank: false,
      label: 'Font',
      value: element.font?.name ?? 'default',
      items: {
        'default': 'Default (${_design.font.label})',
        for (final font in LabelFont.values) font.name: font.label,
      },
      onChanged: (name) => _changeSelected(
        element.copyWith(font: () => LabelFont.values.asNameMap()[name]),
      ),
    ),
    ColorField(
      label: 'Text color',
      color: element.color,
      defaultColor: _design.color,
      enabled: !_design.glows,
      onChanged: (color) =>
          _changeSelected(element.copyWith(color: () => color)),
    ),
    Row(
      spacing: 8,
      children: [
        Expanded(
          child: NumberField(
            key: ValueKey(('size', _selected)),
            label: 'Type size',
            suffix: 'pt',
            value: element.fontSize,
            min: LabelElement.smallestType,
            max: LabelElement.largestType,
            onChanged: (size) =>
                _changeSelected(element.copyWith(fontSize: size)),
          ),
        ),
        IconButton(
          tooltip: 'Bold',
          isSelected: element.bold,
          icon: const Icon(Icons.format_bold),
          onPressed: () =>
              _changeSelected(element.copyWith(bold: !element.bold)),
        ),
        IconButton(
          tooltip: 'Italic',
          isSelected: element.italic,
          icon: const Icon(Icons.format_italic),
          onPressed: () =>
              _changeSelected(element.copyWith(italic: !element.italic)),
        ),
      ],
    ),
    SegmentedButton<LabelAlign>(
      showSelectedIcon: false,
      segments: const [
        ButtonSegment(
          value: LabelAlign.left,
          icon: Icon(Icons.format_align_left),
          tooltip: 'Align left',
        ),
        ButtonSegment(
          value: LabelAlign.center,
          icon: Icon(Icons.format_align_center),
          tooltip: 'Centre',
        ),
        ButtonSegment(
          value: LabelAlign.right,
          icon: Icon(Icons.format_align_right),
          tooltip: 'Align right',
        ),
      ],
      selected: {element.align},
      onSelectionChanged: (selection) =>
          _changeSelected(element.copyWith(align: selection.single)),
    ),
    _pair(
      _length(
        'From left',
        element.x,
        (value) => _changeSelected(element.copyWith(x: value)),
      ),
      _length(
        'From top',
        element.y,
        (value) => _changeSelected(element.copyWith(y: value)),
      ),
    ),
    _pair(
      _length(
        'Box width',
        element.width,
        (value) => _changeSelected(element.copyWith(width: value)),
        min: LabelElement.minSide,
      ),
      _length(
        'Box height',
        element.height,
        (value) => _changeSelected(element.copyWith(height: value)),
        min: LabelElement.minSide,
      ),
    ),
    Text(
      'Text that does not fit its box is printed smaller. '
      'A missing value is left blank.',
      style: Theme.of(context).textTheme.bodySmall,
    ),
    OutlinedButton.icon(
      onPressed: _remove,
      icon: const Icon(Icons.delete_outline),
      label: const Text('Remove from label'),
    ),
  ];
}

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.initial});

  final String title;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _accept() {
    final name = _name.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, name);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _name,
      autofocus: true,
      decoration: fieldDecoration('Design name'),
      onSubmitted: (_) => _accept(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _accept, child: const Text('OK')),
    ],
  );
}
