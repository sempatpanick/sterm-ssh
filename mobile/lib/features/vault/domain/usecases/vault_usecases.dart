import 'package:sterm_mobile/core/error/app_failure.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/vault/domain/entities/vault_entities.dart';
import 'package:sterm_mobile/features/vault/domain/repositories/vault_repository.dart';

class GetVaultStatus {
  const GetVaultStatus(this._repo);
  final VaultRepository _repo;

  Future<Result<VaultStatusEntity>> call() => _repo.getStatus();
}

class InitializeVault {
  const InitializeVault(this._repo);
  final VaultRepository _repo;

  Future<Result<VaultStatusEntity>> call({
    required String masterPassword,
    required bool enableBiometrics,
  }) async {
    if (masterPassword.trim().length < 8) {
      return const Failure<VaultStatusEntity>(
        InvalidMasterPasswordFailure(
          'Master password must be at least 8 characters long.',
        ),
      );
    }
    return _repo.initializeVault(
      masterPassword: masterPassword,
      enableBiometrics: enableBiometrics,
    );
  }
}

class UnlockVaultWithPassword {
  const UnlockVaultWithPassword(this._repo);
  final VaultRepository _repo;

  Future<Result<VaultStatusEntity>> call({
    required String masterPassword,
    required bool enableBiometrics,
  }) async {
    if (masterPassword.isEmpty) {
      return const Failure<VaultStatusEntity>(
        InvalidMasterPasswordFailure('Enter your master password to unlock.'),
      );
    }
    return _repo.unlockWithPassword(
      masterPassword: masterPassword,
      enableBiometrics: enableBiometrics,
    );
  }
}

class UnlockVaultWithBiometrics {
  const UnlockVaultWithBiometrics(this._repo);
  final VaultRepository _repo;

  Future<Result<VaultStatusEntity>> call() => _repo.unlockWithBiometrics();
}

class SetBiometricUnlockEnabled {
  const SetBiometricUnlockEnabled(this._repo);
  final VaultRepository _repo;

  Future<Result<VaultStatusEntity>> call({required bool enabled}) =>
      _repo.setBiometricUnlockEnabled(enabled: enabled);
}

class LockVault {
  const LockVault(this._repo);
  final VaultRepository _repo;

  Future<Result<VaultStatusEntity>> call() => _repo.lockVault();
}

class ChangeMasterPassword {
  const ChangeMasterPassword(this._repo);
  final VaultRepository _repo;

  Future<Result<VaultStatusEntity>> call({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (newPassword.trim().length < 8) {
      return const Failure<VaultStatusEntity>(
        InvalidMasterPasswordFailure(
          'New master password must be at least 8 characters long.',
        ),
      );
    }
    return _repo.changeMasterPassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
  }
}

class LoadVaultSnapshot {
  const LoadVaultSnapshot(this._repo);
  final VaultRepository _repo;

  Future<Result<VaultSnapshotEntity>> call() => _repo.loadSnapshot();
}

class ExportEncryptedBackup {
  const ExportEncryptedBackup(this._repo);
  final VaultRepository _repo;

  Future<Result<void>> call({
    required String backupPassphrase,
    required String destPath,
  }) async {
    if (backupPassphrase.trim().length < 8) {
      return const Failure<void>(
        InvalidBackupFailure(
          'Backup passphrase must be at least 8 characters long.',
        ),
      );
    }
    return _repo.exportBackup(
      backupPassphrase: backupPassphrase,
      destPath: destPath,
    );
  }
}

class ImportEncryptedBackup {
  const ImportEncryptedBackup(this._repo);
  final VaultRepository _repo;

  Future<Result<BackupImportReportEntity>> call({
    required String backupPassphrase,
    required String srcPath,
  }) =>
      _repo.importBackup(backupPassphrase: backupPassphrase, srcPath: srcPath);
}

class ResetLocalVault {
  const ResetLocalVault(this._repo);
  final VaultRepository _repo;

  Future<Result<VaultStatusEntity>> call() => _repo.resetLocalVault();
}
