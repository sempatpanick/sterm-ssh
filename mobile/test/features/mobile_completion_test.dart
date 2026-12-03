import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sterm_mobile/app.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/feedback/app_toast_service.dart';
import 'package:sterm_mobile/core/platform/background_keep_alive_service.dart';
import 'package:sterm_mobile/core/platform/network_monitor.dart';
import 'package:sterm_mobile/core/platform/secure_key_store.dart';
import 'package:sterm_mobile/core/router/app_router.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/settings/domain/entities/app_preferences_entity.dart';
import 'package:sterm_mobile/features/settings/presentation/controllers/settings_controller.dart';
import 'package:sterm_mobile/features/sync/domain/entities/sync_entities.dart';
import 'package:sterm_mobile/features/sync/presentation/widgets/account_sync_sheet.dart';
import 'package:sterm_mobile/features/sync/domain/repositories/sync_repository.dart';
import 'package:sterm_mobile/features/terminal/domain/entities/terminal_entities.dart';
import 'package:sterm_mobile/features/terminal/domain/repositories/ssh_repository.dart';
import 'package:sterm_mobile/features/terminal/presentation/controllers/terminal_sessions_controller.dart';
import 'package:sterm_mobile/features/terminal/presentation/widgets/auth_challenge_overlay.dart';
import 'package:sterm_mobile/features/tunnels/domain/repositories/tunnels_repository.dart';
import 'package:sterm_mobile/features/vault/domain/entities/vault_entities.dart';
import 'package:sterm_mobile/features/vault/domain/repositories/vault_repository.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';

class _Vault extends Mock implements VaultRepository {}

class _Ssh extends Mock implements SshRepository {}

class _Sync extends Mock implements SyncRepository {}

class _Tunnels extends Mock implements TunnelsRepository {}

const _host = HostEntity(
  id: 'h',
  label: 'server',
  hostname: 'server.local',
  username: 'ops',
  updatedAt: 0,
);
const _unlocked = VaultStatusEntity(
  initialized: true,
  unlocked: true,
  biometricEnabled: false,
);
const _locked = VaultStatusEntity(
  initialized: true,
  unlocked: false,
  biometricEnabled: false,
);

class _Harness {
  _Harness({bool unlocked = true}) {
    when(() => vault.getStatus())
        .thenAnswer((_) async => Success(unlocked ? _unlocked : _locked));
    when(() => vault.loadSnapshot()).thenAnswer(
      (_) async => const Success(VaultSnapshotEntity(hosts: [_host])),
    );
    when(() => vault.lockVault())
        .thenAnswer((_) async => const Success(_locked));
    when(
      () => vault.unlockWithPassword(
        masterPassword: any(named: 'masterPassword'),
        enableBiometrics: any(named: 'enableBiometrics'),
      ),
    ).thenAnswer((_) async => const Success(_unlocked));
    when(
      () => sync.restoreSavedSession(),
    ).thenAnswer((_) async => const Success(SyncStatusEntity(signedIn: false)));
    when(() => tunnels.listActiveTunnels())
        .thenAnswer((_) async => const Success([]));
    when(
      () => ssh.connectHost(
        hostId: any(named: 'hostId'),
        cols: any(named: 'cols'),
        rows: any(named: 'rows'),
        overridePassword: any(named: 'overridePassword'),
      ),
    ).thenAnswer((_) => sessions.stream);
    when(() => ssh.activeKeepAliveCounts()).thenAnswer(
      (_) async => const Success(
        ActiveKeepAliveCountsEntity(
          activeTerminals: 0,
          activeSftp: 0,
          activeTunnels: 0,
        ),
      ),
    );
    container = ProviderContainer(
      overrides: [
        vaultRepositoryProvider.overrideWithValue(vault),
        sshRepositoryProvider.overrideWithValue(ssh),
        syncRepositoryProvider.overrideWithValue(sync),
        tunnelsRepositoryProvider.overrideWithValue(tunnels),
        secureKeyStoreProvider.overrideWithValue(InMemorySecureKeyStore()),
        backgroundKeepAliveServiceProvider.overrideWithValue(
          NoopKeepAliveService(),
        ),
        appToastServiceProvider.overrideWithValue(const NoopToastService()),
        connectionEventsProvider.overrideWith((ref) => challenges.stream),
        networkChangesProvider.overrideWith((ref) => const Stream.empty()),
      ],
    );
  }
  final vault = _Vault();
  final ssh = _Ssh();
  final sync = _Sync();
  final tunnels = _Tunnels();
  final challenges = StreamController<TerminalSessionEvent>.broadcast();
  final sessions = StreamController<TerminalSessionEvent>.broadcast();
  late final ProviderContainer container;
  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const StermMobileApp(),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await challenges.close();
      await sessions.close();
    });
  }
}

