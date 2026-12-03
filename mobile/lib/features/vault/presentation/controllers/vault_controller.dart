import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/error/app_failure.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/vault/domain/entities/vault_entities.dart';

final vaultRevisionProvider = NotifierProvider<VaultRevision, int>(
  VaultRevision.new,
);

class VaultRevision extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final vaultStatusControllerProvider =
    AsyncNotifierProvider<VaultStatusController, VaultStatusEntity>(
      VaultStatusController.new,
    );

final vaultSnapshotControllerProvider =
    AsyncNotifierProvider<VaultSnapshotController, VaultSnapshotEntity>(
      VaultSnapshotController.new,
    );

class VaultStatusController extends AsyncNotifier<VaultStatusEntity> {
  @override
  Future<VaultStatusEntity> build() async {
    final res = await ref.watch(getVaultStatusProvider)();
    return switch (res) {
      Success<VaultStatusEntity>(:final value) => value,
      Failure<VaultStatusEntity>(:final failure) => throw failure,
    };
  }

  Future<Result<VaultStatusEntity>> initialize({
    required String masterPassword,
    required bool enableBiometrics,
  }) async {
    final res = await ref.read(initializeVaultProvider)(
      masterPassword: masterPassword,
      enableBiometrics: enableBiometrics,
    );
    if (res is Success<VaultStatusEntity>) {
      state = AsyncData<VaultStatusEntity>(res.value);
      ref.read(vaultRevisionProvider.notifier).bump();
    }
    return res;
  }

  Future<Result<VaultStatusEntity>> unlockWithPassword({
    required String masterPassword,
    required bool enableBiometrics,
  }) async {
    final res = await ref.read(unlockWithPasswordProvider)(
      masterPassword: masterPassword,
      enableBiometrics: enableBiometrics,
    );
    if (res is Success<VaultStatusEntity>) {
      state = AsyncData<VaultStatusEntity>(res.value);
      ref.read(vaultRevisionProvider.notifier).bump();
    }
    return res;
  }

  Future<Result<VaultStatusEntity>> unlockWithBiometrics() async {
    final res = await ref.read(unlockWithBiometricsProvider)();
    if (res is Success<VaultStatusEntity>) {
      state = AsyncData<VaultStatusEntity>(res.value);
      ref.read(vaultRevisionProvider.notifier).bump();
    }
    return res;
  }

  Future<Result<VaultStatusEntity>> setBiometricEnabled(bool enabled) async {
    final res = await ref.read(setBiometricUnlockEnabledProvider)(
      enabled: enabled,
    );
    if (res is Success<VaultStatusEntity>) {
      state = AsyncData<VaultStatusEntity>(res.value);
    }
    return res;
  }

  Future<void> lock() async {
    final current = state.value;
    if (current == null || !current.unlocked) return;
    state = AsyncData(current.copyWith(unlocked: false));
    ref.read(vaultRevisionProvider.notifier).bump();
    final res = await ref.read(lockVaultProvider)();
    if (res is Success<VaultStatusEntity>) {
      state = AsyncData<VaultStatusEntity>(res.value);
      ref.read(vaultRevisionProvider.notifier).bump();
    }
  }

  Future<Result<VaultStatusEntity>> changeMasterPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final res = await ref.read(changeMasterPasswordProvider)(
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
    if (res is Success<VaultStatusEntity>) {
      state = AsyncData<VaultStatusEntity>(res.value);
    }
    return res;
  }

  Future<Result<void>> exportEncryptedBackup({
    required String passphrase,
    required String destPath,
  }) => ref.read(exportBackupProvider)(
    backupPassphrase: passphrase,
    destPath: destPath,
  );

  Future<Result<BackupImportReportEntity>> importEncryptedBackup({
    required String passphrase,
    required String srcPath,
  }) async {
    final res = await ref.read(importBackupProvider)(
      backupPassphrase: passphrase,
      srcPath: srcPath,
    );
    if (res is Success<BackupImportReportEntity>) {
      ref.read(vaultRevisionProvider.notifier).bump();
    }
    return res;
  }

  Future<Result<VaultStatusEntity>> resetVault() async {
    final res = await ref.read(resetLocalVaultProvider)();
    if (res is Success<VaultStatusEntity>) {
      state = AsyncData<VaultStatusEntity>(res.value);
      ref.read(vaultRevisionProvider.notifier).bump();
    }
    return res;
  }
}

class VaultSnapshotController extends AsyncNotifier<VaultSnapshotEntity> {
  @override
  FutureOr<VaultSnapshotEntity> build() {
    ref.watch(vaultRevisionProvider);
    final status = ref.watch(vaultStatusControllerProvider);
    if (status.isLoading || !(status.value?.unlocked ?? false)) {
      return const VaultSnapshotEntity();
    }
    return _load();
  }

  Future<VaultSnapshotEntity> _load() async {
    final res = await ref.watch(loadVaultSnapshotProvider)();
    return switch (res) {
      Success<VaultSnapshotEntity>(:final value) => value,
      Failure<VaultSnapshotEntity>(:final failure) =>
        failure is VaultLockedFailure
            ? const VaultSnapshotEntity()
            : throw failure,
    };
  }

  void clear() => state = const AsyncData(VaultSnapshotEntity());

  Future<void> reload() async {
    if (!(ref.read(vaultStatusControllerProvider).value?.unlocked ?? false)) {
      clear();
      return;
    }
    final res = await ref.read(loadVaultSnapshotProvider)();
    if (!ref.mounted) return;
    if (!(ref.read(vaultStatusControllerProvider).value?.unlocked ?? false)) {
      clear();
      return;
    }
    if (res is Success<VaultSnapshotEntity>) {
      state = AsyncData<VaultSnapshotEntity>(res.value);
    } else if (res is Failure<VaultSnapshotEntity>) {
      state = AsyncError<VaultSnapshotEntity>(res.failure, StackTrace.current);
    }
  }
}
