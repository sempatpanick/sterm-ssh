import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/sync/domain/entities/sync_entities.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';

final syncControllerProvider =
    AsyncNotifierProvider<SyncController, SyncStatusEntity>(SyncController.new);

class SyncController extends AsyncNotifier<SyncStatusEntity> {
  @override
  Future<SyncStatusEntity> build() async {
    final vaultStatus = await ref.watch(vaultStatusControllerProvider.future);
    if (!vaultStatus.unlocked) {
      return const SyncStatusEntity(signedIn: false);
    }
    final res = await ref.watch(restoreSyncSessionProvider)();
    return switch (res) {
      Success<SyncStatusEntity>(:final value) => value,
      Failure<SyncStatusEntity>() => const SyncStatusEntity(signedIn: false),
    };
  }

  Future<Result<SyncStatusEntity>> register({
    required String serverUrl,
    required String email,
    required String masterPassword,
  }) async {
    final res = await ref.read(registerSyncAccountProvider)(
      serverUrl: serverUrl,
      email: email,
      masterPassword: masterPassword,
    );
    if (res is Success<SyncStatusEntity>) {
      state = AsyncData<SyncStatusEntity>(res.value);
      ref.invalidate(vaultStatusControllerProvider);
      await ref.read(vaultSnapshotControllerProvider.notifier).reload();
    }
    return res;
  }

  Future<Result<SyncStatusEntity>> login({
    required String serverUrl,
    required String email,
    required String masterPassword,
  }) async {
    final res = await ref.read(loginSyncAccountProvider)(
      serverUrl: serverUrl,
      email: email,
      masterPassword: masterPassword,
    );
    if (res is Success<SyncStatusEntity>) {
      state = AsyncData<SyncStatusEntity>(res.value);
      ref.invalidate(vaultStatusControllerProvider);
      await ref.read(vaultSnapshotControllerProvider.notifier).reload();
    }
    return res;
  }

  Future<Result<SyncRunReportEntity>> syncNow() async {
    final res = await ref.read(runSyncNowProvider)();
    if (res is Success<SyncRunReportEntity>) {
      final statusRes = await ref.read(getSyncStatusProvider)();
      if (statusRes is Success<SyncStatusEntity>) {
        state = AsyncData<SyncStatusEntity>(statusRes.value);
      }
      await ref.read(vaultSnapshotControllerProvider.notifier).reload();
    }
    return res;
  }

  Future<Result<List<PeerDeviceEntity>>> listPeers() =>
      ref.read(listPeerDevicesProvider)();

  Future<Result<void>> revokePeer(String deviceId) =>
      ref.read(revokePeerDeviceProvider)(deviceId);

  Future<Result<SyncStatusEntity>> logout() async {
    final res = await ref.read(logoutSyncProvider)();
    if (res is Success<SyncStatusEntity>) {
      state = AsyncData<SyncStatusEntity>(res.value);
    }
    return res;
  }

  Future<Result<void>> deleteAccount(String currentPassword) async {
    final res = await ref.read(deleteSyncAccountProvider)(
      currentPassword: currentPassword,
    );
    if (res is Success<void>) {
      state = const AsyncData<SyncStatusEntity>(
        SyncStatusEntity(signedIn: false),
      );
    }
    return res;
  }
}