void main() {
  testWidgets('sync form prefills the relay and allows a custom server', (
    tester,
  ) async {
    final harness = _Harness();
    await harness.mount(tester);
    unawaited(AccountSyncSheet.show(tester.element(find.byType(Scaffold).first)));
    await tester.pumpAndSettle();
    final relay = find.widgetWithText(TextField, 'Sync relay URL');
    expect(tester.widget<TextField>(relay).controller!.text,
        'https://sterm-sync.panick.my.id');
    await tester.enterText(relay, 'https://relay.example.test');
    await tester.tap(find.text('Register Account'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(relay).controller!.text,
        'https://relay.example.test');
  });

  test(
    'auto reconnect retains scrollback and respects manual disconnect',
    () async {
      final h = _Harness();
      when(() => h.ssh.isSessionAlive(any()))
          .thenAnswer((_) async => const Success(false));
      when(() => h.ssh.disconnectSession(any()))
          .thenAnswer((_) async => const Success<void>(null));
      addTearDown(() async {
        h.container.dispose();
        await h.sessions.close();
        await h.challenges.close();
      });
      await h.container.read(vaultStatusControllerProvider.future);
      await h.container.read(settingsControllerProvider.future);
      await h.container
          .read(settingsControllerProvider.notifier)
          .updatePreferences((p) => p.copyWith(autoReconnect: true));
      final controller = h.container.read(
        terminalSessionsControllerProvider.notifier,
      );
      await controller.openHostSession(_host);
      h.sessions.add(
        const TerminalConnectedEvent(
          sessionId: 'session',
          hostId: 'h',
          label: 'server',
          hostname: 'server.local',
          port: 22,
          username: 'ops',
        ),
      );
      await Future<void>.delayed(Duration.zero);
      final terminal = h.container
          .read(terminalSessionsControllerProvider)
          .activeTab!
          .terminal;
      terminal.write('retained scrollback');
      final healthCheck = controller.verifySessionsOnResume();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      await healthCheck;
      expect(
        h.container
            .read(terminalSessionsControllerProvider)
            .activeTab!
            .terminal,
        same(terminal),
      );
      expect(terminal.buffer.getText(), contains('retained scrollback'));
      verify(
        () => h.ssh.connectHost(
          hostId: 'h',
          cols: any(named: 'cols'),
          rows: any(named: 'rows'),
          overridePassword: null,
        ),
      ).called(2);
      final tab = h.container
          .read(terminalSessionsControllerProvider)
          .activeTab!;
      final disconnect = controller.disconnectTab(tab.tabId);
      await Future<void>.delayed(Duration.zero);
      await disconnect;
      await controller.verifySessionsOnResume();
      verifyNever(
        () => h.ssh.connectHost(
          hostId: 'h',
          cols: any(named: 'cols'),
          rows: any(named: 'rows'),
          overridePassword: null,
        ),
      );
    },
  );

  testWidgets(
    'account deletion requires typed identity and password; cancel leaves account intact',
    (tester) async {
      final h = _Harness();
      when(() => h.sync.restoreSavedSession()).thenAnswer(
        (_) async => const Success(
          SyncStatusEntity(
            signedIn: true,
            email: 'ops@example.test',
            serverUrl: 'https://relay.example.test',
          ),
        ),
      );
      when(() => h.sync.listPeers()).thenAnswer((_) async => const Success([]));
      when(() => h.sync.deleteAccount(currentPassword: 'account-password'))
          .thenAnswer((_) async => const Success<void>(null));
      await h.mount(tester);
      final context = tester.element(find.byType(Scaffold).first);
      unawaited(AccountSyncSheet.show(context));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('delete_sync_account_btn')),
      );
      await tester.tap(find.byKey(const Key('delete_sync_account_btn')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('destructive_confirm_btn')),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const Key('destructive_cancel_btn')));
      await tester.pumpAndSettle();
      verifyNever(
        () => h.sync.deleteAccount(
          currentPassword: any(named: 'currentPassword'),
        ),
      );
      await tester.tap(find.byKey(const Key('delete_sync_account_btn')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('destructive_confirm_input')),
        'ops@example.test',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('destructive_confirm_btn')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('confirm_delete_account')),
            )
            .onPressed,
        isNull,
      );
      await tester.enterText(
        find.byKey(const Key('delete_account_password')),
        'account-password',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('confirm_delete_account')));
      await tester.pumpAndSettle();
      verify(() => h.sync.deleteAccount(currentPassword: 'account-password'))
          .called(1);
      expect(find.byKey(const Key('delete_sync_account_btn')), findsNothing);
    },
  );

  testWidgets(
    'locked SSH link waits for unlock and snapshot before opening its host',
    (tester) async {
      final h = _Harness(unlocked: false);
      final snapshot = Completer<Result<VaultSnapshotEntity>>();
      when(() => h.vault.loadSnapshot()).thenAnswer((_) => snapshot.future);
      await h.mount(tester);
      h.container.read(appRouterProvider).go('ssh://ops@server.local');
      await tester.pumpAndSettle();
      expect(find.text('Vault Locked'), findsOneWidget);
      await h.container
          .read(vaultStatusControllerProvider.notifier)
          .unlockWithPassword(
            masterPassword: 'password',
            enableBiometrics: false,
          );
      await tester.pump();
      expect(
        h.container.read(terminalSessionsControllerProvider).tabs,
        isEmpty,
      );
      snapshot.complete(
        Success(
          VaultSnapshotEntity(
            hosts: [_host.copyWith(username: '', groupId: 'ops-team')],
            groups: const [
              GroupEntity(
                id: 'ops-team',
                name: 'Operations',
                defaultUsername: 'ops',
                updatedAt: 0,
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        h.container
            .read(appRouterProvider)
            .routeInformationProvider
            .value
            .uri
            .path,
        '/terminal',
      );
      expect(
        h.container.read(terminalSessionsControllerProvider).activeTab?.host.id,
        'h',
      );
    },
  );

  testWidgets(
    'background deadline locks and clears cached vault before backend returns',
    (tester) async {
      final h = _Harness();
      final lockResult = Completer<Result<VaultStatusEntity>>();
      when(() => h.vault.lockVault()).thenAnswer((_) => lockResult.future);
      await h.mount(tester);
      await h.container
          .read(settingsControllerProvider.notifier)
          .updatePreferences(
            (p) => p.copyWith(autoLockTimeout: AutoLockTimeout.oneMinute),
          );
      expect(
        h.container.read(vaultSnapshotControllerProvider).value?.hosts,
        isNotEmpty,
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(minutes: 1));
      expect(
        h.container.read(vaultStatusControllerProvider).value?.unlocked,
        false,
      );
      expect(
        h.container.read(vaultSnapshotControllerProvider).value?.hosts,
        isEmpty,
      );
      verify(() => h.vault.lockVault()).called(1);
      lockResult.complete(const Success(_locked));
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Vault Locked'), findsOneWidget);
    },
  );

  testWidgets(
    'standalone transport challenges appear over the SFTP route in FIFO order',
    (tester) async {
      final h = _Harness();
      when(() => h.ssh.resolveHostKey(challengeId: 'host-key', accept: false))
          .thenAnswer((_) async => const Success(true));
      when(
        () => h.ssh.resolveKbi(
          challengeId: 'two-factor',
          answers: any(named: 'answers'),
        ),
      ).thenAnswer((_) async => const Success(true));
      await h.mount(tester);
      h.container.read(appRouterProvider).go('/sftp');
      await tester.pumpAndSettle();
      h.challenges.add(
        const TerminalHostKeyPromptEvent(
          HostKeyChallengeEntity(
            challengeId: 'host-key',
            hostname: 'server.local',
            port: 22,
            algorithm: 'ssh-ed25519',
            fingerprintSha256: 'SHA256:test',
            publicKeyB64: 'test',
          ),
        ),
      );
      h.challenges.add(
        const TerminalKbiPromptEvent(
          KbiChallengeEntity(
            challengeId: 'two-factor',
            hostname: 'server.local',
            port: 22,
            username: 'ops',
            name: 'Standalone 2FA',
            instructions: 'Enter code',
            prompts: [KbiPromptItemEntity(prompt: 'Code', echo: false)],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('host_key_accept_btn')), findsOneWidget);
      await h.container
          .read(challengeQueueControllerProvider.notifier)
          .resolveFrontHostKey(accept: false);
      await tester.pump();
      expect(find.text('Standalone 2FA'), findsOneWidget);
      expect(
        h.container.read(terminalSessionsControllerProvider).tabs,
        isEmpty,
      );
      await h.container
          .read(challengeQueueControllerProvider.notifier)
          .resolveFrontKbi(null);
      await tester.pump();
      expect(h.container.read(challengeQueueControllerProvider), isEmpty);
    },
  );
}
