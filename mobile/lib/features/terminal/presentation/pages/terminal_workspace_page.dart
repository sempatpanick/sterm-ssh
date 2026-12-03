import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sterm_mobile/core/router/shell_navigation_intents.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/core/widgets/data_state_views.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/settings/domain/entities/app_preferences_entity.dart';
import 'package:sterm_mobile/features/settings/presentation/controllers/settings_controller.dart';
import 'package:sterm_mobile/features/snippets/presentation/widgets/command_snippets_sheet.dart';
import 'package:sterm_mobile/features/terminal/presentation/controllers/terminal_sessions_controller.dart';
import 'package:sterm_mobile/features/terminal/presentation/widgets/extra_keys_bar.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';
import 'package:flutter/services.dart';
import 'package:sterm_mobile/core/widgets/environment_badge.dart';
import 'package:sterm_mobile/features/hosts/presentation/controllers/hosts_controller.dart';
import 'package:sterm_mobile/features/hosts/presentation/widgets/hop_tracer_sheet.dart';
import 'package:sterm_mobile/features/terminal/presentation/widgets/mobile_terminal_view.dart';

/// Screen #6: Multi-Tab xterm3 SSH Terminal Workspace with FIFO Challenge Overlay & Docked Extra-Keys Bar.
class TerminalWorkspacePage extends ConsumerStatefulWidget {
  const TerminalWorkspacePage({super.key});

  @override
  ConsumerState<TerminalWorkspacePage> createState() =>
      _TerminalWorkspacePageState();
}

