import 'dart:convert';
import 'dart:typed_data';

import 'package:sqlite3/common.dart';

import '../app_database.dart';
import 'sync_records.dart';
import 'sync_repository.dart';
import 'sync_schema.dart';
import 'sync_server.dart';

/// What a sync did here.
class SyncOutcome {
  /// Records that other devices changed.
  int received = 0;
  int sent = 0;

  /// New sequence numbers by old one, of specimens added while offline.
  final renumbered = <int, int>{};
}

/// Makes the collection and the online one the same.
///
/// Each round fetches what other devices changed, merges it with changes made
/// here, and sends the result. The service refuses a change that is not based
/// on the latest version, so another round then merges again. All decisions
/// are made here; the service only keeps records.
class SyncEngine {
  SyncEngine(this._database, this._server, {this.canApply});

  final AppDatabase _database;
  final SyncServer _server;

  /// Asked just before changing the collection. If it says no, for example
  /// because the user is editing, sync stops and can be tried again later.
  final bool Function()? canApply;

  /// The service accepts at most 250 records at a time.
  static const _batchRecords = 200;
  static const _batchCharacters = 400000;
  static const _rounds = 12;

  CommonDatabase get _db => _database.raw;

  Future<SyncOutcome> run({void Function(SyncOutcome)? onProgress}) async {
    final outcome = SyncOutcome();
    // Sent first and together, so that they can exchange numbers.
    var first = const <String>{};
    var fruitless = 0;
    while (true) {
      await _receive(outcome);
      onProgress?.call(outcome);

      final batch = _database.transaction(() => _collect(first));
      if (batch.isEmpty) return outcome;
      final PushAnswer answer;
      try {
        answer = await _server.push([
          for (final change in batch) change.record,
        ], lastNumber: _lastNumber);
      } on SyncException catch (error) {
        if (error.problem != SyncProblem.busy || ++fruitless >= _rounds) {
          rethrow;
        }
        continue;
      }
      _database.transaction(() => _acknowledge(batch, answer));
      outcome.sent += answer.versions.length;
      onProgress?.call(outcome);

      first = {
        for (final MapEntry(key: id, value: holder) in answer.refused.entries)
          if (holder != null) ...[id, holder],
        // Several may each wait for the next.
        if (answer.versions.isEmpty) ...first,
      };
      fruitless = answer.versions.isEmpty ? fruitless + 1 : 0;
      if (fruitless >= _rounds) {
        throw const SyncException(
          SyncProblem.other,
          'Some changes could not be sent. They are kept here.',
        );
      }
    }
  }

  int get _lastNumber =>
      _db
              .select('SELECT LastNumber FROM specimen_sequence')
              .single['LastNumber']
          as int;

  // ---- Sending -------------------------------------------------------------

  List<({OutgoingRecord record, int revision})> _collect(Set<String> first) {
    final records = SyncRecords(_db);
    final batch = <({OutgoingRecord record, int revision})>[];
    var characters = 0;
    try {
      final changed = _db.select(
        'SELECT * FROM sync_record WHERE Changed > 0 '
        'ORDER BY Id NOT IN (SELECT value FROM json_each(?)), Kind, LocalKey '
        'LIMIT 2000',
        [jsonEncode(first.toList())],
      );
      for (final row in changed) {
        if (batch.length >= _batchRecords || characters > _batchCharacters) {
          break;
        }
        final kind = row['Kind'] as String;
        final id = row['Id'] as String;
        final version = row['Version'] as int;
        final data = records.read(kind, row['LocalKey'] as String);
        final neverSent = version == 0 && row['Sent'] == null;
        final base = _decode(row['Base']);
        if (data == null && neverSent) {
          _db.execute('DELETE FROM sync_record WHERE Id = ?', [id]);
          continue;
        }
        if (data != null && base != null && sameData(data, base)) {
          _db.execute(
            'UPDATE sync_record SET Changed = 0, ChangedAt = NULL WHERE Id = ?',
            [id],
          );
          continue;
        }
        final text = jsonEncode(data ?? const {});
        characters += text.length;
        _db.execute('UPDATE sync_record SET Sent = ? WHERE Id = ?', [
          _encode(text),
          id,
        ]);
        batch.add((
          revision: row['Changed'] as int,
          record: (
            id: id,
            kind: kind,
            base: version,
            deleted: data == null,
            number: kind == SyncRecords.specimen
                ? int.parse(row['LocalKey'] as String)
                : null,
            code: _codeOf(data),
            data: text,
          ),
        ));
      }
    } finally {
      records.close();
    }
    // Everything looked at was unchanged after all: there may be more.
    return batch.isEmpty &&
            _db
                .select('SELECT 1 FROM sync_record WHERE Changed > 0 LIMIT 1')
                .isNotEmpty
        ? _collect(first)
        : batch;
  }

