import 'package:sterm_mobile/core/error/app_failure.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/sync/domain/entities/sync_entities.dart';
import 'package:sterm_mobile/features/sync/domain/repositories/sync_repository.dart';

class RestoreSyncSession {
  const RestoreSyncSession(this._repo);
  final SyncRepository _repo;

  Future<Result<SyncStatusEntity>> call() => _repo.restoreSavedSession();
}

class GetSyncStatus {
  const GetSyncStatus(this._repo);
  final SyncRepository _repo;

  Future<Result<SyncStatusEntity>> call() => _repo.getStatus();
}

class RegisterSyncAccount {
  const RegisterSyncAccount(this._repo);
  final SyncRepository _repo;

  Future<Result<SyncStatusEntity>> call({
    required String serverUrl,
    required String email,
    required String masterPassword,
  }) async {
    if (!email.contains('@')) {
      return const Failure<SyncStatusEntity>(
        SyncAuthFailure('Enter a valid email address.'),
      );
    }
    if (serverUrl.trim().isEmpty) {
      return const Failure<SyncStatusEntity>(
        SyncNetworkFailure('Enter the sync relay URL.'),
      );
    }
    return _repo.register(
      serverUrl: serverUrl.trim(),
      email: email.trim(),
      masterPassword: masterPassword,
    );
  }
}

class LoginSyncAccount {
  const LoginSyncAccount(this._repo);
  final SyncRepository _repo;

  Future<Result<SyncStatusEntity>> call({
    required String serverUrl,
    required String email,
    required String masterPassword,
  }) async {
    if (!email.contains('@')) {
      return const Failure<SyncStatusEntity>(
        SyncAuthFailure('Enter a valid email address.'),
      );
    }
    if (serverUrl.trim().isEmpty) {
      return const Failure<SyncStatusEntity>(
        SyncNetworkFailure('Enter the sync relay URL.'),
      );
    }
    return _repo.login(
      serverUrl: serverUrl.trim(),
      email: email.trim(),
      masterPassword: masterPassword,
    );
  }
}

class RunSyncNow {
  const RunSyncNow(this._repo);
  final SyncRepository _repo;

  Future<Result<SyncRunReportEntity>> call() => _repo.syncNow();
}

class GetAccountProfile {
  const GetAccountProfile(this._repo);
  final SyncRepository _repo;

  Future<Result<AccountProfileEntity>> call() => _repo.getProfile();
}

class ListPeerDevices {
  const ListPeerDevices(this._repo);
  final SyncRepository _repo;

  Future<Result<List<PeerDeviceEntity>>> call() => _repo.listPeers();
}

class RevokePeerDevice {
  const RevokePeerDevice(this._repo);
  final SyncRepository _repo;

  Future<Result<void>> call(String deviceId) => _repo.revokePeer(deviceId);
}

class LogoutSync {
  const LogoutSync(this._repo);
  final SyncRepository _repo;

  Future<Result<SyncStatusEntity>> call() => _repo.logout();
}

class DeleteSyncAccount {
  const DeleteSyncAccount(this._repo);
  final SyncRepository _repo;

  Future<Result<void>> call({required String currentPassword}) =>
      _repo.deleteAccount(currentPassword: currentPassword);
}
