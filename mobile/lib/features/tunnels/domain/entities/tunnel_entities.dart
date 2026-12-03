enum PortForwardKind { local, remote, dynamicSocks5 }

class PortForwardEntity {
  const PortForwardEntity({
    required this.id,
    required this.label,
    required this.hostId,
    required this.kind,
    this.bindAddress = '127.0.0.1',
    required this.bindPort,
    this.targetHost,
    this.targetPort,
    this.autoStart = false,
    required this.updatedAt,
  });

  final String id;
  final String label;
  final String hostId;
  final PortForwardKind kind;
  final String bindAddress;
  final int bindPort;
  final String? targetHost;
  final int? targetPort;
  final bool autoStart;
  final int updatedAt;

  String get kindFlag => switch (kind) {
    PortForwardKind.local => '-L Local',
    PortForwardKind.remote => '-R Remote',
    PortForwardKind.dynamicSocks5 => '-D SOCKS5',
  };

  String get routeSummary => switch (kind) {
    PortForwardKind.local =>
      '$bindAddress:$bindPort -> ${targetHost ?? "127.0.0.1"}:${targetPort ?? 80}',
    PortForwardKind.remote =>
      'remote $bindAddress:$bindPort -> ${targetHost ?? "127.0.0.1"}:${targetPort ?? 80}',
    PortForwardKind.dynamicSocks5 => 'socks5://$bindAddress:$bindPort',
  };
}

class TunnelStatsEntity {
  const TunnelStatsEntity({
    required this.tunnelId,
    required this.sessionId,
    this.hostId,
    this.hostLabel,
    required this.kind,
    required this.bindAddress,
    required this.bindPort,
    this.targetHost,
    this.targetPort,
    required this.activeConnections,
    required this.bytesTx,
    required this.bytesRx,
    required this.running,
  });

  final String tunnelId;
  final String sessionId;
  final String? hostId;
  final String? hostLabel;
  final PortForwardKind kind;
  final String bindAddress;
  final int bindPort;
  final String? targetHost;
  final int? targetPort;
  final int activeConnections;
  final int bytesTx;
  final int bytesRx;
  final bool running;

  String get routeSummary => switch (kind) {
    PortForwardKind.local =>
      '$bindAddress:$bindPort -> ${targetHost ?? "127.0.0.1"}:${targetPort ?? 80}',
    PortForwardKind.remote =>
      'remote $bindAddress:$bindPort -> ${targetHost ?? "127.0.0.1"}:${targetPort ?? 80}',
    PortForwardKind.dynamicSocks5 => 'socks5://$bindAddress:$bindPort',
  };
}
