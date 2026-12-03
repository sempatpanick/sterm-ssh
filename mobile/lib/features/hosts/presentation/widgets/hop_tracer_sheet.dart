import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/hosts/presentation/controllers/hosts_controller.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';

/// Screen #5: ProxyJump Multi-Hop Route & Latency Tracer Sheet.
class HopTracerSheet extends ConsumerStatefulWidget {
  const HopTracerSheet({
    super.key,
    required this.destination,
    this.redactedReport,
  });

  final HostEntity destination;
  final String? redactedReport;

  static Future<void> show(
    BuildContext context,
    HostEntity destination, {
    String? redactedReport,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => SingleChildScrollView(
        child: HopTracerSheet(
          destination: destination,
          redactedReport: redactedReport,
        ),
      ),
    );
  }

  @override
  ConsumerState<HopTracerSheet> createState() => _HopTracerSheetState();
}

class _HopTracerSheetState extends ConsumerState<HopTracerSheet> {
  bool _probing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _probeChain());
  }

  Future<void> _probeChain() async {
    final snap = ref.read(vaultSnapshotControllerProvider).value;
    final chain = widget.destination.resolveHopChain(
      snap?.hosts ?? const <HostEntity>[],
      snap?.groups ?? const <GroupEntity>[],
    );
    setState(() => _probing = true);
    await ref.read(hostLatenciesControllerProvider.notifier).probeAll(chain);
    if (mounted) {
      setState(() => _probing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    final snap = ref.watch(vaultSnapshotControllerProvider).value;
    final latencies = ref.watch(hostLatenciesControllerProvider);
    final chain = widget.destination.resolveHopChain(
      snap?.hosts ?? const <HostEntity>[],
      snap?.groups ?? const <GroupEntity>[],
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.route_outlined, color: tokens.accent, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'SSH Route & ProxyJump Hops',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Re-probe TCP hops',
                onPressed: _probing ? null : _probeChain,
                icon: const Icon(Icons.refresh_rounded),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          if (widget.redactedReport?.isNotEmpty ?? false) ...[
            const SizedBox(height: 12),
            SelectableText(
              widget.redactedReport!,
              style: StermAppThemes.tabularMonoStyle.copyWith(fontSize: 12),
            ),
          ],
          const SizedBox(height: 12),
          _HopCard(
            stepLabel: 'HOP 0 | CLIENT',
            title: 'This Device',
            subtitle: 'SSH client',
            latencyText: '0 ms',
            latencyColor: tokens.statusOnline,
          ),
          for (var i = 0; i < chain.length; i++) ...<Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: <Widget>[
                  const SizedBox(width: 22),
                  Icon(Icons.south_rounded, size: 18, color: tokens.accent),
                  const SizedBox(width: 8),
                  Text(
                    i == 0 && chain[i].proxyUrl != null
                        ? 'via configured proxy'
                        : i == 0
                        ? 'Direct TCP handshake'
                        : 'SSH direct-tcpip tunnel',
                    style: StermAppThemes.tabularMonoStyle.copyWith(
                      fontSize: 11,
                      color: tokens.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            Builder(
              builder: (context) {
                final hop = chain[i];
                final isDest = i == chain.length - 1;
                final ms = latencies[hop.id];
                final hasEntry = latencies.containsKey(hop.id);
                return _HopCard(
                  stepLabel: isDest
                      ? 'HOP ${i + 1} | DESTINATION'
                      : 'HOP ${i + 1} | BASTION',
                  title: hop.label,
                  subtitle: hop.endpointDisplay,
                  latencyText: _probing && !hasEntry
                      ? 'probing...'
                      : ms != null
                      ? '$ms ms'
                      : i > 0
                      ? 'not directly probed'
                      : hasEntry
                      ? 'unreachable'
                      : '--',
                  latencyColor: ms != null
                      ? tokens.statusOnline
                      : i > 0
                      ? tokens.accent
                      : tokens.textMuted,
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _HopCard extends StatelessWidget {
  const _HopCard({
    required this.stepLabel,
    required this.title,
    required this.subtitle,
    required this.latencyText,
    required this.latencyColor,
  });

  final String stepLabel;
  final String title;
  final String subtitle;
  final String latencyText;
  final Color latencyColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    return Container(
      padding: const EdgeInsets.all(12),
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
                  stepLabel,
                  style: StermAppThemes.tabularMonoStyle.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: tokens.accent,
                  ),
                ),
                const SizedBox(height: 2),
                Text(title, style: Theme.of(context).textTheme.titleSmall),
                Text(
                  subtitle,
                  style: StermAppThemes.tabularMonoStyle.copyWith(
                    fontSize: 11.5,
                    color: tokens.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: tokens.ground,
              borderRadius: BorderRadius.circular(tokens.controlRadius),
              border: Border.all(color: tokens.border),
            ),
            child: Text(
              latencyText,
              style: StermAppThemes.tabularMonoStyle.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: latencyColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
