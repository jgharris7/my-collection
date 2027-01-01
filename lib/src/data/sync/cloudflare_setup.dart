import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import 'connect_link.dart';
import 'sync_server.dart';

/// The files of the online service, from the `server` folder.
typedef ServiceFiles = ({String service, String worker, String schema});

typedef CloudflareAccount = ({String id, String name});

enum SetupStep {
  database('Making the online database'),
  service('Installing the sync service'),
  address('Getting a web address'),
  waiting('Waiting for it to start');

  const SetupStep(this.label);

  final String label;
}

/// Why setup stopped, with a message for the user.
class SetupException implements Exception {
  const SetupException(this.message, {this.isKeyProblem = false});

  final String message;

  /// Whether another key is needed.
  final bool isKeyProblem;

  @override
  String toString() => message;
}

/// Puts the sync service in the user's own Cloudflare account: the same as
/// the commands in `server/package.json`, without any tools. Every step can be
/// done again without harm, and an existing collection is kept.
///
/// The key can change the account, so it is only held here, and never stored.
class CloudflareSetup {
  CloudflareSetup(
    String key, {
    http.Client? client,
    Random? random,
    this.pause = _sleep,
    this.isReady = _answers,
  }) : _key = key.trim(),
       _client = client ?? http.Client(),
       _random = random ?? Random.secure();

  final String _key;
  final http.Client _client;
  final Random _random;
  final Future<void> Function(Duration) pause;

  /// Whether the service answers at an address.
  final Future<bool> Function(Uri address) isReady;

  static const serviceName = 'my-collection-sync';
  static const compatibilityDate = '2026-12-01';
  static const signUpPage = 'https://dash.cloudflare.com/sign-up';
  static const keysPage = 'https://dash.cloudflare.com/profile/api-tokens';
  static const _api = 'https://api.cloudflare.com/client/v4';

  /// Opens the page that makes a key, with only the permissions that are
  /// needed filled in.
  static final String newKeyPage = Uri.parse(keysPage)
      .replace(
        queryParameters: {
          'permissionGroupKeys': jsonEncode(const [
            {'key': 'workers_scripts', 'type': 'edit'},
            {'key': 'd1', 'type': 'edit'},
            {'key': 'account_settings', 'type': 'read'},
          ]),
          'accountId': '*',
          'zoneId': 'all',
          'name': 'My Collection setup',
        },
      )
      .toString()
      .replaceAll('+', '%20');

  static Future<void> _sleep(Duration time) => Future.delayed(time);

  static Future<bool> _answers(Uri address) async {
    final server = HttpSyncServer(address, 'none');
    try {
      await server.changes(0);
      return true;
    } on SyncException catch (error) {
      return error.problem == SyncProblem.unpaired;
    } finally {
      server.close();
    }
  }

  void close() => _client.close();

  Future<Object?> _call(
    String method,
    String path, {
    Object? body,
    http.BaseRequest? request,
    int? ignoreCode,
  }) async {
    final sent = request ?? http.Request(method, Uri.parse('$_api$path'));
    sent.headers['authorization'] = 'Bearer $_key';
    if (body != null) {
      (sent as http.Request)
        ..headers['content-type'] = 'application/json'
        ..body = jsonEncode(body);
    }
    final int status;
    final Map<String, dynamic> answer;
    try {
      final response = await http.Response.fromStream(await _client.send(sent))
          .timeout(const Duration(minutes: 1));
      status = response.statusCode;
      answer =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } on FormatException {
      throw const SetupException(
        'Cloudflare gave an answer that could not be read. Try again later.',
      );
    } on Exception {
      throw const SetupException(
        'Cloudflare cannot be reached. Check your internet connection, and try '
        'again.',
      );
    }
    if (answer['success'] == true) return answer['result'];
    final errors = answer['errors'] as List? ?? const [];
    final error = errors.isEmpty ? const {} : errors.first as Map;
    if (ignoreCode != null && error['code'] == ignoreCode) return null;
    if (error['code'] == 10034) {
      throw const SetupException(
        'Cloudflare has not confirmed your email address yet. Open the email '
        'from Cloudflare, choose the link in it, and try again.',
      );
    }
    if (status == 401 ||
        status == 403 ||
        status == 400 && path == '/accounts') {
      throw const SetupException(
        'Cloudflare did not accept this key. Copy the whole key again, or make '
        'a new one without changing the permissions on the page.',
        isKeyProblem: true,
      );
    }
    throw SetupException(
      'Cloudflare could not do this: '
      '${error['message'] ?? 'no reason given ($status)'}',
    );
  }

