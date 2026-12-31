import '../domain/configuration.dart';
import '../domain/specimen_field.dart';
import 'app_database.dart';

/// Keeps the [Configuration] in `config_data`.
///
/// Lists use SASKlithic's own rows. Labels and hidden fields use keys of this
/// app, by column name: SASKlithic's (`SpecLbl`, `SpecFieldVis`) go by position
/// in a list that lacks the fields added for rocks and fossils.
class ConfigurationRepository {
  ConfigurationRepository(this._database);

  final AppDatabase _database;

  static const _labelKey = 'FieldLabel';
  static const _hiddenKey = 'FieldHidden';

  /// The placeholder for "nothing chosen" that starts every SASKlithic list.
  static const _placeholder = '-';

  static final listKeys = {
    SpecimenField.sizeClass: 'SizeClass',
    SpecimenField.acquiredBy: 'AcquiredBy',
    SpecimenField.status: 'Status',
    SpecimenField.condition: 'Condition',
    SpecimenField.color: 'Color',
    SpecimenField.form: 'Form',
    for (final (index, field) in Configuration.customFields.indexed)
      field: 'ListCustom[$index]',
  };

  late Configuration _current = _load();

  Configuration get current => _current;

  /// Reads it again after sync changed it.
  void reload() => _current = _load();

  Configuration _load() {
    final labels = _byColumn(_labelKey);
    final hidden = _byColumn(_hiddenKey);
    return Configuration(
      labels: {
        for (final field in SpecimenField.values) field: ?labels[field.column],
      },
      hidden: {
        for (final field in SpecimenField.values)
          if (hidden.containsKey(field.column)) field,
      },
      lists: {
        for (final MapEntry(key: field, value: key) in listKeys.entries)
          field: _list(key),
      },
    );
  }

  Map<String, String> _byColumn(String key) => {
    for (final row in _database.raw.select(
      'SELECT config_arg, config_value FROM config_data WHERE config_key = ?',
      [key],
    ))
      row['config_arg'] as String: row['config_value'] as String,
  };

  List<String> _list(String key) => [
    for (final row in _database.raw.select(
      'SELECT config_value FROM config_data WHERE config_key = ? '
      "AND config_arg = 'value' AND config_value NOT IN ('', ?) "
      'ORDER BY config_index',
      [key, _placeholder],
    ))
      row['config_value'] as String,
  ];

  /// Saves [configuration]. Specimens are not changed: one with a value that is
  /// no longer in a list keeps it.
  void save(Configuration configuration) {
    _database.transaction(() {
      _database.raw.execute(
        'DELETE FROM config_data WHERE config_key IN (?, ?)',
        [_labelKey, _hiddenKey],
      );
      for (final field in SpecimenField.values) {
        final label = configuration.labels[field]?.trim() ?? '';
        if (label.isNotEmpty && label != field.label) {
          _insert(_labelKey, 0, field.column, label);
        }
        if (!configuration.isShown(field)) {
          _insert(_hiddenKey, 0, field.column, '1');
        }
      }
      for (final MapEntry(key: field, value: key) in listKeys.entries) {
        final values = {
          _placeholder,
          for (final value in configuration.listOf(field))
            if (value.trim().isNotEmpty) value.trim(),
        };
        _database.raw.execute(
          'DELETE FROM config_data WHERE config_key = ? '
          "AND config_arg IN ('size', 'value')",
          [key],
        );
        _insert(key, 1, 'size', '${values.length}');
        for (final (index, value) in values.indexed) {
          _insert(key, index, 'value', value);
        }
      }
    });
    _current = _load();
  }

  void _insert(String key, int index, String argument, String value) =>
      _database.raw.execute('INSERT INTO config_data VALUES (?, ?, ?, ?)', [
        key,
        index,
        argument,
        value,
      ]);
}
