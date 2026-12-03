import 'package:sterm_mobile/features/hosts/data/mappers/host_mapper.dart';
import 'package:sterm_mobile/features/keys/data/mappers/key_mapper.dart';
import 'package:sterm_mobile/features/snippets/data/mappers/snippet_mapper.dart';
import 'package:sterm_mobile/features/tunnels/data/mappers/tunnel_mapper.dart';
import 'package:sterm_mobile/features/vault/domain/entities/vault_entities.dart';
import 'package:sterm_mobile/src/rust/types.dart';

class VaultMapper {
  const VaultMapper._();

  static VaultStatusEntity statusToDomain(
    VaultStatusDto dto, {
    required bool biometricEnabled,
  }) {
    return VaultStatusEntity(
      initialized: dto.initialized,
      unlocked: dto.unlocked,
      biometricEnabled: biometricEnabled,
      vaultId: dto.vaultId,
    );
  }

  static VaultSnapshotEntity snapshotToDomain(VaultSnapshotDto dto) {
    return VaultSnapshotEntity(
      hosts: dto.hosts.map(HostMapper.toDomain).toList(growable: false),
      groups: dto.groups.map(HostMapper.groupToDomain).toList(growable: false),
      credentials: dto.credentials
          .map(KeyMapper.credentialToDomain)
          .toList(growable: false),
      knownHosts: dto.knownHosts
          .map(KeyMapper.knownHostToDomain)
          .toList(growable: false),
      commands: dto.commands
          .map(SnippetMapper.toDomain)
          .toList(growable: false),
      portForwards: dto.portForwards
          .map(TunnelMapper.portForwardToDomain)
          .toList(growable: false),
    );
  }

  static BackupImportReportEntity backupReportToDomain(
    BackupImportReportDto dto,
  ) {
    return BackupImportReportEntity(
      hosts: dto.hosts.toInt(),
      groups: dto.groups.toInt(),
      credentials: dto.credentials.toInt(),
      knownHosts: dto.knownHosts.toInt(),
      portForwards: dto.portForwards.toInt(),
    );
  }
}
