import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/tunnels/domain/entities/tunnel_entities.dart';

abstract interface class TunnelsRepository {
  Future<Result<PortForwardEntity>> upsertPortForward(PortForwardEntity item);
  Future<Result<void>> deletePortForward(String portForwardId);
  Future<Result<TunnelStatsEntity>> startTunnel({
    required String hostId,
    required PortForwardKind kind,
    required String bindAddress,
    required int bindPort,
    String? targetHost,
    int? targetPort,
  });
  Future<Result<void>> stopTunnel(String tunnelId);
  Future<Result<List<TunnelStatsEntity>>> listActiveTunnels();
}
