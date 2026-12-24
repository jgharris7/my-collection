import 'package:flutter/foundation.dart';

import 'specimen_field.dart';
import 'specimen_type.dart';

/// An immutable specimen record of any [SpecimenType].
///
/// Values are text, as in the database. Values that the current type does not
/// show are kept, so changing a specimen's type never discards data.
@immutable
class Specimen {
  Specimen({
    required this.type,
    this.specNum,
    this.flagged = false,
    Map<SpecimenField, String> values = const {},
  }) : _values = Map.unmodifiable({
         for (final MapEntry(:key, :value) in values.entries)
           if (value.isNotEmpty) key: value,
       });

  /// Sequence number, never reused; null until the specimen has been saved.
  final int? specNum;
  final SpecimenType type;
  final bool flagged;
  final Map<SpecimenField, String> _values;

  String operator [](SpecimenField field) => _values[field] ?? '';

  Map<SpecimenField, String> get values => _values;

  /// Best available title: a fossil may have only a scientific name.
  String get displayName {
    final name = this[SpecimenField.name];
    if (name.isNotEmpty) return name;
    return [
      this[SpecimenField.genus],
      this[SpecimenField.species],
    ].where((part) => part.isNotEmpty).join(' ');
  }

  Specimen withValue(SpecimenField field, String value) =>
      withValues({field: value});

  Specimen withValues(Map<SpecimenField, String> changes) => Specimen(
    specNum: specNum,
    type: type,
    flagged: flagged,
    values: {..._values, ...changes},
  );

  Specimen withType(SpecimenType type) =>
      Specimen(specNum: specNum, type: type, flagged: flagged, values: _values);

  /// An unsaved copy without the specimen number, which must be unique.
  Specimen duplicate() =>
      Specimen(type: type, values: {..._values}..remove(SpecimenField.specId));

  @override
  bool operator ==(Object other) =>
      other is Specimen &&
      other.specNum == specNum &&
      other.type == type &&
      other.flagged == flagged &&
      mapEquals(other._values, _values);

  @override
  int get hashCode => Object.hash(
    specNum,
    type,
    flagged,
    Object.hashAllUnordered(
      _values.entries.map((e) => Object.hash(e.key, e.value)),
    ),
  );
}
