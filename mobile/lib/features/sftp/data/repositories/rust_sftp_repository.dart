import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/platform/rust_error_mapper.dart';
import 'package:sterm_mobile/features/sftp/domain/entities/sftp_entities.dart';
import 'package:sterm_mobile/features/sftp/domain/repositories/sftp_repository.dart';
import 'package:sterm_mobile/src/rust/api/sftp.dart' as sftp_api;
import 'package:sterm_mobile/src/rust/types.dart';

class SftpMapper {
  const SftpMapper._();

  static SftpHandleEntity handleToDomain(SftpHandleDto dto) {
    return SftpHandleEntity(
      sftpId: dto.sftpId,
      sessionId: dto.sessionId,
      hostId: dto.hostId,
      hostLabel: dto.hostLabel,
      remoteCwd: dto.remoteCwd,
      localCwd: dto.localCwd,
    );
  }

  static FileEntryEntity entryToDomain(FileEntryDto dto) {
    return FileEntryEntity(
      name: dto.name,
      path: dto.path,
      isDir: dto.isDir,
      isSymlink: dto.isSymlink,
      size: dto.size.toInt(),
      modifiedAt: dto.modifiedAt?.toInt(),
      permissions: dto.permissions,
    );
  }

  static DirectoryListingEntity listingToDomain(DirectoryListingDto dto) {
    return DirectoryListingEntity(
      resolvedPath: dto.resolvedPath,
      entries: dto.entries.map(entryToDomain).toList(growable: false),
    );
  }

  static TransferProgressEntity progressToDomain(TransferProgressDto dto) {
    return TransferProgressEntity(
      transferId: dto.transferId,
      direction: switch (dto.direction) {
        TransferDirectionDto.upload => TransferDirection.upload,
        TransferDirectionDto.download => TransferDirection.download,
      },
      fileName: dto.fileName,
      localPath: dto.localPath,
      remotePath: dto.remotePath,
      bytesTransferred: dto.bytesTransferred.toInt(),
      totalBytes: dto.totalBytes.toInt(),
      status: switch (dto.status) {
        TransferStatusDto.running => TransferStatus.running,
        TransferStatusDto.completed => TransferStatus.completed,
        TransferStatusDto.cancelled => TransferStatus.cancelled,
        TransferStatusDto.failed => TransferStatus.failed,
      },
      error: dto.error,
    );
  }
}

class RustSftpRepository implements SftpRepository {
  const RustSftpRepository();

  @override
  Future<Result<SftpHandleEntity>> openForHost(String hostId) =>
      guardRustCall(() async {
        final dto = await sftp_api.openSftpForHost(hostId: hostId);
        return SftpMapper.handleToDomain(dto);
      });

  @override
  Future<Result<SftpHandleEntity>> openForSession(String sessionId) =>
      guardRustCall(() async {
        final dto = await sftp_api.openSftpForSession(sessionId: sessionId);
        return SftpMapper.handleToDomain(dto);
      });

  @override
  Future<Result<void>> close(String sftpId) =>
      guardRustCall(() => sftp_api.closeSftp(sftpId: sftpId));

  @override
  Future<Result<DirectoryListingEntity>> listRemoteDir({
    required String sftpId,
    required String path,
  }) => guardRustCall(() async {
    final dto = await sftp_api.listRemoteDir(sftpId: sftpId, path: path);
    return SftpMapper.listingToDomain(dto);
  });

  @override
  Future<Result<DirectoryListingEntity>> listLocalDir(String path) =>
      guardRustCall(() async {
        final dto = await sftp_api.listLocalDir(path: path);
        return SftpMapper.listingToDomain(dto);
      });

  @override
  Stream<TransferProgressEntity> downloadFile({
    required String sftpId,
    required String remotePath,
    required String localPath,
  }) {
    return sftp_api
        .downloadFile(
          sftpId: sftpId,
          remotePath: remotePath,
          localPath: localPath,
        )
        .map(SftpMapper.progressToDomain);
  }

  @override
  Stream<TransferProgressEntity> uploadFile({
    required String sftpId,
    required String localPath,
    required String remotePath,
  }) {
    return sftp_api
        .uploadFile(
          sftpId: sftpId,
          localPath: localPath,
          remotePath: remotePath,
        )
        .map(SftpMapper.progressToDomain);
  }

  @override
  Future<Result<bool>> cancelTransfer(String transferId) =>
      guardRustCall(() => sftp_api.cancelTransfer(transferId: transferId));

  @override
  Future<Result<String>> readRemoteText({
    required String sftpId,
    required String remotePath,
  }) => guardRustCall(
    () => sftp_api.readRemoteText(sftpId: sftpId, remotePath: remotePath),
  );

  @override
  Future<Result<void>> writeRemoteText({
    required String sftpId,
    required String remotePath,
    required String content,
  }) => guardRustCall(
    () => sftp_api.writeRemoteText(
      sftpId: sftpId,
      remotePath: remotePath,
      content: content,
    ),
  );

  @override
  Future<Result<void>> createRemoteDir({
    required String sftpId,
    required String remotePath,
  }) => guardRustCall(
    () => sftp_api.mkdir(sftpId: sftpId, remotePath: remotePath),
  );

  @override
  Future<Result<void>> renameRemoteEntry({
    required String sftpId,
    required String oldPath,
    required String newPath,
  }) => guardRustCall(
    () => sftp_api.rename(sftpId: sftpId, oldPath: oldPath, newPath: newPath),
  );

  @override
  Future<Result<void>> deleteRemoteEntry({
    required String sftpId,
    required String remotePath,
    required bool isDir,
  }) => guardRustCall(
    () => sftp_api.deleteEntry(
      sftpId: sftpId,
      remotePath: remotePath,
      isDir: isDir,
    ),
  );

  @override
  Future<Result<void>> chmodRemoteEntry({
    required String sftpId,
    required String remotePath,
    required int mode,
  }) => guardRustCall(
    () => sftp_api.chmod(sftpId: sftpId, remotePath: remotePath, mode: mode),
  );
}
