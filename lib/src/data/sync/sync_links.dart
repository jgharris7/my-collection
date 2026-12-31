/// How this device reaches the online copy of a collection. Whoever has the
/// [key] can read and change it.
typedef SyncLink = ({String address, String key, bool paused});

/// Where the links are kept, by the id of the online collection.
abstract interface class SyncLinks {
  SyncLink? linkOf(String collection);
  void setLink(String collection, SyncLink? link);
}

SyncLink? readSyncLink(Object? json) => switch (json) {
  {'address': final String address, 'key': final String key} => (
    address: address,
    key: key,
    paused: json['paused'] == true,
  ),
  _ => null,
};

Map<String, Object>? writeSyncLink(SyncLink? link) => link == null
    ? null
    : {'address': link.address, 'key': link.key, 'paused': link.paused};
