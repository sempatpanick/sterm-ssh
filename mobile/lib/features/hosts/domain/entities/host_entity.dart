enum HostAuthMode { credential, sshAgent, keyboardInteractive }

class GroupDefaultsEntity {
  const GroupDefaultsEntity({
    this.jumpHostId,
    this.proxyUrl,
    this.terminalTheme,
    this.keepaliveSecs,
    this.logHighlights = const <String>[],
  });

  final String? jumpHostId;
  final String? proxyUrl;
  final String? terminalTheme;
  final int? keepaliveSecs;
  final List<String> logHighlights;

  GroupDefaultsEntity copyWith({
    Object? jumpHostId = _sentinel,
    Object? proxyUrl = _sentinel,
    Object? terminalTheme = _sentinel,
    Object? keepaliveSecs = _sentinel,
    List<String>? logHighlights,
  }) {
    return GroupDefaultsEntity(
      jumpHostId: identical(jumpHostId, _sentinel)
          ? this.jumpHostId
          : jumpHostId as String?,
      proxyUrl: identical(proxyUrl, _sentinel)
          ? this.proxyUrl
          : proxyUrl as String?,
      terminalTheme: identical(terminalTheme, _sentinel)
          ? this.terminalTheme
          : terminalTheme as String?,
      keepaliveSecs: identical(keepaliveSecs, _sentinel)
          ? this.keepaliveSecs
          : keepaliveSecs as int?,
      logHighlights: logHighlights ?? this.logHighlights,
    );
  }
}

