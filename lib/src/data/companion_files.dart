import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../domain/specimen_search.dart';
import 'app_database.dart';
import 'collection_store.dart';
import 'companion_storage.dart';
import 'sync/sync_links.dart';

/// The phone app's files in its own folder (iPhone, Android).
class CompanionFiles implements CompanionStorage {
  CompanionFiles(this.folder);

  final String folder;

  String get databasePath => p.join(folder, 'collection.db');
  File get _settingsFile => File(p.join(folder, 'search_settings.json'));

  @override
  bool get hasDatabase => File(databasePath).existsSync();

  @override
  DateTime? get copiedAt =>
      hasDatabase ? File(databasePath).lastModifiedSync() : null;

  @override
  CollectionStore open() => CollectionStore(AppDatabase.open(databasePath));

  @override
  Future<CollectionStore> load(Uint8List bytes, {required String name}) async {
    Directory(folder).createSync(recursive: true);
    final incoming = File('$databasePath.partial');
    incoming.writeAsBytesSync(bytes, flush: true);
    try {
      AppDatabase.open(incoming.path).close(); // Checks and upgrades it.
    } on DatabaseException catch (error) {
      incoming.deleteSync();
      throw DatabaseException(error.message.replaceAll(incoming.path, name));
    } catch (_) {
      incoming.deleteSync();
      rethrow;
    }
    incoming.renameSync(databasePath);
    return open();
  }

  @override
  Uint8List read() => File(databasePath).readAsBytesSync();

  @override
  Future<void> flush() async {} // Written to disk by SQLite itself.

  File get _linksFile => File(p.join(folder, 'sync.json'));

  Map<String, dynamic> _readLinks() {
    try {
      return jsonDecode(_linksFile.readAsStringSync()) as Map<String, dynamic>;
    } on Object {
      return {}; // Not paired yet.
    }
  }

  @override
  SyncLink? linkOf(String collection) => readSyncLink(_readLinks()[collection]);

  @override
  void setLink(String collection, SyncLink? link) {
    final links = {..._readLinks(), collection: writeSyncLink(link)}
      ..removeWhere((_, value) => value == null);
    Directory(folder).createSync(recursive: true);
    File('${_linksFile.path}.partial')
      ..writeAsStringSync(jsonEncode(links), flush: true)
      ..renameSync(_linksFile.path);
  }

  @override
  SearchSettings get settings {
    try {
      return SearchSettings.fromJson(
        jsonDecode(_settingsFile.readAsStringSync()),
      );
    } on Object {
      return const SearchSettings(); // Missing or damaged: the defaults.
    }
  }

  @override
  set settings(SearchSettings settings) {
    Directory(folder).createSync(recursive: true);
    _settingsFile.writeAsStringSync(jsonEncode(settings.toJson()));
  }
}
