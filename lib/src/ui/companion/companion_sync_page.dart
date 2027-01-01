import 'package:material_ui/material_ui.dart';

import '../../data/sync/connect_link.dart';
import '../../data/sync/sync_server.dart';
import '../sync/pair_form.dart';
import '../sync/sync_panel.dart';
import 'companion_session.dart';

/// Connects the phone to the online collection, and shows how sync is doing.
class CompanionSyncPage extends StatelessWidget {
  const CompanionSyncPage({
    super.key,
    this.session,
    this.link,
    this.takePicture,
    required this.onPaired,
    required this.pair,
  });

  /// Null if the phone has no copy yet.
  final CompanionSession? session;

  /// Where to connect, if the app was opened by scanning a QR code.
  final ConnectLink? link;
  final PictureTaker? takePicture;
  final Future<void> Function(Pairing pairing, Uri address) onPaired;
  final PairDevice pair;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Sync')),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: switch ((session, link)) {
          (_, final link?) => _form(
            'Your phone found your collection. Tap Connect to download it.',
            link,
          ),
          (final session?, _) => SyncPanel(
            sync: session.sync,
            pair: pair,
            onPaired: onPaired,
            onSettled: session.changed,
            onTurnedOff: session.changed,
            takePicture: takePicture,
          ),
          _ => _form(
            'On your computer choose Settings > Sync and backups…, then Add a '
            'device. It shows a square code.',
          ),
        },
      ),
    ),
  );

  Widget _form(String text, [ConnectLink? link]) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 16,
    children: [
      Text(text),
      PairForm(
        onPaired: onPaired,
        pair: pair,
        link: link,
        takePicture: takePicture,
      ),
    ],
  );
}
