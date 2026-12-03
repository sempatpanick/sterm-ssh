import 'package:flutter/material.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';

/// Screen #14: Remote File Line Diff Preview Sheet before saving over SFTP.
class SftpDiffSheet extends StatelessWidget {
  const SftpDiffSheet({
    super.key,
    required this.remotePath,
    required this.originalText,
    required this.modifiedText,
    this.confirmLabel = 'Write Changes Over SFTP',
  });

  final String remotePath;
  final String originalText;
  final String modifiedText;
  final String confirmLabel;

  static Future<bool> show(
    BuildContext context, {
    required String remotePath,
    required String originalText,
    required String modifiedText,
    String confirmLabel = 'Write Changes Over SFTP',
  }) async {
    final res = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => SftpDiffSheet(
        remotePath: remotePath,
        originalText: originalText,
        modifiedText: modifiedText,
        confirmLabel: confirmLabel,
      ),
    );
    return res ?? false;
  }

  List<(String prefix, String line)> _computeLineDiff() {
    final oldLines = originalText.split('\n');
    final newLines = modifiedText.split('\n');
    final out = <(String, String)>[];
    var i = 0;
    var j = 0;
    while (i < oldLines.length || j < newLines.length) {
      if (i < oldLines.length &&
          j < newLines.length &&
          oldLines[i] == newLines[j]) {
        out.add((' ', oldLines[i]));
        i++;
        j++;
      } else if (j < newLines.length &&
          (i >= oldLines.length ||
              (i + 1 < oldLines.length && oldLines[i + 1] != newLines[j]))) {
        out.add(('+', newLines[j]));
        j++;
      } else if (i < oldLines.length) {
        out.add(('-', oldLines[i]));
        i++;
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    final diffLines = _computeLineDiff();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 540),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Review Remote File Changes',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(false),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text(
              remotePath,
              style: StermAppThemes.tabularMonoStyle.copyWith(
                fontSize: 11.5,
                color: tokens.textMuted,
              ),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: Container(
                decoration: BoxDecoration(
                  color: tokens.terminalBg,
                  borderRadius: BorderRadius.circular(tokens.controlRadius),
                  border: Border.all(color: tokens.border),
                ),
                child: ListView.builder(
                  padding: const EdgeInsets.all(10),
                  itemCount: diffLines.length,
                  itemBuilder: (context, idx) {
                    final (prefix, line) = diffLines[idx];
                    final bg = switch (prefix) {
                      '+' => const Color(0x2610B981),
                      '-' => const Color(0x26EF4444),
                      _ => Colors.transparent,
                    };
                    final fg = switch (prefix) {
                      '+' => const Color(0xFF6EE7B7),
                      '-' => const Color(0xFFFCA5A5),
                      _ => const Color(0xFFE2E8F0),
                    };
                    return ColoredBox(
                      color: bg,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        child: Text(
                          '$prefix $line',
                          style: StermAppThemes.tabularMonoStyle.copyWith(
                            fontSize: 11.5,
                            color: fg,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).pop(true),
              icon: const Icon(Icons.cloud_upload_outlined, size: 18),
              label: Text(confirmLabel),
            ),
          ],
        ),
      ),
    );
  }
}
