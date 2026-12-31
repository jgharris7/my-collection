import 'package:flutter/foundation.dart';

import '../../data/collection_store.dart';
import '../../data/companion_storage.dart';
import '../../data/sync/sync_controller.dart';
import '../../data/sync/sync_server.dart';
import '../specimen/specimen_controller.dart';

/// The open collection of the phone app. Notifies when it has changed.
class CompanionSession extends ChangeNotifier {
  CompanionSession(
    this.storage,
    this.store, {
    SyncServerFactory serverFactory = HttpSyncServer.new,
  }) {
    specimen = SpecimenController(store, onChanged: _edited);
    sync = SyncController(
      store: store,
      links: storage,
      serverFactory: serverFactory,
      canSync: () => !specimen.isEditing,
      onReceived: (outcome) {
        specimen.refresh(renumbered: outcome.renumbered);
        changed(renumbered: outcome.renumbered);
      },
      onStored: storage.flush,
    )..start();
  }

  final CompanionStorage storage;
  final CollectionStore store;
  late final SpecimenController specimen;
  late final SyncController sync;

  /// The numbers that the last change gave to specimens, by old number.
  Map<int, int> renumbered = const {};

  /// Without sync the copy is only searched: edits would go nowhere.
  bool get canEdit => sync.link != null && store.sync.hasContent;

  void _edited() {
    changed();
    storage.flush();
    sync.syncNow();
  }

  void changed({Map<int, int> renumbered = const {}}) {
    this.renumbered = {...renumbered};
    notifyListeners();
  }

  @override
  void dispose() {
    sync.dispose();
    specimen.dispose();
    store.close();
    super.dispose();
  }
}