  /// The accounts the key is for: nearly always one.
  Future<List<CloudflareAccount>> accounts() async {
    // A header cannot hold other characters. Pasting something else is easy.
    if (!RegExp(r'^[\x21-\x7E]{20,}$').hasMatch(_key)) {
      throw const SetupException(
        'This is not a key from Cloudflare. Copy the whole key and paste it '
        'again.',
        isKeyProblem: true,
      );
    }
    final accounts = [
      for (final account in await _call('GET', '/accounts') as List)
        (id: account['id'] as String, name: '${account['name']}'),
    ];
    if (accounts.isEmpty) {
      throw const SetupException(
        'This key is not for any account. Make a new one without changing '
        'what is filled in on the page.',
        isKeyProblem: true,
      );
    }
    return accounts;
  }

  /// Installs the service, or its latest version, and returns what this
  /// device needs to connect to it.
  Future<ConnectLink> install(
    String accountId,
    ServiceFiles files, {
    required void Function(SetupStep) onStep,
  }) async {
    final account = '/accounts/$accountId';
    onStep(SetupStep.database);
    final database = await _database(account);
    Future<void> query(String sql, [List<String> parameters = const []]) =>
        _call(
          'POST',
          '$account/d1/database/$database/query',
          body: {'sql': sql, if (parameters.isNotEmpty) 'params': parameters},
        );
    await query(files.schema.replaceAll(RegExp(r'--.*'), '').trim());

    onStep(SetupStep.service);
    await _upload(account, database, files);

    onStep(SetupStep.address);
    final (:name, :isNew) = await _subdomain(account);
    await _call(
      'POST',
      '$account/workers/scripts/$serviceName/subdomain',
      body: {'enabled': true, 'previews_enabled': false},
    );

    onStep(SetupStep.waiting);
    final address = Uri.parse('https://$serviceName.$name.workers.dev');
    await _waitFor(address, isNew: isNew);
    final code = _newCode();
    await query('INSERT INTO pairing (code_hash, expires) VALUES (?, ?)', [
      // As in `normalCode` of the service.
      '${sha256.convert(utf8.encode(code.replaceAll('-', '')))}',
      '${DateTime.now().millisecondsSinceEpoch ~/ 1000 + 600}',
    ]);
    return (address: '$address', code: code);
  }

  Future<String> _database(String account) async {
    final found = await _call('GET', '$account/d1/database?name=$serviceName');
    for (final database in found as List) {
      if (database['name'] == serviceName) return database['uuid'] as String;
    }
    final made = await _call(
      'POST',
      '$account/d1/database',
      body: {'name': serviceName},
    );
    return (made as Map)['uuid'] as String;
  }

  Future<void> _upload(
    String account,
    String database,
    ServiceFiles files,
  ) async {
    http.MultipartFile part(String name, String content, String type) =>
        http.MultipartFile.fromBytes(
          name,
          utf8.encode(content),
          filename: name,
          contentType: MediaType('application', type),
        );
    await _call(
      'PUT',
      '',
      request:
          http.MultipartRequest(
              'PUT',
              Uri.parse('$_api$account/workers/scripts/$serviceName'),
            )
            ..fields['metadata'] = jsonEncode({
              'main_module': 'worker.js',
              'compatibility_date': compatibilityDate,
              'bindings': [
                {'type': 'd1', 'name': 'DB', 'database_id': database},
              ],
            })
            ..files.addAll([
              part('worker.js', files.worker, 'javascript+module'),
              part('service.js', files.service, 'javascript+module'),
            ]),
    );
  }

  /// The account's own part of the address. New accounts have none.
  Future<({String name, bool isNew})> _subdomain(String account) async {
    final path = '$account/workers/subdomain';
    final current = await _call('GET', path, ignoreCode: 10007);
    if ((current as Map?)?['subdomain'] case final String name
        when name.isNotEmpty) {
      return (name: name, isNew: false);
    }
    final letters = List.generate(
      8,
      (_) => 'abcdefghjkmnpqrstuvwxyz23456789'[_random.nextInt(31)],
    ).join();
    final made = await _call(
      'PUT',
      path,
      body: {'subdomain': 'collection-$letters'},
    );
    return (name: (made as Map)['subdomain'] as String, isNew: true);
  }

  /// A new address takes some minutes to work everywhere.
  Future<void> _waitFor(Uri address, {required bool isNew}) async {
    // Computers remember for a while that an address did not exist.
    if (isNew) await pause(const Duration(seconds: 30));
    for (var i = 0; i < 40; i++) {
      if (await isReady(address)) return;
      await pause(const Duration(seconds: 15));
    }
    throw const SetupException(
      'The service is installed but does not answer yet. That can take a while '
      'for a new account. Try again in 15 minutes; nothing is lost.',
    );
  }

  String _newCode() {
    const letters = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    String four() =>
        List.generate(4, (_) => letters[_random.nextInt(32)]).join();
    return '${four()}-${four()}';
  }
}
