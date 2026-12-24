import '../domain/label_content.dart';
import '../domain/specimen.dart';
import '../domain/specimen_field.dart';
import '../domain/specimen_type.dart';
import 'app_database.dart';
import 'configuration_repository.dart';

/// An entry of the geologic time table.
typedef GeologicTime = ({int index, String name, String rank});

/// Supplies dropdown values and autocomplete suggestions.
class LookupRepository {
  LookupRepository(this._database);

  final AppDatabase _database;

  static const _limit = 50;

  List<GeologicTime> geologicTimes() => [
    for (final row in _database.raw.select(
      'SELECT time_index, stratigraphy, time_rank FROM geologic_time '
      'ORDER BY time_index',
    ))
      (
        index: row['time_index'] as int,
        name: row['stratigraphy'] as String,
        rank: row['time_rank'] as String,
      ),
  ];

  /// What labels need from the reference tables.
  LabelNames labelNames() {
    Abbreviations abbreviations(String prefix, Map<String, Object?> row) => (
      medium: (row['${prefix}_Mid'] as String? ?? '').trim(),
      short: (row['${prefix}_Short'] as String? ?? '').trim(),
    );
    return LabelNames(
      periods: {for (final time in geologicTimes()) '${time.index}': time.name},
      nations: {
        for (final row in _database.raw.select(
          'SELECT Nation, Nation_Mid, Nation_Short FROM nation '
          'WHERE Nation IS NOT NULL',
        ))
          LabelNames.nationKey(row['Nation'] as String): abbreviations(
            'Nation',
            row,
          ),
      },
      states: {
        for (final row in _database.raw.select(
          'SELECT Nation, State, State_Mid, State_Short FROM state '
          'WHERE Nation IS NOT NULL AND State IS NOT NULL',
        ))
          LabelNames.stateKey(row['Nation'] as String, row['State'] as String):
              abbreviations('State', row),
      },
    );
  }

  /// Suggestions for [field] matching [query], given the rest of the [context]
  /// being edited. Those starting with [query] come first.
  List<String> suggest(SpecimenField field, String query, Specimen context) {
    final nation = context[SpecimenField.nation].trim();
    final state = context[SpecimenField.state].trim();
    return switch (field) {
      SpecimenField.name => _suggestName(context.type, query),
      SpecimenField.associations => _suggestName(SpecimenType.mineral, query),
      SpecimenField.variety => _suggestVariety(context, query),
      SpecimenField.genus => _run(
        'SELECT genus AS v, 0 AS p FROM taxonomy '
        'UNION ALL SELECT Genus, 0 FROM fossil_details',
        query,
      ),
      SpecimenField.species => _run(
        'SELECT species AS v, 0 AS p FROM taxonomy '
        "WHERE ?1 = '' OR genus = ?1 COLLATE NOCASE "
        'UNION ALL SELECT Species, 0 FROM fossil_details '
        "WHERE ?1 = '' OR Genus = ?1 COLLATE NOCASE",
        query,
        [context[SpecimenField.genus].trim()],
      ),
      SpecimenField.rock => _suggestName(SpecimenType.rock, query),
      SpecimenField.formation => _run(
        'SELECT Formation AS v, 0 AS p FROM specimen_geology',
        query,
      ),
      SpecimenField.nation => _suggestNation(query),
      SpecimenField.state => _suggestState(nation, query),
      SpecimenField.city ||
      SpecimenField.county ||
      SpecimenField.place => _suggestWithin(field.column, nation, state, query),
      SpecimenField.color || SpecimenField.form => _run(
        'SELECT config_value AS v, 0 AS p FROM config_data '
        "WHERE config_key = ?1 AND config_arg = 'value' "
        'UNION ALL SELECT ${field.column}, 1 FROM specimens',
        query,
        [ConfigurationRepository.listKeys[field]],
      ),
      _ => const [],
    };
  }

  List<String> _suggestName(SpecimenType type, String query) => switch (type) {
    SpecimenType.mineral => _run(
      'SELECT Name AS v, 0 AS p FROM minerals '
      'UNION ALL SELECT AltName, 0 FROM minerals',
      query,
    ),
    SpecimenType.rock => _run(
      'SELECT Name AS v, 0 AS p FROM rocks '
      "UNION ALL SELECT Name, 0 FROM specimens WHERE SpecType = 'rock' "
      'UNION ALL SELECT Rock, 0 FROM fossil_details',
      query,
    ),
    SpecimenType.fossil => _run(
      'SELECT common_name AS v, 0 AS p FROM taxonomy '
      "UNION ALL SELECT Name, 0 FROM minerals WHERE MinStatus = 'Fossil' "
      "UNION ALL SELECT Name, 0 FROM specimens WHERE SpecType = 'fossil'",
      query,
    ),
  };

