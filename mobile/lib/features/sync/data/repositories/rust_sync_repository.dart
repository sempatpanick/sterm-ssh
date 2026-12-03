import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/platform/rust_error_mapper.dart';
import 'package:sterm_mobile/core/platform/secure_key_store.dart';
import 'package:sterm_mobile/features/sync/data/mappers/sync_mapper.dart';
import 'package:sterm_mobile/features/sync/domain/entities/sync_entities.dart';
import 'package:sterm_mobile/features/sync/domain/repositories/sync_repository.dart';
import 'package:sterm_mobile/src/rust/api/sync.dart' as sync_api;

class RustSyncRepository implements SyncRepository {
  RustSyncRepository({required this.keyStore});

  final SecureKeyStore keyStore;

  @override
  Future<Result<SyncStatusEntity>> restoreSavedSession() =>
      guardRustCall(() async {
        final savedJson = await keyStore.read(
          FlutterSecureKeyStore.syncSessionSlot,
        );
        if (savedJson == null || savedJson.isEmpty) {
          final dto = await sync_api.syncStatus();
          return SyncMapper.statusToDomain(dto);
        }
        final dto = await sync_api.syncRestoreSession(sessionJson: savedJson);
        if (!dto.signedIn) {
          await keyStore.delete(FlutterSecureKeyStore.syncSessionSlot);
        }
        return SyncMapper.statusToDomain(dto);
      });

  @override
  Future<Result<SyncStatusEntity>> getStatus() => guardRustCall(() async {
    final dto = await sync_api.syncStatus();
    return SyncMapper.statusToDomain(dto);
  });

  @override
  Future<Result<SyncStatusEntity>> register({
    required String serverUrl,
    required String email,
    required String masterPassword,
  }) => guardRustCall(() async {
    final bioEnabled =
        await keyStore.read(FlutterSecureKeyStore.biometricEnabledSlot) ==
        'true';
    final res = await sync_api.syncRegister(
      serverUrl: serverUrl,
      email: email,
      masterPassword: masterPassword,
      exportKeyForBiometrics: bioEnabled,
    );
    await keyStore.write(
      FlutterSecureKeyStore.syncSessionSlot,
      res.sessionJson,
    );
    if (bioEnabled && res.exportedVaultKeyB64 != null) {
      await keyStore.write(
        FlutterSecureKeyStore.vaultKeySlot,
        res.exportedVaultKeyB64!,
      );
    }
    return SyncMapper.statusToDomain(res.status);
  });

  @override
  Future<Result<SyncStatusEntity>> login({
    required String serverUrl,
    required String email,
    required String masterPassword,
  }) => guardRustCall(() async {
    final bioEnabled =
        await keyStore.read(FlutterSecureKeyStore.biometricEnabledSlot) ==
        'true';
    final res = await sync_api.syncLogin(
      serverUrl: serverUrl,
      email: email,
      masterPassword: masterPassword,
      exportKeyForBiometrics: bioEnabled,
    );
    await keyStore.write(
      FlutterSecureKeyStore.syncSessionSlot,
      res.sessionJson,
    );
    if (bioEnabled && res.exportedVaultKeyB64 != null) {
      await keyStore.write(
        FlutterSecureKeyStore.vaultKeySlot,
        res.exportedVaultKeyB64!,
      );
    }
    return SyncMapper.statusToDomain(res.status);
  });

  @override
  Future<Result<SyncRunReportEntity>> syncNow() => guardRustCall(() async {
    final dto = await sync_api.syncNow();
    return SyncMapper.reportToDomain(dto);
  });

  @override
  Future<Result<AccountProfileEntity>> getProfile() => guardRustCall(() async {
    final dto = await sync_api.syncProfile();
    return SyncMapper.profileToDomain(dto);
  });

  @override
  Future<Result<List<PeerDeviceEntity>>> listPeers() => guardRustCall(() async {
    final list = await sync_api.syncListPeers();
    return list.map(SyncMapper.peerToDomain).toList(growable: false);
  });

  @override
  Future<Result<void>> revokePeer(String deviceId) =>
      guardRustCall(() => sync_api.syncRevokePeer(deviceId: deviceId));

  @override
  Future<Result<SyncStatusEntity>> logout() => guardRustCall(() async {
    await keyStore.delete(FlutterSecureKeyStore.syncSessionSlot);
    final dto = await sync_api.syncLogout();
    return SyncMapper.statusToDomain(dto);
  });

  @override
  Future<Result<void>> deleteAccount({required String currentPassword}) =>
      guardRustCall(() async {
        await sync_api.syncDeleteAccount(currentPassword: currentPassword);
        await keyStore.delete(FlutterSecureKeyStore.syncSessionSlot);
      });
}
