import '../domain/specimen.dart';
import '../domain/specimen_field.dart';
import 'app_database.dart';

/// Nations, states and the places within them.
class LocationRepository {
  LocationRepository(this._database);

  final AppDatabase _database;

  bool nationExists(String nation) => _exists(
    'SELECT 1 FROM nation WHERE Nation = ? COLLATE NOCASE',
    [nation.trim()],
  );

  bool stateExists(String nation, String state) => _exists(
    'SELECT 1 FROM state '
    'WHERE Nation = ? COLLATE NOCASE AND State = ? COLLATE NOCASE',
    [nation.trim(), state.trim()],
  );

  void addNation(String nation) => _database.raw.execute(
    'INSERT INTO nation (Nation) VALUES (?)',
    [nation.trim()],
  );

  void addState(String nation, String state) => _database.raw.execute(
    'INSERT INTO state (Nation, State) VALUES (?, ?)',
    [nation.trim(), state.trim()],
  );

  /// Adds the specimen's locality to the location table if it is new, and
  /// returns whether it was.
  ///
  /// A locality is not new if a known one agrees with everything that was
  /// entered: leaving the city blank for a known mine adds nothing.
  bool addPlaceIfNew(Specimen specimen) {
    String text(SpecimenField field) => specimen[field].trim();
    final nation = text(SpecimenField.nation);
    final state = text(SpecimenField.state);
    final city = text(SpecimenField.city);
    final county = text(SpecimenField.county);
    final place = text(SpecimenField.place);
    if (nation.isEmpty || (city.isEmpty && county.isEmpty && place.isEmpty)) {
      return false;
    }
    final known = _exists(
      'SELECT 1 FROM location WHERE Nation = ?1 COLLATE NOCASE '
      "AND (?2 = '' OR State = ?2 COLLATE NOCASE) "
      "AND (?3 = '' OR City = ?3 COLLATE NOCASE) "
      "AND (?4 = '' OR County = ?4 COLLATE NOCASE) "
      "AND (?5 = '' OR Mine = ?5 COLLATE NOCASE)",
      [nation, state, city, county, place],
    );
    if (known) return false;
    _database.raw.execute(
      'INSERT INTO location (Nation, State, City, County, Mine, MineLoc) '
      'VALUES (?, ?, ?, ?, ?, ?)',
      [nation, state, city, county, place, text(SpecimenField.details)],
    );
    return true;
  }

  /// The state, city and county recorded for [place], or null unless exactly
  /// one combination is known, so nothing is ever guessed.
  Map<SpecimenField, String>? localityOf(String place, {String nation = ''}) {
    final rows = _database.raw.select(
      "SELECT DISTINCT ifnull(Nation, '') AS Nation, ifnull(State, '') AS State, "
      "ifnull(City, '') AS City, ifnull(County, '') AS County FROM location "
      'WHERE Mine = ?1 COLLATE NOCASE '
      "AND (?2 = '' OR Nation = ?2 COLLATE NOCASE)",
      [place.trim(), nation.trim()],
    );
    if (rows.length != 1) return null;
    return {
      for (final field in const [
        SpecimenField.nation,
        SpecimenField.state,
        SpecimenField.city,
        SpecimenField.county,
      ])
        field: rows.single[field.column] as String,
    };
  }

  bool _exists(String sql, List<Object?> parameters) =>
      _database.raw.select('$sql LIMIT 1', parameters).isNotEmpty;
}
