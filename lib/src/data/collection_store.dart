import 'app_database.dart';
import 'configuration_repository.dart';
import 'label_repository.dart';
import 'location_repository.dart';
import 'lookup_repository.dart';
import 'mineral_repository.dart';
import 'photo_repository.dart';
import 'specimen_repository.dart';
import 'sync/sync_repository.dart';

/// The repositories over one open database.
class CollectionStore {
  CollectionStore(this.database)
    : configuration = ConfigurationRepository(database),
      specimens = SpecimenRepository(database),
      minerals = MineralRepository(database),
      locations = LocationRepository(database),
      labels = LabelRepository(database),
      lookups = LookupRepository(database),
      photos = PhotoRepository(database),
      sync = SyncRepository(database);

  final AppDatabase database;
  final ConfigurationRepository configuration;
  final SpecimenRepository specimens;
  final MineralRepository minerals;
  final LocationRepository locations;
  final LabelRepository labels;
  final LookupRepository lookups;
  final PhotoRepository photos;
  final SyncRepository sync;

  void close() => database.close();
}
