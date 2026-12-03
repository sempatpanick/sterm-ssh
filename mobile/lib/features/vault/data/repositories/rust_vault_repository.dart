import 'package:sterm_mobile/core/error/app_failure.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/platform/biometric_auth_service.dart';
import 'package:sterm_mobile/core/platform/rust_error_mapper.dart';
import 'package:sterm_mobile/core/platform/secure_key_store.dart';
import 'package:sterm_mobile/features/vault/data/mappers/vault_mapper.dart';
import 'package:sterm_mobile/features/vault/domain/entities/vault_entities.dart';
import 'package:sterm_mobile/features/vault/domain/repositories/vault_repository.dart';
import 'package:sterm_mobile/src/rust/api/vault.dart' as vault_api;
import 'package:sterm_mobile/src/rust/api/sync.dart' as sync_api;

class RustVaultRepository implements VaultRepository {
  RustVaultRepository({required this.keyStore, required this.biometrics});

  final SecureKeyStore keyStore;
  final BiometricAuthService biometrics;

  Future<bool> _hasBiometricKey() async {
    final enabled = await keyStore.read(
      FlutterSecureKeyStore.biometricEnabledSlot,
    );
    final key = await keyStore.read(FlutterSecureKeyStore.vaultKeySlot);
    return enabled == 'true' && key != null && key.isEmpty == false;
  }

  @override
  Future<Result<VaultStatusEntity>> getStatus() => guardRustCall(() async {
    final dto = await vault_api.vaultStatus();
    final bio = await _hasBiometricKey();
    return VaultMapper.statusToDomain(dto, biometricEnabled: bio);
  });

  @override
  Future<Result<VaultStatusEntity>> initializeVault({
    required String masterPassword,
    required bool enableBiometrics,
  }) => guardRustCall(() async {
    final res = await vault_api.initializeVault(
      masterPassword: masterPassword,
      enableBiometricKeyExport: enableBiometrics,
    );
    if (enableBiometrics && res.exportedVaultKeyB64 != null) {
      await keyStore.write(
        FlutterSecureKeyStore.vaultKeySlot,
        res.exportedVaultKeyB64!,
      );
      await keyStore.write(FlutterSecureKeyStore.biometricEnabledSlot, 'true');
    }
    final bio = await _hasBiometricKey();
    return VaultMapper.statusToDomain(res.status, biometricEnabled: bio);
  });

  @override
  Future<Result<VaultStatusEntity>> unlockWithPassword({
    required String masterPassword,
    required bool enableBiometrics,
  }) => guardRustCall(() async {
    final preserveExistingBio = enableBiometrics || await _hasBiometricKey();
    final res = await vault_api.unlockWithPassword(
      masterPassword: masterPassword,
      exportKeyForBiometrics: preserveExistingBio,
    );
    if (preserveExistingBio && res.exportedVaultKeyB64 != null) {
      await keyStore.write(
        FlutterSecureKeyStore.vaultKeySlot,
        res.exportedVaultKeyB64!,
      );
      await keyStore.write(FlutterSecureKeyStore.biometricEnabledSlot, 'true');
    }
    final bio = await _hasBiometricKey();
    return VaultMapper.statusToDomain(res.status, biometricEnabled: bio);
  });

  @override
  Future<Result<VaultStatusEntity>> unlockWithBiometrics() async {
    final authResult = await biometrics.authenticate(
      reason: 'Unlock your STerm SSH encrypted vault',
    );
    if (authResult is Failure<bool>) {
      return Failure<VaultStatusEntity>(authResult.failure);
    }
    if (authResult is! Success<bool> || !authResult.value) {
      return const Failure<VaultStatusEntity>(BiometricCancelledFailure());
    }

    return guardRustCall(() async {
      final storedKey = await keyStore.read(FlutterSecureKeyStore.vaultKeySlot);
      if (storedKey == null || storedKey.isEmpty) {
        throw const BiometricUnavailableFailure(
          'Unlock once with your master password to enroll biometric quick unlock.',
        );
      }
      final dto = await vault_api.unlockWithVaultKeyB64(vaultKeyB64: storedKey);
      return VaultMapper.statusToDomain(dto, biometricEnabled: true);
    });
  }

