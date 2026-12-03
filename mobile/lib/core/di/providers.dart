import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/feedback/app_toast_service.dart';
import 'package:sterm_mobile/core/platform/background_keep_alive_service.dart';
import 'package:sterm_mobile/core/platform/biometric_auth_service.dart';
import 'package:sterm_mobile/core/platform/secure_key_store.dart';
import 'package:sterm_mobile/core/platform/sensitive_clipboard_service.dart';
import 'package:sterm_mobile/features/hosts/data/repositories/rust_hosts_repository.dart';
import 'package:sterm_mobile/features/hosts/domain/repositories/hosts_repository.dart';
import 'package:sterm_mobile/features/hosts/domain/usecases/hosts_usecases.dart';
import 'package:sterm_mobile/features/keys/data/repositories/rust_keys_repository.dart';
import 'package:sterm_mobile/features/keys/domain/repositories/keys_repository.dart';
import 'package:sterm_mobile/features/keys/domain/usecases/keys_usecases.dart';
import 'package:sterm_mobile/features/settings/data/repositories/secure_settings_repository.dart';
import 'package:sterm_mobile/features/settings/domain/repositories/settings_repository.dart';
import 'package:sterm_mobile/features/sftp/data/repositories/rust_sftp_repository.dart';
import 'package:sterm_mobile/features/sftp/domain/repositories/sftp_repository.dart';
import 'package:sterm_mobile/features/snippets/data/repositories/rust_snippets_repository.dart';
import 'package:sterm_mobile/features/snippets/domain/repositories/snippets_repository.dart';
import 'package:sterm_mobile/features/snippets/domain/usecases/snippets_usecases.dart';
import 'package:sterm_mobile/features/sync/data/repositories/rust_sync_repository.dart';
import 'package:sterm_mobile/features/sync/domain/repositories/sync_repository.dart';
import 'package:sterm_mobile/features/sync/domain/usecases/sync_usecases.dart';
import 'package:sterm_mobile/features/terminal/data/repositories/rust_ssh_repository.dart';
import 'package:sterm_mobile/features/terminal/domain/repositories/ssh_repository.dart';
import 'package:sterm_mobile/features/tunnels/data/repositories/rust_tunnels_repository.dart';
import 'package:sterm_mobile/features/tunnels/domain/repositories/tunnels_repository.dart';
import 'package:sterm_mobile/features/tunnels/domain/usecases/tunnels_usecases.dart';
import 'package:sterm_mobile/features/vault/data/repositories/rust_vault_repository.dart';
import 'package:sterm_mobile/features/vault/domain/repositories/vault_repository.dart';
import 'package:sterm_mobile/features/vault/domain/usecases/vault_usecases.dart';

// Platform services
final secureKeyStoreProvider = Provider<SecureKeyStore>(
  (ref) => FlutterSecureKeyStore(),
);

final biometricAuthServiceProvider = Provider<BiometricAuthService>(
  (ref) => LocalBiometricAuthService(),
);

final backgroundKeepAliveServiceProvider = Provider<BackgroundKeepAliveService>(
  (ref) => AndroidForegroundKeepAliveService(),
);

final sensitiveClipboardServiceProvider = Provider<SensitiveClipboardService>((
  ref,
) {
  final svc = SensitiveClipboardService();
  ref.onDispose(svc.dispose);
  return svc;
});

final appToastServiceProvider = Provider<AppToastService>(
  (ref) => const ToastificationToastService(),
);

/// Writable app sandbox directory path used for SFTP downloads and encrypted vault backups.
final appSandboxDirectoryProvider = Provider<String>((ref) => '.');

// Repositories
final vaultRepositoryProvider = Provider<VaultRepository>(
  (ref) => RustVaultRepository(
    keyStore: ref.watch(secureKeyStoreProvider),
    biometrics: ref.watch(biometricAuthServiceProvider),
  ),
);

final hostsRepositoryProvider = Provider<HostsRepository>(
  (ref) => const RustHostsRepository(),
);

