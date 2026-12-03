import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';

abstract interface class HostsRepository {
  Future<Result<HostEntity>> upsertHost(HostEntity host);
  Future<Result<void>> deleteHost(String hostId);
  Future<Result<GroupEntity>> upsertGroup(GroupEntity group);
  Future<Result<void>> deleteGroup(String groupId);
  Future<Result<int?>> probeLatency({
    required String hostname,
    required int port,
    int timeoutMs = 2500,
  });
}
