import 'package:material_ui/material_ui.dart';

import '../../data/sync/sync_server.dart';
import '../sync/pair_form.dart';
import '../sync/sync_panel.dart';
import 'companion_session.dart';

/// Connects the phone to the online collection, and shows how sync is doing.
class CompanionSyncPage extends StatelessWidget {
  const CompanionSyncPage({
    super.key,
    this.session,
    required this.onPaired,
    required this.pair,
  });

  /// Null if the phone has no copy yet.
  final CompanionSession? session;
  final Future<void> Function(Pairing pairing, Uri address) onPaired;
  final PairDevice pair;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Sync')),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: switch (session) {
          final session? => SyncPanel(
            sync: session.sync,
            pair: pair,
            onPaired: onPaired,
            onSettled: session.changed,
            onTurnedOff: session.changed,
          ),
          null => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 16,
            children: [
              const Text(
                'On your computer choose Settings > Sync and backups…, then '
                'Add a device. Enter what it shows here.',
              ),
              PairForm(onPaired: onPaired, pair: pair),
            ],
          ),
        },
      ),
    ),
  );
}
