/// The kinds of specimen the collection can hold.
///
/// [code] is what is stored in the database (`specimen_type.Code`). To add a
/// new kind: add a value here, a form layout in `specimen_form_layout.dart`,
/// and a migration that inserts the row and any extra table it needs.
enum SpecimenType {
  mineral('mineral', 'Mineral'),
  rock('rock', 'Rock'),
  fossil('fossil', 'Fossil');

  const SpecimenType(this.code, this.label);

  final String code;
  final String label;

  static SpecimenType fromCode(String code) => values.firstWhere(
    (type) => type.code == code,
    orElse: () => throw ArgumentError.value(code, 'code', 'Unknown type'),
  );
}
