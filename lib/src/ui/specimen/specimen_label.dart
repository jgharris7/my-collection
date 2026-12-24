import '../../domain/specimen.dart';
import '../../domain/specimen_field.dart';

/// The text of a paper label for [specimen].
String specimenLabelText(Specimen specimen) {
  String join(List<SpecimenField> fields) => fields
      .map((field) => specimen[field])
      .where((text) => text.isNotEmpty)
      .join(', ');
  return [
    specimen.displayName,
    join([SpecimenField.variety]),
    if (specimen[SpecimenField.name].isNotEmpty)
      '${specimen[SpecimenField.genus]} ${specimen[SpecimenField.species]}'
          .trim(),
    if (specimen[SpecimenField.associations].isNotEmpty)
      'with ${specimen[SpecimenField.associations]}',
    join([SpecimenField.formation]),
    join([SpecimenField.place, SpecimenField.details]),
    join([
      SpecimenField.city,
      SpecimenField.county,
      SpecimenField.state,
      SpecimenField.nation,
    ]),
    specimen[SpecimenField.specId],
  ].where((line) => line.isNotEmpty).join('\n');
}
