import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/feedback/app_toast_service.dart';
import 'package:sterm_mobile/core/platform/secure_key_store.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/terminal/presentation/controllers/terminal_sessions_controller.dart';
import 'package:sterm_mobile/features/terminal/presentation/widgets/mobile_terminal_view.dart';
import 'package:xterm3/xterm.dart';

void main() {
  testWidgets('terminal renderer applies inherited theme and highlights', (
    tester,
  ) async {
    final terminal = Terminal()..write('ERROR message');
    final controller = TerminalController();
    final tab = TerminalSessionTab(
      tabId: 't',
      host: const HostEntity(
        id: 'h',
        label: 'h',
        hostname: 'host',
        username: 'ops',
        groupId: 'g',
        updatedAt: 0,
      ),
      terminal: terminal,
      terminalController: controller,
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: StermAppThemes.obsidianDark(),
          home: Scaffold(
            body: MobileTerminalView(
              tab: tab,
              fontSize: 14,
              alwaysShowCursor: false,
              groups: const [
                GroupEntity(
                  id: 'g',
                  name: 'group',
                  defaults: GroupDefaultsEntity(
                    terminalTheme: 'nord',
                    logHighlights: ['ERROR'],
                  ),
                  updatedAt: 0,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 150));
    expect(
      tester.widget<TerminalView>(find.byType(TerminalView)).theme.background,
      const Color(0xFF2E3440),
    );
    expect(controller.searchHighlights, hasLength(1));
    expect(terminal.buffer.getText(), contains('ERROR message'));
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets(
    'long press exposes selection handles and copy; two fingers resize text',
    (tester) async {
      final terminal = Terminal()..write('selected terminal text');
      final controller = TerminalController();
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('app.sterm.ssh/security'),
        (call) async {
          if (call.method == 'copySensitiveText') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      final container = ProviderContainer(
        overrides: [
          secureKeyStoreProvider.overrideWithValue(InMemorySecureKeyStore()),
          appToastServiceProvider.overrideWithValue(const NoopToastService()),
        ],
      );
      final tab = TerminalSessionTab(
        tabId: 'tab',
        host: const HostEntity(
          id: 'h',
          label: 'h',
          hostname: 'local',
          username: 'ops',
          updatedAt: 0,
        ),
        terminal: terminal,
        terminalController: controller,
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: StermAppThemes.obsidianDark(),
            home: Scaffold(
              body: MobileTerminalView(
                tab: tab,
                fontSize: 14,
                alwaysShowCursor: false,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final origin = tester.getTopLeft(find.byType(TerminalView));
      await tester.longPressAt(origin + const Offset(35, 16));
      await tester.pump();
      expect(find.text('Copy'), findsOneWidget);
      expect(find.bySemanticsLabel('Selection start'), findsOneWidget);
      expect(find.bySemanticsLabel('Selection end'), findsOneWidget);
      await tester.tap(find.text('Copy'));
      await tester.pumpAndSettle();
      expect(copied, contains('selected'));
      final first = await tester.startGesture(
        origin + const Offset(100, 120),
        pointer: 1,
      );
      final second = await tester.startGesture(
        origin + const Offset(200, 120),
        pointer: 2,
      );
      await second.moveTo(origin + const Offset(210, 120));
      await second.moveTo(origin + const Offset(250, 120));
      await tester.pump();
      expect(
        tester
            .widget<TerminalView>(find.byType(TerminalView))
            .textStyle
            .fontSize,
        greaterThan(14),
      );
      await first.up();
      await second.up();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      controller.dispose();
    },
  );
}
