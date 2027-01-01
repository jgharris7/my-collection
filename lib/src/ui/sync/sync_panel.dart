import 'package:material_ui/material_ui.dart';

import '../../data/app_database.dart';
import '../../data/sync/connect_link.dart';
import '../../data/sync/sync_controller.dart';
import '../../data/sync/sync_repository.dart';
import '../../data/sync/sync_server.dart';
import '../common/dialogs.dart';
import 'invite_card.dart';
import 'pair_form.dart';

/// One line on how sync is doing.
String syncStatusText(BuildContext context, SyncController sync) {
  final pending = sync.pending;
  final waiting = pending == 0
      ? ''
      : ' · $pending change${pending == 1 ? '' : 's'} to send';
  return switch (sync.status) {
    SyncStatus.off => 'Sync is off',
    SyncStatus.paused => 'Sync is paused$waiting',
    SyncStatus.syncing => switch (sync.progress) {
      final progress? when progress.sent + progress.received > 0 =>
        'Syncing… ${progress.sent} sent, ${progress.received} received',
      _ => 'Syncing…',
    },
    SyncStatus.offline => 'No connection$waiting',
    SyncStatus.problem => 'Sync needs attention$waiting',
    SyncStatus.ready => switch (sync.lastSynced) {
      final time? when pending == 0 =>
        'Synced at ${TimeOfDay.fromDateTime(time).format(context)}',
      _ => 'Sync is on$waiting',
    },
  };
}

IconData syncStatusIcon(SyncStatus status) => switch (status) {
  SyncStatus.off || SyncStatus.offline => Icons.cloud_off,
  SyncStatus.paused => Icons.pause_circle_outline,
  SyncStatus.syncing => Icons.sync,
  SyncStatus.problem => Icons.sync_problem,
  SyncStatus.ready => Icons.cloud_done_outlined,
};

/// Everything about sync: setting it up, its state, what the user has to
/// check, and the paired devices.
class SyncPanel extends StatefulWidget {
  const SyncPanel({
    super.key,
    required this.sync,
    required this.onPaired,
    required this.onSettled,
    this.pair = HttpSyncServer.pair,
    this.onTurnedOff,
    this.onSetUp,
    this.takePicture,
  });

  final SyncController sync;

  /// Called with a new pairing while this collection is not linked.
  final Future<void> Function(Pairing pairing, Uri address) onPaired;

  /// Called after the user's answer to an issue changed the collection.
  final VoidCallback onSettled;
  final PairDevice pair;
  final VoidCallback? onTurnedOff;

  /// Opens the guide for a collection that is not online yet. Null on phones.
  final VoidCallback? onSetUp;
  final PictureTaker? takePicture;

  @override
  State<SyncPanel> createState() => _SyncPanelState();
}

class _SyncPanelState extends State<SyncPanel> {
  List<PairedDevice>? _devices;
  ConnectLink? _invitation;
  String? _error;

  SyncController get _sync => widget.sync;

  /// Runs [action], showing why it failed if it does.
  Future<void> _try(Future<void> Function() action) async {
    try {
      await action();
      _error = null;
    } on Exception catch (error) {
      _error = '$error';
    }
    if (mounted) setState(() {});
  }

  Future<void> _loadDevices() =>
      _try(() async => _devices = await _sync.server?.devices());

  Future<void> _addDevice() => _try(() async {
    final code = await _sync.server!.createCode();
    _invitation = (address: _sync.link!.address, code: code);
  });

  Future<void> _cancelDevice(PairedDevice device) async {
    if (!await confirm(
      context,
      title: 'Cancel ${device.name}?',
      message:
          'It can no longer receive or send changes. The copy it already has '
          'stays on it.',
      action: 'Cancel device',
    )) {
      return;
    }
    await _try(() async {
      await _sync.server?.cancelDevice(device.id);
      _devices = await _sync.server?.devices();
    });
  }

  Future<void> _turnOff() async {
    final pending = _sync.pending;
    if (!await confirm(
      context,
      title: 'Turn sync off?',
      message:
          'This collection stays on this device as it is, but no longer '
          'follows the others.'
          '${pending == 0 ? '' : ' $pending changes have not been sent yet.'}',
      action: 'Turn off',
    )) {
      return;
    }
    await _sync.turnOff();
    widget.onTurnedOff?.call();
    if (mounted) {
      setState(() {
        _devices = null;
        _invitation = null;
      });
    }
  }

  void _settle(SyncIssue issue, {required bool useMine}) {
    try {
      _sync.store.sync.settle(issue.id, useMine: useMine);
      _sync.store.configuration.reload();
      if (useMine) widget.onSettled();
    } on DatabaseException catch (error) {
      _error = error.message;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _sync,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        if (_error case final error?)
          Text(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (_sync.link == null) ..._setUp() else ..._state(context),
      ],
    ),
  );