final keysRepositoryProvider = Provider<KeysRepository>(
  (ref) => const RustKeysRepository(),
);

final snippetsRepositoryProvider = Provider<SnippetsRepository>(
  (ref) => const RustSnippetsRepository(),
);

final tunnelsRepositoryProvider = Provider<TunnelsRepository>(
  (ref) => const RustTunnelsRepository(),
);

final syncRepositoryProvider = Provider<SyncRepository>(
  (ref) => RustSyncRepository(keyStore: ref.watch(secureKeyStoreProvider)),
);

final sshRepositoryProvider = Provider<SshRepository>(
  (ref) => const RustSshRepository(),
);

final sftpRepositoryProvider = Provider<SftpRepository>(
  (ref) => const RustSftpRepository(),
);

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SecureSettingsRepository(ref.watch(secureKeyStoreProvider)),
);

// Vault use cases
final getVaultStatusProvider = Provider<GetVaultStatus>(
  (ref) => GetVaultStatus(ref.watch(vaultRepositoryProvider)),
);
final initializeVaultProvider = Provider<InitializeVault>(
  (ref) => InitializeVault(ref.watch(vaultRepositoryProvider)),
);
final unlockWithPasswordProvider = Provider<UnlockVaultWithPassword>(
  (ref) => UnlockVaultWithPassword(ref.watch(vaultRepositoryProvider)),
);
final unlockWithBiometricsProvider = Provider<UnlockVaultWithBiometrics>(
  (ref) => UnlockVaultWithBiometrics(ref.watch(vaultRepositoryProvider)),
);
final setBiometricUnlockEnabledProvider = Provider<SetBiometricUnlockEnabled>(
  (ref) => SetBiometricUnlockEnabled(ref.watch(vaultRepositoryProvider)),
);
final lockVaultProvider = Provider<LockVault>(
  (ref) => LockVault(ref.watch(vaultRepositoryProvider)),
);
final changeMasterPasswordProvider = Provider<ChangeMasterPassword>(
  (ref) => ChangeMasterPassword(ref.watch(vaultRepositoryProvider)),
);
final loadVaultSnapshotProvider = Provider<LoadVaultSnapshot>(
  (ref) => LoadVaultSnapshot(ref.watch(vaultRepositoryProvider)),
);
final exportBackupProvider = Provider<ExportEncryptedBackup>(
  (ref) => ExportEncryptedBackup(ref.watch(vaultRepositoryProvider)),
);
final importBackupProvider = Provider<ImportEncryptedBackup>(
  (ref) => ImportEncryptedBackup(ref.watch(vaultRepositoryProvider)),
);
final resetLocalVaultProvider = Provider<ResetLocalVault>(
  (ref) => ResetLocalVault(ref.watch(vaultRepositoryProvider)),
);

// Hosts use cases
final upsertHostProvider = Provider<UpsertHost>(
  (ref) => UpsertHost(ref.watch(hostsRepositoryProvider)),
);
final deleteHostProvider = Provider<DeleteHost>(
  (ref) => DeleteHost(ref.watch(hostsRepositoryProvider)),
);
final upsertGroupProvider = Provider<UpsertGroup>(
  (ref) => UpsertGroup(ref.watch(hostsRepositoryProvider)),
);
final deleteGroupProvider = Provider<DeleteGroup>(
  (ref) => DeleteGroup(ref.watch(hostsRepositoryProvider)),
);
final probeHostLatencyProvider = Provider<ProbeHostLatency>(
  (ref) => ProbeHostLatency(ref.watch(hostsRepositoryProvider)),
);

