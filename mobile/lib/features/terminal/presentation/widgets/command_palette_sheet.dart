import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sterm_mobile/core/router/shell_navigation_intents.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/features/hosts/presentation/widgets/add_host_modal.dart';
import 'package:sterm_mobile/features/keys/presentation/widgets/keypair_generator_sheet.dart';
import 'package:sterm_mobile/features/settings/domain/entities/app_preferences_entity.dart';
import 'package:sterm_mobile/features/settings/presentation/controllers/settings_controller.dart';
import 'package:sterm_mobile/features/terminal/presentation/controllers/terminal_sessions_controller.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';

/// Screen #9: Unified Command Palette Sheet (`Ctrl+K` / Search Button).
class CommandPaletteSheet extends ConsumerStatefulWidget {
  const CommandPaletteSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const CommandPaletteSheet(),
    );
  }

  @override
  ConsumerState<CommandPaletteSheet> createState() =>
      _CommandPaletteSheetState();
}

class _PaletteAction {
  const _PaletteAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.onInvoke,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String category;
  final VoidCallback onInvoke;
}

class _CommandPaletteSheetState extends ConsumerState<CommandPaletteSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    final snap = ref.watch(vaultSnapshotControllerProvider).value;
    final activeTab = ref.watch(terminalSessionsControllerProvider).activeTab;
    final router = GoRouter.maybeOf(context);

    final actions = <_PaletteAction>[
      for (final h in snap?.hosts ?? const []) ...<_PaletteAction>[
        _PaletteAction(
          icon: Icons.terminal_rounded,
          title: 'SSH: ${h.label}',
          subtitle: h.endpointDisplay,
          category: 'HOST',
          onInvoke: () {
            Navigator.of(context).pop();
            ref
                .read(shellNavigationIntentProvider.notifier)
                .requestTerminalForHost(h.id);
            router?.go('/terminal');
          },
        ),
        _PaletteAction(
          icon: Icons.folder_open_rounded,
          title: 'SFTP: ${h.label}',
          subtitle: 'Browse files on ${h.endpointDisplay}',
          category: 'SFTP',
          onInvoke: () {
            Navigator.of(context).pop();
            ref
                .read(shellNavigationIntentProvider.notifier)
                .requestSftpForHost(h.id);
            router?.go('/sftp');
          },
        ),
      ],
      if (activeTab != null)
        for (final s in snap?.commands ?? const [])
          _PaletteAction(
            icon: Icons.play_arrow_rounded,
            title: 'Run Snippet: ${s.displayTitle}',
            subtitle: s.command,
            category: 'SNIPPET',
            onInvoke: () {
              Navigator.of(context).pop();
              ref
                  .read(terminalSessionsControllerProvider.notifier)
                  .sendRawString('${s.command}\n');
            },
          ),
      _PaletteAction(
        icon: Icons.add_circle_outline_rounded,
        title: 'Add New SSH Host',
        subtitle: 'Create server profile in encrypted vault',
        category: 'ACTION',
        onInvoke: () {
          Navigator.of(context).pop();
          AddHostModal.show(context);
        },
      ),
      _PaletteAction(
        icon: Icons.vpn_key_outlined,
        title: 'Generate Ed25519 SSH Keypair',
        subtitle: 'Create OpenSSH key inside vault',
        category: 'ACTION',
        onInvoke: () {
          Navigator.of(context).pop();
          KeypairGeneratorSheet.show(context);
        },
      ),
      _PaletteAction(
        icon: Icons.contrast_rounded,
        title: 'Switch Theme (Obsidian Dark / Studio Light)',
        subtitle: 'Toggle UI surface palette',
        category: 'THEME',
        onInvoke: () {
          Navigator.of(context).pop();
          ref
              .read(settingsControllerProvider.notifier)
              .updatePreferences(
                (cur) => cur.copyWith(
                  themeChoice: cur.themeChoice == AppThemeChoice.obsidianDark
                      ? AppThemeChoice.studioLight
                      : AppThemeChoice.obsidianDark,
                ),
              );
        },
      ),
      _PaletteAction(
        icon: Icons.lock_outline_rounded,
        title: 'Lock Encrypted Vault Immediately',
        subtitle: 'Zeroize in-memory master key',
        category: 'SECURITY',
        onInvoke: () {
          Navigator.of(context).pop();
          ref.read(vaultStatusControllerProvider.notifier).lock();
        },
      ),
    ];

    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? actions
        : actions
              .where(
                (a) =>
                    a.title.toLowerCase().contains(q) ||
                    a.subtitle.toLowerCase().contains(q) ||
                    a.category.toLowerCase().contains(q),
              )
              .toList(growable: false);

    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(),
      },
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 14, 16, 16 + bottomInset),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 500),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                key: const Key('command_palette_input'),
                autofocus: true,
                onChanged: (v) => setState(() => _query = v),
                onSubmitted: (_) {
                  if (filtered.isNotEmpty) {
                    filtered.first.onInvoke();
                  }
                },
                decoration: const InputDecoration(
                  hintText: 'Jump to host, SFTP, snippet, or vault action...',
                  prefixIcon: Icon(Icons.terminal_rounded, size: 19),
                ),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    return ListTile(
                      dense: true,
                      leading: Icon(item.icon, color: tokens.accent, size: 20),
                      title: Text(item.title),
                      subtitle: Text(
                        item.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: StermAppThemes.tabularMonoStyle.copyWith(
                          fontSize: 11,
                          color: tokens.textMuted,
                        ),
                      ),
                      trailing: Text(
                        item.category,
                        style: StermAppThemes.tabularMonoStyle.copyWith(
                          fontSize: 10,
                          color: tokens.textMuted,
                        ),
                      ),
                      onTap: item.onInvoke,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
