import 'dart:async';

import 'package:flutter/foundation.dart';

import '../collection_store.dart';
import 'sync_engine.dart';
import 'sync_links.dart';
import 'sync_server.dart';

enum SyncStatus {
  /// Not set up, or this device has no key.
  off,
  paused,
  syncing,

  /// Nothing is wrong; there may be changes that will be sent in a moment.
  ready,
  offline,

  /// Something the user has to do, see [SyncController.message].
  problem,
}

typedef SyncServerFactory = SyncServer Function(Uri address, String key);

/// Syncs the open collection by itself: at the start, soon after a change, and
/// every few minutes to see what other devices changed.
class SyncController extends ChangeNotifier {
  SyncController({
    required this.store,
    required this.links,
    required this.canSync,
    required this.onReceived,
    this.onStored,
    this.serverFactory = HttpSyncServer.new,
  });

  final CollectionStore store;
  final SyncLinks links;

  /// Whether the collection may change now: not during an edit.
  final bool Function() canSync;

  /// Called after records of other devices were stored. The numbers in
  /// `renumbered` are those changed since the last call.
  final void Function(SyncOutcome outcome) onReceived;
  final SyncServerFactory serverFactory;

  /// Called after each sync, to make sure that what it stored is kept.
  final Future<void> Function()? onStored;

  static const _tick = Duration(seconds: 4);
  static const _checkEvery = Duration(minutes: 3);
  static const _longestWait = Duration(minutes: 5);

  Timer? _timer;
  SyncServer? _server;
  Future<void>? _running;
  var _disposed = false;
  var _wait = Duration.zero;
  DateTime? _lastTry;

  /// When everything was last the same as online.
  DateTime? lastSynced;
  String? message;
  SyncStatus _status = SyncStatus.off;
  SyncStatus get status => _status;

  /// What has been done in the sync that is running.
  SyncOutcome? progress;

  SyncLink? get link => switch (store.sync.collection) {
    final collection? => links.linkOf(collection),
    null => null,
  };

  /// Null while sync is off.
  SyncServer? get server => _server;

  int get pending => store.sync.pending;
  int get issueCount => store.sync.issueCount;

  /// Starts, or starts again after the link was changed.
  void start() {
    _timer?.cancel();
    _server?.close();
    _server = null;
    _wait = Duration.zero;
    _lastTry = null;
    message = null;
    final link = this.link;
    if (link == null) {
      _status = SyncStatus.off;
    } else {
      _server = serverFactory(Uri.parse(link.address), link.key);
      _status = link.paused ? SyncStatus.paused : SyncStatus.ready;
      if (!link.paused) {
        _timer = Timer.periodic(_tick, (_) => _syncIfDue());
        // Not during the build that may have started this.
        scheduleMicrotask(_syncIfDue);
      }
    }
    _changed();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void _syncIfDue() {
    if (_disposed || _running != null || !canSync()) return;
    final since = _lastTry == null
        ? _checkEvery
        : DateTime.now().difference(_lastTry!);
    // Probably the user has to do something first.
    if (_status == SyncStatus.problem && since < _longestWait) return;
    if (since >= _checkEvery || (since >= _wait && pending > 0)) {
      unawaited(syncNow());
    }
  }

  /// Syncs now, or waits for the sync that is running. Never throws: see
  /// [status] and [message].
  Future<void> syncNow() => _running ??= _sync().whenComplete(() {
    _running = null;
    _changed();
  });

  Future<void> _sync() async {
    final server = _server;
    if (server == null || _status == SyncStatus.paused) return;
    _lastTry = DateTime.now();
    _status = SyncStatus.syncing;
    message = null;
    progress = null;
    _changed();
    var received = 0;
    void onProgress(SyncOutcome outcome) {
      progress = outcome;
      if (outcome.received > received && !_disposed) {
        received = outcome.received;
        store.configuration.reload();
        onReceived(outcome);
        outcome.renumbered.clear(); // Tell of each only once.
      }
      _changed();
    }

    try {
      await SyncEngine(
        store.database,
        server,
        canApply: () => !_disposed && canSync(),
      ).run(onProgress: onProgress);
      _wait = Duration.zero;
      lastSynced = DateTime.now();
      await onStored?.call();
      if (_server == server) _status = SyncStatus.ready;
    } on SyncException catch (error) {
      if (_server != server) return;
      switch (error.problem) {
        case SyncProblem.postponed:
          _status = SyncStatus.ready;
        case SyncProblem.offline || SyncProblem.busy:
          _status = SyncStatus.offline;
        case SyncProblem.unpaired || SyncProblem.outdated || SyncProblem.other:
          _status = SyncStatus.problem;
      }
      message = error.message;
      _wait = _wait == Duration.zero
          ? const Duration(seconds: 15)
          : (_wait * 2 > _longestWait ? _longestWait : _wait * 2);
    } on Object catch (error) {
      // For example a locked file. The collection is as it was before.
      if (_disposed) return;
      _status = SyncStatus.problem;
      message = 'Sync stopped: $error';
    }
  }

  void setPaused(bool paused) {
    final link = this.link;
    if (link == null) return;
    links.setLink(store.sync.collection!, (
      address: link.address,
      key: link.key,
      paused: paused,
    ));
    start();
  }

  /// Uses [link] for this collection, and starts.
  void setLink(SyncLink link) {
    links.setLink(store.sync.collection!, link);
    start();
  }

  /// Uploads this collection as the first one.
  Future<void> upload(Pairing pairing, Uri address) async {
    final server = serverFactory(address, pairing.key);
    try {
      await server.start();
    } finally {
      server.close();
    }
    store.sync.setUp(pairing.collection);
    setLink((address: '$address', key: pairing.key, paused: false));
  }

  /// Stops syncing this collection for good. It stays as it is.
  Future<void> turnOff() async {
    final collection = store.sync.collection;
    if (collection == null) return;
    try {
      await cancelThisDevice(_server);
    } on SyncException {
      // Another device can cancel it.
    }
    await _running;
    store.sync.remove();
    links.setLink(collection, null);
    start();
  }

  static Future<void> cancelThisDevice(SyncServer? server) async {
    final devices = await server?.devices() ?? const [];
    for (final device in devices) {
      if (device.current) await server!.cancelDevice(device.id);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _server?.close();
    super.dispose();
  }
}
