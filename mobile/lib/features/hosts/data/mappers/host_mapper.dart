import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/src/rust/types.dart';

class HostMapper {
  const HostMapper._();

  static HostAuthMode authModeToDomain(HostAuthModeDto dto) => switch (dto) {
    HostAuthModeDto.credential => HostAuthMode.credential,
    HostAuthModeDto.sshAgent => HostAuthMode.sshAgent,
    HostAuthModeDto.keyboardInteractive => HostAuthMode.keyboardInteractive,
  };

  static HostAuthModeDto authModeToDto(HostAuthMode mode) => switch (mode) {
    HostAuthMode.credential => HostAuthModeDto.credential,
    HostAuthMode.sshAgent => HostAuthModeDto.sshAgent,
    HostAuthMode.keyboardInteractive => HostAuthModeDto.keyboardInteractive,
  };

  static HostEntity toDomain(HostDto dto) {
    return HostEntity(
      id: dto.id,
      label: dto.label,
      hostname: dto.hostname,
      port: dto.port,
      username: dto.username,
      groupId: dto.groupId,
      tags: List<String>.unmodifiable(dto.tags),
      credentialId: dto.credentialId,
      jumpHostId: dto.jumpHostId,
      terminalTheme: dto.terminalTheme,
      keepaliveSecs: dto.keepaliveSecs,
      inheritKeepalive: dto.inheritKeepalive,
      logHighlights: List<String>.unmodifiable(dto.logHighlights),
      startupCommand: dto.startupCommand,
      notes: dto.notes,
      authMode: authModeToDomain(dto.authMode),
      forwardAgent: dto.forwardAgent,
      proxyUrl: dto.proxyUrl,
      favorite: dto.favorite,
      lastConnectedAt: dto.lastConnectedAt?.toInt(),
      updatedAt: dto.updatedAt.toInt(),
    );
  }

  static HostDto toDto(HostEntity entity) {
    return HostDto(
      id: entity.id,
      label: entity.label,
      hostname: entity.hostname,
      port: entity.port,
      username: entity.username,
      groupId: entity.groupId,
      tags: List<String>.of(entity.tags),
      credentialId: entity.credentialId,
      jumpHostId: entity.jumpHostId,
      terminalTheme: entity.terminalTheme,
      keepaliveSecs: entity.keepaliveSecs,
      inheritKeepalive: entity.inheritKeepalive,
      logHighlights: List<String>.of(entity.logHighlights),
      startupCommand: entity.startupCommand,
      notes: entity.notes,
      authMode: authModeToDto(entity.authMode),
      forwardAgent: entity.forwardAgent,
      proxyUrl: entity.proxyUrl,
      favorite: entity.favorite,
      lastConnectedAt: entity.lastConnectedAt,
      updatedAt: entity.updatedAt,
    );
  }

  static GroupDefaultsEntity groupDefaultsToDomain(GroupDefaultsDto dto) {
    return GroupDefaultsEntity(
      jumpHostId: dto.jumpHostId,
      proxyUrl: dto.proxyUrl,
      terminalTheme: dto.terminalTheme,
      keepaliveSecs: dto.keepaliveSecs,
      logHighlights: List<String>.unmodifiable(dto.logHighlights),
    );
  }

  static GroupDefaultsDto groupDefaultsToDto(GroupDefaultsEntity entity) {
    return GroupDefaultsDto(
      jumpHostId: entity.jumpHostId,
      proxyUrl: entity.proxyUrl,
      terminalTheme: entity.terminalTheme,
      keepaliveSecs: entity.keepaliveSecs,
      logHighlights: List<String>.of(entity.logHighlights),
    );
  }

  static GroupEntity groupToDomain(GroupDto dto) {
    return GroupEntity(
      id: dto.id,
      name: dto.name,
      parentId: dto.parentId,
      color: dto.color,
      defaultUsername: dto.defaultUsername,
      defaultCredentialId: dto.defaultCredentialId,
      defaults: groupDefaultsToDomain(dto.defaults),
      updatedAt: dto.updatedAt.toInt(),
    );
  }

  static GroupDto groupToDto(GroupEntity entity) {
    return GroupDto(
      id: entity.id,
      name: entity.name,
      parentId: entity.parentId,
      color: entity.color,
      defaultUsername: entity.defaultUsername,
      defaultCredentialId: entity.defaultCredentialId,
      defaults: groupDefaultsToDto(entity.defaults),
      updatedAt: entity.updatedAt,
    );
  }
}
