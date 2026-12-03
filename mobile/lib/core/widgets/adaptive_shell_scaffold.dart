import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';

class ShellNavDestination {
  const ShellNavDestination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.badgeCount = 0,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final int badgeCount;
}

/// Responsive navigation shell across Phone (<600px bottom NavigationBar),
/// Compact Tablet (600..1023px NavigationRail), and Wide Tablet/Foldable (>=1024px extended NavigationRail).
class AdaptiveShellScaffold extends StatelessWidget {
  const AdaptiveShellScaffold({
    super.key,
    required this.currentIndex,
    required this.onSelectIndex,
    required this.destinations,
    required this.body,
    required this.onOpenCommandPalette,
    required this.onOpenSyncSheet,
    required this.onOpenSettings,
    required this.onLockVault,
    required this.syncSignedIn,
  });

  final int currentIndex;
  final ValueChanged<int> onSelectIndex;
  final List<ShellNavDestination> destinations;
  final Widget body;
  final VoidCallback onOpenCommandPalette;
  final VoidCallback onOpenSyncSheet;
  final VoidCallback onOpenSettings;
  final VoidCallback onLockVault;
  final bool syncSignedIn;

  static const double compactBreakpoint = 600;
  static const double wideBreakpoint = 1024;

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        for (var i = 0; i < destinations.length; i++)
          SingleActivator(
            [
              LogicalKeyboardKey.digit1,
              LogicalKeyboardKey.digit2,
              LogicalKeyboardKey.digit3,
              LogicalKeyboardKey.digit4,
              LogicalKeyboardKey.digit5,
            ][i],
            control: true,
            alt: true,
          ): () =>
              onSelectIndex(i),
        const SingleActivator(
          LogicalKeyboardKey.keyL,
          control: true,
          shift: true,
        ): onLockVault,
        const SingleActivator(LogicalKeyboardKey.comma, control: true):
            onOpenSettings,
        const SingleActivator(LogicalKeyboardKey.keyK, control: true):
            onOpenCommandPalette,
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
            onOpenCommandPalette,
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final isPhone = width < compactBreakpoint;
          final isWide = width >= wideBreakpoint;

          final topBar = AppBar(
            titleSpacing: 16,
            title: Row(
              children: <Widget>[
                if (width >= 340) ...[
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: tokens.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(tokens.controlRadius),
                      border: Border.all(
                        color: tokens.accent.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Icon(
                      Icons.terminal_rounded,
                      size: 17,
                      color: tokens.accent,
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Flexible(
                  child: Text(
                    destinations[currentIndex].label,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            actions: <Widget>[
              IconButton(
                key: const Key('shell_command_palette_btn'),
                tooltip: 'Command Palette',
                onPressed: onOpenCommandPalette,
                icon: const Icon(Icons.search_rounded),
              ),
              IconButton(
                key: const Key('shell_sync_btn'),
                tooltip: syncSignedIn ? 'Cloud Sync Connected' : 'Cloud Sync',
                onPressed: onOpenSyncSheet,
                icon: Icon(
                  syncSignedIn
                      ? Icons.cloud_done_outlined
                      : Icons.cloud_outlined,
                  color: syncSignedIn
                      ? tokens.statusOnline
                      : tokens.textSecondary,
                ),
              ),
              IconButton(
                key: const Key('shell_lock_vault_btn'),
                tooltip: 'Lock Vault',
                onPressed: onLockVault,
                icon: const Icon(Icons.lock_outline_rounded),
              ),
              IconButton(
                key: const Key('shell_settings_btn'),
                tooltip: 'Settings',
                onPressed: onOpenSettings,
                icon: const Icon(Icons.tune_rounded),
              ),
              const SizedBox(width: 4),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Divider(
                height: 1,
                color: tokens.border.withValues(alpha: 0.55),
              ),
            ),
          );

          if (isPhone) {
            return Scaffold(
              appBar: topBar,
              body: body,
              bottomNavigationBar: Container(
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: tokens.border.withValues(alpha: 0.55),
                    ),
                  ),
                ),
                child: NavigationBar(
                  key: const Key('phone_bottom_nav'),
                  selectedIndex: currentIndex,
                  onDestinationSelected: onSelectIndex,
                  destinations: destinations
                      .map(
                        (d) => NavigationDestination(
                          icon: _badgedIcon(d.icon, d.badgeCount, tokens),
                          selectedIcon: _badgedIcon(
                            d.selectedIcon,
                            d.badgeCount,
                            tokens,
                          ),
                          label: d.label,
                          tooltip: d.label,
                        ),
                      )
                      .toList(),
                ),
              ),
            );
          }

          return Scaffold(
            appBar: topBar,
            body: Row(
              children: <Widget>[
                NavigationRail(
                  key: const Key('tablet_nav_rail'),
                  extended: isWide,
                  backgroundColor: tokens.card,
                  selectedIndex: currentIndex,
                  onDestinationSelected: onSelectIndex,
                  minWidth: 72,
                  minExtendedWidth: 192,
                  labelType: isWide
                      ? NavigationRailLabelType.none
                      : NavigationRailLabelType.all,
                  indicatorColor: tokens.accent.withValues(alpha: 0.18),
                  selectedIconTheme: IconThemeData(color: tokens.accent),
                  unselectedIconTheme: IconThemeData(color: tokens.textMuted),
                  selectedLabelTextStyle: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                    color: tokens.accent,
                  ),
                  unselectedLabelTextStyle: TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 12,
                    color: tokens.textMuted,
                  ),
                  destinations: destinations
                      .map(
                        (d) => NavigationRailDestination(
                          icon: _badgedIcon(d.icon, d.badgeCount, tokens),
                          selectedIcon: _badgedIcon(
                            d.selectedIcon,
                            d.badgeCount,
                            tokens,
                          ),
                          label: Text(d.label),
                        ),
                      )
                      .toList(),
                ),
                VerticalDivider(
                  width: 1,
                  color: tokens.border.withValues(alpha: 0.55),
                ),
                Expanded(child: body),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _badgedIcon(IconData icon, int count, StermSurfaceTokens tokens) {
    if (count <= 0) {
      return Icon(icon);
    }
    return Badge(
      backgroundColor: tokens.accent,
      textColor: tokens.variant == StermThemeVariant.obsidianDark
          ? const Color(0xFF00283B)
          : Colors.white,
      label: Text(
        '$count',
        style: StermAppThemes.tabularMonoStyle.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
      child: Icon(icon),
    );
  }
}
