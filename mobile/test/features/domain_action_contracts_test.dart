import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sterm_mobile/core/error/app_failure.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/vault/domain/repositories/vault_repository.dart';
import 'package:sterm_mobile/features/vault/domain/usecases/vault_usecases.dart';
import 'package:sterm_mobile/features/hosts/domain/repositories/hosts_repository.dart';
import 'package:sterm_mobile/features/hosts/domain/usecases/hosts_usecases.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/keys/domain/repositories/keys_repository.dart';
import 'package:sterm_mobile/features/keys/domain/usecases/keys_usecases.dart';
import 'package:sterm_mobile/features/keys/domain/entities/key_entities.dart';
import 'package:sterm_mobile/features/snippets/domain/repositories/snippets_repository.dart';
import 'package:sterm_mobile/features/snippets/domain/usecases/snippets_usecases.dart';
import 'package:sterm_mobile/features/snippets/domain/entities/command_snippet_entity.dart';
import 'package:sterm_mobile/features/sync/domain/repositories/sync_repository.dart';
import 'package:sterm_mobile/features/sync/domain/usecases/sync_usecases.dart';
import 'package:sterm_mobile/features/settings/domain/repositories/settings_repository.dart';
import 'package:sterm_mobile/features/settings/domain/entities/app_preferences_entity.dart';
import 'package:sterm_mobile/features/tunnels/domain/repositories/tunnels_repository.dart';
import 'package:sterm_mobile/features/tunnels/domain/usecases/tunnels_usecases.dart';
import 'package:sterm_mobile/features/tunnels/domain/entities/tunnel_entities.dart';
import 'package:sterm_mobile/features/terminal/domain/repositories/ssh_repository.dart';
import 'package:sterm_mobile/features/sftp/domain/repositories/sftp_repository.dart';

class _Vault extends Mock implements VaultRepository {}

class _Hosts extends Mock implements HostsRepository {}

class _Keys extends Mock implements KeysRepository {}

class _Snippets extends Mock implements SnippetsRepository {}

class _Sync extends Mock implements SyncRepository {}

class _Settings extends Mock implements SettingsRepository {}

class _Tunnels extends Mock implements TunnelsRepository {}

class _Ssh extends Mock implements SshRepository {}

class _Sftp extends Mock implements SftpRepository {}

const failure = UnexpectedFailure('Backend unavailable');
void checkResult<T>(
  String label,
  Future<Result<T>> Function() action,
  Future<Result<T>> Function() backend,
) {
  test(label, () async {
    when(backend).thenAnswer((_) async => Failure<T>(failure));
    final result = await action();
    expect(
      result,
      isA<Failure<T>>().having((r) => r.failure, 'cause', same(failure)),
    );
    verify(backend).called(1);
  });
}

void checkStream<T>(
  String label,
  Stream<T> Function() action,
  Stream<T> Function() backend,
) {
  test(label, () async {
    when(backend).thenAnswer((_) => Stream<T>.error(failure));
    await expectLater(
      action(),
      emitsInOrder([emitsError(same(failure)), emitsDone]),
    );
    verify(backend).called(1);
  });
}

