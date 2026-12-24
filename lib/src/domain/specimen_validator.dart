import 'month_year.dart';
import 'specimen.dart';
import 'specimen_field.dart';
import 'specimen_type.dart';

/// Checks that need no database access. Returns a message per invalid field.
Map<SpecimenField, String> validateSpecimen(
  Specimen specimen, {
  Specimen? original,
}) {
  final errors = <SpecimenField, String>{};

  if (specimen[SpecimenField.specId].trim().isEmpty) {
    errors[SpecimenField.specId] = 'Specimen number is required';
  }
  if (specimen.displayName.trim().isEmpty) {
    errors[SpecimenField.name] = specimen.type == SpecimenType.fossil
        ? 'Enter a common name or a genus'
        : '${specimen.type.label} name is required';
  }

  // Values that came from the original database are not re-checked, so an old
  // irregular value never blocks an unrelated edit.
  bool changed(SpecimenField field) =>
      original == null || original[field] != specimen[field];

  for (final field in const [SpecimenField.cost, SpecimenField.value]) {
    final text = specimen[field];
    if (changed(field) && text.isNotEmpty && parseAmount(text) == null) {
      errors[field] = 'Enter an amount such as 25.00';
    }
  }
  for (final field in const [SpecimenField.acquired, SpecimenField.valued]) {
    final text = specimen[field];
    if (changed(field) && text.isNotEmpty && MonthYear.tryParse(text) == null) {
      errors[field] = 'Choose a month and a 4-digit year';
    }
  }
  return errors;
}

/// Parses an amount, accepting `$` and thousands separators.
double? parseAmount(String text) {
  final amount = double.tryParse(text.replaceAll(RegExp(r'[$,\s]'), ''));
  return amount == null || !amount.isFinite || amount < 0 ? null : amount;
}
