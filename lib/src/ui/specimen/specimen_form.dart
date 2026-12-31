import 'package:material_ui/material_ui.dart';

import '../../data/lookup_repository.dart';
import '../../domain/associations.dart';
import '../../domain/configuration.dart';
import '../../domain/specimen.dart';
import '../../domain/specimen_field.dart';
import '../../domain/specimen_type.dart';
import '../common/form_inputs.dart';
import 'specimen_controller.dart';
import 'specimen_form_layout.dart';

/// The fields of the shown specimen, laid out for its type.
class SpecimenForm extends StatelessWidget {
  const SpecimenForm({super.key, required this.controller});

  final SpecimenController controller;

  static const _narrowWidth = 520.0;

  @override
  Widget build(BuildContext context) {
    final specimen = controller.shown!;
    final configuration = controller.store.configuration.current;
    final sections = [
      for (final section in formLayoutFor(specimen.type))
        (
          title: section.title,
          rows: [
            for (final row in section.rows)
              if (row.where(configuration.isShown).toList() case final shown
                  when shown.isNotEmpty)
                shown,
          ],
        ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The number goes below the types if there is no room beside them.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _TypeSelector(controller: controller, type: specimen.type),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Sequence no. ${controller.sequenceNumber}'
                  '${controller.isProvisional ? ' (provisional)' : ''}',
                ),
              ),
            ],
          ),
          for (final section in sections)
            if (section.rows.isNotEmpty)
              _Section(
                title: section.title,
                children: [
                  for (final row in section.rows)
                    _FieldRow(
                      stacked: constraints.maxWidth < _narrowWidth,
                      children: [
                        for (final field in row)
                          _FieldInput(
                            key: ValueKey(field),
                            field: field,
                            specimen: specimen,
                            controller: controller,
                          ),
                      ],
                    ),
                ],
              ),
        ],
      ),
    );
  }
}

class _TypeSelector extends StatelessWidget {
  const _TypeSelector({required this.controller, required this.type});

  final SpecimenController controller;
  final SpecimenType type;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: SegmentedButton<SpecimenType>(
      segments: [
        for (final type in SpecimenType.values)
          ButtonSegment(value: type, label: Text(type.label)),
      ],
      selected: {type},
      onSelectionChanged: controller.isEditing
          ? (selection) => controller.setType(selection.single)
          : null,
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card.outlined(
    margin: const EdgeInsets.only(bottom: 10),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    ),
  );
}

class _FieldRow extends StatelessWidget {
  const _FieldRow({required this.children, this.stacked = false});

  final List<Widget> children;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    if (stacked && children.length > 1) {
      return Column(
        children: [
          for (final child in children)
            Padding(padding: const EdgeInsets.only(bottom: 10), child: child),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (index, child) in children.indexed) ...[
            if (index > 0) const SizedBox(width: 10),
            Expanded(child: child),
          ],
        ],
      ),
    );
  }
}

/// Chooses the right kind of input for one field.
class _FieldInput extends StatelessWidget {
  const _FieldInput({
    super.key,
    required this.field,
    required this.specimen,
    required this.controller,
  });

  final SpecimenField field;
  final Specimen specimen;
  final SpecimenController controller;

  Configuration get _configuration => controller.store.configuration.current;
  LookupRepository get _lookups => controller.store.lookups;
  String get _label => _configuration.labelOf(field, specimen.type);

  @override
  Widget build(BuildContext context) => switch (field) {
    _ when _configuration.listOf(field).isNotEmpty => _dropdown({
      for (final value in _configuration.listOf(field)) value: value,
    }),
    SpecimenField.period => _dropdown({
      for (final time in _lookups.geologicTimes())
        '${time.index}': '${time.name} (${time.rank})',
    }),
    SpecimenField.acquired || SpecimenField.valued => MonthYearField(
      label: _label,
      value: specimen[field],
      revision: controller.formRevision,
      enabled: controller.isEditing,
      error: controller.errors[field],
      onChanged: (value) => controller.setValue(field, value),
    ),
    SpecimenField.associations => _associations(),
    SpecimenField.name ||
    SpecimenField.variety ||
    SpecimenField.genus ||
    SpecimenField.species ||
    SpecimenField.formation ||
    SpecimenField.rock ||
    SpecimenField.nation ||
    SpecimenField.state ||
    SpecimenField.city ||
    SpecimenField.county ||
    SpecimenField.place ||
    SpecimenField.color ||
    SpecimenField.form => _text(autocomplete: true),
    _ => _text(),
  };

  Iterable<String> _suggest(String query) =>
      _lookups.suggest(field, query, controller.shown ?? specimen);

  Widget _text({bool autocomplete = false}) => ValueTextField(
    label: _label,
    value: specimen[field],
    revision: controller.formRevision,
    enabled: controller.isEditing,
    error: controller.errors[field],
    suggestions: autocomplete ? _suggest : null,
    onSelected: field == SpecimenField.place ? controller.choosePlace : null,
    onChanged: (value) => controller.setValue(field, value),
  );

  Widget _dropdown(Map<String, String> items) => ValueDropdown(
    label: _label,
    value: specimen[field],
    items: items,
    enabled: controller.isEditing,
    error: controller.errors[field],
    onChanged: (value) => controller.setValue(field, value),
  );

  Widget _associations() {
    final parts = splitAssociations(specimen[field]);
    return _AssociationFields(
      label: _configuration.labels[field] == null
          ? 'Associated mineral'
          : _label,
      parts: parts,
      revision: controller.formRevision,
      enabled: controller.isEditing,
      suggestions: _suggest,
      onChanged: (parts) => controller.setValue(field, joinAssociations(parts)),
    );
  }
}

/// Three autocomplete fields that are stored as one list.
class _AssociationFields extends StatefulWidget {
  const _AssociationFields({
    required this.label,
    required this.parts,
    required this.revision,
    required this.enabled,
    required this.suggestions,
    required this.onChanged,
  });

  final String label;
  final List<String> parts;
  final int revision;
  final bool enabled;
  final Iterable<String> Function(String) suggestions;
  final ValueChanged<List<String>> onChanged;

  @override
  State<_AssociationFields> createState() => _AssociationFieldsState();
}

class _AssociationFieldsState extends State<_AssociationFields> {
  // Held here because joining drops blanks: filling only the second field must
  // not move its text to the first while typing.
  late var _parts = [...widget.parts];

  @override
  void didUpdateWidget(_AssociationFields oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revision != oldWidget.revision) _parts = [...widget.parts];
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final fields = [
        for (var i = 0; i < associationSlots; i++)
          ValueTextField(
            label: '${widget.label} ${i + 1}',
            value: _parts[i],
            revision: widget.revision,
            enabled: widget.enabled,
            suggestions: widget.suggestions,
            onChanged: (value) {
              _parts[i] = value;
              widget.onChanged(_parts);
            },
          ),
      ];
      final isNarrow = constraints.maxWidth < SpecimenForm._narrowWidth;
      return Flex(
        direction: isNarrow ? Axis.vertical : Axis.horizontal,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: isNarrow
            ? fields
            : [for (final field in fields) Expanded(child: field)],
      );
    },
  );
}
