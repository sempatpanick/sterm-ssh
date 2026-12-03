import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sterm_mobile/app.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/feedback/app_toast_service.dart';
import 'package:sterm_mobile/core/platform/secure_key_store.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';
import 'package:sterm_mobile/src/rust/frb_generated.dart';
import 'package:sterm_mobile/src/rust/api/app.dart' as native;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'native vault initialization, host CRUD, keepalive override and lock/unlock',
    (tester) async {
      await RustLib.init();
      final cache = await getTemporaryDirectory();
      final root = await Directory(cache.path).createTemp('sterm-smoke-');
      await native.initMobileCore(
        appDataDir: root.path,
        localSftpRoot: root.path,
        deviceLabel: 'Android integration test',
      );
      final container = ProviderContainer(
        overrides: [
          secureKeyStoreProvider.overrideWithValue(InMemorySecureKeyStore()),
          appSandboxDirectoryProvider.overrideWithValue(root.path),
          appToastServiceProvider.overrideWithValue(const NoopToastService()),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const StermMobileApp(),
        ),
      );
      Future<void> waitFor(Finder finder) async {
        for (
          var attempt = 0;
          attempt < 150 && finder.evaluate().isEmpty;
          attempt++
        ) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        expect(finder, findsWidgets);
        await tester.pumpAndSettle();
      }

      Future<void> tapVisible(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await waitFor(find.byKey(const Key('vault_confirm_password_field')));
      await tester.enterText(
        find.byKey(const Key('vault_master_password_field')),
        'integration-password',
      );
      await tester.enterText(
        find.byKey(const Key('vault_confirm_password_field')),
        'integration-password',
      );
      await tapVisible(find.byType(CheckboxListTile));
      await tapVisible(find.byKey(const Key('vault_primary_submit_btn')));
      await waitFor(find.text('Add First Host'));
      await tapVisible(find.text('Add First Host'));
      await tester.enterText(
        find.byKey(const Key('host_label_field')),
        'Smoke host',
      );
      await tester.enterText(
        find.byKey(const Key('host_hostname_field')),
        '127.0.0.1',
      );
      await tester.enterText(
        find.byKey(const Key('host_username_field')),
        'ops',
      );
      await tapVisible(find.text('Advanced Routing & Startup Options'));
      await tapVisible(find.byKey(const Key('host_inherit_keepalive')));
      await tester.enterText(
        find.byKey(const Key('host_keepalive_seconds')),
        '0',
      );
      await tester.enterText(
        find.byKey(const Key('host_terminal_theme')),
        'nord',
      );
      await tester.enterText(
        find.byKey(const Key('host_log_highlights')),
        'ERROR',
      );
      await tapVisible(find.byKey(const Key('save_host_btn')));
      await waitFor(find.text('Smoke host'));
      final saved = container
          .read(vaultSnapshotControllerProvider)
          .value!
          .hosts
          .single;
      expect(saved.inheritKeepalive, false);
      expect(saved.keepaliveSecs, 0);
      expect(saved.terminalTheme, 'nord');
      expect(saved.logHighlights, ['ERROR']);
      await tapVisible(find.byKey(Key('host_card_${saved.id}')));
      await tapVisible(find.text('Edit Host'));
      await tester.enterText(
        find.byKey(const Key('host_label_field')),
        'Edited host',
      );
      await tapVisible(find.byKey(const Key('save_host_btn')));
      await waitFor(find.text('Edited host'));
      expect(
        container
            .read(vaultSnapshotControllerProvider)
            .value!
            .hosts
            .single
            .inheritKeepalive,
        false,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapVisible(find.byKey(const Key('shell_lock_vault_btn')));
      await waitFor(find.byKey(const Key('vault_master_password_field')));
      await tester.enterText(
        find.byKey(const Key('vault_master_password_field')),
        'integration-password',
      );
      await tapVisible(find.byKey(const Key('vault_primary_submit_btn')));
      await waitFor(find.byKey(Key('host_card_${saved.id}')));
      await tapVisible(find.byKey(Key('host_card_${saved.id}')));
      await tapVisible(find.text('Delete Host'));
      await tapVisible(find.byKey(const Key('destructive_confirm_btn')));
      await waitFor(find.text('Add First Host'));
      expect(
        container.read(vaultSnapshotControllerProvider).value!.hosts,
        isEmpty,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
