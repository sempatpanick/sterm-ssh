import 'package:flutter/material.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/core/utils/formatters.dart';

/// Screen #13: Interactive Octal & rwx Permission Matrix Sheet (`chmod`).
class SftpChmodSheet extends StatefulWidget {
  const SftpChmodSheet({
    super.key,
    required this.fileName,
    required this.initialMode,
  });

  final String fileName;
  final int initialMode;

  static Future<int?> show(
    BuildContext context, {
    required String fileName,
    required int initialMode,
  }) {
    return showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      builder: (_) =>
          SftpChmodSheet(fileName: fileName, initialMode: initialMode),
    );
  }

  @override
  State<SftpChmodSheet> createState() => _SftpChmodSheetState();
}

class _SftpChmodSheetState extends State<SftpChmodSheet> {
  late int _mode;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode & 0xfff;
  }

  void _toggleBit(int mask) {
    setState(() => _mode ^= mask);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'File Permissions (chmod)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Text(
            widget.fileName,
            style: StermAppThemes.tabularMonoStyle.copyWith(
              fontSize: 12,
              color: tokens.textMuted,
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: tokens.ground,
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(color: tokens.border),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  formatUnixModeRwx(_mode),
                  style: StermAppThemes.tabularMonoStyle.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: tokens.accent,
                  ),
                ),
                Text(
                  formatUnixModeOctal(_mode),
                  style: StermAppThemes.tabularMonoStyle.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: tokens.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _RoleBitsRow(
            role: 'Owner',
            mode: _mode,
            rMask: 0x100,
            wMask: 0x080,
            xMask: 0x040,
            onToggle: _toggleBit,
          ),
          const SizedBox(height: 8),
          _RoleBitsRow(
            role: 'Group',
            mode: _mode,
            rMask: 0x020,
            wMask: 0x010,
            xMask: 0x008,
            onToggle: _toggleBit,
          ),
          const SizedBox(height: 8),
          _RoleBitsRow(
            role: 'Public',
            mode: _mode,
            rMask: 0x004,
            wMask: 0x002,
            xMask: 0x001,
            onToggle: _toggleBit,
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_mode),
            child: Text('Apply ${formatUnixModeOctal(_mode)}'),
          ),
        ],
      ),
    );
  }
}

class _RoleBitsRow extends StatelessWidget {
  const _RoleBitsRow({
    required this.role,
    required this.mode,
    required this.rMask,
    required this.wMask,
    required this.xMask,
    required this.onToggle,
  });

  final String role;
  final int mode;
  final int rMask;
  final int wMask;
  final int xMask;
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        SizedBox(
          width: 72,
          child: Text(role, style: Theme.of(context).textTheme.titleSmall),
        ),
        Expanded(
          child: FilterChip(
            label: const Text('Read'),
            selected: (mode & rMask) != 0,
            onSelected: (_) => onToggle(rMask),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: FilterChip(
            label: const Text('Write'),
            selected: (mode & wMask) != 0,
            onSelected: (_) => onToggle(wMask),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: FilterChip(
            label: const Text('Exec'),
            selected: (mode & xMask) != 0,
            onSelected: (_) => onToggle(xMask),
          ),
        ),
      ],
    );
  }
}
