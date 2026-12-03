import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/keys/domain/entities/key_entities.dart';
import 'package:sterm_mobile/features/snippets/domain/entities/command_snippet_entity.dart';
import 'package:sterm_mobile/features/tunnels/domain/entities/tunnel_entities.dart';

class VaultStatusEntity {
  const VaultStatusEntity({
    required this.initialized,
    required this.unlocked,
    required this.biometricEnabled,
    this.vaultId,
  });

  final bool initialized;
  final bool unlocked;
  final bool biometricEnabled;
  final String? vaultId;

  VaultStatusEntity copyWith({
    bool? initialized,
    bool? unlocked,
    bool? biometricEnabled,
    String? vaultId,
  }) {
    return VaultStatusEntity(
      initialized: initialized ?? this.initialized,
      unlocked: unlocked ?? this.unlocked,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      vaultId: vaultId ?? this.vaultId,
    );
  }
}

class VaultSnapshotEntity {
  const VaultSnapshotEntity({
    this.hosts = const <HostEntity>[],
    this.groups = const <GroupEntity>[],
    this.credentials = const <CredentialEntity>[],
    this.knownHosts = const <KnownHostEntity>[],
    this.commands = const <CommandSnippetEntity>[],
    this.portForwards = const <PortForwardEntity>[],
  });

  final List<HostEntity> hosts;
  final List<GroupEntity> groups;
  final List<CredentialEntity> credentials;
  final List<KnownHostEntity> knownHosts;
  final List<CommandSnippetEntity> commands;
  final List<PortForwardEntity> portForwards;
}

class BackupImportReportEntity {
  const BackupImportReportEntity({
    required this.hosts,
    required this.groups,
    required this.credentials,
    required this.knownHosts,
    required this.portForwards,
  });

  final int hosts;
  final int groups;
  final int credentials;
  final int knownHosts;
  final int portForwards;
}
