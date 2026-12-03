import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/tunnels/domain/entities/tunnel_entities.dart';
import 'package:sterm_mobile/features/tunnels/presentation/controllers/tunnels_controller.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';

/// Screen #16: Port Tunnel Creation Sheet (`-L` Local, `-R` Remote, `-D` Dynamic SOCKS5).
class TunnelCreationSheet extends ConsumerStatefulWidget {
  const TunnelCreationSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const TunnelCreationSheet(),
    );
  }

  @override
  ConsumerState<TunnelCreationSheet> createState() =>
      _TunnelCreationSheetState();
}

class _TunnelCreationSheetState extends ConsumerState<TunnelCreationSheet> {
  PortForwardKind _kind = PortForwardKind.local;
  String? _hostId;
  final TextEditingController _labelCtrl = TextEditingController();
  final TextEditingController _bindAddrCtrl = TextEditingController(
    text: '127.0.0.1',
  );
  final TextEditingController _bindPortCtrl = TextEditingController(
    text: '8080',
  );
  final TextEditingController _targetHostCtrl = TextEditingController(
    text: '127.0.0.1',
  );
  final TextEditingController _targetPortCtrl = TextEditingController(
    text: '5432',
  );
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _labelCtrl.dispose();
    _bindAddrCtrl.dispose();
    _bindPortCtrl.dispose();
    _targetHostCtrl.dispose();
    _targetPortCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit({required bool startNow}) async {
    final hosts =
        ref.read(vaultSnapshotControllerProvider).value?.hosts ??
        const <HostEntity>[];
    final selectedHostId = _hostId ?? hosts.firstOrNull?.id;
    if (selectedHostId == null) {
      setState(() => _error = 'Add an SSH host first.');
      return;
    }

    final bindPort = int.tryParse(_bindPortCtrl.text.trim()) ?? -1;
    final targetPort = _kind == PortForwardKind.dynamicSocks5
        ? null
        : (int.tryParse(_targetPortCtrl.text.trim()) ?? -1);
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    final rule = PortForwardEntity(
      id: 'pf-${DateTime.now().microsecondsSinceEpoch}',
      label: _labelCtrl.text.trim().isEmpty
          ? '${_kind.name.toUpperCase()} :$bindPort'
          : _labelCtrl.text.trim(),
      hostId: selectedHostId,
      kind: _kind,
      bindAddress: _bindAddrCtrl.text.trim().isEmpty
          ? '127.0.0.1'
          : _bindAddrCtrl.text.trim(),
      bindPort: bindPort,
      targetHost: _kind == PortForwardKind.dynamicSocks5
          ? null
          : _targetHostCtrl.text.trim(),
      targetPort: targetPort,
      updatedAt: now,
    );

    setState(() {
      _busy = true;
      _error = null;
    });
    final res = await ref
        .read(activeTunnelsControllerProvider.notifier)
        .saveRule(rule, startImmediately: startNow);
    if (!mounted) return;
    setState(() => _busy = false);
    if (res is Success<PortForwardEntity>) {
      Navigator.of(context).pop();
    } else if (res is Failure<PortForwardEntity>) {
      setState(() => _error = res.failure.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    final hosts =
        ref.watch(vaultSnapshotControllerProvider).value?.hosts ??
        const <HostEntity>[];
    final effectiveHostId = _hostId ?? hosts.firstOrNull?.id;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'New SSH Port Tunnel',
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
            const SizedBox(height: 12),
            SegmentedButton<PortForwardKind>(
              segments: const <ButtonSegment<PortForwardKind>>[
                ButtonSegment<PortForwardKind>(
                  value: PortForwardKind.local,
                  label: Text('-L Local'),
                ),
                ButtonSegment<PortForwardKind>(
                  value: PortForwardKind.remote,
                  label: Text('-R Remote'),
                ),
                ButtonSegment<PortForwardKind>(
                  value: PortForwardKind.dynamicSocks5,
                  label: Text('-D SOCKS5'),
                ),
              ],
              selected: <PortForwardKind>{_kind},
              onSelectionChanged: (s) => setState(() => _kind = s.first),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              initialValue: effectiveHostId,
              decoration: const InputDecoration(labelText: 'SSH relay host'),
              items: hosts
                  .map(
                    (h) => DropdownMenuItem<String>(
                      value: h.id,
                      child: Text('${h.label} (${h.endpointDisplay})'),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => _hostId = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _labelCtrl,
              decoration: const InputDecoration(
                labelText: 'Tunnel label',
                hintText: 'Prod Postgres Forward',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _bindAddrCtrl,
                    style: StermAppThemes.tabularMonoStyle.copyWith(
                      fontSize: 13,
                      color: tokens.textPrimary,
                    ),
                    decoration: InputDecoration(
                      labelText: _kind == PortForwardKind.remote
                          ? 'Remote bind address'
                          : 'Local bind address',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _bindPortCtrl,
                    keyboardType: TextInputType.number,
                    style: StermAppThemes.tabularMonoStyle.copyWith(
                      fontSize: 13,
                      color: tokens.textPrimary,
                    ),
                    decoration: const InputDecoration(labelText: 'Bind port'),
                  ),
                ),
              ],
            ),
            if (_kind != PortForwardKind.dynamicSocks5) ...<Widget>[
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _targetHostCtrl,
                      style: StermAppThemes.tabularMonoStyle.copyWith(
                        fontSize: 13,
                        color: tokens.textPrimary,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Target host',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _targetPortCtrl,
                      keyboardType: TextInputType.number,
                      style: StermAppThemes.tabularMonoStyle.copyWith(
                        fontSize: 13,
                        color: tokens.textPrimary,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Target port',
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (_error != null) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: tokens.statusDanger),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : () => _submit(startNow: false),
                    child: const Text('Save Rule Only'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busy ? null : () => _submit(startNow: true),
                    icon: const Icon(Icons.bolt_rounded, size: 18),
                    label: const Text('Save & Start'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
