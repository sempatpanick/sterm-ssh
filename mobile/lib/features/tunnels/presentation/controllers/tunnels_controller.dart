import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/error/app_failure.dart';
import 'package:sterm_mobile/features/terminal/domain/entities/terminal_entities.dart';
import 'package:sterm_mobile/features/tunnels/domain/entities/tunnel_entities.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';

final activeTunnelsControllerProvider =
    AsyncNotifierProvider<ActiveTunnelsController, List<TunnelStatsEntity>>(
      ActiveTunnelsController.new,
    );

class ActiveTunnelsController extends AsyncNotifier<List<TunnelStatsEntity>> {
  Timer? _statsTimer;
  final Set<String> _autoStarted = {};
  final Set<String> _starting = {};

  @override
  Future<List<TunnelStatsEntity>> build() async {
    ref.onDispose(() => _statsTimer?.cancel());
    final res = await ref.watch(listActiveTunnelsProvider)();
    final list = res.valueOrNull ?? const <TunnelStatsEntity>[];
    _configureStatsPolling(list);
    return list;
  }

  void _configureStatsPolling(List<TunnelStatsEntity> active) {
    _statsTimer?.cancel();
    if (active.any((t) => t.running)) {
      _statsTimer = Timer.periodic(const Duration(seconds: 2), (_) {
        refreshStats();
      });
    }
  }

  Future<void> _syncKeepAlive() async {
    final res = await ref.read(getActiveKeepAliveCountsProvider)();
    if (res is Success<ActiveKeepAliveCountsEntity>) {
      await ref
          .read(backgroundKeepAliveServiceProvider)
          .syncActiveCounts(
            activeTerminals: res.value.activeTerminals,
            activeSftp: res.value.activeSftp,
            activeTunnels: res.value.activeTunnels,
          );
    }
  }

  Future<void> refreshStats() async {
    final res = await ref.read(listActiveTunnelsProvider)();
    if (res is Success<List<TunnelStatsEntity>>) {
      state = AsyncData<List<TunnelStatsEntity>>(res.value);
      _configureStatsPolling(res.value);
    }
  }

  Future<void> autoStartRules(List<PortForwardEntity> rules) async {
    for (final rule in rules.where((r) => r.autoStart)) {
      if (!_autoStarted.add(rule.id)) continue;
      final active = state.value ?? const <TunnelStatsEntity>[];
      if (active.any(
        (t) =>
            t.running &&
            t.hostId == rule.hostId &&
            t.kind == rule.kind &&
            t.bindAddress == rule.bindAddress &&
            t.bindPort == rule.bindPort,
      )) {
        continue;
      }
      await startRule(rule);
    }
  }

  Future<Result<TunnelStatsEntity>> startRule(PortForwardEntity rule) async {
    if (!_starting.add(rule.id)) {
      return const Failure<TunnelStatsEntity>(
        UnexpectedFailure('This tunnel is already starting.'),
      );
    }
    try {
      final res = await ref.read(startTunnelProvider)(
        hostId: rule.hostId,
        kind: rule.kind,
        bindAddress: rule.bindAddress,
        bindPort: rule.bindPort,
        targetHost: rule.targetHost,
        targetPort: rule.targetPort,
      );
      if (res is Success<TunnelStatsEntity>) {
        await refreshStats();
        await _syncKeepAlive();
        ref
            .read(appToastServiceProvider)
            .success('Tunnel active', description: res.value.routeSummary);
      } else if (res is Failure<TunnelStatsEntity>) {
        ref
            .read(appToastServiceProvider)
            .error('Could not start tunnel', description: res.failure.message);
      }
      return res;
    } finally {
      _starting.remove(rule.id);
    }
  }

  Future<void> stopActive(String tunnelId) async {
    final res = await ref.read(stopTunnelProvider)(tunnelId);
    if (res is Success<void>) {
      await refreshStats();
      await _syncKeepAlive();
      ref.read(appToastServiceProvider).info('Tunnel stopped');
    } else if (res is Failure<void>) {
      ref
          .read(appToastServiceProvider)
          .error('Could not stop tunnel', description: res.failure.message);
    }
  }

  Future<Result<PortForwardEntity>> saveRule(
    PortForwardEntity rule, {
    bool startImmediately = false,
  }) async {
    final res = await ref.read(upsertPortForwardProvider)(rule);
    if (res is Success<PortForwardEntity>) {
      await ref.read(vaultSnapshotControllerProvider.notifier).reload();
      if (startImmediately) {
        await startRule(res.value);
      } else {
        ref
            .read(appToastServiceProvider)
            .success('Tunnel rule saved', description: res.value.label);
      }
    }
    return res;
  }

  Future<void> deleteRule(PortForwardEntity rule) async {
    final res = await ref.read(deletePortForwardProvider)(rule.id);
    if (res is Success<void>) {
      await ref.read(vaultSnapshotControllerProvider.notifier).reload();
      ref
          .read(appToastServiceProvider)
          .info('Tunnel rule deleted', description: rule.label);
    } else if (res is Failure<void>) {
      ref
          .read(appToastServiceProvider)
          .error(
            'Could not delete tunnel rule',
            description: res.failure.message,
          );
    }
  }
}
