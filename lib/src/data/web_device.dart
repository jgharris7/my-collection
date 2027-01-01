import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'sync/connect_link.dart';

@JS('navigator.standalone')
external bool? get _onHomeScreen;

/// Whether this is Safari on an iPhone or iPad and not the app on its Home
/// Screen, which has a storage of its own.
bool needsHomeScreen() {
  final navigator = web.window.navigator;
  final isApple =
      RegExp('iPhone|iPad|iPod').hasMatch(navigator.userAgent) ||
      // An iPad says that it is a Mac.
      (navigator.userAgent.contains('Macintosh') &&
          navigator.maxTouchPoints > 1);
  return isApple && _onHomeScreen != true;
}

/// The link that opened the app, if it came from a QR code. It is taken out of
/// the address, so that the code does not stay in the browser's history.
ConnectLink? takeConnectLink() {
  final link = readConnectLink(web.window.location.hash);
  if (link != null) {
    web.window.history.replaceState(null, '', web.window.location.pathname);
  }
  return link;
}

/// Opens the phone's camera for one picture.
Future<Uint8List?> takePicture() async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = 'image/*'
    ..setAttribute('capture', 'environment')
    ..style.display = 'none';
  final done = Completer<web.File?>();
  void finish(web.File? file) {
    if (!done.isCompleted) done.complete(file);
  }

  input
    ..onchange = ((web.Event _) => finish(input.files?.item(0))).toJS
    ..addEventListener('cancel', ((web.Event _) => finish(null)).toJS);
  web.document.body!.append(input);
  input.click();
  final file = await done.future;
  input.remove();
  if (file == null) return null;
  return (await file.arrayBuffer().toDart).toDart.asUint8List();
}
