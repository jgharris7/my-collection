import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'src/data/settings_store.dart';
import 'src/ui/app.dart';

/// Starts the app. A database path may be given as the first argument.
Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  final folder = await getApplicationSupportDirectory();
  runApp(
    MyCollectionApp(
      settings: SettingsStore(folder.path),
      databasePath: arguments.firstOrNull,
    ),
  );
}
