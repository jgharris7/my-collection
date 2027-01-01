import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:my_collection/src/data/sync/cloudflare_setup.dart';
import 'package:my_collection/src/data/sync/connect_link.dart';
import 'package:my_collection/src/data/sync/sync_server.dart';

const _key = 'test-key-for-the-fake-cloudflare';

/// Sends what is meant for Cloudflare to the fake one.
class _Redirect extends http.BaseClient {
  _Redirect(this.fake);

  final Uri fake;
  final _client = http.Client();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    expect(request.url.host, 'api.cloudflare.com');
    final sent = http.Request(
      request.method,
      fake.replace(path: request.url.path, query: request.url.query),
    )..bodyBytes = await request.finalize().toBytes();
    sent.headers.addAll(request.headers);
    return _client.send(sent);
  }

  @override
  void close() => _client.close();
}

void main() {
  final ServiceFiles files = (
    service: File('server/src/service.js').readAsStringSync(),
    worker: File('server/src/worker.js').readAsStringSync(),
    schema: File('server/schema.sql').readAsStringSync(),
  );

  group('Setup of the online service', () {
    late Process process;
    late Uri fake;
    final hasNode = () {
      try {
        return Process.runSync('node', ['--version']).exitCode == 0;
      } on ProcessException {
        return false;
      }
    }();

    setUp(() async {
      if (!hasNode) return;
      process = await Process.start('node', [
        '--no-warnings',
        'test/support/fake_cloudflare.mjs',
      ]);
      process.stderr.listen(stderr.add);
      final line = await process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .first;
      fake = Uri.parse(line.replaceFirst('READY ', ''));
    });
    tearDown(() {
      if (hasNode) process.kill();
    });

    Future<Map<String, dynamic>> state() async =>
        jsonDecode(await http.read(fake.resolve('/state')))
            as Map<String, dynamic>;

    CloudflareSetup setup([String key = _key]) => CloudflareSetup(
      key,
      client: _Redirect(fake),
      pause: (_) async {},
      isReady: (_) async {
        final answer = await http.get(
          fake.resolve('/v1/changes?after=0'),
          headers: {'x-protocol': '1', 'authorization': 'Bearer none'},
        );
        return answer.statusCode == 401;
      },
    );

    test('installs a service that works, and again without loss', () async {
      final steps = <SetupStep>[];
      final guide = setup('  $_key\n');
      final account = (await guide.accounts()).single;
      final first = await guide.install(account.id, files, onStep: steps.add);
      expect(steps, SetupStep.values);
      final name = (await state())['subdomain'];
      expect(name, matches(r'^collection-[a-z2-9]{8}$'));
      expect(first.address, 'https://my-collection-sync.$name.workers.dev');

      final live = fake;
      final pairing = await HttpSyncServer.pair(
        live,
        code: first.code,
        deviceName: 'PC',
      );
      expect(pairing.empty, isTrue);
      final server = HttpSyncServer(live, pairing.key);
      await server.start();
      await server.push([
        (
          id: 'a',
          kind: 'mineral',
          base: 0,
          deleted: false,
          number: null,
          code: null,
          data: '{}',
        ),
      ]);

      final second = await guide.install(account.id, files, onStep: (_) {});
      expect(second.address, first.address);
      expect(await state(), containsPair('databases', 1));
      expect(await state(), containsPair('uploads', 2));
      final again = await HttpSyncServer.pair(
        live,
        code: second.code,
        deviceName: 'Mac',
      );
      expect(again.empty, isFalse);
      expect(again.collection, pairing.collection);
      expect((await server.changes(0)).records, hasLength(1));
      server.close();
      guide.close();
    }, skip: hasNode ? false : 'Needs Node');

    test('explains a wrong key', () async {
      for (final key in [
        'short',
        'words that were copied by mistake',
        'x' * 40,
      ]) {
        await expectLater(
          setup(key).accounts(),
          throwsA(
            isA<SetupException>().having(
              (e) => e.isKeyProblem,
              'isKeyProblem',
              isTrue,
            ),
          ),
        );
      }
    }, skip: hasNode ? false : 'Needs Node');
  });

  Future<void> expectMessage(MockClient client, String message) => expectLater(
    CloudflareSetup(_key, client: client).accounts(),
    throwsA(
      isA<SetupException>().having(
        (e) => e.message,
        'message',
        contains(message),
      ),
    ),
  );

  test('explains other problems of the setup', () async {
    await expectMessage(
      MockClient((_) async => throw http.ClientException('x')),
      'Check your internet connection',
    );
    await expectMessage(
      MockClient((_) async => http.Response('<html>', 502)),
      'could not be read',
    );
    await expectMessage(
      MockClient(
        (_) async => http.Response(
          '{"success":false,"errors":[{"code":10034,"message":"verify"}]}',
          403,
        ),
      ),
      'email',
    );
    await expectMessage(
      MockClient(
        (_) async => http.Response('{"success":true,"result":[]}', 200),
      ),
      'not for any account',
    );
  });

  test('gives up when the service does not start', () async {
    final setup = CloudflareSetup(
      _key,
      client: MockClient(
        (request) async => http.Response(
          jsonEncode({
            'success': true,
            'result': switch (request.url.pathSegments.last) {
              'database' => [
                {'name': 'my-collection-sync', 'uuid': 'u'},
              ],
              _ => {'subdomain': 'me'},
            },
          }),
          200,
        ),
      ),
      pause: (_) async {},
      isReady: (_) async => false,
    );
    await expectLater(
      setup.install('acc', files, onStep: (_) {}),
      throwsA(isA<SetupException>()),
    );
  });

  test('the page for a key asks for no more than is needed', () {
    final page = Uri.parse(CloudflareSetup.newKeyPage);
    expect(page.host, 'dash.cloudflare.com');
    expect(jsonDecode(page.queryParameters['permissionGroupKeys']!), [
      {'key': 'workers_scripts', 'type': 'edit'},
      {'key': 'd1', 'type': 'edit'},
      {'key': 'account_settings', 'type': 'read'},
    ]);
  });

  test('the setup and server/wrangler.jsonc install the same', () {
    final config = File('server/wrangler.jsonc').readAsStringSync();
    expect(config, contains('"${CloudflareSetup.compatibilityDate}"'));
    expect(config, contains('"${CloudflareSetup.serviceName}"'));
    expect(config, contains('"DB"'));
  });

  test('a connect link can be read back, and others are refused', () {
    const link = (address: 'https://sync.example.dev', code: 'ABCD-2345');
    for (final webApp in ['https://me.github.io/my-collection/', '']) {
      final text = writeConnectLink(link, webApp: webApp);
      expect(readConnectLink(text), link);
      expect(Uri.parse(text).query, isEmpty, reason: 'It would be sent');
    }
    for (final text in [
      '',
      'hello',
      'https://x.org/#top',
      '#connect=a',
      '#%',
    ]) {
      expect(readConnectLink(text), isNull);
    }
  });

  test('a wrong address is explained while connecting', () async {
    await expectLater(
      HttpSyncServer.pair(
        Uri.parse('http://127.0.0.1:9'),
        code: 'ABCD-2345',
        deviceName: 'PC',
      ),
      throwsA(
        isA<SyncException>().having(
          (e) => e.message,
          'message',
          allOf(contains('127.0.0.1'), contains('Check that this address')),
        ),
      ),
    );
  });
}
