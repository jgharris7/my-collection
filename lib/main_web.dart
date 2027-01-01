import 'package:flutter/widgets.dart';

import 'src/data/web_companion_storage.dart';
import 'src/data/web_device.dart';
import 'src/ui/companion/companion_app.dart';

/// Starts the phone app in a browser, for example on an iPhone's Home Screen.
/// Build with `flutter build web -t lib/main_web.dart`.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final link = takeConnectLink();
  runApp(
    CompanionApp(
      storage: await openWebStorage(),
      link: link,
      needsHomeScreen: needsHomeScreen(),
      takePicture: takePicture,
    ),
  );
}
