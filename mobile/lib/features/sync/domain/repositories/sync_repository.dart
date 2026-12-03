import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/sync/domain/entities/sync_entities.dart';

abstract interface class SyncRepository {
  Future<Result<SyncStatusEntity>> restoreSavedSession();
  Future<Result<SyncStatusEntity>> getStatus();
  Future<Result<SyncStatusEntity>> register({
    required String serverUrl,
    required String email,
    required String masterPassword,
  });
  Future<Result<SyncStatusEntity>> login({
    required String serverUrl,
    required String email,
    required String masterPassword,
  });
  Future<Result<SyncRunReportEntity>> syncNow();
  Future<Result<AccountProfileEntity>> getProfile();
  Future<Result<List<PeerDeviceEntity>>> listPeers();
  Future<Result<void>> revokePeer(String deviceId);
  Future<Result<SyncStatusEntity>> logout();
  Future<Result<void>> deleteAccount({required String currentPassword});
}