  /// Compared by the service, and by the database here, ignoring case.
  static String? _codeOf(RecordData? data) => (data?['SpecId'] as String?)
      ?.replaceAllMapped(RegExp('[A-Z]'), (m) => m[0]!.toLowerCase());

  void _acknowledge(
    List<({OutgoingRecord record, int revision})> batch,
    PushAnswer answer,
  ) {
    final records = SyncRecords(_db);
    try {
      for (final (:record, :revision) in batch) {
        final version = answer.versions[record.id];
        if (version == null) continue;
        final row = _rowOf(record.id)!;
        if (record.deleted &&
            records.read(record.kind, row['LocalKey'] as String) == null) {
          _db.execute('DELETE FROM sync_record WHERE Id = ?', [record.id]);
          continue;
        }
        // Changed again while it was being sent: send it again.
        _db.execute(
          'UPDATE sync_record SET Version = ?1, Base = ?2, Sent = NULL, '
          'ChangedAt = CASE WHEN Changed = ?3 THEN NULL ELSE ChangedAt END, '
          'Changed = CASE WHEN Changed = ?3 THEN 0 ELSE Changed END '
          'WHERE Id = ?4',
          [version, _encode(record.data), revision, record.id],
        );
      }
      // If nobody else changed anything, there is no need to fetch these.
      final cursor = _cursor;
      final versions = answer.versions.values.toSet();
      if (versions.isNotEmpty &&
          Iterable.generate(
            versions.length,
            (i) => cursor + i + 1,
          ).every(versions.contains)) {
        _db.execute('UPDATE sync_state SET Cursor = ?', [
          cursor + versions.length,
        ]);
      }
    } finally {
      records.close();
    }
  }

  // ---- Receiving -----------------------------------------------------------

  int get _cursor =>
      _db.select('SELECT Cursor FROM sync_state').single['Cursor'] as int;

  Row? _rowOf(String id) =>
      _db.select('SELECT * FROM sync_record WHERE Id = ?', [id]).firstOrNull;

  Future<void> _receive(SyncOutcome outcome) async {
    final latest = <String, RemoteRecord>{};
    var after = _cursor;
    ChangesPage page;
    do {
      page = await _server.changes(after);
      if (page.behind) {
        throw const SyncException(
          SyncProblem.other,
          'The online collection went back to an earlier state. Turn sync off '
          'on this device and set it up again.',
        );
      }
      for (final record in page.records) {
        latest.remove(record.id);
        latest[record.id] = record;
      }
      after = page.version;
    } while (page.more);
    if (latest.isEmpty && after == _cursor && page.lastNumber <= _lastNumber) {
      return;
    }
    if (latest.values.any((record) => !SyncRecords.knows(record.kind))) {
      throw const SyncException(
        SyncProblem.outdated,
        'Another device uses a newer version of My Collection. Update the app '
        'on this device.',
      );
    }
    if (latest.isNotEmpty && !(canApply?.call() ?? true)) {
      throw const SyncException(
        SyncProblem.postponed,
        'Sync waits until the edit in progress is finished.',
      );
    }
    _database.transaction(() {
      _db.execute('UPDATE sync_state SET Tracking = 0');
      final merge = _Merge(_db, outcome);
      try {
        merge.apply(latest.values.toList(), page.lastNumber);
      } finally {
        merge.records.close();
      }
      _db
        ..execute('UPDATE sync_state SET Tracking = 1, Cursor = ?', [after])
        ..execute(
          'UPDATE specimen_sequence SET LastNumber = max(LastNumber, ?)',
          [page.lastNumber],
        );
    });
  }
}

