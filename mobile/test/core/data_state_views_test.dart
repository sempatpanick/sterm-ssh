import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/widgets/data_state_views.dart';

void main() {
  testWidgets(
    'empty and error actions remain reachable with keyboard-sized space and large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 180);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final light in [false, true]) {
        var actions = 0;
        for (final state in [
          EmptyStateView(
            icon: Icons.dns_outlined,
            title: 'No SSH hosts in vault yet',
            description: 'Add a server to connect to your terminal.',
            primaryActionLabel: 'Add host',
            onPrimaryAction: () => actions++,
          ),
          ErrorStateView(
            title: 'Could not load hosts',
            cause: 'The encrypted vault is locked.',
            details: 'Unlock your vault to try again.',
            retryLabel: 'Retry',
            onRetry: () => actions++,
          ),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: light
                  ? StermAppThemes.studioLight()
                  : StermAppThemes.obsidianDark(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(2)),
                child: child!,
              ),
              home: Scaffold(body: state),
            ),
          );
          expect(tester.takeException(), isNull);
          final button = find.byType(FilledButton);
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          await tester.tap(button);
          expect(tester.takeException(), isNull);
        }
        expect(actions, 2);
      }
    },
  );
}
