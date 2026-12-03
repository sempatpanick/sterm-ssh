import 'package:sterm_mobile/core/error/app_failure.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/tunnels/domain/entities/tunnel_entities.dart';
import 'package:sterm_mobile/features/tunnels/domain/repositories/tunnels_repository.dart';

class UpsertPortForward {
  const UpsertPortForward(this._repo);
  final TunnelsRepository _repo;

  Future<Result<PortForwardEntity>> call(PortForwardEntity item) async {
    if (item.label.trim().isEmpty) {
      return const Failure<PortForwardEntity>(
        UnexpectedFailure('Tunnel label is required.'),
      );
    }
    if (item.bindPort < 0 || item.bindPort > 65535) {
      return const Failure<PortForwardEntity>(
        UnexpectedFailure('Bind port must be between 0 and 65535.'),
      );
    }
    if (item.kind != PortForwardKind.dynamicSocks5) {
      if (item.targetHost == null || item.targetHost!.trim().isEmpty) {
        return const Failure<PortForwardEntity>(
          UnexpectedFailure(
            'Target host is required for Local and Remote forwards.',
          ),
        );
      }
      if (item.targetPort == null ||
          item.targetPort! < 1 ||
          item.targetPort! > 65535) {
        return const Failure<PortForwardEntity>(
          UnexpectedFailure('Target port must be between 1 and 65535.'),
        );
      }
    }
    return _repo.upsertPortForward(item);
  }
}

class DeletePortForward {
  const DeletePortForward(this._repo);
  final TunnelsRepository _repo;

  Future<Result<void>> call(String portForwardId) =>
      _repo.deletePortForward(portForwardId);
}

class StartTunnel {
  const StartTunnel(this._repo);
  final TunnelsRepository _repo;

  Future<Result<TunnelStatsEntity>> call({
    required String hostId,
    required PortForwardKind kind,
    required String bindAddress,
    required int bindPort,
    String? targetHost,
    int? targetPort,
  }) => _repo.startTunnel(
    hostId: hostId,
    kind: kind,
    bindAddress: bindAddress,
    bindPort: bindPort,
    targetHost: targetHost,
    targetPort: targetPort,
  );
}

class StopTunnel {
  const StopTunnel(this._repo);
  final TunnelsRepository _repo;

  Future<Result<void>> call(String tunnelId) => _repo.stopTunnel(tunnelId);
}

class ListActiveTunnels {
  const ListActiveTunnels(this._repo);
  final TunnelsRepository _repo;

  Future<Result<List<TunnelStatsEntity>>> call() => _repo.listActiveTunnels();
}
