import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/error/app_failure.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/sftp/domain/entities/sftp_entities.dart';
import 'package:sterm_mobile/features/terminal/domain/entities/terminal_entities.dart';

class SftpBrowserState {
  const SftpBrowserState({
    this.handle,
    this.connecting = false,
    this.loadingRemote = false,
    this.loadingLocal = false,
    this.remotePath = '.',
    this.localPath = '.',
    this.remoteEntries = const <FileEntryEntity>[],
    this.localEntries = const <FileEntryEntity>[],
    this.transfers = const <TransferProgressEntity>[],
    this.error,
  });

  final SftpHandleEntity? handle;
  final bool connecting;
  final bool loadingRemote;
  final bool loadingLocal;
  final String remotePath;
  final String localPath;
  final List<FileEntryEntity> remoteEntries;
  final List<FileEntryEntity> localEntries;
  final List<TransferProgressEntity> transfers;
  final String? error;

  SftpBrowserState copyWith({
    Object? handle = _sentinel,
    bool? connecting,
    bool? loadingRemote,
    bool? loadingLocal,
    String? remotePath,
    String? localPath,
    List<FileEntryEntity>? remoteEntries,
    List<FileEntryEntity>? localEntries,
    List<TransferProgressEntity>? transfers,
    Object? error = _sentinel,
  }) {
    return SftpBrowserState(
      handle: identical(handle, _sentinel)
          ? this.handle
          : handle as SftpHandleEntity?,
      connecting: connecting ?? this.connecting,
      loadingRemote: loadingRemote ?? this.loadingRemote,
      loadingLocal: loadingLocal ?? this.loadingLocal,
      remotePath: remotePath ?? this.remotePath,
      localPath: localPath ?? this.localPath,
      remoteEntries: remoteEntries ?? this.remoteEntries,
      localEntries: localEntries ?? this.localEntries,
      transfers: transfers ?? this.transfers,
      error: identical(error, _sentinel) ? this.error : error as String?,
    );
  }
}

const Object _sentinel = Object();

final sftpControllerProvider =
    NotifierProvider<SftpController, SftpBrowserState>(SftpController.new);

class SftpController extends Notifier<SftpBrowserState> {
  int _connectionRevision = 0;
  int _remoteRevision = 0;
  int _localRevision = 0;
  final List<StreamSubscription<TransferProgressEntity>> _transferSubs =
      <StreamSubscription<TransferProgressEntity>>[];

  Future<void> _syncKeepAlive() async {
    final res = await ref.read(getActiveKeepAliveCountsProvider)();
    if (res is Success<ActiveKeepAliveCountsEntity>) {
      await ref
          .read(backgroundKeepAliveServiceProvider)
          .syncActiveCounts(
            activeTerminals: res.value.activeTerminals,
            activeSftp: res.value.activeSftp,
            activeTunnels: res.value.activeTunnels,
          );
    }
  }

  @override
  SftpBrowserState build() {
    ref.onDispose(() {
      for (final sub in _transferSubs) {
        sub.cancel();
      }
      _transferSubs.clear();
    });
    return const SftpBrowserState();
  }

  Future<void> connectHost(String hostId) async {
    final revision = ++_connectionRevision;
    ++_remoteRevision;
    ++_localRevision;
    final previous = state.handle;
    final close = ref.read(closeSftpHandleProvider);
    final open = ref.read(openSftpForHostProvider);
    state = const SftpBrowserState(connecting: true);
    if (previous != null) await close(previous.sftpId);
    if (!ref.mounted || revision != _connectionRevision) return;
    final res = await open(hostId);
    if (!ref.mounted || revision != _connectionRevision) {
      if (res is Success<SftpHandleEntity>) await close(res.value.sftpId);
      if (ref.mounted) await _syncKeepAlive();
      return;
    }
    if (res is Failure<SftpHandleEntity>) {
      state = state.copyWith(connecting: false, error: res.failure.message);
      await _syncKeepAlive();
      return;
    }
    final handle = (res as Success<SftpHandleEntity>).value;
    state = state.copyWith(
      connecting: false,
      handle: handle,
      remotePath: handle.remoteCwd,
      localPath: handle.localCwd,
    );
    await _syncKeepAlive();
    await Future.wait(<Future<void>>[
      loadRemoteDirectory(handle.remoteCwd),
      loadLocalDirectory(handle.localCwd),
    ]);
  }

