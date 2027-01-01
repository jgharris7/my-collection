import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/sync/connect_link.dart';
import '../../data/sync/sync_server.dart';
import 'qr_code.dart';

/// Shows how to connect another device with [link], and says when one has.
class InviteCard extends StatefulWidget {
  const InviteCard({super.key, required this.link, required this.server});

  final ConnectLink link;
  final SyncServer server;

  @override
  State<InviteCard> createState() => _InviteCardState();
}

class _InviteCardState extends State<InviteCard> {
  static const _camera =
      '1. Point the phone\'s camera at this square, and tap the link that '
      'appears.\n\n'
      '2. Follow the steps on the phone.';
  static const _inApp =
      'If the My Collection app is already on the phone: open it, tap Connect '
      'to my collection, then Scan the code.';

  late final Timer _timer;
  Set<String>? _known;
  String? _connected;
  var _checks = 0;

  @override
  void initState() {
    super.initState();
    _check();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _check());
  }

  @override
  void didUpdateWidget(InviteCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.link != widget.link) {
      _known = null;
      _connected = null;
      _checks = 0;
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    // The code works for ten minutes.
    if (_connected != null || _checks++ > 120) return;
    try {
      final devices = await widget.server.devices();
      final known = _known ??= {for (final device in devices) device.id};
      final added = devices.where((device) => !known.contains(device.id));
      if (mounted && added.isNotEmpty) {
        setState(() => _connected = added.first.name);
      }
    } on SyncException {
      // It is only a courtesy.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (:address, :code) = widget.link;
    if (_connected case final name?) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(Icons.check_circle, color: theme.colorScheme.primary),
        title: Text('$name is connected'),
        subtitle: const Text('It downloads your collection now.'),
      );
    }
    return Card.filled(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Text('A phone', style: theme.textTheme.titleSmall),
            Wrap(
              spacing: 16,
              runSpacing: 10,
              children: [
                QrCode(writeConnectLink(widget.link)),
                const SizedBox(
                  width: 260,
                  child: Text(
                    webAppAddress == '' ? _inApp : '$_camera\n\n$_inApp',
                  ),
                ),
              ],
            ),
            Text('Another computer', style: theme.textTheme.titleSmall),
            const Text(
              'Open My Collection there. Choose Connect to my collection on the '
              'first page, or under Settings > Sync and backups…, and enter:',
            ),
            for (final (label, value) in [
              ('Address', address),
              ('Pairing code', code),
            ])
              Row(
                children: [
                  Expanded(child: SelectableText('$label: $value')),
                  IconButton(
                    tooltip: 'Copy: $label',
                    icon: const Icon(Icons.copy, size: 18),
                    onPressed: () =>
                        Clipboard.setData(ClipboardData(text: value)),
                  ),
                ],
              ),
            Text(
              'This works once, for 10 minutes. Do not send it to anyone: '
              'whoever has it can read and change your collection.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
