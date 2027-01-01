import 'dart:io';

/// Builds the app for this computer, or `web`, with the address of the phone
/// app built in, so that a phone's camera can open it from the QR code:
///
///     dart run tool/build_release.dart [windows|macos|web]
///
/// The address is that of GitHub Pages of this repository, or `WEB_APP`.
Future<void> main(List<String> arguments) async {
  final platform = arguments.firstOrNull ?? Platform.operatingSystem;
  final webApp = Platform.environment['WEB_APP'] ?? await _githubPages();
  stdout.writeln(
    webApp == null
        ? 'No phone app address: set WEB_APP to have it in the QR code.'
        : 'Phone app: $webApp',
  );
  final build = await Process.start(
    'flutter',
    [
      'build',
      platform,
      '--release',
      if (platform == 'web') ...[
        '-t',
        'lib/main_web.dart',
        '--no-web-resources-cdn',
      ],
      if (webApp != null) '--dart-define=WEB_APP=$webApp',
    ],
    mode: ProcessStartMode.inheritStdio,
    runInShell: true,
  );
  exitCode = await build.exitCode;
}

Future<String?> _githubPages() async {
  final remote = await Process.run('git', ['remote', 'get-url', 'origin']);
  final match = RegExp(r'github\.com[:/]([^/]+)/([^/\s]+?)(\.git)?\s*$')
      .firstMatch('${remote.stdout}');
  return match == null
      ? null
      : 'https://${match[1]!.toLowerCase()}.github.io/${match[2]}/';
}
