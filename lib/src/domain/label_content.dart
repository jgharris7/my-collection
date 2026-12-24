import 'configuration.dart';
import 'label_design.dart';
import 'month_year.dart';
import 'specimen.dart';
import 'specimen_field.dart';

/// What can be put on a label: specimen fields, by column name, and a few more.
abstract final class LabelContent {
  static const text = 'Text';
  static const sequenceNumber = 'SpecNum';

  /// Place, city, county, state and nation, leaving out the missing ones.
  static const locality = 'Locality';

  static final _fields = {
    for (final field in SpecimenField.values) field.column: field,
  };

  /// Every kind of content with its label, leaving out hidden fields.
  static Map<String, String> choices(Configuration configuration) => {
    text: 'Fixed text',
    locality: 'Full locality',
    sequenceNumber: 'Sequence no.',
    for (final field in SpecimenField.values)
      if (configuration.isShown(field))
        field.column: configuration.labelOf(field),
  };

  static String labelOf(String content, Configuration configuration) =>
      choices(configuration)[content] ??
      switch (_fields[content]) {
        final field? => configuration.labelOf(field),
        null => content,
      };

  /// The text [element] has for [specimen]: blank if the value is missing.
  /// [periods] has the names of the geologic times by index.
  static String textOf(
    LabelElement element,
    Specimen specimen, {
    Map<String, String> periods = const {},
  }) {
    if (element.content == text) return element.text;
    final value = switch (element.content) {
      sequenceNumber => '${specimen.specNum ?? ''}',
      locality =>
        const [
              SpecimenField.place,
              SpecimenField.city,
              SpecimenField.county,
              SpecimenField.state,
              SpecimenField.nation,
            ]
            .map((field) => _value(specimen[field]))
            .where((part) => part.isNotEmpty)
            .join(', '),
      final column => switch (_fields[column]) {
        null => '',
        SpecimenField.period =>
          periods[specimen[SpecimenField.period].trim()] ?? '',
        final field && (SpecimenField.acquired || SpecimenField.valued) =>
          MonthYear.tryParse(specimen[field])?.toString() ??
              _value(specimen[field]),
        final field => _value(specimen[field]),
      },
    };
    return value.isEmpty ? '' : '${element.text}$value';
  }

  /// SASKlithic stored "-" when nothing was chosen.
  static String _value(String stored) {
    final value = stored.trim();
    return value == '-' ? '' : value;
  }
}
