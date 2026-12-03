import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sterm_mobile/core/router/shell_navigation_intents.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/core/utils/formatters.dart';
import 'package:sterm_mobile/core/widgets/data_state_views.dart';
import 'package:sterm_mobile/core/widgets/destructive_confirm_dialog.dart';
import 'package:sterm_mobile/core/widgets/environment_badge.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/hosts/presentation/controllers/hosts_controller.dart';
import 'package:sterm_mobile/features/hosts/presentation/widgets/add_host_modal.dart';
import 'package:sterm_mobile/features/hosts/presentation/widgets/hop_tracer_sheet.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';

/// Screen #4: Host Detail Page & Split-Pane Inspector.
class HostDetailPage extends ConsumerWidget {
  const HostDetailPage({
    super.key,
    required this.hostId,
    this.embedded = false,
  });

  final String hostId;
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.stermTokens;
    final snapAsync = ref.watch(vaultSnapshotControllerProvider);
    final latencies = ref.watch(hostLatenciesControllerProvider);

    return snapAsync.when(
      loading: () => const LoadingStateView(label: 'Loading host details...'),
      error: (e, _) => ErrorStateView(
        title: 'Could not load host',
        cause: e.toString(),
        retryLabel: 'Retry',
        onRetry: () =>
            ref.read(vaultSnapshotControllerProvider.notifier).reload(),
      ),
      data: (snap) {
        final host = snap.hosts.where((h) => h.id == hostId).firstOrNull;
        if (host == null) {
          final notFound = EmptyStateView(
            icon: Icons.dns_outlined,
            title: 'Host not found',
            description: 'This host may have been deleted from the vault.',
          );
          return embedded
              ? notFound
              : Scaffold(appBar: AppBar(), body: notFound);
        }

        final effective = host.withGroupDefaults(snap.groups);
        final group = snap.groups
            .where((g) => g.id == host.groupId)
            .firstOrNull;
        final cred = snap.credentials
            .where((c) => c.id == effective.credentialId)
            .firstOrNull;
        final bastion = snap.hosts
            .where((h) => h.id == effective.jumpHostId)
            .firstOrNull;
        final forwards = snap.portForwards
            .where((p) => p.hostId == host.id)
            .toList();
        final tier = resolveEnvironmentTier(
          tags: host.tags,
          groupName: group?.name,
        );
        final latencyMs = latencies[host.id];

        final content = ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: tokens.card,
                borderRadius: BorderRadius.circular(tokens.cardRadius),
                border: Border.all(color: tokens.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          host.label,
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                      ),
                      if (tier != null) ...<Widget>[
                        EnvironmentBadge(tier: tier),
                        const SizedBox(width: 8),
                      ],
                      IconButton(
                        tooltip: host.favorite
                            ? 'Remove favorite'
                            : 'Pin as favorite',
                        onPressed: () => ref
                            .read(hostsActionsControllerProvider)
                            .toggleFavorite(host),
                        icon: Icon(
                          host.favorite
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          color: host.favorite
                              ? tokens.statusWarning
                              : tokens.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    effective.endpointDisplay,
                    style: StermAppThemes.tabularMonoStyle.copyWith(
                      fontSize: 13.5,
                      color: tokens.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    children: <Widget>[
                      Text(
                        'Last connected: ${formatRelativeEpochSeconds(host.lastConnectedAt)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        latencyMs != null
                            ? 'TCP RTT: $latencyMs ms'
                            : 'TCP RTT: unprobed',
                        style: StermAppThemes.tabularMonoStyle.copyWith(
                          fontSize: 11.5,
                          color: latencyMs != null
                              ? tokens.statusOnline
                              : tokens.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: <Widget>[
                      FilledButton.icon(
                        key: Key('detail_connect_btn_${host.id}'),
                        onPressed: () {
                          ref
                              .read(shellNavigationIntentProvider.notifier)
                              .requestTerminalForHost(host.id);
                          context.go('/terminal');
                        },
                        icon: const Icon(Icons.terminal_rounded, size: 18),
                        label: const Text('Open SSH Shell'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () {
                          ref
                              .read(shellNavigationIntentProvider.notifier)
                              .requestSftpForHost(host.id);
                          context.go('/sftp');
                        },
                        icon: const Icon(Icons.folder_open_rounded, size: 18),
                        label: const Text('Browse SFTP'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => HopTracerSheet.show(context, host),
                        icon: const Icon(Icons.route_outlined, size: 18),
                        label: const Text('Trace Route'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => ref
                            .read(hostLatenciesControllerProvider.notifier)
                            .probe(host),
                        icon: const Icon(Icons.network_ping_rounded, size: 18),
                        label: const Text('Probe TCP'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: tokens.card,
                borderRadius: BorderRadius.circular(tokens.cardRadius),
                border: Border.all(color: tokens.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Connection Profile',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 12),
                  _MetaRow(label: 'Group', value: group?.name ?? 'Ungrouped'),
                  _MetaRow(
                    label: 'Auth Mode',
                    value: switch (host.authMode) {
                      HostAuthMode.credential =>
                        cred != null
                            ? 'Credential (${cred.label})'
                            : 'Password prompt',
                      HostAuthMode.keyboardInteractive =>
                        'Keyboard-Interactive (2FA)',
                      HostAuthMode.sshAgent => 'Desktop SSH Agent',
                    },
                  ),
                  _MetaRow(
                    label: 'ProxyJump',
                    value: bastion != null
                        ? '${bastion.label} (${bastion.endpointDisplay})'
                        : 'Direct',
                  ),
                  if (effective.proxyUrl != null)
                    _MetaRow(label: 'Proxy URL', value: effective.proxyUrl!),
                  _MetaRow(
                    label: 'Keepalive',
                    value: '${effective.keepaliveSecs}s',
                  ),
                  if (host.startupCommand != null)
                    _MetaRow(
                      label: 'Startup Command',
                      value: host.startupCommand!,
                    ),
                  if (host.tags.isNotEmpty)
                    _MetaRow(label: 'Tags', value: host.tags.join(', ')),
                  if (host.notes != null && host.notes!.isNotEmpty)
                    _MetaRow(label: 'Notes', value: host.notes!),
                ],
              ),
            ),
            if (forwards.isNotEmpty) ...<Widget>[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: tokens.card,
                  borderRadius: BorderRadius.circular(tokens.cardRadius),
                  border: Border.all(color: tokens.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Saved Port Tunnels (${forwards.length})',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    ...forwards.map(
                      (pf) => Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          '${pf.kindFlag}: ${pf.routeSummary}',
                          style: StermAppThemes.tabularMonoStyle.copyWith(
                            fontSize: 12,
                            color: tokens.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        AddHostModal.show(context, existingHost: host),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Edit Host'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: tokens.statusDanger,
                      side: BorderSide(color: tokens.statusDanger),
                    ),
                    onPressed: () async {
                      final ok = await DestructiveConfirmDialog.show(
                        context,
                        title: 'Delete Host',
                        targetLabel: host.label,
                        impacts: <String>[
                          'Removes ${host.endpointDisplay} from your encrypted vault.',
                          if (forwards.isNotEmpty)
                            'Also affects ${forwards.length} saved port tunnel rule(s) targeting this host.',
                        ],
                        confirmActionLabel: 'Delete Host',
                      );
                      if (ok && context.mounted) {
                        final result = await ref
                            .read(hostsActionsControllerProvider)
                            .deleteHost(host);
                        if (result.isSuccess && !embedded && context.mounted) {
                          context.pop();
                        }
                      }
                    },
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('Delete Host'),
                  ),
                ),
              ],
            ),
          ],
        );

        if (embedded) {
          return content;
        }
        return Scaffold(
          appBar: AppBar(title: Text(host.label)),
          body: content,
        );
      },
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 126,
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: StermAppThemes.tabularMonoStyle.copyWith(
                fontSize: 12,
                color: tokens.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
