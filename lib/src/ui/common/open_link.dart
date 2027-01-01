import 'dart:io';

/// Opens a web page in the user's browser.
typedef LinkOpener = Future<void> Function(String url);

Future<void> openInBrowser(String url) async {
  final (program, arguments) = switch (Platform.operatingSystem) {
    'windows' => ('rundll32', ['url.dll,FileProtocolHandler', url]),
    'macos' => ('open', [url]),
    _ => ('xdg-open', [url]),
  };
  await Process.run(program, arguments);
}
