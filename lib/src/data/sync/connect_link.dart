/// What a new device needs to connect: shown as a QR code, or copied.
typedef ConnectLink = ({String address, String code});

/// The published phone app, set when the app is built (`tool/build_release.dart`).
/// Without it a phone cannot open the link, but the phone app can still scan it.
const webAppAddress = String.fromEnvironment('WEB_APP');

/// A link that opens the phone app and tells it where to connect. What follows
/// the `#` is not sent to the web server.
String writeConnectLink(ConnectLink link, {String webApp = webAppAddress}) =>
    Uri.parse(webApp.isEmpty ? '${link.address}/' : webApp)
        .replace(
          fragment: Uri(
            queryParameters: {'connect': link.address, 'code': link.code},
          ).query,
        )
        .toString();

/// Null if [text] is not such a link.
ConnectLink? readConnectLink(String text) {
  final hash = text.indexOf('#');
  if (hash < 0) return null;
  try {
    final values = Uri.splitQueryString(
      Uri.decodeFull(text.substring(hash + 1).trim()),
    );
    return switch (values) {
      {'connect': final address, 'code': final code}
          when address.isNotEmpty && code.isNotEmpty =>
        (address: address, code: code),
      _ => null,
    };
  } on Object {
    return null; // Some other link.
  }
}
