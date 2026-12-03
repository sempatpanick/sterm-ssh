import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';

class HostsFilterState {
  const HostsFilterState({
    this.searchQuery = '',
    this.selectedGroupId,
    this.favoritesOnly = false,
  });

  final String searchQuery;
  final String? selectedGroupId;
  final bool favoritesOnly;

  HostsFilterState copyWith({
    String? searchQuery,
    Object? selectedGroupId = _sentinel,
    bool? favoritesOnly,
  }) {
    return HostsFilterState(
      searchQuery: searchQuery ?? this.searchQuery,
      selectedGroupId: identical(selectedGroupId, _sentinel)
          ? this.selectedGroupId
          : selectedGroupId as String?,
      favoritesOnly: favoritesOnly ?? this.favoritesOnly,
    );
  }
}

const Object _sentinel = Object();

final hostsFilterControllerProvider =
    NotifierProvider<HostsFilterController, HostsFilterState>(
      HostsFilterController.new,
    );

class HostsFilterController extends Notifier<HostsFilterState> {
  @override
  HostsFilterState build() => const HostsFilterState();

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void setSelectedGroup(String? groupId) {
    state = state.copyWith(selectedGroupId: groupId);
  }

  void toggleFavoritesOnly() {
    state = state.copyWith(favoritesOnly: !state.favoritesOnly);
  }
}

final hostLatenciesControllerProvider =
    NotifierProvider<HostLatenciesController, Map<String, int?>>(
      HostLatenciesController.new,
    );

class HostLatenciesController extends Notifier<Map<String, int?>> {
  @override
  Map<String, int?> build() => const <String, int?>{};

  Future<int?> probe(HostEntity host) async {
    final res = await ref.read(probeHostLatencyProvider)(
      hostname: host.hostname,
      port: host.port,
    );
    final ms = res.valueOrNull;
    state = <String, int?>{...state, host.id: ms};
    return ms;
  }

  Future<void> probeAll(List<HostEntity> hosts) async {
    for (final host in hosts) {
      await probe(host);
    }
  }
}

final hostsActionsControllerProvider = Provider<HostsActionsController>(
  HostsActionsController.new,
);

class HostsActionsController {
  HostsActionsController(this._ref);
  final Ref _ref;

  Future<Result<HostEntity>> saveHost(HostEntity host) async {
    final res = await _ref.read(upsertHostProvider)(
      host,
      groups:
          _ref.read(vaultSnapshotControllerProvider).value?.groups ?? const [],
    );
    if (res is Success<HostEntity>) {
      await _ref.read(vaultSnapshotControllerProvider.notifier).reload();
      _ref
          .read(appToastServiceProvider)
          .success(
            'Host saved',
            description: '${res.value.label} (${res.value.endpointDisplay})',
          );
    } else if (res is Failure<HostEntity>) {
      _ref
          .read(appToastServiceProvider)
          .error('Could not save host', description: res.failure.message);
    }
    return res;
  }

  Future<Result<void>> deleteHost(HostEntity host) async {
    final res = await _ref.read(deleteHostProvider)(host.id);
    if (res is Success<void>) {
      await _ref.read(vaultSnapshotControllerProvider.notifier).reload();
      _ref
          .read(appToastServiceProvider)
          .info('Host deleted', description: host.label);
    } else if (res is Failure<void>) {
      _ref
          .read(appToastServiceProvider)
          .error('Could not delete host', description: res.failure.message);
    }
    return res;
  }

  Future<void> toggleFavorite(HostEntity host) async {
    final updated = host.copyWith(
      favorite: !host.favorite,
      updatedAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
    );
    await saveHost(updated);
  }

  Future<Result<GroupEntity>> saveGroup(GroupEntity group) async {
    final res = await _ref.read(upsertGroupProvider)(group);
    if (res is Success<GroupEntity>) {
      await _ref.read(vaultSnapshotControllerProvider.notifier).reload();
      _ref
          .read(appToastServiceProvider)
          .success('Group saved', description: res.value.name);
    }
    return res;
  }

  Future<Result<void>> deleteGroup(String groupId) async {
    final res = await _ref.read(deleteGroupProvider)(groupId);
    if (res is Success<void>) {
      await _ref.read(vaultSnapshotControllerProvider.notifier).reload();
    } else if (res is Failure<void>) {
      _ref
          .read(appToastServiceProvider)
          .error('Could not delete group', description: res.failure.message);
    }
    return res;
  }
}
