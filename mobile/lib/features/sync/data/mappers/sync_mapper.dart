import 'package:sterm_mobile/features/sync/domain/entities/sync_entities.dart';
import 'package:sterm_mobile/src/rust/types.dart';

class SyncMapper {
  const SyncMapper._();

  static SyncStatusEntity statusToDomain(SyncStatusDto dto) {
    return SyncStatusEntity(
      signedIn: dto.signedIn,
      serverUrl: dto.serverUrl,
      accountId: dto.accountId,
      email: dto.email,
      lastSyncedAt: dto.lastSyncedAt?.toInt(),
    );
  }

  static SyncRunReportEntity reportToDomain(SyncRunReportDto dto) {
    return SyncRunReportEntity(
      pulled: dto.pulled.toInt(),
      pushed: dto.pushed.toInt(),
      conflicts: List<String>.unmodifiable(dto.conflicts),
      serverSeq: dto.serverSeq.toInt(),
      syncedAt: dto.syncedAt.toInt(),
    );
  }

  static AccountProfileEntity profileToDomain(AccountProfileDto dto) {
    return AccountProfileEntity(
      accountId: dto.accountId,
      email: dto.email,
      createdAt: dto.createdAt.toInt(),
      itemCount: dto.itemCount.toInt(),
    );
  }

  static PeerDeviceEntity peerToDomain(PeerDeviceDto dto) {
    return PeerDeviceEntity(
      id: dto.id,
      name: dto.name,
      lastSeen: dto.lastSeen.toInt(),
      current: dto.current,
    );
  }
}