  Future<void> disconnect() async {
    ++_connectionRevision;
    ++_remoteRevision;
    ++_localRevision;
    final sftpId = state.handle?.sftpId;
    state = const SftpBrowserState();
    if (sftpId != null) {
      await ref.read(closeSftpHandleProvider)(sftpId);
    }
    if (ref.mounted) await _syncKeepAlive();
  }

  Future<void> loadRemoteDirectory(String path) async {
    final sftpId = state.handle?.sftpId;
    if (sftpId == null) return;
    final revision = ++_remoteRevision;
    state = state.copyWith(loadingRemote: true, error: null);
    final res = await ref.read(listRemoteDirectoryProvider)(
      sftpId: sftpId,
      path: path,
    );
    if (!ref.mounted || revision != _remoteRevision) return;
    if (res is Success<DirectoryListingEntity>) {
      state = state.copyWith(
        loadingRemote: false,
        remotePath: res.value.resolvedPath,
        remoteEntries: res.value.entries,
      );
    } else if (res is Failure<DirectoryListingEntity>) {
      state = state.copyWith(loadingRemote: false, error: res.failure.message);
      ref
          .read(appToastServiceProvider)
          .error(
            'Could not open remote directory',
            description: res.failure.message,
          );
    }
  }

  Future<void> loadLocalDirectory(String path) async {
    final revision = ++_localRevision;
    state = state.copyWith(loadingLocal: true);
    final res = await ref.read(listLocalDirectoryProvider)(path);
    if (!ref.mounted || revision != _localRevision) return;
    if (res is Success<DirectoryListingEntity>) {
      state = state.copyWith(
        loadingLocal: false,
        localPath: res.value.resolvedPath,
        localEntries: res.value.entries,
      );
    } else if (res is Failure<DirectoryListingEntity>) {
      state = state.copyWith(loadingLocal: false);
      ref
          .read(appToastServiceProvider)
          .error(
            'Could not open local directory',
            description: res.failure.message,
          );
    }
  }

  void startDownload(FileEntryEntity entry) {
    final sftpId = state.handle?.sftpId;
    if (sftpId == null) return;
    final destLocal = '${state.localPath}/${entry.name}';
    final stream = ref.read(downloadRemoteFileProvider)(
      sftpId: sftpId,
      remotePath: entry.path,
      localPath: destLocal,
    );
    _listenTransfer(stream, refreshLocalOnComplete: true);
  }

  void startUpload(String localFilePath, String fileName) {
    final sftpId = state.handle?.sftpId;
    if (sftpId == null) return;
    final base = state.remotePath.endsWith('/')
        ? state.remotePath.substring(0, state.remotePath.length - 1)
        : state.remotePath;
    final destRemote = '$base/$fileName';
    final stream = ref.read(uploadLocalFileProvider)(
      sftpId: sftpId,
      localPath: localFilePath,
      remotePath: destRemote,
    );
    _listenTransfer(stream, refreshRemoteOnComplete: true);
  }

  void _listenTransfer(
    Stream<TransferProgressEntity> stream, {
    bool refreshRemoteOnComplete = false,
    bool refreshLocalOnComplete = false,
  }) {
    final revision = _connectionRevision;
    late final StreamSubscription<TransferProgressEntity> sub;
    sub = stream.listen(
      (progress) {
        if (!ref.mounted || revision != _connectionRevision) return;
        final list = List<TransferProgressEntity>.of(state.transfers);
        final idx = list.indexWhere(
          (t) => t.transferId.isNotEmpty && t.transferId == progress.transferId,
        );
        if (idx >= 0) {
          list[idx] = progress;
        } else {
          list.insert(0, progress);
        }
        state = state.copyWith(transfers: list);

        if (progress.status == TransferStatus.completed) {
          ref
              .read(appToastServiceProvider)
              .success('Transfer complete', description: progress.fileName);
          if (refreshRemoteOnComplete) {
            loadRemoteDirectory(state.remotePath);
          }
          if (refreshLocalOnComplete) {
            loadLocalDirectory(state.localPath);
          }
        } else if (progress.status == TransferStatus.cancelled) {
          ref
              .read(appToastServiceProvider)
              .info('Transfer cancelled', description: progress.fileName);
        } else if (progress.status == TransferStatus.failed) {
          ref
              .read(appToastServiceProvider)
              .error(
                'Transfer failed',
                description: progress.error ?? progress.fileName,
              );
        }
      },
      onError: (Object error) {
        if (!ref.mounted || revision != _connectionRevision) return;
        state = state.copyWith(error: error.toString());
        ref
            .read(appToastServiceProvider)
            .error('Transfer failed', description: error.toString());
      },
      onDone: () {
        _transferSubs.remove(sub);
      },
    );
    _transferSubs.add(sub);
  }

