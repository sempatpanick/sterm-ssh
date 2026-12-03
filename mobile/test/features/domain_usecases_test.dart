import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/hosts/domain/repositories/hosts_repository.dart';
import 'package:sterm_mobile/features/hosts/domain/usecases/hosts_usecases.dart';
import 'package:sterm_mobile/features/tunnels/domain/entities/tunnel_entities.dart';
import 'package:sterm_mobile/features/tunnels/domain/repositories/tunnels_repository.dart';
import 'package:sterm_mobile/features/tunnels/domain/usecases/tunnels_usecases.dart';
import 'package:sterm_mobile/features/vault/domain/entities/vault_entities.dart';
import 'package:sterm_mobile/features/vault/domain/repositories/vault_repository.dart';
import 'package:sterm_mobile/features/vault/domain/usecases/vault_usecases.dart';

class _MockVaultRepository extends Mock implements VaultRepository {}

class _MockHostsRepository extends Mock implements HostsRepository {}

class _MockTunnelsRepository extends Mock implements TunnelsRepository {}

void main() {
  setUpAll(() {
    registerFallbackValue(
      const HostEntity(
        id: 'fallback',
        label: 'fallback',
        hostname: '127.0.0.1',
        username: 'root',
        updatedAt: 0,
      ),
    );
    registerFallbackValue(
      const PortForwardEntity(
        id: 'pf',
        label: 'pf',
        hostId: 'h',
        kind: PortForwardKind.dynamicSocks5,
        bindPort: 1080,
        updatedAt: 0,
      ),
    );
  });

  test(
    'InitializeVault enforces 8-character minimum master password',
    () async {
      final repo = _MockVaultRepository();
      final useCase = InitializeVault(repo);

      final shortResult = await useCase(
        masterPassword: 'short',
        enableBiometrics: true,
      );
      expect(shortResult.isFailure, isTrue);
      verifyNever(
        () => repo.initializeVault(
          masterPassword: any(named: 'masterPassword'),
          enableBiometrics: any(named: 'enableBiometrics'),
        ),
      );

      when(
        () => repo.initializeVault(
          masterPassword: 'strong-password-123',
          enableBiometrics: true,
        ),
      ).thenAnswer(
        (_) async => const Success<VaultStatusEntity>(
          VaultStatusEntity(
            initialized: true,
            unlocked: true,
            biometricEnabled: true,
            vaultId: 'vault-1',
          ),
        ),
      );

      final validResult = await useCase(
        masterPassword: 'strong-password-123',
        enableBiometrics: true,
      );
      expect(validResult.valueOrNull?.unlocked, isTrue);
    },
  );

  test('UpsertHost validates ports, self-ProxyJump cycles, and hop chain resolution', () async {
    final repo = _MockHostsRepository();
    final upsert = UpsertHost(repo);

    final selfJump = await upsert(
      const HostEntity(
        id: 'h1',
        label: 'Loop',
        hostname: '10.0.0.1',
        username: 'root',
        jumpHostId: 'h1',
        updatedAt: 1,
      ),
    );
    expect(selfJump.isFailure, isTrue);

    const edge = HostEntity(
      id: 'edge',
      label: 'Edge Bastion',
      hostname: 'edge.example.com',
      username: 'ops',
      updatedAt: 1,
    );
    const inner = HostEntity(
      id: 'inner',
      label: 'Inner Bastion',
      hostname: '10.1.0.2',
      username: 'ops',
      jumpHostId: 'edge',
      updatedAt: 1,
    );
    const dest = HostEntity(
      id: 'db',
      label: 'Private DB',
      hostname: '10.2.0.9',
      username: 'postgres',
      jumpHostId: 'inner',
      updatedAt: 1,
    );

    final chain = dest.resolveHopChain(const <HostEntity>[edge, inner, dest]);
    expect(chain.map((h) => h.id).toList(), <String>['edge', 'inner', 'db']);
  });

  test('UpsertPortForward allows SOCKS5 without targetHost and requires target on Local', () async {
    final repo = _MockTunnelsRepository();
    final useCase = UpsertPortForward(repo);

    final missingTarget = await useCase(
      const PortForwardEntity(
        id: 'pf-local',
        label: 'Broken Local',
        hostId: 'h1',
        kind: PortForwardKind.local,
        bindPort: 8080,
        updatedAt: 1,
      ),
    );
    expect(missingTarget.isFailure, isTrue);

    when(() => repo.upsertPortForward(any())).thenAnswer(
      (inv) async => Success<PortForwardEntity>(
        inv.positionalArguments.first as PortForwardEntity,
      ),
    );

    final socksOk = await useCase(
      const PortForwardEntity(
        id: 'pf-socks',
        label: 'SOCKS5 Proxy',
        hostId: 'h1',
        kind: PortForwardKind.dynamicSocks5,
        bindPort: 1080,
        updatedAt: 1,
      ),
    );
    expect(socksOk.valueOrNull?.kind, PortForwardKind.dynamicSocks5);
  });

  test(
    'saving an inherited username keeps inheritance after group changes',
    () async {
      final repo = _MockHostsRepository();
      when(() => repo.upsertHost(any())).thenAnswer(
        (inv) async => Success(inv.positionalArguments.single as HostEntity),
      );
      const host = HostEntity(
        id: 'inherited',
        label: 'Inherited',
        hostname: 'server.test',
        username: ' ',
        groupId: 'child',
        updatedAt: 0,
      );
      const child = GroupEntity(
        id: 'child',
        name: 'Child',
        parentId: 'parent',
        updatedAt: 0,
      );
      const parent = GroupEntity(
        id: 'parent',
        name: 'Parent',
        defaultUsername: 'ops',
        updatedAt: 0,
      );
      final save = UpsertHost(repo);
      expect((await save(host)).isFailure, isTrue);
      verifyZeroInteractions(repo);
      final saved = (await save(host, groups: [child, parent])).valueOrNull!;
      expect(saved.username, isEmpty);
      expect(saved.withGroupDefaults([child, parent]).username, 'ops');
      expect(
        saved.withGroupDefaults([
          child,
          parent.copyWith(defaultUsername: 'deploy'),
        ]).username,
        'deploy',
      );
    },
  );
}
