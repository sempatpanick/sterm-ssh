import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sterm_mobile/core/router/shell_navigation_intents.dart';
import 'package:sterm_mobile/core/router/ssh_deep_link.dart';
import 'package:sterm_mobile/core/widgets/adaptive_shell_scaffold.dart';
import 'package:sterm_mobile/features/hosts/presentation/pages/host_detail_page.dart';
import 'package:sterm_mobile/features/hosts/presentation/pages/hosts_dashboard_page.dart';
import 'package:sterm_mobile/features/settings/presentation/pages/settings_page.dart';
import 'package:sterm_mobile/features/sftp/presentation/pages/sftp_manager_page.dart';
import 'package:sterm_mobile/features/sftp/presentation/pages/sftp_text_editor_page.dart';
import 'package:sterm_mobile/features/sync/presentation/controllers/sync_controller.dart';
import 'package:sterm_mobile/features/sync/presentation/widgets/account_sync_sheet.dart';
import 'package:sterm_mobile/features/terminal/presentation/controllers/terminal_sessions_controller.dart';
import 'package:sterm_mobile/features/terminal/presentation/pages/terminal_workspace_page.dart';
import 'package:sterm_mobile/features/terminal/presentation/widgets/command_palette_sheet.dart';
import 'package:sterm_mobile/features/tunnels/presentation/controllers/tunnels_controller.dart';
import 'package:sterm_mobile/features/tunnels/presentation/pages/port_tunnels_page.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';
import 'package:sterm_mobile/features/vault/presentation/pages/vault_lock_page.dart';
import 'package:sterm_mobile/features/vault/presentation/pages/vault_security_page.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterVaultListenable(ref);
  ref.onDispose(refreshNotifier.dispose);

  SshDeepLinkTarget? pendingLink;
  final router = GoRouter(
    initialLocation: '/hosts',
    refreshListenable: refreshNotifier,
    redirect: (BuildContext context, GoRouterState state) async {
      pendingLink = parseSshDeepLinkUri(state.uri) ?? pendingLink;
      final vaultAsync = ref.read(vaultStatusControllerProvider);
      if (vaultAsync.isLoading) {
        return state.matchedLocation == '/lock' ? null : '/lock';
      }
      final unlocked = vaultAsync.value?.unlocked ?? false;
      final onLockRoute = state.matchedLocation == '/lock';
      if (!unlocked) {
        return onLockRoute ? null : '/lock';
      }
      final deepTarget = pendingLink;
      if (deepTarget != null) {
        await ref.read(vaultSnapshotControllerProvider.notifier).reload();
        final snapshot = await ref.read(vaultSnapshotControllerProvider.future);
        if (!ref.mounted ||
            !(ref.read(vaultStatusControllerProvider).value?.unlocked ??
                false)) {
          return '/lock';
        }
        if (!identical(pendingLink, deepTarget)) return null;
        pendingLink = null;
        final match = snapshot.hosts.where((h) {
          final sameHost =
              h.hostname.toLowerCase() == deepTarget.hostname.toLowerCase() &&
              h.port == deepTarget.port;
          if (!sameHost) return false;
          return deepTarget.username == null ||
              h.withGroupDefaults(snapshot.groups).username ==
                  deepTarget.username;
        }).firstOrNull;
        if (match != null) {
          ref
              .read(shellNavigationIntentProvider.notifier)
              .requestTerminalForHost(match.id);
          return '/terminal';
        }
        return Uri(
          path: '/hosts',
          queryParameters: {
            'connect': deepTarget.hostname,
            'port': '${deepTarget.port}',
            if (deepTarget.username != null) 'user': deepTarget.username!,
          },
        ).toString();
      }
      return onLockRoute ? '/hosts' : null;
    },
    routes: <RouteBase>[
      GoRoute(
        path: '/lock',
        builder: (context, state) => const VaultLockPage(),
      ),
      GoRoute(
        path: '/settings',
        builder: (context, state) => const SettingsPage(),
      ),
      GoRoute(
        path: '/hosts/:hostId',
        builder: (context, state) =>
            HostDetailPage(hostId: state.pathParameters['hostId'] ?? ''),
      ),
      GoRoute(
        path: '/sftp/edit',
        builder: (context, state) => SftpTextEditorPage(
          remotePath: state.uri.queryParameters['path'] ?? '',
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return _ShellHostWrapper(navigationShell: navigationShell);
        },
        branches: <StatefulShellBranch>[
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/hosts',
                builder: (context, state) => const HostsDashboardPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/terminal',
                builder: (context, state) => const TerminalWorkspacePage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/sftp',
                builder: (context, state) => const SftpManagerPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/tunnels',
                builder: (context, state) => const PortTunnelsPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: <RouteBase>[
              GoRoute(
                path: '/vault',
                builder: (context, state) => const VaultSecurityPage(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class _RouterVaultListenable extends ChangeNotifier {
  _RouterVaultListenable(Ref ref) {
    _sub = ref.listen(vaultStatusControllerProvider, (_, _) {
      notifyListeners();
    });
  }

  late final ProviderSubscription<Object?> _sub;

  @override
  void dispose() {
    _sub.close();
    super.dispose();
  }
}

class _ShellHostWrapper extends ConsumerWidget {
  const _ShellHostWrapper({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activeShellCount = ref
        .watch(terminalSessionsControllerProvider)
        .tabs
        .length;
    final activeTunnelCount =
        ref.watch(activeTunnelsControllerProvider).value?.length ?? 0;
    final syncSignedIn =
        ref.watch(syncControllerProvider).value?.signedIn ?? false;

    return AdaptiveShellScaffold(
      currentIndex: navigationShell.currentIndex,
      onSelectIndex: (idx) => navigationShell.goBranch(
        idx,
        initialLocation: idx == navigationShell.currentIndex,
      ),
      onOpenCommandPalette: () => CommandPaletteSheet.show(context),
      onOpenSyncSheet: () => AccountSyncSheet.show(context),
      onOpenSettings: () => context.push('/settings'),
      onLockVault: () =>
          ref.read(vaultStatusControllerProvider.notifier).lock(),
      syncSignedIn: syncSignedIn,
      destinations: <ShellNavDestination>[
        const ShellNavDestination(
          label: 'Hosts',
          icon: Icons.dns_outlined,
          selectedIcon: Icons.dns_rounded,
        ),
        ShellNavDestination(
          label: 'Terminal',
          icon: Icons.terminal_outlined,
          selectedIcon: Icons.terminal_rounded,
          badgeCount: activeShellCount,
        ),
        const ShellNavDestination(
          label: 'SFTP',
          icon: Icons.folder_outlined,
          selectedIcon: Icons.folder_rounded,
        ),
        ShellNavDestination(
          label: 'Tunnels',
          icon: Icons.swap_horiz_outlined,
          selectedIcon: Icons.swap_horiz_rounded,
          badgeCount: activeTunnelCount,
        ),
        const ShellNavDestination(
          label: 'Vault',
          icon: Icons.shield_outlined,
          selectedIcon: Icons.shield_rounded,
        ),
      ],
      body: navigationShell,
    );
  }
}