  Future<void> cancelTransfer(String transferId) async {
    if (transferId.isEmpty) return;
    final res = await ref.read(cancelSftpTransferProvider)(transferId);
    if (ref.mounted && res is Failure<bool>) {
      ref
          .read(appToastServiceProvider)
          .error('Could not cancel transfer', description: res.failure.message);
    }
  }

  Future<Result<String>> readText(String remotePath) async {
    final sftpId = state.handle?.sftpId;
    if (sftpId == null) {
      return const Failure<String>(
        SftpTransferFailure('No active SFTP session.'),
      );
    }
    return ref.read(readRemoteTextFileProvider)(
      sftpId: sftpId,
      remotePath: remotePath,
    );
  }

  Future<Result<void>> writeText(String remotePath, String content) async {
    final sftpId = state.handle?.sftpId;
    if (sftpId == null) {
      return const Failure<void>(
        SftpTransferFailure('No active SFTP session.'),
      );
    }
    final res = await ref.read(writeRemoteTextFileProvider)(
      sftpId: sftpId,
      remotePath: remotePath,
      content: content,
    );
    if (res is Success<void>) {
      await loadRemoteDirectory(state.remotePath);
    }
    return res;
  }

  Future<void> mkdir(String folderName) async {
    final sftpId = state.handle?.sftpId;
    if (sftpId == null || folderName.trim().isEmpty) return;
    final base = state.remotePath.endsWith('/')
        ? state.remotePath.substring(0, state.remotePath.length - 1)
        : state.remotePath;
    final res = await ref.read(createRemoteDirectoryProvider)(
      sftpId: sftpId,
      remotePath: '$base/${folderName.trim()}',
    );
    if (!ref.mounted || state.handle?.sftpId != sftpId) return;
    if (res is Success<void>) {
      await loadRemoteDirectory(state.remotePath);
    } else if (res is Failure<void>) {
      ref
          .read(appToastServiceProvider)
          .error(
            'Could not create directory',
            description: res.failure.message,
          );
    }
  }

  Future<void> renameEntry(FileEntryEntity entry, String newName) async {
    final sftpId = state.handle?.sftpId;
    if (sftpId == null || newName.trim().isEmpty) return;
    if (newName == '.' ||
        newName == '..' ||
        newName.contains('/') ||
        newName.contains('\\')) {
      ref
          .read(appToastServiceProvider)
          .error('Enter a file name without path separators');
      return;
    }
    final parent = entry.path.contains('/')
        ? entry.path.substring(0, entry.path.lastIndexOf('/'))
        : '.';
    final dest = '${parent.isEmpty ? "" : parent}/${newName.trim()}';
    final res = await ref.read(renameRemotePathProvider)(
      sftpId: sftpId,
      oldPath: entry.path,
      newPath: dest,
    );
    if (res is Success<void>) {
      await loadRemoteDirectory(state.remotePath);
    } else if (res is Failure<void>) {
      ref
          .read(appToastServiceProvider)
          .error('Rename failed', description: res.failure.message);
    }
  }

  Future<void> deleteEntry(FileEntryEntity entry) async {
    final sftpId = state.handle?.sftpId;
    if (sftpId == null) return;
    final res = await ref.read(deleteRemotePathProvider)(
      sftpId: sftpId,
      remotePath: entry.path,
      isDir: entry.isDir,
    );
    if (res is Success<void>) {
      await loadRemoteDirectory(state.remotePath);
    } else if (res is Failure<void>) {
      ref
          .read(appToastServiceProvider)
          .error('Delete failed', description: res.failure.message);
    }
  }

  Future<void> chmodEntry(FileEntryEntity entry, int mode) async {
    final sftpId = state.handle?.sftpId;
    if (sftpId == null) return;
    final res = await ref.read(changeRemotePermissionsProvider)(
      sftpId: sftpId,
      remotePath: entry.path,
      mode: mode,
    );
    if (!ref.mounted || state.handle?.sftpId != sftpId) return;
    if (res is Success<void>) {
      await loadRemoteDirectory(state.remotePath);
      if (ref.mounted) {
        ref.read(appToastServiceProvider).success('Permissions updated');
      }
    } else if (res is Failure<void>) {
      ref
          .read(appToastServiceProvider)
          .error(
            'Could not change permissions',
            description: res.failure.message,
          );
    }
  }
}
