import 'specimen_field.dart';
import 'specimen_type.dart';

/// The user's choices about fields: their labels, whether they are shown, and
/// the values allowed in those that take them from a list.
class Configuration {
  const Configuration({
    this.labels = const {},
    this.hidden = const {},
    this.lists = const {},
  });

  /// Only the labels that differ from the default.
  final Map<SpecimenField, String> labels;
  final Set<SpecimenField> hidden;
  final Map<SpecimenField, List<String>> lists;

  /// The ten custom fields, in order.
  static const customFields = [
    SpecimenField.locationCode,
    SpecimenField.numberAtLocation,
    SpecimenField.miscIdNotes,
    SpecimenField.hardness,
    SpecimenField.fluorescence,
    SpecimenField.chemTest,
    SpecimenField.properties,
    SpecimenField.dimensions,
    SpecimenField.c9,
    SpecimenField.mindatId,
  ];

  /// The fields that can have a list of allowed values. With an empty list any
  /// text may be entered.
  static const listFields = [
    SpecimenField.acquiredBy,
    SpecimenField.color,
    SpecimenField.condition,
    SpecimenField.form,
    SpecimenField.sizeClass,
    SpecimenField.status,
    ...customFields,
  ];

  /// Every specimen needs these, so they cannot be hidden.
  static const alwaysShown = {SpecimenField.specId, SpecimenField.name};

  bool isShown(SpecimenField field) =>
      alwaysShown.contains(field) || !hidden.contains(field);

  List<String> listOf(SpecimenField field) => lists[field] ?? const [];

  /// The label of [field]. The default one for the name depends on [type].
  String labelOf(SpecimenField field, [SpecimenType? type]) =>
      labels[field] ??
      (field != SpecimenField.name
          ? field.label
          : switch (type) {
              SpecimenType.mineral => 'Mineral',
              SpecimenType.rock => 'Rock',
              SpecimenType.fossil => 'Common name',
              null => field.label,
            });
}