  @override
  Future<Result<VaultStatusEntity>> setBiometricUnlockEnabled({
    required bool enabled,
  }) async {
    if (!enabled) {
      await keyStore.delete(FlutterSecureKeyStore.vaultKeySlot);
      await keyStore.delete(FlutterSecureKeyStore.biometricEnabledSlot);
      return getStatus();
    }

    final authResult = await biometrics.authenticate(
      reason: 'Enable biometric quick unlock for STerm SSH',
    );
    if (authResult is Failure<bool>) {
      return Failure<VaultStatusEntity>(authResult.failure);
    }
    if (authResult is! Success<bool> || !authResult.value) {
      return const Failure<VaultStatusEntity>(BiometricCancelledFailure());
    }

    return guardRustCall(() async {
      final exportedB64 = await vault_api.exportUnlockedVaultKeyB64();
      await keyStore.write(FlutterSecureKeyStore.vaultKeySlot, exportedB64);
      await keyStore.write(FlutterSecureKeyStore.biometricEnabledSlot, 'true');
      final dto = await vault_api.vaultStatus();
      return VaultMapper.statusToDomain(dto, biometricEnabled: true);
    });
  }

  @override
  Future<Result<VaultStatusEntity>> lockVault() => guardRustCall(() async {
    final dto = await vault_api.lockVault();
    final bio = await _hasBiometricKey();
    return VaultMapper.statusToDomain(dto, biometricEnabled: bio);
  });

  @override
  Future<Result<VaultStatusEntity>> changeMasterPassword({
    required String currentPassword,
    required String newPassword,
  }) => guardRustCall(() async {
    final bio = await _hasBiometricKey();
    final res = await vault_api.changeMasterPassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
      exportKeyForBiometrics: bio,
    );
    final session = await sync_api.syncExportSessionJson();
    if (session != null) {
      await keyStore.write(FlutterSecureKeyStore.syncSessionSlot, session);
    }
    if (bio && res.exportedVaultKeyB64 != null) {
      await keyStore.write(
        FlutterSecureKeyStore.vaultKeySlot,
        res.exportedVaultKeyB64!,
      );
    }
    return VaultMapper.statusToDomain(res.status, biometricEnabled: bio);
  });

  @override
  Future<Result<VaultSnapshotEntity>> loadSnapshot() => guardRustCall(() async {
    final dto = await vault_api.listSnapshot();
    return VaultMapper.snapshotToDomain(dto);
  });

  @override
  Future<Result<void>> exportBackup({
    required String backupPassphrase,
    required String destPath,
  }) => guardRustCall(
    () => vault_api.exportBackup(
      backupPassphrase: backupPassphrase,
      destPath: destPath,
    ),
  );

  @override
  Future<Result<BackupImportReportEntity>> importBackup({
    required String backupPassphrase,
    required String srcPath,
  }) => guardRustCall(() async {
    final dto = await vault_api.importBackup(
      backupPassphrase: backupPassphrase,
      srcPath: srcPath,
    );
    return VaultMapper.backupReportToDomain(dto);
  });

  @override
  Future<Result<VaultStatusEntity>> resetLocalVault() =>
      guardRustCall(() async {
        await keyStore.delete(FlutterSecureKeyStore.vaultKeySlot);
        await keyStore.delete(FlutterSecureKeyStore.biometricEnabledSlot);
        await keyStore.delete(FlutterSecureKeyStore.syncSessionSlot);
        final dto = await vault_api.resetLocalVault();
        return VaultMapper.statusToDomain(dto, biometricEnabled: false);
      });
}