/// Kept as UTF-8: as text it would take twice the space in the collection.
Uint8List _encode(String json) => utf8.encode(json);

RecordData? _decode(Object? json) => json == null
    ? null
    : jsonDecode(json is Uint8List ? utf8.decode(json) : json as String)
          as RecordData;

/// Merges records from the service with the collection, in one transaction.
class _Merge {
  _Merge(this._db, this._outcome);

  final CommonDatabase _db;
  final SyncOutcome _outcome;
  late final records = SyncRecords(_db);

  static const _specId = 'SpecId';

  Row? _rowOf(String id) =>
      _db.select('SELECT * FROM sync_record WHERE Id = ?', [id]).firstOrNull;

  void apply(List<RemoteRecord> incoming, int lastNumber) {
    var highest = lastNumber;
    for (final record in incoming) {
      if (record.number case final number? when number > highest) {
        highest = number;
      }
    }
    _db.execute(
      'UPDATE specimen_sequence SET LastNumber = max(LastNumber, ?)',
      [highest],
    );

    final toWrite = <_Planned>[];
    for (final record in incoming) {
      final row = _rowOf(record.id);
      if (row != null && record.version <= (row['Version'] as int)) continue;
      _outcome.received++;
      if (record.deleted) {
        _delete(record, row);
        // Its sequence number is not used again.
        if (record.number case final number?) _vacate(number, record.id);
      } else {
        toWrite.add(_plan(record, row));
      }
    }
    _makeRoom(toWrite);
    // First those that have the specimen number the service says they have.
    // Whoever is in their way took the number without knowing.
    toWrite.sort(
      (a, b) => a.ownSpecId == b.ownSpecId ? 0 : (a.ownSpecId ? 1 : -1),
    );
    for (final planned in toWrite) {
      _write(planned);
    }
  }

  void _issue(
    String recordId,
    SyncIssueType type, {
    String? field,
    Object? mine,
    Object? theirs,
  }) => _db.execute(
    'INSERT INTO sync_issue (RecordId, Type, Field, Mine, Theirs) '
    'VALUES (?, ?, ?, ?, ?)',
    [
      recordId,
      type.name,
      field,
      if (mine == null) null else jsonEncode(mine),
      if (theirs == null) null else jsonEncode(theirs),
    ],
  );

  void _delete(RemoteRecord record, Row? row) {
    if (row == null) return;
    final localKey = row['LocalKey'] as String;
    final local = records.read(record.kind, localKey);
    final base = _decode(row['Base']);
    final changedHere =
        (row['Changed'] as int) > 0 &&
        local != null &&
        (base == null || !sameData(local, base));
    if (!changedHere) {
      if (local != null) records.remove(record.kind, localKey);
      _db.execute('DELETE FROM sync_record WHERE Id = ?', [record.id]);
      return;
    }
    _db.execute(
      'UPDATE sync_record SET Version = ?, Base = ?, Sent = NULL WHERE Id = ?',
      [record.version, _encode('{}'), record.id],
    );
    _issue(record.id, SyncIssueType.keptDeletedElsewhere);
  }

