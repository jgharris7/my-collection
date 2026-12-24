import 'configuration.dart';
import 'label_design.dart';
import 'month_year.dart';
import 'specimen.dart';
import 'specimen_field.dart';

/// Names that specimens do not hold themselves, from the reference tables.
class LabelNames {
  const LabelNames({
    this.periods = const {},
    this.nations = const {},
    this.states = const {},
  });

  /// Names of geologic times by index.
  final Map<String, String> periods;

  /// Abbreviations by [nationKey] and [stateKey].
  final Map<String, Abbreviations> nations;
  final Map<String, Abbreviations> states;

  static String nationKey(String nation) => nation.trim().toLowerCase();

  /// States of different nations can have the same name.
  static String stateKey(String nation, String state) =>
      '${nationKey(nation)}\n${state.trim().toLowerCase()}';
}

/// Such as "Pa." and "PA"; blank if there is none.
typedef Abbreviations = ({String medium, String short});

/// What can be put on a label: specimen fields, by column name, and a few more.
abstract final class LabelContent {
  static const text = 'Text';
  static const sequenceNumber = 'SpecNum';

  /// Place, city, county, state and nation, leaving out the missing ones.
  static const locality = 'Locality';

  static const stateMedium = 'StateMedium';
  static const stateShort = 'StateShort';
  static const nationMedium = 'NationMedium';
  static const nationShort = 'NationShort';

  static final _fields = {
    for (final field in SpecimenField.values) field.column: field,
  };

  /// Every kind of content with its label, leaving out hidden fields.
  static Map<String, String> choices(Configuration configuration) => {
    text: 'Fixed text',
    locality: 'Full locality',
    sequenceNumber: 'Sequence no.',
    for (final field in SpecimenField.values)
      if (configuration.isShown(field)) ...{
        field.column: configuration.labelOf(field),
        if (field == SpecimenField.nation) ...{
          nationMedium: '${configuration.labelOf(field)}, as USA',
          nationShort: '${configuration.labelOf(field)}, as US',
        },
        if (field == SpecimenField.state) ...{
          stateMedium: '${configuration.labelOf(field)}, as Pa.',
          stateShort: '${configuration.labelOf(field)}, as PA',
        },
      },
  };

  static String labelOf(String content, Configuration configuration) =>
      choices(configuration)[content] ??
      switch (_fields[content]) {
        final field? => configuration.labelOf(field),
        null => content,
      };

  /// What [element] shows, such as "City, State".
  static String describe(LabelElement element, Configuration configuration) => [
    labelOf(element.content, configuration),
    for (final field in element.joined) ...[
      field.separator,
      labelOf(field.content, configuration),
    ],
  ].join();

  /// The text [element] has for [specimen]: blank if every value is missing.
  static String textOf(
    LabelElement element,
    Specimen specimen, {
    LabelNames names = const LabelNames(),
  }) {
    final isText = element.content == text;
    var line = isText
        ? element.text
        : _valueOf(element.content, specimen, names);
    // Where fields are missing, the first separator after the last value is
    // used: "Middleburg, US", not "Middleburg,  US".
    String? separator;
    for (final field in element.joined) {
      separator ??= field.separator;
      final value = _valueOf(field.content, specimen, names);
      if (value.isEmpty) continue;
      line = line.isEmpty ? value : '$line$separator$value';
      separator = null;
    }
    return line.isEmpty || isText ? line : '${element.text}$line';
  }

  static String _valueOf(String content, Specimen specimen, LabelNames names) {
    final nation = _value(specimen[SpecimenField.nation]);
    final state = _value(specimen[SpecimenField.state]);
    final nationNames = names.nations[LabelNames.nationKey(nation)];
    final stateNames = names.states[LabelNames.stateKey(nation, state)];
    // The full name is better than nothing if there is no abbreviation.
    String abbreviated(String? abbreviation, String name) =>
        name.isEmpty || abbreviation == null || abbreviation.isEmpty
        ? name
        : abbreviation;
    return switch (content) {
      sequenceNumber => '${specimen.specNum ?? ''}',
      nationMedium => abbreviated(nationNames?.medium, nation),
      nationShort => abbreviated(nationNames?.short, nation),
      stateMedium => abbreviated(stateNames?.medium, state),
      stateShort => abbreviated(stateNames?.short, state),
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
          names.periods[specimen[SpecimenField.period].trim()] ?? '',
        final field && (SpecimenField.acquired || SpecimenField.valued) =>
          MonthYear.tryParse(specimen[field])?.toString() ??
              _value(specimen[field]),
        final field => _value(specimen[field]),
      },
    };
  }

  /// SASKlithic stored "-" when nothing was chosen.
  static String _value(String stored) {
    final value = stored.trim();
    return value == '-' ? '' : value;
  }
}