class _TerminalWorkspacePageState extends ConsumerState<TerminalWorkspacePage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _consumePendingIntent(),
    );
  }

  void _consumePendingIntent() {
    final intent = ref.read(shellNavigationIntentProvider);
    if (intent is ConnectHostTerminalIntent) {
      ref.read(shellNavigationIntentProvider.notifier).consume();
      final hosts =
          ref.read(vaultSnapshotControllerProvider).value?.hosts ??
          const <HostEntity>[];
      final target = hosts.where((h) => h.id == intent.hostId).firstOrNull;
      if (target != null) {
        ref
            .read(terminalSessionsControllerProvider.notifier)
            .openHostSession(target);
      }
    }
  }

  Future<void> _promptPasswordReconnect(TerminalSessionTab tab) async {
    final ctrl = TextEditingController();
    final pw = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Password for ${tab.host.endpointDisplay}'),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'SSH password'),
        ),
        actions: <Widget>[
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: const Text('Authenticate'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (pw != null && pw.isNotEmpty) {
      await ref
          .read(terminalSessionsControllerProvider.notifier)
          .reconnectTab(tab.tabId, overridePassword: pw);
    }
  }

  Future<void> _pickHostAndConnect() async {
    final snapshot = await ref.read(vaultSnapshotControllerProvider.future);
    if (!mounted) return;
    final hosts = snapshot.hosts;
    if (hosts.isEmpty) {
      context.go('/hosts');
      return;
    }
    final chosen = await showModalBottomSheet<HostEntity>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text(
            'Open New SSH Session',
            style: Theme.of(ctx).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          for (final h in hosts)
            ListTile(
              leading: const Icon(Icons.terminal_rounded),
              title: Text(h.label),
              subtitle: Text(h.endpointDisplay),
              onTap: () => Navigator.of(ctx).pop(h),
            ),
        ],
      ),
    );
    if (chosen != null) {
      await ref
          .read(terminalSessionsControllerProvider.notifier)
          .openHostSession(chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ShellNavigationIntent?>(shellNavigationIntentProvider, (
      _,
      next,
    ) {
      if (next is ConnectHostTerminalIntent) {
        _consumePendingIntent();
      }
    });

    ref.listen(terminalSessionsControllerProvider, (previous, next) {
      for (final tab in next.tabs) {
        final old = previous?.tabs
            .where((t) => t.tabId == tab.tabId)
            .firstOrNull;
        if (tab.status == TerminalTabConnectionState.failed &&
            old?.status != tab.status) {
          ref
              .read(appToastServiceProvider)
              .error(
                'SSH connection failed',
                description: tab.stageLabel,
                onTap: () {
                  if (mounted) {
                    HopTracerSheet.show(
                      context,
                      tab.host,
                      redactedReport: tab.redactedReport,
                    );
                  }
                },
              );
        }
      }
    });
    final tokens = context.stermTokens;
    final workspace = ref.watch(terminalSessionsControllerProvider);
    final prefs =
        ref.watch(settingsControllerProvider).value ??
        const AppPreferencesEntity();
    final activeTab = workspace.activeTab;

    final terminalPane = Stack(
      children: <Widget>[
        if (activeTab == null)
          EmptyStateView(
            icon: Icons.terminal_rounded,
            title: 'No active SSH shell tabs',
            description: 'Connect to any saved server to launch an interactive 256-color xterm session with ProxyJump and Extra-Keys support.',
            primaryActionLabel: 'Connect to Host',
            onPrimaryAction: _pickHostAndConnect,
          )
        else
          Column(
            children: <Widget>[
              // Session tab bar
              Container(
                height: 44,
                color: tokens.card,
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        itemCount: workspace.tabs.length,
                        itemBuilder: (context, idx) {
                          final t = workspace.tabs[idx];
                          final isSelected = t.tabId == activeTab.tabId;
                          final dotColor = switch (t.status) {
                            TerminalTabConnectionState.connected =>
                              tokens.statusOnline,
                            TerminalTabConnectionState.connecting =>
                              tokens.statusWarning,
                            TerminalTabConnectionState.disconnected =>
                              tokens.textMuted,
                            TerminalTabConnectionState.failed =>
                              tokens.statusDanger,
                          };

                          return Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 3,
                              vertical: 5,
                            ),
                            child: Material(
                              color: isSelected
                                  ? tokens.elevated
                                  : tokens.ground,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  tokens.controlRadius,
                                ),
                                side: BorderSide(
                                  color: isSelected
                                      ? tokens.accent
                                      : tokens.border,
                                ),
                              ),
                              child: InkWell(
                                onTap: () => ref
                                    .read(
                                      terminalSessionsControllerProvider
                                          .notifier,
                                    )
                                    .selectTab(t.tabId),
                                child: Padding(
                                  padding: const EdgeInsets.only(
                                    left: 10,
                                    right: 4,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Container(
                                        width: 7,
                                        height: 7,
                                        decoration: BoxDecoration(
                                          color: dotColor,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 7),
                                      Text(
                                        t.host.label,
                                        style: StermAppThemes.tabularMonoStyle
                                            .copyWith(
                                              fontSize: 12,
                                              fontWeight: isSelected
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                              color: tokens.textPrimary,
                                            ),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        tooltip: 'Close tab ${t.host.label}',
                                        onPressed: () => ref
                                            .read(
                                              terminalSessionsControllerProvider
                                                  .notifier,
                                            )
                                            .closeTab(t.tabId),
                                        icon: const Icon(Icons.close, size: 15),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    IconButton(
                      tooltip: 'Open SFTP on this SSH transport',
                      onPressed: activeTab.sessionId == null
                          ? null
                          : () {
                              ref
                                  .read(shellNavigationIntentProvider.notifier)
                                  .requestSftpForHost(activeTab.host.id);
                              context.go('/sftp');
                            },
                      icon: const Icon(Icons.folder_open_rounded, size: 19),
                    ),
                    IconButton(
                      tooltip: 'New SSH session tab',
                      onPressed: _pickHostAndConnect,
                      icon: const Icon(Icons.add_rounded, size: 20),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 48,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      const SizedBox(width: 12),
                      if (resolveEnvironmentTier(tags: activeTab.host.tags)
                          case final tier?)
                        EnvironmentBadge(tier: tier),
                      TextButton.icon(
                        onPressed: () => ref
                            .read(hostLatenciesControllerProvider.notifier)
                            .probe(activeTab.host),
                        icon: const Icon(Icons.network_ping, size: 16),
                        label: Text(
                          ref.watch(
                                    hostLatenciesControllerProvider,
                                  )[activeTab.host.id] ==
                                  null
                              ? 'Probe latency'
                              : '${ref.watch(hostLatenciesControllerProvider)[activeTab.host.id]} ms',
                        ),
                      ),
                      IconButton(
                        tooltip: 'Tunnels',
                        icon: const Icon(Icons.swap_horiz),
                        onPressed: () => context.go('/tunnels'),
                      ),
                      IconButton(
                        tooltip: 'Hop tracer',
                        icon: const Icon(Icons.route),
                        onPressed: () => HopTracerSheet.show(
                          context,
                          activeTab.host,
                          redactedReport: activeTab.redactedReport,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Reconnect',
                        icon: const Icon(Icons.refresh),
                        onPressed:
                            activeTab.status ==
                                TerminalTabConnectionState.connecting
                            ? null
                            : () => ref
                                  .read(
                                    terminalSessionsControllerProvider.notifier,
                                  )
                                  .reconnectTab(activeTab.tabId),
                      ),
                      IconButton(
                        tooltip: 'Disconnect',
                        icon: const Icon(Icons.link_off),
                        onPressed: () => ref
                            .read(terminalSessionsControllerProvider.notifier)
                            .disconnectTab(activeTab.tabId),
                      ),
                      IconButton(
                        tooltip: 'Paste',
                        icon: const Icon(Icons.content_paste),
                        onPressed: () async {
                          final data = await Clipboard.getData(
                            Clipboard.kTextPlain,
                          );
                          if (mounted && data?.text != null) {
                            activeTab.terminal.paste(data!.text!);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
              // Status / Reconnect banner when connecting, dropped, or failed
              if (activeTab.status != TerminalTabConnectionState.connected &&
                  prefs.autoReconnectBanner)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  color: activeTab.status == TerminalTabConnectionState.failed
                      ? tokens.statusDanger.withValues(alpha: 0.14)
                      : tokens.elevated,
                  child: Row(
                    children: <Widget>[
                      if (activeTab.status ==
                          TerminalTabConnectionState.connecting)
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        Icon(
                          activeTab.status == TerminalTabConnectionState.failed
                              ? Icons.error_outline_rounded
                              : Icons.wifi_off_rounded,
                          size: 17,
                          color:
                              activeTab.status ==
                                  TerminalTabConnectionState.failed
                              ? tokens.statusDanger
                              : tokens.statusWarning,
                        ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          activeTab.errorSummary ?? activeTab.stageLabel,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: StermAppThemes.tabularMonoStyle.copyWith(
                            fontSize: 11.5,
                            color: tokens.textPrimary,
                          ),
                        ),
                      ),
                      if (activeTab.isAuthFailure)
                        TextButton(
                          onPressed: () => _promptPasswordReconnect(activeTab),
                          child: const Text('Enter Password'),
                        ),
                      if (activeTab.status !=
                          TerminalTabConnectionState.connecting)
                        FilledButton.tonal(
                          key: const Key('terminal_reconnect_btn'),
                          onPressed: () => ref
                              .read(terminalSessionsControllerProvider.notifier)
                              .reconnectTab(activeTab.tabId),
                          child: const Text('Reconnect'),
                        ),
                    ],
                  ),
                ),
              // Terminal viewport (always dark canvas even in Studio Light per design spec)
              Expanded(
                child: ColoredBox(
                  color: tokens.terminalBg,
                  child: MobileTerminalView(
                    groups:
                        ref
                            .watch(vaultSnapshotControllerProvider)
                            .value
                            ?.groups ??
                        const [],
                    key: ValueKey(activeTab.tabId),
                    tab: activeTab,
                    fontSize: prefs.terminalFontSize,
                    alwaysShowCursor: prefs.cursorBlink,
                  ),
                ),
              ),
              ExtraKeysBar(
                onOpenSnippets: () => CommandSnippetsSheet.show(
                  context,
                  activeHostId: activeTab.host.id,
                  onRunSnippet: (cmd, {required executeImmediately}) {
                    ref
                        .read(terminalSessionsControllerProvider.notifier)
                        .sendRawString(executeImmediately ? '$cmd\n' : cmd);
                  },
                ),
              ),
            ],
          ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 1024) return terminalPane;
        final hosts =
            ref.watch(vaultSnapshotControllerProvider).value?.hosts ??
            const <HostEntity>[];
        return Row(
          children: [
            Expanded(
              flex: 4,
              child: Material(
                color: tokens.card,
                child: ListView(
                  children: [
                    const ListTile(title: Text('Hosts')),
                    for (final host in hosts)
                      ListTile(
                        selected: activeTab?.host.id == host.id,
                        leading: const Icon(Icons.dns_outlined),
                        title: Text(host.label),
                        subtitle: Text(host.endpointDisplay),
                        onTap: () => ref
                            .read(terminalSessionsControllerProvider.notifier)
                            .openHostSession(host),
                      ),
                  ],
                ),
              ),
            ),
            VerticalDivider(width: 1, color: tokens.border),
            Expanded(flex: 8, child: terminalPane),
          ],
        );
      },
    );
  }
}
