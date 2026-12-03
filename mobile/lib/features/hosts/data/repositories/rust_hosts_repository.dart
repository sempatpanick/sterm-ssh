import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/platform/rust_error_mapper.dart';
import 'package:sterm_mobile/features/hosts/data/mappers/host_mapper.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/hosts/domain/repositories/hosts_repository.dart';
import 'package:sterm_mobile/src/rust/api/ssh.dart' as ssh_api;
import 'package:sterm_mobile/src/rust/api/vault.dart' as vault_api;

class RustHostsRepository implements HostsRepository {
  const RustHostsRepository();

  @override
  Future<Result<HostEntity>> upsertHost(HostEntity host) =>
      guardRustCall(() async {
        final saved = await vault_api.upsertHost(host: HostMapper.toDto(host));
        return HostMapper.toDomain(saved);
      });

  @override
  Future<Result<void>> deleteHost(String hostId) =>
      guardRustCall(() => vault_api.deleteHost(hostId: hostId));

  @override
  Future<Result<GroupEntity>> upsertGroup(GroupEntity group) =>
      guardRustCall(() async {
        final saved = await vault_api.upsertGroup(
          group: HostMapper.groupToDto(group),
        );
        return HostMapper.groupToDomain(saved);
      });

  @override
  Future<Result<void>> deleteGroup(String groupId) =>
      guardRustCall(() => vault_api.deleteGroup(groupId: groupId));

  @override
  Future<Result<int?>> probeLatency({
    required String hostname,
    required int port,
    int timeoutMs = 2500,
  }) => guardRustCall(() async {
    final ms = await ssh_api.probeHostLatency(
      hostname: hostname,
      port: port,
      timeoutMs: BigInt.from(timeoutMs),
    );
    return ms?.toInt();
  });
}
