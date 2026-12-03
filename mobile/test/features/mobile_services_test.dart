import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/error/app_failure.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/platform/background_keep_alive_service.dart';
import 'package:sterm_mobile/core/platform/biometric_auth_service.dart';
import 'package:sterm_mobile/core/platform/secure_key_store.dart';
import 'package:sterm_mobile/features/sftp/domain/entities/sftp_entities.dart';
import 'package:sterm_mobile/features/sftp/domain/repositories/sftp_repository.dart';
import 'package:sterm_mobile/features/sftp/presentation/controllers/sftp_controller.dart';
import 'package:sterm_mobile/features/terminal/domain/entities/terminal_entities.dart';
import 'package:sterm_mobile/features/terminal/domain/repositories/ssh_repository.dart';
import 'package:sterm_mobile/features/vault/data/repositories/rust_vault_repository.dart';
import 'package:sterm_mobile/features/vault/domain/entities/vault_entities.dart';

class _Biometrics extends Mock implements BiometricAuthService {}

class _KeyStore extends Mock implements SecureKeyStore {}

class _Sftp extends Mock implements SftpRepository {}

class _Ssh extends Mock implements SshRepository {}

class _KeepAlive extends Mock implements BackgroundKeepAliveService {}

void main() {
  test(
    'declined authentication never reads the vault key or calls Rust',
    () async {
      final biometrics = _Biometrics();
      final keys = _KeyStore();
      when(() => biometrics.authenticate(reason: any(named: 'reason')))
          .thenAnswer((_) async => const Success(false));
      final repo = RustVaultRepository(keyStore: keys, biometrics: biometrics);
      final result = await repo.unlockWithBiometrics();
      expect(result, isA<Failure<VaultStatusEntity>>());
      expect(
        (result as Failure<VaultStatusEntity>).failure,
        isA<BiometricCancelledFailure>(),
      );
      expect(
        await repo.setBiometricUnlockEnabled(enabled: true),
        isA<Failure<VaultStatusEntity>>(),
      );
      verifyZeroInteractions(keys);
    },
  );

  test('secure storage exceptions become an unlock failure', () async {
    final biometrics = _Biometrics();
    final keys = _KeyStore();
    when(() => biometrics.authenticate(reason: any(named: 'reason')))
        .thenAnswer((_) async => const Success(true));
    when(() => keys.read(FlutterSecureKeyStore.vaultKeySlot))
        .thenThrow(StateError('storage unavailable'));
    final repo = RustVaultRepository(keyStore: keys, biometrics: biometrics);
    expect(
      await repo.unlockWithBiometrics(),
      isA<Failure<VaultStatusEntity>>(),
    );
  });

  test(
    'disconnect closes a late SFTP connection instead of restoring it',
    () async {
      final sftp = _Sftp();
      final ssh = _Ssh();
      final pending = Completer<Result<SftpHandleEntity>>();
      when(() => sftp.openForHost('host')).thenAnswer((_) => pending.future);
      when(() => sftp.close('late'))
          .thenAnswer((_) async => const Success<void>(null));
      when(() => ssh.activeKeepAliveCounts()).thenAnswer(
        (_) async => const Success(
          ActiveKeepAliveCountsEntity(
            activeTerminals: 0,
            activeSftp: 0,
            activeTunnels: 0,
          ),
        ),
      );
      final container = ProviderContainer(
        overrides: [
          sftpRepositoryProvider.overrideWithValue(sftp),
          sshRepositoryProvider.overrideWithValue(ssh),
          backgroundKeepAliveServiceProvider.overrideWithValue(
            NoopKeepAliveService(),
          ),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(sftpControllerProvider.notifier);
      final connecting = controller.connectHost('host');
      expect(container.read(sftpControllerProvider).connecting, isTrue);
      await controller.disconnect();
      pending.complete(
        const Success(
          SftpHandleEntity(
            sftpId: 'late',
            sessionId: 'ssh',
            hostId: 'host',
            hostLabel: 'test',
            remoteCwd: '/',
            localCwd: '/sandbox',
          ),
        ),
      );
      await connecting;
      expect(container.read(sftpControllerProvider).handle, isNull);
      expect(container.read(sftpControllerProvider).connecting, isFalse);
      verify(() => sftp.close('late')).called(1);
      verifyNever(
        () => sftp.listRemoteDir(
          sftpId: any(named: 'sftpId'),
          path: any(named: 'path'),
        ),
      );
    },
  );

  test(
    'SFTP alone updates foreground service on connect and disconnect',
    () async {
      final sftp = _Sftp();
      final ssh = _Ssh();
      final keepAlive = _KeepAlive();
      var active = 0;
      when(() => sftp.openForHost('host')).thenAnswer((_) async {
        active = 1;
        return const Success(
          SftpHandleEntity(
            sftpId: 'sftp',
            sessionId: 'ssh',
            hostId: 'host',
            hostLabel: 'test',
            remoteCwd: '/',
            localCwd: '/sandbox',
          ),
        );
      });
      when(() => sftp.close('sftp')).thenAnswer((_) async {
        active = 0;
        return const Success<void>(null);
      });
      when(() => sftp.listRemoteDir(sftpId: 'sftp', path: '/')).thenAnswer(
        (_) async => const Success(
          DirectoryListingEntity(resolvedPath: '/', entries: []),
        ),
      );
      when(() => sftp.listLocalDir('/sandbox')).thenAnswer(
        (_) async => const Success(
          DirectoryListingEntity(resolvedPath: '/sandbox', entries: []),
        ),
      );
      when(() => ssh.activeKeepAliveCounts()).thenAnswer(
        (_) async => Success(
          ActiveKeepAliveCountsEntity(
            activeTerminals: 0,
            activeSftp: active,
            activeTunnels: 0,
          ),
        ),
      );
      when(
        () => keepAlive.syncActiveCounts(
          activeTerminals: any(named: 'activeTerminals'),
          activeSftp: any(named: 'activeSftp'),
          activeTunnels: any(named: 'activeTunnels'),
        ),
      ).thenAnswer((_) async {});
      final container = ProviderContainer(
        overrides: [
          sftpRepositoryProvider.overrideWithValue(sftp),
          sshRepositoryProvider.overrideWithValue(ssh),
          backgroundKeepAliveServiceProvider.overrideWithValue(keepAlive),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(sftpControllerProvider.notifier);
      await controller.connectHost('host');
      verify(
        () => keepAlive.syncActiveCounts(
          activeTerminals: 0,
          activeSftp: 1,
          activeTunnels: 0,
        ),
      ).called(1);
      await controller.disconnect();
      verify(
        () => keepAlive.syncActiveCounts(
          activeTerminals: 0,
          activeSftp: 0,
          activeTunnels: 0,
        ),
      ).called(1);
    },
  );
}
