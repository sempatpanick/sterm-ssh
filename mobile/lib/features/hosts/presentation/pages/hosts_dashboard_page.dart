import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sterm_mobile/core/router/shell_navigation_intents.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/core/widgets/adaptive_shell_scaffold.dart';
import 'package:sterm_mobile/core/widgets/data_state_views.dart';
import 'package:sterm_mobile/core/widgets/environment_badge.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/hosts/presentation/controllers/hosts_controller.dart';
import 'package:sterm_mobile/features/hosts/presentation/pages/host_detail_page.dart';
import 'package:sterm_mobile/features/hosts/presentation/widgets/add_host_modal.dart';
import 'package:sterm_mobile/features/hosts/presentation/widgets/groups_sheet.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';

/// Screen #2: Responsive Hosts Inventory Dashboard (Phone list, Tablet 2-col grid, Wide 4/8 split-pane).
class HostsDashboardPage extends ConsumerStatefulWidget {
  const HostsDashboardPage({super.key});

  @override
  ConsumerState<HostsDashboardPage> createState() => _HostsDashboardPageState();
}

class _HostsDashboardPageState extends ConsumerState<HostsDashboardPage> {
  String? _selectedHostId;
  String? _handledLink;

  void _consumeLink() {
    final uri = GoRouterState.of(context).uri;
    final hostname = uri.queryParameters['connect'];
    if (hostname == null || _handledLink == uri.toString()) return;
    _handledLink = uri.toString();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final host = await AddHostModal.show(
        context,
        draftHost: HostEntity(
          id: 'host-${DateTime.now().microsecondsSinceEpoch}',
          label: hostname,
          hostname: hostname,
          port: int.tryParse(uri.queryParameters['port'] ?? '') ?? 22,
          username: uri.queryParameters['user'] ?? '',
          updatedAt: 0,
        ),
      );
      if (!mounted) return;
      if (host != null) {
        ref
            .read(shellNavigationIntentProvider.notifier)
            .requestTerminalForHost(host.id);
        context.go('/terminal');
      } else {
        context.go('/hosts');
      }
    });
  }

  List<HostEntity> _applyFilter(
    List<HostEntity> hosts,
    HostsFilterState filter,
  ) {
    final q = filter.searchQuery.trim().toLowerCase();
    final filtered = hosts.where((h) {
      if (filter.favoritesOnly && !h.favorite) return false;
      if (filter.selectedGroupId != null &&
          h.groupId != filter.selectedGroupId) {
        return false;
      }
      if (q.isEmpty) return true;
      return h.label.toLowerCase().contains(q) ||
          h.hostname.toLowerCase().contains(q) ||
          h.username.toLowerCase().contains(q) ||
          h.tags.any((t) => t.toLowerCase().contains(q));
    }).toList();

    filtered.sort((a, b) {
      if (a.favorite != b.favorite) {
        return a.favorite ? -1 : 1;
      }
      return a.label.toLowerCase().compareTo(b.label.toLowerCase());
    });
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    _consumeLink();
    final tokens = context.stermTokens;
    final snapAsync = ref.watch(vaultSnapshotControllerProvider);
    final filter = ref.watch(hostsFilterControllerProvider);
    final latencies = ref.watch(hostLatenciesControllerProvider);

    return snapAsync.when(
      loading: () =>
          const LoadingStateView(label: 'Decrypting SSH hosts inventory...'),
      error: (err, _) => ErrorStateView(
        title: 'Could not load SSH hosts',
        cause: err.toString(),
        retryLabel: 'Reload Inventory',
        onRetry: () =>
            ref.read(vaultSnapshotControllerProvider.notifier).reload(),
      ),
      data: (snap) {
        final groupsById = <String, GroupEntity>{
          for (final g in snap.groups) g.id: g,
        };
        final filtered = _applyFilter(snap.hosts, filter);

        if (snap.hosts.isEmpty) {
          return EmptyStateView(
            icon: Icons.dns_outlined,
            title: 'No SSH hosts in vault yet',
            description: 'Add your first Linux, BSD, or bastion server, or sign in to Cloud Sync to pull encrypted desktop hosts.',
            primaryActionLabel: 'Add First Host',
            onPrimaryAction: () => AddHostModal.show(context),
          );
        }

        final selectedId =
            _selectedHostId != null &&
                filtered.any((h) => h.id == _selectedHostId)
            ? _selectedHostId
            : filtered.firstOrNull?.id;

        return LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final isWide = width >= AdaptiveShellScaffold.wideBreakpoint;
            final isTablet =
                width >= AdaptiveShellScaffold.compactBreakpoint &&
                width < AdaptiveShellScaffold.wideBreakpoint;

            final headerControls = Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: TextField(
                          key: const Key('hosts_search_field'),
                          onChanged: ref
                              .read(hostsFilterControllerProvider.notifier)
                              .setSearchQuery,
                          decoration: const InputDecoration(
                            hintText: 'Filter by host, IP, user, or tag...',
                            prefixIcon: Icon(Icons.search_rounded, size: 19),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      IconButton(
                        tooltip: 'Probe TCP latency',
                        onPressed: () => ref
                            .read(hostLatenciesControllerProvider.notifier)
                            .probeAll(filtered),
                        icon: const Icon(Icons.network_ping_rounded),
                      ),
                      FilledButton.icon(
                        key: const Key('hosts_add_btn'),
                        onPressed: () => AddHostModal.show(context),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add Host'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        ActionChip(
                          label: const Text('Manage groups'),
                          onPressed: () => GroupsSheet.show(context),
                        ),
                        const SizedBox(width: 8),
                        FilterChip(
                          label: const Text('All Hosts'),
                          selected:
                              filter.selectedGroupId == null &&
                              !filter.favoritesOnly,
                          onSelected: (_) {
                            final ctrl = ref.read(
                              hostsFilterControllerProvider.notifier,
                            );
                            ctrl.setSelectedGroup(null);
                            if (filter.favoritesOnly) {
                              ctrl.toggleFavoritesOnly();
                            }
                          },
                        ),
                        const SizedBox(width: 8),
                        FilterChip(
                          avatar: const Icon(Icons.star_rounded, size: 16),
                          label: const Text('Favorites'),
                          selected: filter.favoritesOnly,
                          onSelected: (_) => ref
                              .read(hostsFilterControllerProvider.notifier)
                              .toggleFavoritesOnly(),
                        ),
                        for (final g in snap.groups) ...<Widget>[
                          const SizedBox(width: 8),
                          FilterChip(
                            label: Text(g.name),
                            selected: filter.selectedGroupId == g.id,
                            onSelected: (sel) => ref
                                .read(hostsFilterControllerProvider.notifier)
                                .setSelectedGroup(sel ? g.id : null),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );

            Widget buildCardsList() {
              if (filtered.isEmpty) {
                return EmptyStateView(
                  icon: Icons.filter_alt_off_outlined,
                  title: 'No matching hosts',
                  description:
                      'Clear your search query or group filter to see all ${snap.hosts.length} hosts.',
                );
              }

              if (isTablet) {
                return GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    mainAxisExtent: 118,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (context, idx) {
                    final h = filtered[idx];
                    return _HostCard(
                      host: h.withGroupDefaults(snap.groups),
                      groupName: groupsById[h.groupId]?.name,
                      latencyMs: latencies[h.id],
                      selected: false,
                      onTap: () => context.push('/hosts/${h.id}'),
                      onConnect: () {
                        ref
                            .read(shellNavigationIntentProvider.notifier)
                            .requestTerminalForHost(h.id);
                        context.go('/terminal');
                      },
                    );
                  },
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, idx) {
                  final h = filtered[idx];
                  return _HostCard(
                    host: h.withGroupDefaults(snap.groups),
                    groupName: groupsById[h.groupId]?.name,
                    latencyMs: latencies[h.id],
                    selected: isWide && h.id == selectedId,
                    onTap: () {
                      if (isWide) {
                        setState(() => _selectedHostId = h.id);
                      } else {
                        context.push('/hosts/${h.id}');
                      }
                    },
                    onConnect: () {
                      ref
                          .read(shellNavigationIntentProvider.notifier)
                          .requestTerminalForHost(h.id);
                      context.go('/terminal');
                    },
                  );
                },
              );
            }

            if (!isWide) {
              return Column(
                children: <Widget>[
                  headerControls,
                  Expanded(child: buildCardsList()),
                ],
              );
            }

            return Row(
              children: <Widget>[
                Expanded(
                  flex: 5,
                  child: Column(
                    children: <Widget>[
                      headerControls,
                      Expanded(child: buildCardsList()),
                    ],
                  ),
                ),
                VerticalDivider(
                  width: 1,
                  color: tokens.border.withValues(alpha: 0.55),
                ),
                Expanded(
                  flex: 7,
                  child: selectedId == null
                      ? const EmptyStateView(
                          icon: Icons.ads_click_rounded,
                          title: 'Select a host',
                          description: 'Choose a server on the left to inspect routing, credentials, and port tunnels.',
                        )
                      : HostDetailPage(hostId: selectedId, embedded: true),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _HostCard extends StatelessWidget {
  const _HostCard({
    required this.host,
    required this.groupName,
    required this.latencyMs,
    required this.selected,
    required this.onTap,
    required this.onConnect,
  });

  final HostEntity host;
  final String? groupName;
  final int? latencyMs;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    final tier = resolveEnvironmentTier(tags: host.tags, groupName: groupName);

    return Material(
      color: selected ? tokens.accent.withValues(alpha: 0.1) : tokens.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        side: BorderSide(
          color: selected ? tokens.accent : tokens.border,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        key: Key('host_card_${host.id}'),
        borderRadius: BorderRadius.circular(tokens.cardRadius),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: <Widget>[
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: latencyMs != null
                      ? tokens.statusOnline
                      : tokens.border,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            host.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        if (host.favorite) ...<Widget>[
                          const SizedBox(width: 6),
                          Icon(
                            Icons.star_rounded,
                            size: 15,
                            color: tokens.statusWarning,
                          ),
                        ],
                        if (tier != null) ...<Widget>[
                          const SizedBox(width: 8),
                          EnvironmentBadge(tier: tier),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      host.endpointDisplay,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: StermAppThemes.tabularMonoStyle.copyWith(
                        fontSize: 12,
                        color: tokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: <Widget>[
                        if (groupName != null) ...<Widget>[
                          Text(
                            groupName!,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(width: 10),
                        ],
                        if (host.jumpHostId != null) ...<Widget>[
                          Icon(
                            Icons.route_outlined,
                            size: 13,
                            color: tokens.accent,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            'ProxyJump',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: tokens.accent),
                          ),
                          const SizedBox(width: 10),
                        ],
                        if (latencyMs != null)
                          Text(
                            '$latencyMs ms',
                            style: StermAppThemes.tabularMonoStyle.copyWith(
                              fontSize: 11,
                              color: tokens.statusOnline,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                key: Key('quick_connect_btn_${host.id}'),
                tooltip: 'Connect SSH shell to ${host.label}',
                onPressed: onConnect,
                icon: Icon(Icons.play_arrow_rounded, color: tokens.accent),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