  List<Widget> _setUp() => [
    const Text(
      'Sync keeps this collection the same on all your devices. Every device '
      'has a complete copy and also works without a connection.',
    ),
    if (widget.onSetUp case final onSetUp?) ...[
      FilledButton.icon(
        onPressed: onSetUp,
        icon: const Icon(Icons.cloud_upload_outlined),
        label: const Text('Set up sync…'),
      ),
      const Text(
        'Choose this on the computer that has your collection. A guide leads '
        'you through it.',
      ),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.symmetric(vertical: 8),
        title: const Text('Connect to my collection'),
        subtitle: const Text('If another device of yours already has sync'),
        children: [
          const Text(
            'On the other computer choose Settings > Sync and backups…, then '
            'Add a device. Enter what it shows here.',
          ),
          const SizedBox(height: 12),
          _pairForm(),
        ],
      ),
    ] else ...[
      const Text(
        'On your computer choose Settings > Sync and backups…, then Add a '
        'device. It shows a square code.',
      ),
      _pairForm(),
    ],
  ];

  Widget _pairForm({String address = ''}) => PairForm(
    onPaired: widget.onPaired,
    pair: widget.pair,
    address: address,
    takePicture: widget.takePicture,
  );

  List<Widget> _state(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final link = _sync.link!;
    final issues = _sync.store.sync.issues(_sync.store.configuration.current);
    return [
      Row(
        spacing: 8,
        children: [
          Icon(syncStatusIcon(_sync.status)),
          Expanded(child: Text(syncStatusText(context, _sync))),
        ],
      ),
      if (_sync.message case final message?) Text(message),
      if (_sync.status == SyncStatus.problem)
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.symmetric(vertical: 8),
          title: const Text('Pair this device again'),
          children: [_pairForm(address: link.address)],
        ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            onPressed:
                _sync.status == SyncStatus.syncing ||
                    _sync.status == SyncStatus.paused
                ? null
                : _sync.syncNow,
            icon: const Icon(Icons.sync),
            label: const Text('Sync now'),
          ),
          OutlinedButton(
            onPressed: () => _sync.setPaused(!link.paused),
            child: Text(link.paused ? 'Resume sync' : 'Pause sync'),
          ),
          OutlinedButton(
            onPressed: _turnOff,
            child: const Text('Turn sync off…'),
          ),
        ],
      ),
      if (issues.isNotEmpty) ...[
        Text('To check (${issues.length})', style: theme.titleMedium),
        for (final issue in issues) _IssueCard(issue: issue, onSettle: _settle),
      ],
      Text('Devices', style: theme.titleMedium),
      if (_devices case final devices?)
        for (final device in devices)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              device.current ? '${device.name} (this device)' : device.name,
            ),
            subtitle: Text(
              'Last used ${MaterialLocalizations.of(context).formatMediumDate(device.lastSeen)}',
            ),
            trailing: device.current
                ? null
                : IconButton(
                    tooltip: 'Cancel ${device.name}',
                    icon: const Icon(Icons.link_off),
                    onPressed: () => _cancelDevice(device),
                  ),
          )
      else
        TextButton(onPressed: _loadDevices, child: const Text('Show devices')),
      if (_invitation case final invitation?)
        InviteCard(link: invitation, server: _sync.server!),
      OutlinedButton.icon(
        onPressed: _addDevice,
        icon: const Icon(Icons.add),
        label: Text(_invitation == null ? 'Add a device' : 'Another code'),
      ),
    ];
  }
}

class _IssueCard extends StatelessWidget {
  const _IssueCard({required this.issue, required this.onSettle});

  final SyncIssue issue;
  final void Function(SyncIssue issue, {required bool useMine}) onSettle;

  static String _orBlank(String value) => value.isEmpty ? '(blank)' : value;

  @override
  Widget build(BuildContext context) {
    final (text, mine, keep) = switch (issue.type) {
      SyncIssueType.field => (
        '${issue.field ?? 'This'} was changed on two devices.\n'
            'Here: ${_orBlank(issue.mine)}\n'
            'On the other device, used now: ${_orBlank(issue.theirs)}',
        'Use the one from here',
        'Keep the other',
      ),
      SyncIssueType.keptDeletedElsewhere => (
        'It was deleted on another device but changed here, so it was kept.',
        'Delete it',
        'Keep it',
      ),
      SyncIssueType.restored => (
        'You deleted it here, but it was changed on another device, so it was '
            'kept.',
        'Delete it',
        'Keep it',
      ),
      SyncIssueType.renumbered => (
        'Another device already used sequence number ${issue.mine}. This '
            'specimen now has ${issue.theirs}. If you printed a label, print it '
            'again.',
        null,
        'OK',
      ),
      SyncIssueType.renamed => (
        'Another specimen already had specimen number ${issue.mine}. This one '
            'is now ${issue.theirs}; change it if you like.',
        null,
        'OK',
      ),
    };
    return Card.outlined(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Text(issue.title, style: Theme.of(context).textTheme.titleSmall),
            Text(text),
            Wrap(
              spacing: 8,
              children: [
                if (mine != null)
                  OutlinedButton(
                    onPressed: () => onSettle(issue, useMine: true),
                    child: Text(mine),
                  ),
                FilledButton.tonal(
                  onPressed: () => onSettle(issue, useMine: false),
                  child: Text(keep),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
