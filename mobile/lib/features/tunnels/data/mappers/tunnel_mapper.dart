import 'package:sterm_mobile/features/tunnels/domain/entities/tunnel_entities.dart';
import 'package:sterm_mobile/src/rust/types.dart';

class TunnelMapper {
  const TunnelMapper._();

  static PortForwardKind kindToDomain(PortForwardKindDto dto) => switch (dto) {
    PortForwardKindDto.local => PortForwardKind.local,
    PortForwardKindDto.remote => PortForwardKind.remote,
    PortForwardKindDto.dynamicSocks5 => PortForwardKind.dynamicSocks5,
  };

  static PortForwardKindDto kindToDto(PortForwardKind kind) => switch (kind) {
    PortForwardKind.local => PortForwardKindDto.local,
    PortForwardKind.remote => PortForwardKindDto.remote,
    PortForwardKind.dynamicSocks5 => PortForwardKindDto.dynamicSocks5,
  };

  static PortForwardEntity portForwardToDomain(PortForwardDto dto) {
    return PortForwardEntity(
      id: dto.id,
      label: dto.label,
      hostId: dto.hostId,
      kind: kindToDomain(dto.kind),
      bindAddress: dto.bindAddress,
      bindPort: dto.bindPort,
      targetHost: dto.targetHost,
      targetPort: dto.targetPort,
      autoStart: dto.autoStart,
      updatedAt: dto.updatedAt.toInt(),
    );
  }

  static PortForwardDto portForwardToDto(PortForwardEntity entity) {
    return PortForwardDto(
      id: entity.id,
      label: entity.label,
      hostId: entity.hostId,
      kind: kindToDto(entity.kind),
      bindAddress: entity.bindAddress,
      bindPort: entity.bindPort,
      targetHost: entity.targetHost,
      targetPort: entity.targetPort,
      autoStart: entity.autoStart,
      updatedAt: entity.updatedAt,
    );
  }

  static TunnelStatsEntity statsToDomain(TunnelStatsDto dto) {
    return TunnelStatsEntity(
      tunnelId: dto.tunnelId,
      sessionId: dto.sessionId,
      hostId: dto.hostId,
      hostLabel: dto.hostLabel,
      kind: kindToDomain(dto.kind),
      bindAddress: dto.bindAddress,
      bindPort: dto.bindPort,
      targetHost: dto.targetHost,
      targetPort: dto.targetPort,
      activeConnections: dto.activeConnections.toInt(),
      bytesTx: dto.bytesTx.toInt(),
      bytesRx: dto.bytesRx.toInt(),
      running: dto.running,
    );
  }
}