class GroupEntity {
  const GroupEntity({
    required this.id,
    required this.name,
    this.parentId,
    this.color,
    this.defaultUsername,
    this.defaultCredentialId,
    this.defaults = const GroupDefaultsEntity(),
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String? parentId;
  final String? color;
  final String? defaultUsername;
  final String? defaultCredentialId;
  final GroupDefaultsEntity defaults;
  final int updatedAt;

  GroupEntity copyWith({
    String? id,
    String? name,
    Object? parentId = _sentinel,
    Object? color = _sentinel,
    Object? defaultUsername = _sentinel,
    Object? defaultCredentialId = _sentinel,
    GroupDefaultsEntity? defaults,
    int? updatedAt,
  }) {
    return GroupEntity(
      id: id ?? this.id,
      name: name ?? this.name,
      parentId: identical(parentId, _sentinel)
          ? this.parentId
          : parentId as String?,
      color: identical(color, _sentinel) ? this.color : color as String?,
      defaultUsername: identical(defaultUsername, _sentinel)
          ? this.defaultUsername
          : defaultUsername as String?,
      defaultCredentialId: identical(defaultCredentialId, _sentinel)
          ? this.defaultCredentialId
          : defaultCredentialId as String?,
      defaults: defaults ?? this.defaults,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

/// Lossless domain entity for `HostRecord` preserving every desktop sync field.
class HostEntity {
  const HostEntity({
    required this.id,
    required this.label,
    required this.hostname,
    this.port = 22,
    required this.username,
    this.groupId,
    this.tags = const <String>[],
    this.credentialId,
    this.jumpHostId,
    this.terminalTheme,
    this.keepaliveSecs = 30,
    this.inheritKeepalive = true,
    this.logHighlights = const <String>[],
    this.startupCommand,
    this.notes,
    this.authMode = HostAuthMode.credential,
    this.forwardAgent = false,
    this.proxyUrl,
    this.favorite = false,
    this.lastConnectedAt,
    required this.updatedAt,
  });

  final String id;
  final String label;
  final String hostname;
  final int port;
  final String username;
  final String? groupId;
  final List<String> tags;
  final String? credentialId;
  final String? jumpHostId;
  final String? terminalTheme;
  final int keepaliveSecs;
  final bool inheritKeepalive;
  final List<String> logHighlights;
  final String? startupCommand;
  final String? notes;
  final HostAuthMode authMode;
  final bool forwardAgent;
  final String? proxyUrl;
  final bool favorite;
  final int? lastConnectedAt;
  final int updatedAt;

  String get endpointDisplay =>
      port == 22 ? '$username@$hostname' : '$username@$hostname:$port';

  HostEntity copyWith({
    String? id,
    String? label,
    String? hostname,
    int? port,
    String? username,
    Object? groupId = _sentinel,
    List<String>? tags,
    Object? credentialId = _sentinel,
    Object? jumpHostId = _sentinel,
    Object? terminalTheme = _sentinel,
    int? keepaliveSecs,
    bool? inheritKeepalive,
    List<String>? logHighlights,
    Object? startupCommand = _sentinel,
    Object? notes = _sentinel,
    HostAuthMode? authMode,
    bool? forwardAgent,
    Object? proxyUrl = _sentinel,
    bool? favorite,
    Object? lastConnectedAt = _sentinel,
    int? updatedAt,
  }) {
    return HostEntity(
      id: id ?? this.id,
      label: label ?? this.label,
      hostname: hostname ?? this.hostname,
      port: port ?? this.port,
      username: username ?? this.username,
      groupId: identical(groupId, _sentinel)
          ? this.groupId
          : groupId as String?,
      tags: tags ?? this.tags,
      credentialId: identical(credentialId, _sentinel)
          ? this.credentialId
          : credentialId as String?,
      jumpHostId: identical(jumpHostId, _sentinel)
          ? this.jumpHostId
          : jumpHostId as String?,
      terminalTheme: identical(terminalTheme, _sentinel)
          ? this.terminalTheme
          : terminalTheme as String?,
      keepaliveSecs: keepaliveSecs ?? this.keepaliveSecs,
      inheritKeepalive: inheritKeepalive ?? this.inheritKeepalive,
      logHighlights: logHighlights ?? this.logHighlights,
      startupCommand: identical(startupCommand, _sentinel)
          ? this.startupCommand
          : startupCommand as String?,
      notes: identical(notes, _sentinel) ? this.notes : notes as String?,
      authMode: authMode ?? this.authMode,
      forwardAgent: forwardAgent ?? this.forwardAgent,
      proxyUrl: identical(proxyUrl, _sentinel)
          ? this.proxyUrl
          : proxyUrl as String?,
      favorite: favorite ?? this.favorite,
      lastConnectedAt: identical(lastConnectedAt, _sentinel)
          ? this.lastConnectedAt
          : lastConnectedAt as int?,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  HostEntity withGroupDefaults(List<GroupEntity> groups) {
    final byId = {for (final group in groups) group.id: group};
    final seen = <String>{};
    var host = this;
    var next = groupId;
    while (next != null && seen.add(next)) {
      final group = byId[next];
      if (group == null) break;
      host = host.copyWith(
        username: host.username.trim().isEmpty
            ? group.defaultUsername ?? host.username
            : host.username,
        credentialId: host.credentialId ?? group.defaultCredentialId,
        jumpHostId: host.jumpHostId ?? group.defaults.jumpHostId,
        proxyUrl: host.proxyUrl ?? group.defaults.proxyUrl,
        terminalTheme: host.terminalTheme ?? group.defaults.terminalTheme,
        keepaliveSecs: host.inheritKeepalive
            ? group.defaults.keepaliveSecs ?? host.keepaliveSecs
            : host.keepaliveSecs,
        inheritKeepalive:
            host.inheritKeepalive && group.defaults.keepaliveSecs == null,
        logHighlights: host.logHighlights.isEmpty
            ? group.defaults.logHighlights
            : host.logHighlights,
      );
      next = group.parentId;
    }
    return host;
  }

  /// Resolves the ordered ProxyJump bastion chain from outermost hop to destination,
  /// detecting cycles safely with a max depth of 8 hops.
  List<HostEntity> resolveHopChain(
    List<HostEntity> allHosts, [
    List<GroupEntity> allGroups = const <GroupEntity>[],
  ]) {
    final byId = <String, HostEntity>{for (final h in allHosts) h.id: h};
    final groupsById = <String, GroupEntity>{
      for (final g in allGroups) g.id: g,
    };
    final visited = <String>{id};
    final reversedHops = <HostEntity>[this];
    HostEntity current = withGroupDefaults(allGroups);

    while (reversedHops.length < 9) {
      String? nextJumpId = current.jumpHostId;
      if (nextJumpId == null && current.groupId != null) {
        nextJumpId = groupsById[current.groupId]?.defaults.jumpHostId;
      }
      if (nextJumpId == null || visited.contains(nextJumpId)) {
        break;
      }
      final nextHost = byId[nextJumpId];
      if (nextHost == null) {
        break;
      }
      visited.add(nextJumpId);
      reversedHops.add(nextHost);
      current = nextHost.withGroupDefaults(allGroups);
    }

    return reversedHops.reversed.toList();
  }
}

const Object _sentinel = Object();
