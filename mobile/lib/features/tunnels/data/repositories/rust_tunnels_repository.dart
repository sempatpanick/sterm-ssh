import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/platform/rust_error_mapper.dart';
import 'package:sterm_mobile/features/tunnels/data/mappers/tunnel_mapper.dart';
import 'package:sterm_mobile/features/tunnels/domain/entities/tunnel_entities.dart';
import 'package:sterm_mobile/features/tunnels/domain/repositories/tunnels_repository.dart';
import 'package:sterm_mobile/src/rust/api/ssh.dart' as ssh_api;
import 'package:sterm_mobile/src/rust/api/vault.dart' as vault_api;

class RustTunnelsRepository implements TunnelsRepository {
  const RustTunnelsRepository();

  @override
  Future<Result<PortForwardEntity>> upsertPortForward(PortForwardEntity item) =>
      guardRustCall(() async {
        final dto = await vault_api.upsertPortForward(
          portForward: TunnelMapper.portForwardToDto(item),
        );
        return TunnelMapper.portForwardToDomain(dto);
      });

  @override
  Future<Result<void>> deletePortForward(String portForwardId) => guardRustCall(
    () => vault_api.deletePortForward(portForwardId: portForwardId),
  );

  @override
  Future<Result<TunnelStatsEntity>> startTunnel({
    required String hostId,
    required PortForwardKind kind,
    required String bindAddress,
    required int bindPort,
    String? targetHost,
    int? targetPort,
  }) => guardRustCall(() async {
    final dto = await ssh_api.startTunnel(
      hostId: hostId,
      kind: TunnelMapper.kindToDto(kind),
      bindAddress: bindAddress,
      bindPort: bindPort,
      targetHost: targetHost,
      targetPort: targetPort,
    );
    return TunnelMapper.statsToDomain(dto);
  });

  @override
  Future<Result<void>> stopTunnel(String tunnelId) =>
      guardRustCall(() => ssh_api.stopTunnel(tunnelId: tunnelId));

  @override
  Future<Result<List<TunnelStatsEntity>>> listActiveTunnels() =>
      guardRustCall(() async {
        final list = await ssh_api.listTunnels();
        return list.map(TunnelMapper.statsToDomain).toList(growable: false);
      });
}
