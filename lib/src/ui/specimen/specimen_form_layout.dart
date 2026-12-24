import '../../domain/specimen_field.dart';
import '../../domain/specimen_type.dart';

/// A titled group of rows of fields.
typedef FormSection = ({String title, List<List<SpecimenField>> rows});

/// Which fields each type of specimen shows, and where.
List<FormSection> formLayoutFor(SpecimenType type) => [
  (title: 'Identification', rows: _identification[type]!),
  _locality,
  (
    title: 'Physical properties',
    rows: type == SpecimenType.mineral ? _mineralPhysical : _basicPhysical,
  ),
  (
    title: 'Other properties',
    rows: type == SpecimenType.mineral ? _mineralOther : _basicOther,
  ),
  _acquisition,
];

/// The label of [field], which for the name depends on the type.
String fieldLabel(SpecimenField field, SpecimenType type) =>
    field != SpecimenField.name
    ? field.label
    : switch (type) {
        SpecimenType.mineral => 'Mineral',
        SpecimenType.rock => 'Rock',
        SpecimenType.fossil => 'Common name',
      };

const _identification = {
  SpecimenType.mineral: [
    [SpecimenField.specId, SpecimenField.name],
    [SpecimenField.variety],
    [SpecimenField.associations],
  ],
  SpecimenType.rock: [
    [SpecimenField.specId, SpecimenField.name],
    [SpecimenField.variety, SpecimenField.formation, SpecimenField.period],
  ],
  SpecimenType.fossil: [
    [SpecimenField.specId, SpecimenField.name],
    [SpecimenField.genus, SpecimenField.species],
    [SpecimenField.period, SpecimenField.formation, SpecimenField.rock],
  ],
};

const FormSection _locality = (
  title: 'Locality',
  rows: [
    [SpecimenField.nation, SpecimenField.state],
    [SpecimenField.city, SpecimenField.county],
    [SpecimenField.place],
    [SpecimenField.details],
  ],
);

/// Condition, number at location and dimensions are not in the specification
/// but are in the original screen and hold existing data.
const _mineralPhysical = [
  [SpecimenField.sizeClass, SpecimenField.condition],
  [SpecimenField.mass, SpecimenField.crystalSize],
  [SpecimenField.color, SpecimenField.form],
];
const _basicPhysical = [
  [SpecimenField.sizeClass, SpecimenField.mass, SpecimenField.color],
];

const _mineralOther = [
  [SpecimenField.locationCode, SpecimenField.numberAtLocation],
  [SpecimenField.miscIdNotes, SpecimenField.hardness],
  [SpecimenField.fluorescence, SpecimenField.chemTest],
  [SpecimenField.properties, SpecimenField.dimensions],
  [SpecimenField.c9, SpecimenField.mindatId],
];
const _basicOther = [
  [SpecimenField.locationCode, SpecimenField.miscIdNotes],
  [SpecimenField.fluorescence, SpecimenField.chemTest],
  [SpecimenField.properties],
  [SpecimenField.c9, SpecimenField.mindatId],
];

const FormSection _acquisition = (
  title: 'Acquisition',
  rows: [
    [SpecimenField.acquiredBy, SpecimenField.status],
    [SpecimenField.from],
    [SpecimenField.cost, SpecimenField.acquired],
    [SpecimenField.value, SpecimenField.valued],
    [SpecimenField.placement],
  ],
);