  /// Varieties already recorded for the same name, and for minerals also the
  /// comma-separated list in the reference table.
  List<String> _suggestVariety(Specimen context, String query) {
    final name = context[SpecimenField.name].trim();
    return _run(
      '''
      WITH RECURSIVE listed(rest) AS (
        SELECT Varieties || ',' FROM minerals
          WHERE ?2 = 'mineral' AND Varieties <> ''
            AND (?1 = '' OR Name = ?1 COLLATE NOCASE)
        UNION ALL
        SELECT substr(rest, instr(rest, ',') + 1) FROM listed WHERE rest <> ''
      )
      SELECT substr(rest, 1, instr(rest, ',') - 1) AS v, 0 AS p FROM listed
        WHERE rest <> ''
      UNION ALL
      SELECT Variety, 0 FROM specimens
        WHERE SpecType = ?2 AND (?1 = '' OR Name = ?1 COLLATE NOCASE)
      ''',
      query,
      [name, context.type.code],
    );
  }

  /// Also accepts abbreviations: "USA" suggests "United States".
  List<String> _suggestNation(String query) => {
    ..._byAbbreviation(
      'SELECT Nation AS v FROM nation WHERE '
      '(Nation_Mid = ?1 COLLATE NOCASE OR Nation_Short = ?1 COLLATE NOCASE)',
      [query.trim()],
    ),
    ..._run(
      'SELECT Nation AS v, 0 AS p FROM nation '
      'WHERE ifnull(Nation_NotValid, 0) = 0',
      query,
    ),
  }.toList();

  List<String> _suggestState(String nation, String query) => {
    ..._byAbbreviation(
      'SELECT State AS v FROM state WHERE '
      "(?2 = '' OR Nation = ?2 COLLATE NOCASE) AND "
      '(State_Mid = ?1 COLLATE NOCASE OR State_Short = ?1 COLLATE NOCASE)',
      [query.trim(), nation],
    ),
    ..._run(
      'SELECT State AS v, 0 AS p FROM state '
      "WHERE ?1 = '' OR Nation = ?1 COLLATE NOCASE",
      query,
      [nation],
    ),
  }.toList();

  /// Cities, counties or places in [nation], those in [state] first.
  List<String> _suggestWithin(
    String column,
    String nation,
    String state,
    String query,
  ) => _run(
    'SELECT $column AS v, '
    'CASE WHEN State = ?2 COLLATE NOCASE THEN 0 ELSE 1 END AS p '
    "FROM location WHERE ?1 = '' OR Nation = ?1 COLLATE NOCASE",
    query,
    [nation, state],
  );

  List<String> _byAbbreviation(String sql, List<Object?> parameters) =>
      parameters.first == ''
      ? const []
      : [
          for (final row in _database.raw.select(sql, parameters))
            row['v'] as String,
        ];

  /// Runs [source], which yields values `v` with priority `p`, and keeps the
  /// distinct ones containing [query].
  List<String> _run(
    String source,
    String query, [
    List<Object?> parameters = const [],
  ]) {
    final pattern = query.trim().replaceAllMapped(
      RegExp(r'[\\%_]'),
      (match) => '\\${match[0]}',
    );
    final contains = '?${parameters.length + 1}';
    final prefix = '?${parameters.length + 2}';
    return [
      for (final row in _database.raw.select(
        'SELECT v FROM (SELECT trim(v) AS v, min(p) AS p FROM ($source) '
        '  GROUP BY trim(v) COLLATE NOCASE) '
        "WHERE v NOT IN ('', '-') AND v LIKE $contains ESCAPE '\\' "
        "ORDER BY v LIKE $prefix ESCAPE '\\' DESC, p, v COLLATE NOCASE "
        'LIMIT $_limit',
        [...parameters, '%$pattern%', '$pattern%'],
      ))
        row['v'] as String,
    ];
  }

  static const _titlePrefix = 'Collection of ';

  /// The window title, kept in SASKlithic's GENERAL settings.
  String get collectionTitle {
    final rows = _database.raw.select(
      "SELECT config_value FROM config_data WHERE config_key = 'GENERAL' "
      "AND config_value LIKE '$_titlePrefix%'",
    );
    final title = rows.isEmpty ? '' : rows.first['config_value'] as String;
    return title.isEmpty || title.contains('<insert name here>')
        ? 'My Collection'
        : title;
  }

  void setCollectionOwner(String owner) => _database.transaction(() {
    final title = '$_titlePrefix${owner.trim()}';
    _database.raw.execute(
      'UPDATE config_data SET config_value = ? '
      "WHERE config_key = 'GENERAL' AND config_value LIKE '$_titlePrefix%'",
      [title],
    );
    if (_database.raw.updatedRows == 0) {
      _database.raw.execute(
        "INSERT INTO config_data VALUES ('GENERAL', 0, 'title', ?)",
        [title],
      );
    }
  });
}