  /// Decides what [record] should become here.
  _Planned _plan(RemoteRecord record, Row? row) {
    final theirs = _decode(record.data)!;
    if (row == null) {
      final fixedKey = record.kind == SyncRecords.setting
          ? record.id.substring('setting:'.length)
          : record.number?.toString();
      return _Planned(record, theirs, theirs, null, fixedKey);
    }
    final localKey = row['LocalKey'] as String;
    final local = records.read(record.kind, localKey);
    final base = _decode(row['Base']);
    final sent = _decode(row['Sent']);
    if ((row['Changed'] as int) == 0) {
      return _Planned(record, theirs, theirs, local, localKey);
    }
    if (local == null) {
      final known = sent == null || sent.isEmpty ? base : sent;
      if (known != null && sameData(known, theirs)) {
        // Only our own earlier change came back: it is still to be deleted.
        return _Planned(record, theirs, null, null, localKey);
      }
      _issue(record.id, SyncIssueType.restored);
      return _Planned(record, theirs, theirs, null, localKey);
    }
    final merged = <String, Object?>{};
    for (final field in {...local.keys, ...theirs.keys, ...?base?.keys}) {
      final mine = local[field];
      final other = theirs[field];
      if (sameValue(mine, other)) {
        merged[field] = other;
      } else if ((base != null && sameValue(other, base[field])) ||
          (sent != null && sameValue(other, sent[field]))) {
        merged[field] = mine; // Changed only here.
      } else if (base != null && sameValue(mine, base[field])) {
        merged[field] = other; // Changed only there.
      } else if (field == SyncRecords.photos) {
        merged[field] = {...?other as List?, ...?mine as List?}.toList();
      } else {
        merged[field] = other;
        _issue(
          record.id,
          SyncIssueType.field,
          field: field,
          mine: mine,
          theirs: other,
        );
      }
    }
    return _Planned(record, theirs, merged, local, localKey);
  }

  /// Takes specimen numbers away from specimens that are about to get another
  /// one, so that numbers can be passed on in any order.
  void _makeRoom(List<_Planned> toWrite) {
    for (final planned in toWrite) {
      if (planned.record.kind == SyncRecords.specimen &&
          planned.local != null &&
          !sameValue(planned.local![_specId], planned.data![_specId])) {
        _db.execute('UPDATE specimens SET SpecId = ? WHERE SpecNum = ?', [
          '~${planned.record.id}',
          int.parse(planned.localKey!),
        ]);
        planned.moved = true;
      }
    }
  }

  void _write(_Planned planned) {
    final _Planned(:record, :data, :local, :theirs) = planned;
    // An earlier record may have moved this one to another number.
    var localKey =
        _rowOf(record.id)?['LocalKey'] as String? ??
        planned.localKey ??
        _newLocalKey(record.kind);
    var result = data;
    if (data != null) {
      if (record.kind == SyncRecords.specimen) {
        localKey = _claimNumber(record, localKey, exists: local != null);
        result = _claimSpecId(planned, data, int.parse(localKey));
      }
      if (local == null || planned.moved || !sameData(local, result!)) {
        localKey = records.write(record.kind, localKey, result!);
      }
    }
    final isSame = result != null && sameData(result, theirs);
    _db
      ..execute(
        'INSERT OR IGNORE INTO sync_record (Kind, LocalKey, Id) VALUES (?, ?, ?)',
        [record.kind, localKey, record.id],
      )
      ..execute(
        'UPDATE sync_record SET Version = ?1, Base = ?2, Sent = NULL, '
        'Changed = CASE WHEN ?3 THEN 0 ELSE max(Changed, 1) END, '
        "ChangedAt = CASE WHEN ?3 THEN NULL ELSE ifnull(ChangedAt, strftime('%Y-%m-%dT%H:%M:%SZ', 'now')) END "
        'WHERE Id = ?4',
        [record.version, _encode(record.data), if (isSame) 1 else 0, record.id],
      );
  }

  /// Not the number of a row deleted here if that was not sent yet.
  String _newLocalKey(String kind) {
    final last = _lastKeys[kind] ??= _highestKey(kind);
    return '${_lastKeys[kind] = last + 1}';
  }

  /// The highest used key by kind: looking it up each time takes long.
  final _lastKeys = <String, int>{};

  int _highestKey(String kind) {
    final (:table, :key, kind: _) = syncedTables.firstWhere(
      (table) => table.kind == kind,
    );
    return _db
            .select(
              'SELECT max(ifnull((SELECT max($key) FROM $table), 0), ifnull((SELECT '
              'max(CAST(LocalKey AS INTEGER)) FROM sync_record WHERE Kind = ?), 0))',
              [kind],
            )
            .single
            .values
            .single
        as int;
  }

  /// Makes sure that [record] can have its sequence number here. A specimen
  /// that has it was added while offline, and gets the next free one.
  String _claimNumber(
    RemoteRecord record,
    String localKey, {
    required bool exists,
  }) {
    final number = record.number!;
    _vacate(number, record.id);
    if (exists && localKey != '$number') {
      _renumber(record.id, int.parse(localKey), number, tell: false);
    }
    return '$number';
  }