// Keys use cases
final upsertCredentialProvider = Provider<UpsertCredential>(
  (ref) => UpsertCredential(ref.watch(keysRepositoryProvider)),
);
final deleteCredentialProvider = Provider<DeleteCredential>(
  (ref) => DeleteCredential(ref.watch(keysRepositoryProvider)),
);
final generateSshKeypairProvider = Provider<GenerateSshKeypair>(
  (ref) => GenerateSshKeypair(ref.watch(keysRepositoryProvider)),
);
final inspectPrivateKeyProvider = Provider<InspectPrivateKey>(
  (ref) => InspectPrivateKey(ref.watch(keysRepositoryProvider)),
);
final listKnownHostsProvider = Provider<ListKnownHosts>(
  (ref) => ListKnownHosts(ref.watch(keysRepositoryProvider)),
);
final deleteKnownHostProvider = Provider<DeleteKnownHost>(
  (ref) => DeleteKnownHost(ref.watch(keysRepositoryProvider)),
);

// Snippets use cases
final upsertSnippetProvider = Provider<UpsertSnippet>(
  (ref) => UpsertSnippet(ref.watch(snippetsRepositoryProvider)),
);
final recordSnippetUsageProvider = Provider<RecordSnippetUsage>(
  (ref) => RecordSnippetUsage(ref.watch(snippetsRepositoryProvider)),
);
final deleteSnippetProvider = Provider<DeleteSnippet>(
  (ref) => DeleteSnippet(ref.watch(snippetsRepositoryProvider)),
);

// Tunnels use cases
final upsertPortForwardProvider = Provider<UpsertPortForward>(
  (ref) => UpsertPortForward(ref.watch(tunnelsRepositoryProvider)),
);
final deletePortForwardProvider = Provider<DeletePortForward>(
  (ref) => DeletePortForward(ref.watch(tunnelsRepositoryProvider)),
);
final startTunnelProvider = Provider<StartTunnel>(
  (ref) => StartTunnel(ref.watch(tunnelsRepositoryProvider)),
);
final stopTunnelProvider = Provider<StopTunnel>(
  (ref) => StopTunnel(ref.watch(tunnelsRepositoryProvider)),
);
final listActiveTunnelsProvider = Provider<ListActiveTunnels>(
  (ref) => ListActiveTunnels(ref.watch(tunnelsRepositoryProvider)),
);

// Sync use cases
final restoreSyncSessionProvider = Provider<RestoreSyncSession>(
  (ref) => RestoreSyncSession(ref.watch(syncRepositoryProvider)),
);
final getSyncStatusProvider = Provider<GetSyncStatus>(
  (ref) => GetSyncStatus(ref.watch(syncRepositoryProvider)),
);
final registerSyncAccountProvider = Provider<RegisterSyncAccount>(
  (ref) => RegisterSyncAccount(ref.watch(syncRepositoryProvider)),
);
final loginSyncAccountProvider = Provider<LoginSyncAccount>(
  (ref) => LoginSyncAccount(ref.watch(syncRepositoryProvider)),
);
final runSyncNowProvider = Provider<RunSyncNow>(
  (ref) => RunSyncNow(ref.watch(syncRepositoryProvider)),
);
final getAccountProfileProvider = Provider<GetAccountProfile>(
  (ref) => GetAccountProfile(ref.watch(syncRepositoryProvider)),
);
final listPeerDevicesProvider = Provider<ListPeerDevices>(
  (ref) => ListPeerDevices(ref.watch(syncRepositoryProvider)),
);
final revokePeerDeviceProvider = Provider<RevokePeerDevice>(
  (ref) => RevokePeerDevice(ref.watch(syncRepositoryProvider)),
);
final logoutSyncProvider = Provider<LogoutSync>(
  (ref) => LogoutSync(ref.watch(syncRepositoryProvider)),
);
final deleteSyncAccountProvider = Provider<DeleteSyncAccount>(
  (ref) => DeleteSyncAccount(ref.watch(syncRepositoryProvider)),
);

