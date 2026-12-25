import 'package:flutter/foundation.dart';

import 'specimen_field.dart';
import 'specimen_validator.dart';

/// The location fields, from the largest area to the smallest.
const locationFields = [
  SpecimenField.nation,
  SpecimenField.state,
  SpecimenField.county,
  SpecimenField.city,
  SpecimenField.place,
  SpecimenField.details,
];

/// Turns what the user typed into a SQL `LIKE` pattern for the whole value:
/// `*` stands for any text and `?` for one character. Returns null if there is
/// nothing to search for. Use it with `ESCAPE '\'`.
String? toLikePattern(String input) {
  final text = input.trim();
  if (text.isEmpty) return null;
  return text
      .replaceAllMapped(RegExp(r'[\\%_]'), (match) => '\\${match[0]}')
      .replaceAll('*', '%')
      .replaceAll('?', '_');
}

/// A smallest and largest number; either may be missing.
@immutable
class NumberRange {
  const NumberRange({this.min, this.max});

  /// Parses what the user typed; blank or unreadable text means no limit.
  factory NumberRange.parse(String min, String max) =>
      NumberRange(min: parseAmount(min), max: parseAmount(max));

  final double? min;
  final double? max;

  bool get isEmpty => min == null && max == null;
}

/// What to look for: a pattern for text fields and a range for number fields.
/// A specimen must match all of them. Blank ones are ignored.
@immutable
class SpecimenSearch {
  const SpecimenSearch({this.patterns = const {}, this.ranges = const {}});

  /// What the user typed, which may contain `*` and `?`.
  final Map<SpecimenField, String> patterns;
  final Map<SpecimenField, NumberRange> ranges;

  bool get isEmpty =>
      patterns.values.every((text) => toLikePattern(text) == null) &&
      ranges.values.every((range) => range.isEmpty);
}

/// The fields the phone app searches by and shows in its table, in order.
@immutable
class SearchSettings {
  const SearchSettings({
    this.searchFields = defaultSearchFields,
    this.tableFields = defaultTableFields,
  });

  static const defaultSearchFields = [
    SpecimenField.specId,
    SpecimenField.name,
    ...locationFields,
    SpecimenField.mass,
  ];

  static const defaultTableFields = [
    SpecimenField.specId,
    SpecimenField.name,
    SpecimenField.associations,
    ...locationFields,
    SpecimenField.mass,
  ];

  /// Reads [json] as written by [toJson]. Unknown fields are skipped; an empty
  /// or missing list means the default one.
  factory SearchSettings.fromJson(Object? json) {
    List<SpecimenField> read(String key, List<SpecimenField> fallback) {
      final names = json is Map ? json[key] : null;
      final fields = [
        if (names is List)
          for (final name in names)
            ?SpecimenField.values.where((f) => f.name == name).firstOrNull,
      ];
      return fields.isEmpty ? fallback : fields.toSet().toList();
    }

    return SearchSettings(
      searchFields: read('search', defaultSearchFields),
      tableFields: read('table', defaultTableFields),
    );
  }

  final List<SpecimenField> searchFields;
  final List<SpecimenField> tableFields;

  Map<String, Object> toJson() => {
    'search': [for (final field in searchFields) field.name],
    'table': [for (final field in tableFields) field.name],
  };

  SearchSettings copyWith({
    List<SpecimenField>? searchFields,
    List<SpecimenField>? tableFields,
  }) => SearchSettings(
    searchFields: searchFields ?? this.searchFields,
    tableFields: tableFields ?? this.tableFields,
  );
}