  /// Gives a specimen that was added here, but has the [number] of another one,
  /// the next free number.
  void _vacate(int number, String owner) {
    final occupant = _db.select(
      "SELECT Id FROM sync_record WHERE Kind = 'specimen' AND LocalKey = ? "
      'AND Id <> ?',
      ['$number', owner],
    ).firstOrNull;
    if (occupant == null) return;
    final last =
        _db
                .select('SELECT LastNumber FROM specimen_sequence')
                .single['LastNumber']
            as int;
    _renumber(occupant['Id'] as String, number, last + 1);
  }

  void _renumber(String id, int from, int to, {bool tell = true}) {
    final data = records.read(SyncRecords.specimen, '$from');
    if (data != null) {
      records.remove(SyncRecords.specimen, '$from');
      // Not a number the user chose, but the default one.
      if (data[_specId] == '$from') {
        data[_specId] = _holderOf('$to') == null ? '$to' : _otherSpecId('$to');
      }
      records.write(SyncRecords.specimen, '$to', data);
      // It may already have moved in this sync.
      final first = _outcome.renumbered.entries
          .where((entry) => entry.value == from)
          .firstOrNull
          ?.key;
      _outcome.renumbered[first ?? from] = to;
      if (tell) {
        _issue(id, SyncIssueType.renumbered, mine: from, theirs: to);
      }
    }
    _db
      ..execute('UPDATE sync_record SET LocalKey = ? WHERE Id = ?', ['$to', id])
      ..execute(
        'UPDATE specimen_sequence SET LastNumber = max(LastNumber, ?)',
        [to],
      );
  }

  int? _holderOf(String specId, [int? except]) =>
      _db.select(
            'SELECT SpecNum FROM specimens WHERE SpecId = ? COLLATE NOCASE '
            'AND SpecNum IS NOT ?',
            [specId, except],
          ).firstOrNull?['SpecNum']
          as int?;

  /// Like [taken], but not in use.
  String _otherSpecId(String taken) {
    for (var i = 2; ; i++) {
      if (_holderOf('$taken-$i') == null) return '$taken-$i';
    }
  }

  RecordData _claimSpecId(_Planned planned, RecordData data, int specNum) {
    final wanted = data[_specId] as String? ?? '';
    final holder = _holderOf(wanted, specNum);
    if (holder == null) return data;
    if (planned.ownSpecId) {
      final free = _otherSpecId(wanted);
      _issue(
        planned.record.id,
        SyncIssueType.renamed,
        mine: wanted,
        theirs: free,
      );
      return {...data, _specId: free};
    }
    final own =
        _db.select('SELECT SpecId FROM specimens WHERE SpecNum = ?', [
              holder,
            ]).single['SpecId']
            as String;
    final free = _otherSpecId(own);
    final id =
        _db.select(
              "SELECT Id FROM sync_record WHERE Kind = 'specimen' AND LocalKey = ?",
              ['$holder'],
            ).single['Id']
            as String;
    _db
      ..execute('UPDATE specimens SET SpecId = ? WHERE SpecNum = ?', [
        free,
        holder,
      ])
      ..execute(
        'UPDATE sync_record SET Changed = max(Changed, 1) WHERE Id = ?',
        [id],
      );
    _issue(id, SyncIssueType.renamed, mine: own, theirs: free);
    return data;
  }
}

/// A record from the service and what it will become here.
class _Planned {
  _Planned(this.record, this.theirs, this.data, this.local, this.localKey);

  final RemoteRecord record;
  final RecordData theirs;

  /// The merged values, or null to leave the record deleted here.
  final RecordData? data;

  /// The values it has here, or null if it is not here.
  final RecordData? local;
  final String? localKey;

  /// Whether its specimen number was taken away for the moment.
  bool moved = false;

  /// Whether its specimen number was changed here.
  bool get ownSpecId =>
      data != null && !sameValue(data!['SpecId'], theirs['SpecId']);
}
