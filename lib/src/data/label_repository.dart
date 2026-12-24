import 'dart:convert';

import '../domain/label_design.dart';
import '../domain/label_sheet.dart';
import 'app_database.dart';

enum LengthUnit {
  inch('in', 25.4, 3),
  mm('mm', 1, 2);

  const LengthUnit(this.label, this.millimetres, this.decimals);

  final String label;
  final double millimetres;
  final int decimals;
}

/// How labels were last printed.
class LabelSettings {
  const LabelSettings({
    this.unit = LengthUnit.inch,
    this.sheet = const LabelSheet(),
    this.outline = true,
    this.design = '',
  });

  final LengthUnit unit;
  final LabelSheet sheet;
  final bool outline;

  /// The name of the design last used.
  final String design;

  LabelSettings copyWith({
    LengthUnit? unit,
    LabelSheet? sheet,
    bool? outline,
    String? design,
  }) => LabelSettings(
    unit: unit ?? this.unit,
    sheet: sheet ?? this.sheet,
    outline: outline ?? this.outline,
    design: design ?? this.design,
  );
}

/// Keeps label designs and print settings in `config_data`, as JSON.
class LabelRepository {
  LabelRepository(this._database);

  final AppDatabase _database;

  static const _designKey = 'LabelDesign';
  static const _settingsKey = 'LabelSettings';

  /// The saved designs by name, or the standard one if there are none.
  List<LabelDesign> designs() {
    final saved = [
      for (final row in _database.raw.select(
        'SELECT config_arg, config_value FROM config_data '
        'WHERE config_key = ? ORDER BY config_arg COLLATE NOCASE',
        [_designKey],
      ))
        ?_tryRead(
          row['config_value'] as String,
          (json) => LabelDesign.fromJson(row['config_arg'] as String, json),
        ),
    ];
    return saved.isEmpty ? [LabelDesign.standard] : saved;
  }

  /// Saves [design], replacing any of the same name.
  void saveDesign(LabelDesign design) =>
      _write(_designKey, design.name, design.toJson());

  void deleteDesign(String name) => _delete(_designKey, name);

  LabelSettings get settings {
    final rows = _database.raw.select(
      'SELECT config_value FROM config_data WHERE config_key = ?',
      [_settingsKey],
    );
    return (rows.isEmpty
            ? null
            : _tryRead(
                rows.first['config_value'] as String,
                (json) => LabelSettings(
                  unit: LengthUnit.values.byName(json['unit'] as String),
                  sheet: LabelSheet.fromJson(
                    json['sheet'] as Map<String, dynamic>,
                  ),
                  outline: json['outline'] as bool,
                  design: json['design'] as String,
                ),
              )) ??
        const LabelSettings();
  }

  set settings(LabelSettings settings) => _write(_settingsKey, 'last', {
    'unit': settings.unit.name,
    'sheet': settings.sheet.toJson(),
    'outline': settings.outline,
    'design': settings.design,
  });

  /// Null for anything damaged, which is then treated as not there.
  T? _tryRead<T>(String text, T Function(Map<String, dynamic>) read) {
    try {
      return read(jsonDecode(text) as Map<String, dynamic>);
    } on Object {
      return null;
    }
  }

  void _write(String key, String name, Object json) =>
      _database.transaction(() {
        _delete(key, name);
        _database.raw.execute('INSERT INTO config_data VALUES (?, 0, ?, ?)', [
          key,
          name,
          jsonEncode(json),
        ]);
      });

  void _delete(String key, String name) => _database.raw.execute(
    'DELETE FROM config_data '
    'WHERE config_key = ? AND config_arg = ? COLLATE NOCASE',
    [key, name],
  );
}