void main() {
  const password = ' passphrase ';
  group('Vault repository failures', () {
    late _Vault repo;
    setUp(() => repo = _Vault());

    checkResult(
      'GetVaultStatus',
      () => GetVaultStatus(repo)(),
      () => repo.getStatus(),
    );
    checkResult(
      'InitializeVault',
      () => InitializeVault(repo)(
        masterPassword: password,
        enableBiometrics: true,
      ),
      () => repo.initializeVault(
        masterPassword: password,
        enableBiometrics: true,
      ),
    );
    checkResult(
      'UnlockVaultWithPassword',
      () => UnlockVaultWithPassword(repo)(
        masterPassword: password,
        enableBiometrics: false,
      ),
      () => repo.unlockWithPassword(
        masterPassword: password,
        enableBiometrics: false,
      ),
    );
    checkResult(
      'UnlockVaultWithBiometrics',
      () => UnlockVaultWithBiometrics(repo)(),
      () => repo.unlockWithBiometrics(),
    );
    checkResult(
      'SetBiometricUnlockEnabled',
      () => SetBiometricUnlockEnabled(repo)(enabled: false),
      () => repo.setBiometricUnlockEnabled(enabled: false),
    );
    checkResult('LockVault', () => LockVault(repo)(), () => repo.lockVault());
    checkResult(
      'LoadVaultSnapshot',
      () => LoadVaultSnapshot(repo)(),
      () => repo.loadSnapshot(),
    );
    checkResult(
      'ChangeMasterPassword',
      () => ChangeMasterPassword(repo)(
        currentPassword: password,
        newPassword: "new password",
      ),
      () => repo.changeMasterPassword(
        currentPassword: password,
        newPassword: "new password",
      ),
    );
    checkResult(
      'ExportEncryptedBackup',
      () => ExportEncryptedBackup(repo)(
        backupPassphrase: password,
        destPath: "/export",
      ),
      () => repo.exportBackup(backupPassphrase: password, destPath: "/export"),
    );
    checkResult(
      'ImportEncryptedBackup',
      () => ImportEncryptedBackup(repo)(
        backupPassphrase: password,
        srcPath: "/import",
      ),
      () => repo.importBackup(backupPassphrase: password, srcPath: "/import"),
    );
    checkResult(
      'ResetLocalVault',
      () => ResetLocalVault(repo)(),
      () => repo.resetLocalVault(),
    );
  });
  group('Hosts repository failures', () {
    late _Hosts repo;
    setUp(() => repo = _Hosts());
    const host = HostEntity(
      id: 'h',
      hostname: 'server',
      label: '',
      username: 'ops',
      updatedAt: 0,
    );
    const group = GroupEntity(id: 'g', name: ' Ops ', updatedAt: 0);
    setUpAll(() {
      registerFallbackValue(host);
      registerFallbackValue(group);
    });
    checkResult(
      'UpsertHost',
      () => UpsertHost(repo)(host),
      () => repo.upsertHost(
        any(
          that: isA<HostEntity>().having(
            (h) => h.label,
            'fallback label',
            'server',
          ),
        ),
      ),
    );
    checkResult(
      'UpsertGroup',
      () => UpsertGroup(repo)(group),
      () => repo.upsertGroup(
        any(
          that: isA<GroupEntity>().having(
            (g) => g.name,
            'normalized name',
            'Ops',
          ),
        ),
      ),
    );
    checkResult(
      'DeleteHost',
      () => DeleteHost(repo)('h'),
      () => repo.deleteHost('h'),
    );
    checkResult(
      'DeleteGroup',
      () => DeleteGroup(repo)('g'),
      () => repo.deleteGroup('g'),
    );
    checkResult(
      'ProbeHostLatency',
      () => ProbeHostLatency(repo)(hostname: 'server', port: 2222),
      () => repo.probeLatency(hostname: 'server', port: 2222, timeoutMs: 2500),
    );
  });
  group('Keys repository failures', () {
    late _Keys repo;
    setUp(() => repo = _Keys());
    const input = CredentialInput(
      id: 'key',
      label: 'login',
      kind: CredentialKind.password,
      password: password,
    );
    checkResult(
      'UpsertCredential',
      () => UpsertCredential(repo)(input),
      () => repo.upsertCredential(input),
    );
    checkResult(
      'DeleteCredential',
      () => DeleteCredential(repo)('key'),
      () => repo.deleteCredential('key'),
    );
    checkResult(
      'GenerateSshKeypair',
      () => GenerateSshKeypair(repo)(comment: ' ops ', passphrase: password),
      () => repo.generateEd25519Keypair(comment: 'ops', passphrase: password),
    );
    checkResult(
      'InspectPrivateKey',
      () => InspectPrivateKey(repo)(privateKeyPem: 'key text', passphrase: ''),
      () => repo.inspectPrivateKey(privateKeyPem: 'key text', passphrase: null),
    );
    checkResult(
      'ListKnownHosts',
      () => ListKnownHosts(repo)(),
      () => repo.listKnownHosts(),
    );
    checkResult(
      'DeleteKnownHost',
      () => DeleteKnownHost(repo)('key'),
      () => repo.deleteKnownHost('key'),
    );
  });
  group('Snippets repository failures', () {
    late _Snippets repo;
    setUp(() => repo = _Snippets());
    const snippet = CommandSnippetEntity(
      id: 'c',
      command: ' pwd ',
      lastUsedAt: 0,
      updatedAt: 0,
    );
    setUpAll(() => registerFallbackValue(snippet));
    checkResult(
      'UpsertSnippet',
      () => UpsertSnippet(repo)(snippet),
      () => repo.upsertSnippet(
        any(
          that: isA<CommandSnippetEntity>().having(
            (s) => s.command,
            'command',
            'pwd',
          ),
        ),
      ),
    );
    checkResult(
      'RecordSnippetUsage',
      () => RecordSnippetUsage(repo)(command: 'pwd', hostId: 'h'),
      () => repo.recordUsage(command: 'pwd', hostId: 'h'),
    );
    checkResult(
      'DeleteSnippet',
      () => DeleteSnippet(repo)('c'),
      () => repo.deleteSnippet('c'),
    );
  });
  group('Sync repository failures', () {
    late _Sync repo;
    setUp(() => repo = _Sync());

    checkResult(
      'RestoreSyncSession',
      () => RestoreSyncSession(repo)(),
      () => repo.restoreSavedSession(),
    );
    checkResult(
      'GetSyncStatus',
      () => GetSyncStatus(repo)(),
      () => repo.getStatus(),
    );
    checkResult(
      'RegisterSyncAccount',
      () => RegisterSyncAccount(repo)(
        serverUrl: ' https://relay.test ',
        email: ' ops@example.test ',
        masterPassword: password,
      ),
      () => repo.register(
        serverUrl: 'https://relay.test',
        email: 'ops@example.test',
        masterPassword: password,
      ),
    );
    checkResult(
      'LoginSyncAccount',
      () => LoginSyncAccount(repo)(
        serverUrl: 'https://relay.test',
        email: 'ops@example.test',
        masterPassword: password,
      ),
      () => repo.login(
        serverUrl: 'https://relay.test',
        email: 'ops@example.test',
        masterPassword: password,
      ),
    );
    checkResult('RunSyncNow', () => RunSyncNow(repo)(), () => repo.syncNow());
    checkResult(
      'GetAccountProfile',
      () => GetAccountProfile(repo)(),
      () => repo.getProfile(),
    );
    checkResult(
      'ListPeerDevices',
      () => ListPeerDevices(repo)(),
      () => repo.listPeers(),
    );
    checkResult(
      'RevokePeerDevice',
      () => RevokePeerDevice(repo)('device'),
      () => repo.revokePeer('device'),
    );
    checkResult('LogoutSync', () => LogoutSync(repo)(), () => repo.logout());
    checkResult(
      'DeleteSyncAccount',
      () => DeleteSyncAccount(repo)(currentPassword: password),
      () => repo.deleteAccount(currentPassword: password),
    );
  });
  group('Settings repository failures', () {
    late _Settings repo;
    setUp(() => repo = _Settings());
    const prefs = AppPreferencesEntity(autoReconnect: true);
    checkResult(
      'LoadAppPreferences',
      () => LoadAppPreferences(repo)(),
      () => repo.loadPreferences(),
    );
    checkResult(
      'SaveAppPreferences',
      () => SaveAppPreferences(repo)(prefs),
      () => repo.savePreferences(prefs),
    );
  });
  group('Tunnels repository failures', () {
    late _Tunnels repo;
    setUp(() => repo = _Tunnels());
    const rule = PortForwardEntity(
      id: 'rule',
      label: 'port',
      hostId: 'h',
      kind: PortForwardKind.local,
      bindPort: 0,
      targetHost: 'app',
      targetPort: 443,
      updatedAt: 0,
    );
    checkResult(
      'UpsertPortForward',
      () => UpsertPortForward(repo)(rule),
      () => repo.upsertPortForward(rule),
    );
    checkResult(
      'DeletePortForward',
      () => DeletePortForward(repo)('rule'),
      () => repo.deletePortForward('rule'),
    );
    checkResult(
      'StartTunnel',
      () => StartTunnel(repo)(
        hostId: 'h',
        kind: PortForwardKind.remote,
        bindAddress: '127.0.0.1',
        bindPort: 3000,
        targetHost: 'app',
        targetPort: 80,
      ),
      () => repo.startTunnel(
        hostId: 'h',
        kind: PortForwardKind.remote,
        bindAddress: '127.0.0.1',
        bindPort: 3000,
        targetHost: 'app',
        targetPort: 80,
      ),
    );
    checkResult(
      'StopTunnel',
      () => StopTunnel(repo)('active'),
      () => repo.stopTunnel('active'),
    );
    checkResult(
      'ListActiveTunnels',
      () => ListActiveTunnels(repo)(),
      () => repo.listActiveTunnels(),
    );
  });
  group('Ssh repository failures', () {
    late _Ssh repo;
    setUp(() => repo = _Ssh());
    const bytes = [0x1b, 0x03];
    checkStream(
      'ConnectHostSession',
      () => ConnectHostSession(repo)(
        hostId: 'h',
        cols: 0,
        rows: 1000,
        overridePassword: password,
      ),
      () => repo.connectHost(
        hostId: 'h',
        cols: 20,
        rows: 250,
        overridePassword: password,
      ),
    );
    checkResult(
      'SendTerminalBytes',
      () => SendTerminalBytes(repo)(sessionId: 's', bytes: bytes),
      () => repo.sendTerminalBytes(sessionId: 's', bytes: bytes),
    );
    checkResult(
      'ResizeTerminal',
      () => ResizeTerminal(repo)(sessionId: 's', cols: 800, rows: 1),
      () => repo.resizeTerminal(sessionId: 's', cols: 500, rows: 5),
    );
    checkResult(
      'DisconnectSession',
      () => DisconnectSession(repo)('s'),
      () => repo.disconnectSession('s'),
    );
    checkResult(
      'CheckSessionAlive',
      () => CheckSessionAlive(repo)('s'),
      () => repo.isSessionAlive('s'),
    );
    checkResult(
      'ResolveHostKeyChallenge',
      () => ResolveHostKeyChallenge(repo)(challengeId: 'key', accept: false),
      () => repo.resolveHostKey(challengeId: 'key', accept: false),
    );
    checkResult(
      'ResolveKbiChallenge',
      () => ResolveKbiChallenge(repo)(challengeId: '2fa', answers: null),
      () => repo.resolveKbi(challengeId: '2fa', answers: null),
    );
    checkResult(
      'GetActiveKeepAliveCounts',
      () => GetActiveKeepAliveCounts(repo)(),
      () => repo.activeKeepAliveCounts(),
    );
  });
  group('Sftp repository failures', () {
    late _Sftp repo;
    setUp(() => repo = _Sftp());

    checkResult(
      'OpenSftpForHost',
      () => OpenSftpForHost(repo)('h'),
      () => repo.openForHost('h'),
    );
    checkResult(
      'OpenSftpForSession',
      () => OpenSftpForSession(repo)('s'),
      () => repo.openForSession('s'),
    );
    checkResult(
      'CloseSftpHandle',
      () => CloseSftpHandle(repo)('fs'),
      () => repo.close('fs'),
    );
    checkResult(
      'ListRemoteDirectory',
      () => ListRemoteDirectory(repo)(sftpId: 'fs', path: '/remote'),
      () => repo.listRemoteDir(sftpId: 'fs', path: '/remote'),
    );
    checkResult(
      'ListLocalDirectory',
      () => ListLocalDirectory(repo)('/local'),
      () => repo.listLocalDir('/local'),
    );
    checkStream(
      'DownloadRemoteFile',
      () => DownloadRemoteFile(repo)(
        sftpId: 'fs',
        remotePath: '/remote',
        localPath: '/local',
      ),
      () => repo.downloadFile(
        sftpId: 'fs',
        remotePath: '/remote',
        localPath: '/local',
      ),
    );
    checkStream(
      'UploadLocalFile',
      () => UploadLocalFile(repo)(
        sftpId: 'fs',
        localPath: '/local',
        remotePath: '/remote',
      ),
      () => repo.uploadFile(
        sftpId: 'fs',
        localPath: '/local',
        remotePath: '/remote',
      ),
    );
    checkResult(
      'CancelSftpTransfer',
      () => CancelSftpTransfer(repo)('transfer'),
      () => repo.cancelTransfer('transfer'),
    );
    checkResult(
      'ReadRemoteTextFile',
      () => ReadRemoteTextFile(repo)(sftpId: 'fs', remotePath: '/config'),
      () => repo.readRemoteText(sftpId: 'fs', remotePath: '/config'),
    );
    checkResult(
      'WriteRemoteTextFile',
      () => WriteRemoteTextFile(repo)(
        sftpId: 'fs',
        remotePath: '/config',
        content: 'x\n',
      ),
      () => repo.writeRemoteText(
        sftpId: 'fs',
        remotePath: '/config',
        content: 'x\n',
      ),
    );
    checkResult(
      'CreateRemoteDirectory',
      () => CreateRemoteDirectory(repo)(sftpId: 'fs', remotePath: '/dir'),
      () => repo.createRemoteDir(sftpId: 'fs', remotePath: '/dir'),
    );
    checkResult(
      'RenameRemotePath',
      () => RenameRemotePath(repo)(
        sftpId: 'fs',
        oldPath: '/old',
        newPath: '/new',
      ),
      () => repo.renameRemoteEntry(
        sftpId: 'fs',
        oldPath: '/old',
        newPath: '/new',
      ),
    );
    checkResult(
      'DeleteRemotePath',
      () =>
          DeleteRemotePath(repo)(sftpId: 'fs', remotePath: '/dir', isDir: true),
      () =>
          repo.deleteRemoteEntry(sftpId: 'fs', remotePath: '/dir', isDir: true),
    );
    checkResult(
      'ChangeRemotePermissions',
      () => ChangeRemotePermissions(repo)(
        sftpId: 'fs',
        remotePath: '/file',
        mode: 0,
      ),
      () => repo.chmodRemoteEntry(sftpId: 'fs', remotePath: '/file', mode: 0),
    );
  });
}
