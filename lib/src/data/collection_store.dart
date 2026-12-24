import 'app_database.dart';
import 'location_repository.dart';
import 'lookup_repository.dart';
import 'mineral_repository.dart';
import 'photo_repository.dart';
import 'specimen_repository.dart';

/// The repositories over one open database.
class CollectionStore {
  CollectionStore(this.database)
    : specimens = SpecimenRepository(database),
      minerals = MineralRepository(database),
      locations = LocationRepository(database),
      lookups = LookupRepository(database),
      photos = PhotoRepository(database);

  final AppDatabase database;
  final SpecimenRepository specimens;
  final MineralRepository minerals;
  final LocationRepository locations;
  final LookupRepository lookups;
  final PhotoRepository photos;

  void close() => database.close();
}
