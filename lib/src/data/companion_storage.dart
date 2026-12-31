import 'dart:typed_data';

import '../domain/specimen_search.dart';
import 'collection_store.dart';
import 'sync/sync_links.dart';

/// Where the phone app keeps its copy of the collection, the key to sync it,
/// and its search settings.
abstract interface class CompanionStorage implements SyncLinks {
  bool get hasDatabase;

  /// When the copy was loaded, or null if there is none.
  DateTime? get copiedAt;

  CollectionStore open();

  /// Replaces the copy with [bytes], a database file called [name]. Throws
  /// `DatabaseException`, keeping the old copy, if it cannot be used.
  Future<CollectionStore> load(Uint8List bytes, {required String name});

  /// The copy as a database file.
  Uint8List read();

  /// Makes sure that what was changed in the copy is kept.
  Future<void> flush();

  SearchSettings get settings;
  set settings(SearchSettings settings);
}
