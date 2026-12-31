import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:my_collection/src/data/app_database.dart';
import 'package:my_collection/src/data/collection_store.dart';
import 'package:my_collection/src/data/new_database.dart';
import 'package:my_collection/src/data/sync/sync_engine.dart';
import 'package:my_collection/src/data/sync/sync_records.dart';
import 'package:my_collection/src/data/sync/sync_schema.dart';
import 'package:my_collection/src/data/sync/sync_server.dart';
import 'package:path/path.dart' as p;

const testCollectionId = 'test-collection';

/// The sync service in memory, with the same rules as `server/`.
class MemorySyncServer implements SyncServer {
  final _records = <String, (RemoteRecord, String?)>{};
  var _version = 0;
  var _lastNumber = 0;

  bool get isEmpty => _records.isEmpty;

  /// Set to make every call fail.
  SyncException? failure;

  void _check() {
    if (failure case final failure?) throw failure;
  }

  @override
  Future<ChangesPage> changes(int after) async {
    _check();
    final records = [
      for (final (record, _) in _records.values)
        if (record.version > after) record,
    ]..sort((a, b) => a.version - b.version);
    return (
      records: records,
      version: _version,
      more: false,
      lastNumber: _lastNumber,
      behind: after > _version,
    );
  }

  @override
  Future<PushAnswer> push(
    List<OutgoingRecord> records, {
    int lastNumber = 0,
  }) async {
    _check();
    final versions = <String, int>{};
    final refused = <String, String?>{};
    final sent = {for (final record in records) record.id: record};
    for (final record in records) {
      final current = _records[record.id]?.$1.version;
      if (current != null && current != record.base) refused[record.id] = null;
    }
    int before;
    do {
      before = refused.length;
      for (final record in [
        ...records.where((r) => !refused.containsKey(r.id)),
      ]) {
        for (final (other, code) in _records.values) {
          if (other.id == record.id) continue;
          final leaves =
              sent.containsKey(other.id) && !refused.containsKey(other.id);
          if ((record.number != null && other.number == record.number) ||
              (record.code != null && code == record.code && !leaves)) {
            refused[record.id] = other.id;
          }
        }
      }
    } while (refused.length > before);
    _lastNumber = max(_lastNumber, lastNumber);
    for (final record in records.where((r) => !refused.containsKey(r.id))) {
      versions[record.id] = ++_version;
      _records[record.id] = (
        (
          id: record.id,
          kind: record.kind,
          version: _version,
          deleted: record.deleted,
          number: record.number,
          data: record.data,
        ),
        record.code,
      );
    }
    return (versions: versions, refused: refused);
  }

  @override
  Future<void> start() async => _check();
  @override
  Future<String> createCode() async {
    _check();
    return 'ABCD-2345';
  }

  final paired = <PairedDevice>[
    (id: 'pc', name: 'PC', lastSeen: DateTime(2026, 12, 31), current: true),
    (id: 'ph', name: 'Phone', lastSeen: DateTime(2026, 12, 30), current: false),
  ];
  @override
  Future<List<PairedDevice>> devices() async {
    _check();
    return [...paired];
  }

  @override
  Future<void> cancelDevice(String id) async =>
      paired.removeWhere((device) => device.id == id);
  @override
  void close() {}
}

/// The real service on this computer, or null if Node is not installed.
class LocalService {
  LocalService._(this._process, this.address, this._lines);

  final Process _process;
  final Uri address;
  final StreamIterator<String> _lines;

  static Future<LocalService?> start() async {
    final Process process;
    try {
      process = await Process.start('node', [
        '--no-warnings',
        'server/src/local.js',
        '--port',
        '0',
      ]);
    } on ProcessException {
      return null;
    }
    process.stderr.listen(stderr.add);
    final lines = StreamIterator(
      process.stdout.transform(utf8.decoder).transform(const LineSplitter()),
    );
    if (!await lines.moveNext()) throw StateError('The service did not start');
    final address = Uri.parse(lines.current.replaceFirst('READY ', ''));
    return LocalService._(process, address, lines);
  }

