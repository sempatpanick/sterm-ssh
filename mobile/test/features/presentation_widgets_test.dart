import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sterm_mobile/app.dart';
import 'package:sterm_mobile/core/platform/network_monitor.dart';
import 'package:sterm_mobile/features/terminal/presentation/widgets/auth_challenge_overlay.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/feedback/app_toast_service.dart';
import 'package:sterm_mobile/core/platform/background_keep_alive_service.dart';
import 'package:sterm_mobile/core/platform/secure_key_store.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/widgets/destructive_confirm_dialog.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/hosts/domain/repositories/hosts_repository.dart';
import 'package:sterm_mobile/features/settings/presentation/pages/settings_page.dart';
import 'package:sterm_mobile/features/sync/domain/entities/sync_entities.dart';
import 'package:sterm_mobile/features/sync/domain/repositories/sync_repository.dart';
import 'package:sterm_mobile/features/terminal/domain/entities/terminal_entities.dart';
import 'package:sterm_mobile/features/terminal/domain/repositories/ssh_repository.dart';
import 'package:sterm_mobile/features/terminal/presentation/pages/terminal_workspace_page.dart';
import 'package:sterm_mobile/features/tunnels/domain/entities/tunnel_entities.dart';
import 'package:sterm_mobile/features/tunnels/domain/repositories/tunnels_repository.dart';
import 'package:sterm_mobile/features/vault/domain/entities/vault_entities.dart';
import 'package:sterm_mobile/features/vault/domain/repositories/vault_repository.dart';

class _MockVaultRepo extends Mock implements VaultRepository {}

class _MockHostsRepo extends Mock implements HostsRepository {}

class _MockSyncRepo extends Mock implements SyncRepository {}

class _MockSshRepo extends Mock implements SshRepository {}

class _MockTunnelsRepo extends Mock implements TunnelsRepository {}

