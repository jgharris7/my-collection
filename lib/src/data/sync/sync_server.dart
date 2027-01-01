import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Must be the same as in `server/src/service.js`. Raise both when records
/// change in a way that older versions of the app would damage.
const syncProtocol = 1;

enum SyncProblem { offline, busy, unpaired, outdated, postponed, other }

/// Why sync did not finish, with a message for the user.
class SyncException implements Exception {
  const SyncException(this.problem, this.message);

  final SyncProblem problem;
  final String message;

  @override
  String toString() => message;
}

/// A record as the service holds it.
typedef RemoteRecord = ({
  String id,
  String kind,
  int version,
  bool deleted,
  int? number,
  String data,
});

typedef ChangesPage = ({
  List<RemoteRecord> records,
  int version,
  bool more,
  int lastNumber,
  bool behind,
});

/// A change to send, based on version [base] of the record.
typedef OutgoingRecord = ({
  String id,
  String kind,
  int base,
  bool deleted,
  int? number,
  String? code,
  String data,
});

/// The new version of each accepted record; and of each refused one, which
/// other record has its number, or null if there is a newer version of it.
typedef PushAnswer = ({
  Map<String, int> versions,
  Map<String, String?> refused,
});

typedef PairedDevice = ({
  String id,
  String name,
  DateTime lastSeen,
  bool current,
});

typedef Pairing = ({String key, String collection, bool empty});

/// The online side of sync.
abstract interface class SyncServer {
  /// Changes after version [after], a page at a time.
  Future<ChangesPage> changes(int after);
  Future<PushAnswer> push(List<OutgoingRecord> records, {int lastNumber = 0});

  /// Claims the right to upload the first collection.
  Future<void> start();
  Future<String> createCode();
  Future<List<PairedDevice>> devices();
  Future<void> cancelDevice(String id);
  void close();
}

/// The address as typed, made complete. Throws [FormatException] if it cannot
/// be one: only addresses on this computer may do without encryption.
Uri parseServerAddress(String text) {
  var address = text.trim();
  if (!address.contains('://')) address = 'https://$address';
  final uri = Uri.tryParse(address);
  final isLocal = const ['localhost', '127.0.0.1'].contains(uri?.host);
  if (uri == null ||
      uri.host.isEmpty ||
      !(isLocal || uri.host.contains('.')) ||
      !(uri.scheme == 'https' || (uri.scheme == 'http' && isLocal))) {
    throw const FormatException(
      'Enter the address of your sync service, such as '
      'my-collection-sync.example.workers.dev',
    );
  }
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
  );
}

class HttpSyncServer implements SyncServer {
  HttpSyncServer(this.address, this._key, {http.Client? client})
    : _client = client ?? http.Client();

  final Uri address;
  final String? _key;
  final http.Client _client;

  static const _timeout = Duration(seconds: 30);

  static Future<Pairing> pair(
    Uri address, {
    required String code,
    required String deviceName,
    http.Client? client,
  }) async {
    final server = HttpSyncServer(address, null, client: client);
    try {
      final answer = await server._call('POST', '/v1/pair', {
        'code': code,
        'name': deviceName,
      });
      return (
        key: answer['key'] as String,
        collection: answer['collection'] as String,
        empty: answer['empty'] as bool,
      );
    } on SyncException catch (error) {
      if (error.problem != SyncProblem.offline) rethrow;
      // A mistake in the address looks the same as no connection.
      throw SyncException(
        SyncProblem.offline,
        'There is no answer from ${address.host}. Check that this address is '
        'exactly the one shown on your other device, and that this device is '
        'connected to the internet.',
      );
    } finally {
      if (client == null) server.close();
    }
  }

  Future<Map<String, dynamic>> _call(
    String method,
    String path, [
    Object? body,
  ]) async {
    final request = http.Request(method, address.resolve(path))
      ..headers['x-protocol'] = '$syncProtocol';
    if (_key case final key?) {
      request.headers['authorization'] = 'Bearer $key';
    }
    if (body != null) {
      request
        ..headers['content-type'] = 'application/json'
        ..bodyBytes = utf8.encode(jsonEncode(body));
    }
    final http.Response response;
    try {
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(_timeout);
    } on Exception {
      throw const SyncException(
        SyncProblem.offline,
        'The sync service cannot be reached. Changes are kept here and are '
        'sent when there is a connection.',
      );
    }
    final Map<String, dynamic> answer;
    try {
      answer =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } on Object {
      throw SyncException(
        response.statusCode == 429 ? SyncProblem.busy : SyncProblem.other,
        response.statusCode == 429
            ? 'The daily limit of the sync service has been reached. Changes '
                  'are kept here and are sent later.'
            : 'There is no sync service at this address '
                  '(answer ${response.statusCode}). Check the address.',
      );
    }
    if (response.statusCode == 200) return answer;
    throw SyncException(switch (answer['error']) {
      'busy' => SyncProblem.busy,
      'unpaired' => SyncProblem.unpaired,
      'protocol' => SyncProblem.outdated,
      _ => SyncProblem.other,
    }, '${answer['message'] ?? 'The sync service failed.'}');
  }

  @override
  Future<ChangesPage> changes(int after) async {
    final answer = await _call('GET', '/v1/changes?after=$after');
    return (
      records: [
        for (final record in answer['records'] as List)
          (
            id: record['id'] as String,
            kind: record['kind'] as String,
            version: record['version'] as int,
            deleted: record['deleted'] == 1,
            number: record['number'] as int?,
            data: record['data'] as String,
          ),
      ],
      version: answer['version'] as int,
      more: answer['more'] as bool,
      lastNumber: answer['lastNumber'] as int,
      behind: answer['behind'] as bool,
    );
  }

  @override
  Future<PushAnswer> push(
    List<OutgoingRecord> records, {
    int lastNumber = 0,
  }) async {
    final answer = await _call('POST', '/v1/changes', {
      'lastNumber': lastNumber,
      'records': [
        for (final record in records)
          {
            'id': record.id,
            'kind': record.kind,
            'base': record.base,
            'deleted': record.deleted ? 1 : 0,
            'number': record.number,
            'code': record.code,
            'data': record.data,
          },
      ],
    });
    return (
      versions: (answer['versions'] as Map).cast<String, int>(),
      refused: {
        for (final refused in answer['rejected'] as List)
          refused['id'] as String: refused['holder'] as String?,
      },
    );
  }

  @override
  Future<void> start() => _call('POST', '/v1/start');

  @override
  Future<String> createCode() async =>
      (await _call('POST', '/v1/codes'))['code'] as String;

  @override
  Future<List<PairedDevice>> devices() async => [
    for (final device in (await _call('GET', '/v1/devices'))['devices'] as List)
      (
        id: device['id'] as String,
        name: device['name'] as String,
        lastSeen: DateTime.fromMillisecondsSinceEpoch(
          (device['last_seen'] as int) * 1000,
        ),
        current: device['current'] as bool,
      ),
  ];

  @override
  Future<void> cancelDevice(String id) => _call('DELETE', '/v1/devices/$id');

  @override
  void close() => _client.close();
}
