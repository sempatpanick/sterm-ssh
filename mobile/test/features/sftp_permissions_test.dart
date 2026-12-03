import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/features/sftp/presentation/widgets/sftp_chmod_sheet.dart';

void main() {
  for (final initial in [0, 0x7ed]) {
    testWidgets(
      'permission edit preserves untouched bits of mode ${initial.toRadixString(8)}',
      (tester) async {
        int? submitted;
        await tester.pumpWidget(
          MaterialApp(
            theme: StermAppThemes.obsidianDark(),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async {
                    submitted = await SftpChmodSheet.show(
                      context,
                      fileName: 'fixture',
                      initialMode: initial,
                    );
                  },
                  child: const Text('Permissions'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Permissions'));
        await tester.pumpAndSettle();
        expect(
          find.text('Apply ${initial.toRadixString(8).padLeft(4, '0')}'),
          findsOneWidget,
        );
        final toggle = find.text('Write').first;
        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        final apply = find.widgetWithText(
          FilledButton,
          'Apply ${(initial ^ 0x80).toRadixString(8).padLeft(4, '0')}',
        );
        await tester.ensureVisible(apply);
        await tester.tap(apply);
        await tester.pumpAndSettle();
        expect(submitted, initial ^ 0x80);
      },
    );
  }
}