void main() {
  for (final light in [false, true]) {
    testWidgets(
      'Settings controls render in ${light ? "light" : "dark"} theme',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              connectionEventsProvider.overrideWith(
                (ref) => const Stream.empty(),
              ),
              networkChangesProvider.overrideWith(
                (ref) => const Stream.empty(),
              ),
              secureKeyStoreProvider.overrideWithValue(
                InMemorySecureKeyStore(),
              ),
            ],
            child: MaterialApp(
              theme: light
                  ? StermAppThemes.studioLight()
                  : StermAppThemes.obsidianDark(),
              home: const SettingsPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.drag(find.byType(ListView), const Offset(0, -650));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
  setUpAll(() {
    registerFallbackValue(
      const HostEntity(
        id: 'h',
        label: 'h',
        hostname: '127.0.0.1',
        username: 'root',
        updatedAt: 0,
      ),
    );
  });

  testWidgets(
    'VaultLockPage unlocks into responsive HostsDashboardPage across Phone and Wide Tablet',
    (tester) async {
      final vaultRepo = _MockVaultRepo();
      final hostsRepo = _MockHostsRepo();
      final syncRepo = _MockSyncRepo();
      final tunnelsRepo = _MockTunnelsRepo();

      var unlocked = false;
      final hosts = <HostEntity>[
        const HostEntity(
          id: 'h-prod',
          label: 'prod-api-01',
          hostname: '10.0.1.15',
          username: 'ubuntu',
          tags: <String>['prod'],
          favorite: true,
          updatedAt: 1700000000,
        ),
      ];

      when(() => vaultRepo.getStatus()).thenAnswer(
        (_) async => Success<VaultStatusEntity>(
          VaultStatusEntity(
            initialized: true,
            unlocked: unlocked,
            biometricEnabled: true,
            vaultId: 'v-test',
          ),
        ),
      );
      when(
        () => vaultRepo.unlockWithPassword(
          masterPassword: 'correct-horse-battery',
          enableBiometrics: any(named: 'enableBiometrics'),
        ),
      ).thenAnswer((_) async {
        unlocked = true;
        return const Success<VaultStatusEntity>(
          VaultStatusEntity(
            initialized: true,
            unlocked: true,
            biometricEnabled: true,
            vaultId: 'v-test',
          ),
        );
      });
      when(() => vaultRepo.loadSnapshot()).thenAnswer(
        (_) async => Success<VaultSnapshotEntity>(
          VaultSnapshotEntity(hosts: List<HostEntity>.of(hosts)),
        ),
      );
      when(() => syncRepo.restoreSavedSession()).thenAnswer(
        (_) async =>
            const Success<SyncStatusEntity>(SyncStatusEntity(signedIn: false)),
      );
      when(() => tunnelsRepo.listActiveTunnels()).thenAnswer(
        (_) async =>
            const Success<List<TunnelStatsEntity>>(<TunnelStatsEntity>[]),
      );

      // Phone viewport (390x844)
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connectionEventsProvider.overrideWith(
              (ref) => const Stream.empty(),
            ),
            networkChangesProvider.overrideWith((ref) => const Stream.empty()),
            secureKeyStoreProvider.overrideWithValue(InMemorySecureKeyStore()),
            backgroundKeepAliveServiceProvider.overrideWithValue(
              NoopKeepAliveService(),
            ),
            appToastServiceProvider.overrideWithValue(const NoopToastService()),
            vaultRepositoryProvider.overrideWithValue(vaultRepo),
            hostsRepositoryProvider.overrideWithValue(hostsRepo),
            syncRepositoryProvider.overrideWithValue(syncRepo),
            tunnelsRepositoryProvider.overrideWithValue(tunnelsRepo),
          ],
          child: const StermMobileApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Starts on /lock gate
      expect(find.text('Vault Locked'), findsOneWidget);
      expect(
        find.byKey(const Key('vault_biometric_unlock_btn')),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('vault_master_password_field')),
        'correct-horse-battery',
      );
      await tester.tap(find.byKey(const Key('vault_primary_submit_btn')));
      await tester.pumpAndSettle();

      // Redirected to /hosts with phone bottom NavigationBar
      expect(find.byKey(const Key('phone_bottom_nav')), findsOneWidget);
      expect(find.text('prod-api-01'), findsOneWidget);
      expect(find.text('PROD'), findsOneWidget);

      // Switch to Wide Tablet / Foldable viewport (1280x800) and verify NavigationRail + split-pane detail
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tablet_nav_rail')), findsOneWidget);
      expect(find.text('Connection Profile'), findsOneWidget);
      await tester.tap(find.text('Vault'));
      await tester.pumpAndSettle();
      expect(find.text('Local Vault Unlocked'), findsOneWidget);
    },
  );

  testWidgets(
    'FIFO ChallengeQueue resolves TOFU HostKey, MITM Warning, and 2FA KBI in order',
    (tester) async {
      final sshRepo = _MockSshRepo();
      final vaultRepo = _MockVaultRepo();
      final eventController = StreamController<TerminalSessionEvent>();
      addTearDown(eventController.close);

      const host = HostEntity(
        id: 'h-jump',
        label: 'bastion-2fa',
        hostname: 'bastion.internal',
        username: 'ops',
        updatedAt: 1,
      );

      when(() => vaultRepo.getStatus()).thenAnswer(
        (_) async => const Success<VaultStatusEntity>(
          VaultStatusEntity(
            initialized: true,
            unlocked: true,
            biometricEnabled: false,
          ),
        ),
      );
      when(() => vaultRepo.loadSnapshot()).thenAnswer(
        (_) async => const Success<VaultSnapshotEntity>(
          VaultSnapshotEntity(hosts: <HostEntity>[host]),
        ),
      );
      when(
        () => sshRepo.connectHost(
          hostId: 'h-jump',
          cols: any(named: 'cols'),
          rows: any(named: 'rows'),
          overridePassword: any(named: 'overridePassword'),
        ),
      ).thenAnswer((_) => eventController.stream);
      when(() => sshRepo.activeKeepAliveCounts()).thenAnswer(
        (_) async => const Success<ActiveKeepAliveCountsEntity>(
          ActiveKeepAliveCountsEntity(
            activeTerminals: 1,
            activeSftp: 0,
            activeTunnels: 0,
          ),
        ),
      );

      final resolvedOrder = <String>[];
      when(
        () => sshRepo.resolveHostKey(
          challengeId: any(named: 'challengeId'),
          accept: any(named: 'accept'),
        ),
      ).thenAnswer((inv) async {
        resolvedOrder.add(
          '${inv.namedArguments[#challengeId]}:${inv.namedArguments[#accept]}',
        );
        return const Success<bool>(true);
      });
      when(
        () => sshRepo.resolveKbi(
          challengeId: any(named: 'challengeId'),
          answers: any(named: 'answers'),
        ),
      ).thenAnswer((inv) async {
        final ans = (inv.namedArguments[#answers] as List<String>?)?.join(',');
        resolvedOrder.add('${inv.namedArguments[#challengeId]}:$ans');
        return const Success<bool>(true);
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connectionEventsProvider.overrideWith(
              (ref) => const Stream.empty(),
            ),
            networkChangesProvider.overrideWith((ref) => const Stream.empty()),
            secureKeyStoreProvider.overrideWithValue(InMemorySecureKeyStore()),
            backgroundKeepAliveServiceProvider.overrideWithValue(
              NoopKeepAliveService(),
            ),
            appToastServiceProvider.overrideWithValue(const NoopToastService()),
            vaultRepositoryProvider.overrideWithValue(vaultRepo),
            sshRepositoryProvider.overrideWithValue(sshRepo),
          ],
          child: MaterialApp(
            theme: StermAppThemes.studioLight(),
            home: const AuthChallengeOverlay(
              child: Scaffold(body: TerminalWorkspacePage()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open SSH session via EmptyState CTA
      await tester.tap(find.text('Connect to Host'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('bastion-2fa'));
      await tester.pump();

      // Enqueue 3 challenges back-to-back: TOFU Bastion -> MITM Destination -> 2FA TOTP
      eventController.add(
        const TerminalHostKeyPromptEvent(
          HostKeyChallengeEntity(
            challengeId: 'hk-1',
            hostname: 'bastion.internal',
            port: 22,
            algorithm: 'ssh-ed25519',
            fingerprintSha256: 'SHA256:BastionNewKey111',
            publicKeyB64: 'AAAAC3NzaC1lZDI1NTE5',
          ),
        ),
      );
      eventController.add(
        const TerminalHostKeyPromptEvent(
          HostKeyChallengeEntity(
            challengeId: 'hk-2-mitm',
            hostname: 'db.internal',
            port: 22,
            algorithm: 'ssh-ed25519',
            fingerprintSha256: 'SHA256:ChangedKey999',
            publicKeyB64: 'AAAAC3NzaC1lZDI1NTE5',
            expectedFingerprint: 'SHA256:PinnedOldKey000',
          ),
        ),
      );
      eventController.add(
        const TerminalKbiPromptEvent(
          KbiChallengeEntity(
            challengeId: 'kbi-3',
            hostname: 'db.internal',
            port: 22,
            username: 'ops',
            name: 'PAM 2FA',
            instructions: 'Enter 6-digit TOTP',
            prompts: <KbiPromptItemEntity>[
              KbiPromptItemEntity(prompt: 'Verification code', echo: false),
            ],
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // The connecting indicator keeps animating while challenges are pending.
      expect(find.text('Verify Unknown SSH Host Key'), findsOneWidget);
      expect(find.text('1 of 3'), findsOneWidget);
      await tester.tap(find.byKey(const Key('host_key_accept_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // 2nd in FIFO: MITM Host Key Changed
      expect(find.text('REMOTE HOST KEY CHANGED'), findsOneWidget);
      expect(find.text('SHA256:PinnedOldKey000'), findsOneWidget);
      await tester.tap(find.byKey(const Key('host_key_accept_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // 3rd in FIFO: 2FA KBI Prompt
      expect(find.text('PAM 2FA'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('kbi_prompt_input_0')),
        '482910',
      );
      await tester.tap(find.byKey(const Key('kbi_submit_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        resolvedOrder,
        equals(<String>['hk-1:true', 'hk-2-mitm:true', 'kbi-3:482910']),
      );
    },
  );

  testWidgets(
    'DestructiveConfirmDialog enforces typed target confirmation before enabling action',
    (tester) async {
      bool? dialogOutcome;
      await tester.pumpWidget(
        MaterialApp(
          theme: StermAppThemes.obsidianDark(),
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () async {
                  dialogOutcome = await DestructiveConfirmDialog.show(
                    context,
                    title: 'Reset Local Vault',
                    targetLabel: 'RESET VAULT',
                    impacts: const <String>['Deletes local vault.db'],
                    confirmActionLabel: 'Wipe Vault',
                    requireTypedConfirmation: true,
                  );
                },
                child: const Text('Open Modal'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Modal'));
      await tester.pumpAndSettle();

      final confirmBtn = tester.widget<FilledButton>(
        find.byKey(const Key('destructive_confirm_btn')),
      );
      expect(confirmBtn.onPressed, isNull);

      await tester.enterText(
        find.byKey(const Key('destructive_confirm_input')),
        'RESET VAULT',
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('destructive_confirm_btn')));
      await tester.pumpAndSettle();
      expect(dialogOutcome, isTrue);
    },
  );
}
