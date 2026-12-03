import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/core/utils/formatters.dart';
import 'package:sterm_mobile/core/widgets/data_state_views.dart';
import 'package:sterm_mobile/core/widgets/destructive_confirm_dialog.dart';
import 'package:sterm_mobile/features/tunnels/domain/entities/tunnel_entities.dart';
import 'package:sterm_mobile/features/tunnels/presentation/controllers/tunnels_controller.dart';
import 'package:sterm_mobile/features/tunnels/presentation/widgets/tunnel_creation_sheet.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';

/// Screen #15: Port Forwarding Tunnels Dashboard (`-L`, `-R`, `-D` + Live Throughput).
class PortTunnelsPage extends ConsumerWidget {
  const PortTunnelsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.stermTokens;
    final snapAsync = ref.watch(vaultSnapshotControllerProvider);
    final activeAsync = ref.watch(activeTunnelsControllerProvider);

    return snapAsync.when(
      loading: () =>
          const LoadingStateView(label: 'Loading saved port tunnels...'),
      error: (err, _) => ErrorStateView(
        title: 'Could not load tunnels',
        cause: err.toString(),
        retryLabel: 'Reload',
        onRetry: () =>
            ref.read(vaultSnapshotControllerProvider.notifier).reload(),
      ),
      data: (snap) {
        final active = activeAsync.value ?? const <TunnelStatsEntity>[];
        final rules = snap.portForwards;

        if (active.isEmpty && rules.isEmpty) {
          return EmptyStateView(
            icon: Icons.swap_horiz_rounded,
            title: 'No port tunnels configured',
            description: 'Forward local ports (-L) to internal databases, expose remote listeners (-R), or run a local SOCKS5 proxy (-D) over SSH.',
            primaryActionLabel: 'Create Port Tunnel',
            onPrimaryAction: () => TunnelCreationSheet.show(context),
          );
        }

        final hostsById = <String, String>{
          for (final h in snap.hosts) h.id: h.label,
        };

        return ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Active Listeners (${active.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                FilledButton.icon(
                  onPressed: () => TunnelCreationSheet.show(context),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('New Tunnel'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (active.isEmpty)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: tokens.card,
                  borderRadius: BorderRadius.circular(tokens.cardRadius),
                  border: Border.all(color: tokens.border),
                ),
                child: Text(
                  'No tunnels are currently listening. Start any saved rule below.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              )
            else
              ...active.map(
                (tun) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: tokens.card,
                      borderRadius: BorderRadius.circular(tokens.cardRadius),
                      border: Border.all(color: tokens.statusOnline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: tokens.statusOnline,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                tun.hostLabel ?? 'SSH Session',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => ref
                                  .read(
                                    activeTunnelsControllerProvider.notifier,
                                  )
                                  .stopActive(tun.tunnelId),
                              icon: const Icon(Icons.stop_rounded, size: 16),
                              label: const Text('Stop'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          tun.routeSummary,
                          style: StermAppThemes.tabularMonoStyle.copyWith(
                            fontSize: 12.5,
                            color: tokens.accent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 16,
                          runSpacing: 6,
                          children: <Widget>[
                            Text(
                              'TX ${formatBytes(tun.bytesTx)}',
                              style: StermAppThemes.tabularMonoStyle.copyWith(
                                fontSize: 11.5,
                                color: tokens.textSecondary,
                              ),
                            ),
                            Text(
                              'RX ${formatBytes(tun.bytesRx)}',
                              style: StermAppThemes.tabularMonoStyle.copyWith(
                                fontSize: 11.5,
                                color: tokens.textSecondary,
                              ),
                            ),
                            Text(
                              '${tun.activeConnections} open conn',
                              style: StermAppThemes.tabularMonoStyle.copyWith(
                                fontSize: 11.5,
                                color: tokens.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 20),
            Text(
              'Saved Vault Rules (${rules.length})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 10),
            ...rules.map(
              (rule) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: tokens.card,
                    borderRadius: BorderRadius.circular(tokens.cardRadius),
                    border: Border.all(color: tokens.border),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '${rule.label} (${hostsById[rule.hostId] ?? "Unknown Host"})',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${rule.kindFlag} | ${rule.routeSummary}',
                              style: StermAppThemes.tabularMonoStyle.copyWith(
                                fontSize: 11.5,
                                color: tokens.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Start tunnel ${rule.label}',
                        onPressed: () => ref
                            .read(activeTunnelsControllerProvider.notifier)
                            .startRule(rule),
                        icon: Icon(
                          Icons.play_arrow_rounded,
                          color: tokens.statusOnline,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Delete tunnel rule',
                        onPressed: () async {
                          final ok = await DestructiveConfirmDialog.show(
                            context,
                            title: 'Delete Port Tunnel Rule',
                            targetLabel: rule.label,
                            impacts: const <String>[
                              'Removes this saved port-forwarding configuration from the vault.',
                            ],
                            confirmActionLabel: 'Delete Rule',
                          );
                          if (ok) {
                            await ref
                                .read(activeTunnelsControllerProvider.notifier)
                                .deleteRule(rule);
                          }
                        },
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: tokens.statusDanger,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
