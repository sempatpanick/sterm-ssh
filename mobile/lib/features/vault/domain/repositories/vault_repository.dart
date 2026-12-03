import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/vault/domain/entities/vault_entities.dart';

abstract interface class VaultRepository {
  Future<Result<VaultStatusEntity>> getStatus();
  Future<Result<VaultStatusEntity>> initializeVault({
    required String masterPassword,
    required bool enableBiometrics,
  });
  Future<Result<VaultStatusEntity>> unlockWithPassword({
    required String masterPassword,
    required bool enableBiometrics,
  });
  Future<Result<VaultStatusEntity>> unlockWithBiometrics();
  Future<Result<VaultStatusEntity>> setBiometricUnlockEnabled({
    required bool enabled,
  });
  Future<Result<VaultStatusEntity>> lockVault();
  Future<Result<VaultStatusEntity>> changeMasterPassword({
    required String currentPassword,
    required String newPassword,
  });
  Future<Result<VaultSnapshotEntity>> loadSnapshot();
  Future<Result<void>> exportBackup({
    required String backupPassphrase,
    required String destPath,
  });
  Future<Result<BackupImportReportEntity>> importBackup({
    required String backupPassphrase,
    required String srcPath,
  });
  Future<Result<VaultStatusEntity>> resetLocalVault();
}
