import 'package:sterm_mobile/core/error/app_failure.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/hosts/domain/repositories/hosts_repository.dart';

class UpsertHost {
  const UpsertHost(this._repo);
  final HostsRepository _repo;

  Future<Result<HostEntity>> call(
    HostEntity host, {
    List<GroupEntity> groups = const [],
  }) async {
    final hostname = host.hostname.trim();
    final username = host.username.trim();
    if (hostname.isEmpty) {
      return const Failure<HostEntity>(
        UnexpectedFailure('Hostname or IP address is required.'),
      );
    }
    if (host
        .copyWith(username: username)
        .withGroupDefaults(groups)
        .username
        .trim()
        .isEmpty) {
      return const Failure<HostEntity>(
        UnexpectedFailure('SSH username is required.'),
      );
    }
    if (host.port < 1 || host.port > 65535) {
      return const Failure<HostEntity>(
        UnexpectedFailure('SSH port must be between 1 and 65535.'),
      );
    }
    if (host.jumpHostId != null && host.jumpHostId == host.id) {
      return const Failure<HostEntity>(
        UnexpectedFailure('A host cannot use itself as a ProxyJump bastion.'),
      );
    }
    return _repo.upsertHost(
      host.copyWith(
        label: host.label.trim().isEmpty ? hostname : host.label.trim(),
        hostname: hostname,
        username: username,
      ),
    );
  }
}

class DeleteHost {
  const DeleteHost(this._repo);
  final HostsRepository _repo;

  Future<Result<void>> call(String hostId) => _repo.deleteHost(hostId);
}

class UpsertGroup {
  const UpsertGroup(this._repo);
  final HostsRepository _repo;

  Future<Result<GroupEntity>> call(GroupEntity group) async {
    if (group.name.trim().isEmpty) {
      return const Failure<GroupEntity>(
        UnexpectedFailure('Group name cannot be empty.'),
      );
    }
    return _repo.upsertGroup(group.copyWith(name: group.name.trim()));
  }
}

class DeleteGroup {
  const DeleteGroup(this._repo);
  final HostsRepository _repo;

  Future<Result<void>> call(String groupId) => _repo.deleteGroup(groupId);
}

class ProbeHostLatency {
  const ProbeHostLatency(this._repo);
  final HostsRepository _repo;

  Future<Result<int?>> call({
    required String hostname,
    required int port,
    int timeoutMs = 2500,
  }) =>
      _repo.probeLatency(hostname: hostname, port: port, timeoutMs: timeoutMs);
}