// SSH use cases
final connectHostSessionProvider = Provider<ConnectHostSession>(
  (ref) => ConnectHostSession(ref.watch(sshRepositoryProvider)),
);
final sendTerminalBytesProvider = Provider<SendTerminalBytes>(
  (ref) => SendTerminalBytes(ref.watch(sshRepositoryProvider)),
);
final resizeTerminalProvider = Provider<ResizeTerminal>(
  (ref) => ResizeTerminal(ref.watch(sshRepositoryProvider)),
);
final disconnectSessionProvider = Provider<DisconnectSession>(
  (ref) => DisconnectSession(ref.watch(sshRepositoryProvider)),
);
final checkSessionAliveProvider = Provider<CheckSessionAlive>(
  (ref) => CheckSessionAlive(ref.watch(sshRepositoryProvider)),
);
final resolveHostKeyChallengeProvider = Provider<ResolveHostKeyChallenge>(
  (ref) => ResolveHostKeyChallenge(ref.watch(sshRepositoryProvider)),
);
final resolveKbiChallengeProvider = Provider<ResolveKbiChallenge>(
  (ref) => ResolveKbiChallenge(ref.watch(sshRepositoryProvider)),
);
final getActiveKeepAliveCountsProvider = Provider<GetActiveKeepAliveCounts>(
  (ref) => GetActiveKeepAliveCounts(ref.watch(sshRepositoryProvider)),
);

// SFTP use cases
final openSftpForHostProvider = Provider<OpenSftpForHost>(
  (ref) => OpenSftpForHost(ref.watch(sftpRepositoryProvider)),
);
final openSftpForSessionProvider = Provider<OpenSftpForSession>(
  (ref) => OpenSftpForSession(ref.watch(sftpRepositoryProvider)),
);
final closeSftpHandleProvider = Provider<CloseSftpHandle>(
  (ref) => CloseSftpHandle(ref.watch(sftpRepositoryProvider)),
);
final listRemoteDirectoryProvider = Provider<ListRemoteDirectory>(
  (ref) => ListRemoteDirectory(ref.watch(sftpRepositoryProvider)),
);
final listLocalDirectoryProvider = Provider<ListLocalDirectory>(
  (ref) => ListLocalDirectory(ref.watch(sftpRepositoryProvider)),
);
final downloadRemoteFileProvider = Provider<DownloadRemoteFile>(
  (ref) => DownloadRemoteFile(ref.watch(sftpRepositoryProvider)),
);
final uploadLocalFileProvider = Provider<UploadLocalFile>(
  (ref) => UploadLocalFile(ref.watch(sftpRepositoryProvider)),
);
final cancelSftpTransferProvider = Provider<CancelSftpTransfer>(
  (ref) => CancelSftpTransfer(ref.watch(sftpRepositoryProvider)),
);
final readRemoteTextFileProvider = Provider<ReadRemoteTextFile>(
  (ref) => ReadRemoteTextFile(ref.watch(sftpRepositoryProvider)),
);
final writeRemoteTextFileProvider = Provider<WriteRemoteTextFile>(
  (ref) => WriteRemoteTextFile(ref.watch(sftpRepositoryProvider)),
);
final createRemoteDirectoryProvider = Provider<CreateRemoteDirectory>(
  (ref) => CreateRemoteDirectory(ref.watch(sftpRepositoryProvider)),
);
final renameRemotePathProvider = Provider<RenameRemotePath>(
  (ref) => RenameRemotePath(ref.watch(sftpRepositoryProvider)),
);
final deleteRemotePathProvider = Provider<DeleteRemotePath>(
  (ref) => DeleteRemotePath(ref.watch(sftpRepositoryProvider)),
);
final changeRemotePermissionsProvider = Provider<ChangeRemotePermissions>(
  (ref) => ChangeRemotePermissions(ref.watch(sftpRepositoryProvider)),
);

// Settings use cases
final loadAppPreferencesProvider = Provider<LoadAppPreferences>(
  (ref) => LoadAppPreferences(ref.watch(settingsRepositoryProvider)),
);
final saveAppPreferencesProvider = Provider<SaveAppPreferences>(
  (ref) => SaveAppPreferences(ref.watch(settingsRepositoryProvider)),
);
