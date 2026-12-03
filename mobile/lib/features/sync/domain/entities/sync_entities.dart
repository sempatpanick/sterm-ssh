class SyncStatusEntity {
  const SyncStatusEntity({
    required this.signedIn,
    this.serverUrl,
    this.accountId,
    this.email,
    this.lastSyncedAt,
  });

  final bool signedIn;
  final String? serverUrl;
  final String? accountId;
  final String? email;
  final int? lastSyncedAt;
}

class SyncRunReportEntity {
  const SyncRunReportEntity({
    required this.pulled,
    required this.pushed,
    required this.conflicts,
    required this.serverSeq,
    required this.syncedAt,
  });

  final int pulled;
  final int pushed;
  final List<String> conflicts;
  final int serverSeq;
  final int syncedAt;
}

class AccountProfileEntity {
  const AccountProfileEntity({
    required this.accountId,
    required this.email,
    required this.createdAt,
    required this.itemCount,
  });

  final String accountId;
  final String email;
  final int createdAt;
  final int itemCount;
}

class PeerDeviceEntity {
  const PeerDeviceEntity({
    required this.id,
    required this.name,
    required this.lastSeen,
    required this.current,
  });

  final String id;
  final String name;
  final int lastSeen;
  final bool current;
}
