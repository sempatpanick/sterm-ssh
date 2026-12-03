import 'package:flutter_test/flutter_test.dart';
import 'package:sterm_mobile/features/keys/data/mappers/key_mapper.dart';
import 'package:sterm_mobile/features/keys/domain/entities/key_entities.dart';
import 'package:sterm_mobile/src/rust/types.dart';
import 'package:sterm_mobile/features/hosts/data/mappers/host_mapper.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/snippets/data/mappers/snippet_mapper.dart';
import 'package:sterm_mobile/features/snippets/domain/entities/command_snippet_entity.dart';
import 'package:sterm_mobile/features/tunnels/data/mappers/tunnel_mapper.dart';
import 'package:sterm_mobile/features/tunnels/domain/entities/tunnel_entities.dart';

void main() {
  test('credential summaries and known host trust metadata preserve all native fields', () {
    for (final kind in CredentialKindDto.values) {
      final credential = KeyMapper.credentialToDomain(
        CredentialSummaryDto(
          id: 'c',
          label: 'certificate',
          kind: kind,
          username: 'ops',
          hasPassphrase: true,
          hasCertificate: true,
          publicKeyOpenssh: 'ssh-ed25519 public',
          fingerprintSha256: 'SHA256:key',
          updatedAt: 1700000000,
        ),
      );
      expect(
        [
          credential.id,
          credential.label,
          KeyMapper.kindToDto(credential.kind),
          credential.username,
          credential.hasPassphrase,
          credential.hasCertificate,
          credential.publicKeyOpenssh,
          credential.fingerprintSha256,
          credential.updatedAt,
        ],
        [
          'c',
          'certificate',
          kind,
          'ops',
          true,
          true,
          'ssh-ed25519 public',
          'SHA256:key',
          1700000000,
        ],
      );
    }
    final known = KeyMapper.knownHostToDomain(
      KnownHostDto(
        id: 'k',
        hostname: 'host',
        port: 2222,
        keyAlgorithm: 'ssh-ed25519',
        fingerprintSha256: 'SHA256:trust',
        publicKeyB64: 'public',
        trustedAt: 1700000001,
      ),
    );
    expect(
      [
        known.id,
        known.hostname,
        known.port,
        known.keyAlgorithm,
        known.fingerprintSha256,
        known.publicKeyB64,
        known.trustedAt,
      ],
      ['k', 'host', 2222, 'ssh-ed25519', 'SHA256:trust', 'public', 1700000001],
    );
  });
  test('credential import preserves secret whitespace and optional certificate fields', () {
    final dto = KeyMapper.credentialInputToDto(
      const CredentialInput(
        id: 'c',
        label: 'import',
        kind: CredentialKind.certificate,
        username: 'ops',
        password: ' password ',
        privateKeyPem: 'PEM\n',
        passphrase: ' phrase ',
        certificateOpenssh: 'certificate',
      ),
    );
    expect(
      [
        dto.id,
        dto.label,
        dto.kind,
        dto.username,
        dto.password,
        dto.privateKeyPem,
        dto.passphrase,
        dto.certificateOpenssh,
      ],
      [
        'c',
        'import',
        CredentialKindDto.certificate,
        'ops',
        ' password ',
        'PEM\n',
        ' phrase ',
        'certificate',
      ],
    );
  });

  test(
    'HostMapper and GroupMapper preserve all 21 desktop sync fields losslessly',
    () {
      const originalHost = HostEntity(
        id: 'host-desktop-1',
        label: 'Prod Bastion EU',
        hostname: 'bastion.eu.example.com',
        port: 2222,
        username: 'devops',
        groupId: 'grp-eu',
        tags: <String>['prod', 'eu-central', 'bastion'],
        credentialId: 'cred-ed25519',
        jumpHostId: 'host-edge-0',
        terminalTheme: 'solarized-dark',
        keepaliveSecs: 45,
        inheritKeepalive: false,
        logHighlights: <String>['ERROR', 'WARN', 'OOM'],
        startupCommand: 'tmux attach -t main || tmux new -s main',
        notes: 'Primary jump host with custom desktop highlights',
        authMode: HostAuthMode.keyboardInteractive,
        forwardAgent: true,
        proxyUrl: 'socks5://127.0.0.1:1080',
        favorite: true,
        lastConnectedAt: 1700000100,
        updatedAt: 1700000200,
      );

      final dto = HostMapper.toDto(originalHost);
      final roundTripped = HostMapper.toDomain(dto);

      expect(roundTripped.id, originalHost.id);
      expect(roundTripped.label, originalHost.label);
      expect(roundTripped.hostname, originalHost.hostname);
      expect(roundTripped.port, originalHost.port);
      expect(roundTripped.username, originalHost.username);
      expect(roundTripped.groupId, originalHost.groupId);
      expect(roundTripped.tags, originalHost.tags);
      expect(roundTripped.credentialId, originalHost.credentialId);
      expect(roundTripped.jumpHostId, originalHost.jumpHostId);
      expect(roundTripped.terminalTheme, originalHost.terminalTheme);
      expect(roundTripped.keepaliveSecs, originalHost.keepaliveSecs);
      expect(roundTripped.inheritKeepalive, originalHost.inheritKeepalive);
      expect(roundTripped.logHighlights, originalHost.logHighlights);
      expect(roundTripped.startupCommand, originalHost.startupCommand);
      expect(roundTripped.notes, originalHost.notes);
      expect(roundTripped.authMode, originalHost.authMode);
      expect(roundTripped.forwardAgent, originalHost.forwardAgent);
      expect(roundTripped.proxyUrl, originalHost.proxyUrl);
      expect(roundTripped.favorite, originalHost.favorite);
      expect(roundTripped.lastConnectedAt, originalHost.lastConnectedAt);
      expect(roundTripped.updatedAt, originalHost.updatedAt);

      const originalGroup = GroupEntity(
        id: 'grp-eu',
        name: 'Europe Production',
        parentId: 'grp-root',
        color: '#38bdf8',
        defaultUsername: 'ubuntu',
        defaultCredentialId: 'cred-ed25519',
        defaults: GroupDefaultsEntity(
          jumpHostId: 'host-edge-0',
          proxyUrl: 'http://proxy.internal:3128',
          terminalTheme: 'obsidian',
          keepaliveSecs: 60,
          logHighlights: <String>['PANIC'],
        ),
        updatedAt: 1700000300,
      );

      final groupRoundTrip = HostMapper.groupToDomain(
        HostMapper.groupToDto(originalGroup),
      );
      expect(groupRoundTrip.id, originalGroup.id);
      expect(groupRoundTrip.defaultUsername, originalGroup.defaultUsername);
      expect(
        groupRoundTrip.defaultCredentialId,
        originalGroup.defaultCredentialId,
      );
      expect(groupRoundTrip.updatedAt, originalGroup.updatedAt);
      expect(groupRoundTrip.name, originalGroup.name);
      expect(groupRoundTrip.parentId, originalGroup.parentId);
      expect(groupRoundTrip.color, originalGroup.color);
      expect(
        groupRoundTrip.defaults.jumpHostId,
        originalGroup.defaults.jumpHostId,
      );
      expect(groupRoundTrip.defaults.proxyUrl, originalGroup.defaults.proxyUrl);
      expect(
        groupRoundTrip.defaults.terminalTheme,
        originalGroup.defaults.terminalTheme,
      );
      expect(
        groupRoundTrip.defaults.keepaliveSecs,
        originalGroup.defaults.keepaliveSecs,
      );
      expect(
        groupRoundTrip.defaults.logHighlights,
        originalGroup.defaults.logHighlights,
      );
    },
  );

  test('SnippetMapper and TunnelMapper round-trip without field loss', () {
    const snippet = CommandSnippetEntity(
      id: 'snip-1',
      group: 'K8s',
      command: 'kubectl get nodes -o wide',
      label: 'Cluster Nodes',
      hostId: 'host-1',
      pinned: true,
      useCount: 12,
      lastUsedAt: 1700000050,
      updatedAt: 1700000090,
    );
    final mappedSnippet = SnippetMapper.toDomain(SnippetMapper.toDto(snippet));
    expect(mappedSnippet.id, snippet.id);
    expect(mappedSnippet.group, snippet.group);
    expect(mappedSnippet.label, snippet.label);
    expect(mappedSnippet.hostId, snippet.hostId);
    expect(mappedSnippet.lastUsedAt, snippet.lastUsedAt);
    expect(mappedSnippet.updatedAt, snippet.updatedAt);
    expect(mappedSnippet.command, snippet.command);
    expect(mappedSnippet.pinned, isTrue);
    expect(mappedSnippet.useCount, 12);

    const rule = PortForwardEntity(
      id: 'pf-1',
      label: 'Postgres Tunnel',
      hostId: 'host-1',
      kind: PortForwardKind.local,
      bindAddress: '127.0.0.1',
      bindPort: 15432,
      targetHost: '10.0.4.20',
      targetPort: 5432,
      autoStart: true,
      updatedAt: 1700000100,
    );
    final mappedRule = TunnelMapper.portForwardToDomain(
      TunnelMapper.portForwardToDto(rule),
    );
    expect(mappedRule.id, rule.id);
    expect(mappedRule.label, rule.label);
    expect(mappedRule.hostId, rule.hostId);
    expect(mappedRule.kind, rule.kind);
    expect(mappedRule.bindAddress, rule.bindAddress);
    expect(mappedRule.targetPort, rule.targetPort);
    expect(mappedRule.updatedAt, rule.updatedAt);
    expect(mappedRule.bindPort, 15432);
    expect(mappedRule.targetHost, '10.0.4.20');
    expect(mappedRule.autoStart, isTrue);
  });
}
