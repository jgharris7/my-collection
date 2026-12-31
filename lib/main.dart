import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'src/data/companion_files.dart';
import 'src/data/settings_store.dart';
import 'src/ui/app.dart';
import 'src/ui/companion/companion_app.dart';

/// Starts the app. A database path may be given as the first argument.
///
/// On a phone it starts the companion app, which keeps its own copy.
Future<void> main(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isIOS || Platform.isAndroid) {
    final folder = await getApplicationDocumentsDirectory();
    runApp(CompanionApp(storage: CompanionFiles(folder.path)));
    return;
  }
  final folder = await getApplicationSupportDirectory();
  runApp(
    MyCollectionApp(
      settings: SettingsStore(folder.path),
      databasePath: arguments.firstOrNull,
    ),
  );
}