  /// The first is printed at the start; each line sent gives another.
  Future<String> code() async {
    await _lines.moveNext();
    final code = _lines.current.replaceFirst('CODE ', '');
    _process.stdin.writeln();
    return code;
  }

  void stop() => _process.kill();
}

/// Fails now and then: before the request arrives, or after it was carried out.
class UnreliableServer implements SyncServer {
  UnreliableServer(this._server, this._random, {this.rate = 0.2});

  final SyncServer _server;
  final Random _random;
  double rate;

  /// Everything the service was given.
  final accepted = <String>{};

  static const _failure = SyncException(SyncProblem.offline, 'no connection');

  Future<T> _call<T>(Future<T> Function() call) async {
    if (_random.nextDouble() < rate) throw _failure;
    final answer = await call();
    if (_random.nextDouble() < rate) throw _failure;
    return answer;
  }

  @override
  Future<ChangesPage> changes(int after) => _call(() => _server.changes(after));
  @override
  Future<PushAnswer> push(List<OutgoingRecord> records, {int lastNumber = 0}) =>
      _call(() async {
        final answer = await _server.push(records, lastNumber: lastNumber);
        for (final record in records) {
          if (answer.versions.containsKey(record.id)) accepted.add(record.data);
        }
        return answer;
      });
  @override
  Future<void> start() => _server.start();
  @override
  Future<String> createCode() => _server.createCode();
  @override
  Future<List<PairedDevice>> devices() => _server.devices();
  @override
  Future<void> cancelDevice(String id) => _server.cancelDevice(id);
  @override
  void close() => _server.close();
}

/// A new collection that is ready to receive the online one.
CollectionStore receivingStore(Directory folder, String name) {
  final path = p.join(folder.path, '$name.db');
  createDatabase(
    template: File('assets/empty_collection.db').readAsBytesSync(),
    destination: path,
  );
  return CollectionStore(AppDatabase.open(path))
    ..sync.prepareToReceive(testCollectionId);
}

extension SyncTesting on CollectionStore {
  Future<SyncOutcome> syncWith(SyncServer server) =>
      SyncEngine(database, server).run();

  /// Everything that is synced, by record id, to compare collections.
  Map<String, String> snapshot() {
    final records = SyncRecords(database.raw);
    try {
      return {
        for (final row in database.raw.select(
          'SELECT * FROM sync_record ORDER BY Id',
        ))
          row['Id'] as String: () {
            final data = records.read(
              row['Kind'] as String,
              row['LocalKey'] as String,
            );
            final keys = [...?data?.keys]..sort();
            return jsonEncode([
              row['Kind'],
              if (row['Kind'] == 'specimen') row['LocalKey'],
              for (final key in keys) [key, data![key]],
            ]);
          }(),
      };
    } finally {
      records.close();
    }
  }

  /// Whether sync knows every row of the collection, and no others.
  void checkSyncRecords() {
    for (final (:kind, :table, key: _) in [
      ...syncedTables,
      (kind: 'specimen', table: 'specimens', key: ''),
    ]) {
      final rows = database.raw
          .select('SELECT count(*) AS n FROM $table')
          .single['n'];
      final known = database.raw.select(
        'SELECT count(*) AS n FROM sync_record WHERE Kind = ?',
        [kind],
      ).single['n'];
      if (rows != known) throw StateError('$table: $rows rows, $known known');
    }
    final check = database.raw.select('PRAGMA foreign_key_check');
    if (check.isNotEmpty) throw StateError('Broken links: $check');
    final indexed = database.raw.select(
      'SELECT (SELECT count(*) FROM specimen_fts) = '
      '(SELECT count(*) FROM specimens) AS ok',
    );
    if (indexed.single['ok'] != 1) throw StateError('Search index is wrong');
  }
}
