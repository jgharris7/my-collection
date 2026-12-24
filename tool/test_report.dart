import 'dart:convert';
import 'dart:io';

/// Runs the tests and writes which features passed and which failed to
/// `test_reports/latest.md`. A feature is a `group` in the test files.
///
///     dart run tool/test_report.dart
///
/// Exits with a non-zero code if anything failed.
Future<void> main() async {
  final process = await Process.start('flutter', [
    'test',
    '--machine',
  ], runInShell: true);
  final errors = process.stderr.transform(utf8.decoder).join();

  final groups = <int, String>{};
  final tests = <int, ({String name, String feature})>{};
  final messages = <int, String>{};
  final features =
      <String, List<({String name, String result, String? error})>>{};

  await for (final line
      in process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())) {
    if (!line.startsWith('{')) continue;
    final event = jsonDecode(line) as Map<String, dynamic>;
    switch (event['type']) {
      case 'group':
        final group = event['group'] as Map<String, dynamic>;
        groups[group['id'] as int] = group['name'] as String;
      case 'testStart':
        final test = event['test'] as Map<String, dynamic>;
        final feature = (test['groupIDs'] as List)
            .map((id) => groups[id] ?? '')
            .lastWhere((name) => name.isNotEmpty, orElse: () => 'Other');
        final name = test['name'] as String;
        tests[test['id'] as int] = (
          name: name.startsWith('$feature ')
              ? name.substring(feature.length + 1)
              : name,
          feature: feature,
        );
      case 'print':
        // Widget test failures are printed, not reported as errors.
        final text = '${event['message']}';
        if (text.contains('EXCEPTION CAUGHT')) {
          messages[event['testID'] as int] = text
              .split('\n')
              .take(12)
              .join('\n');
        }
      case 'error':
        messages.update(
          event['testID'] as int,
          (text) => '$text\n${event['error']}',
          ifAbsent: () => '${event['error']}',
        );
      case 'testDone' when event['hidden'] != true:
        final id = event['testID'] as int;
        final test = tests[id]!;
        features.putIfAbsent(test.feature, () => []).add((
          name: test.name,
          result: event['skipped'] == true
              ? 'SKIPPED'
              : event['result'] == 'success'
              ? 'PASSED'
              : 'FAILED',
          error: messages[id],
        ));
    }
  }
  final code = await process.exitCode;

  int count(String result) => features.values
      .expand((tests) => tests)
      .where((test) => test.result == result)
      .length;
  final report = StringBuffer()
    ..writeln('# Test report')
    ..writeln()
    ..writeln('Run: ${DateTime.now().toIso8601String().split('.').first}')
    ..writeln()
    ..writeln(
      '**${count('PASSED')} passed, ${count('FAILED')} failed, '
      '${count('SKIPPED')} skipped**',
    )
    ..writeln()
    ..writeln('| Feature | Result | Tests |')
    ..writeln('| --- | --- | --- |');
  for (final MapEntry(key: feature, value: tests) in features.entries) {
    final failed = tests.where((test) => test.result == 'FAILED').length;
    final skipped = tests.every((test) => test.result == 'SKIPPED');
    report.writeln(
      '| $feature | ${failed > 0
          ? 'FAILED'
          : skipped
          ? 'SKIPPED'
          : 'PASSED'} '
      '| ${tests.length - failed} of ${tests.length} |',
    );
  }
  for (final MapEntry(key: feature, value: tests) in features.entries) {
    report
      ..writeln()
      ..writeln('## $feature')
      ..writeln();
    for (final test in tests) {
      report.writeln('- ${test.result}: ${test.name}');
      if (test.result == 'FAILED') {
        report.writeln('\n```\n${test.error ?? 'No message'}\n```\n');
      }
    }
  }
  if (features.isEmpty) report.writeln('\nNo tests ran.\n\n${await errors}');

  File('test_reports/latest.md')
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('$report');
  stdout.write(report.toString().split('\n## ').first);
  exitCode = code;
}
