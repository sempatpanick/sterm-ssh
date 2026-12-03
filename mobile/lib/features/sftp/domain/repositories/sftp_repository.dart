import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/sftp/domain/entities/sftp_entities.dart';

abstract interface class SftpRepository {
  Future<Result<SftpHandleEntity>> openForHost(String hostId);
  Future<Result<SftpHandleEntity>> openForSession(String sessionId);
  Future<Result<void>> close(String sftpId);
  Future<Result<DirectoryListingEntity>> listRemoteDir({
    required String sftpId,
    required String path,
  });
  Future<Result<DirectoryListingEntity>> listLocalDir(String path);
  Stream<TransferProgressEntity> downloadFile({
    required String sftpId,
    required String remotePath,
    required String localPath,
  });
  Stream<TransferProgressEntity> uploadFile({
    required String sftpId,
    required String localPath,
    required String remotePath,
  });
  Future<Result<bool>> cancelTransfer(String transferId);
  Future<Result<String>> readRemoteText({
    required String sftpId,
    required String remotePath,
  });
  Future<Result<void>> writeRemoteText({
    required String sftpId,
    required String remotePath,
    required String content,
  });
  Future<Result<void>> createRemoteDir({
    required String sftpId,
    required String remotePath,
  });
  Future<Result<void>> renameRemoteEntry({
    required String sftpId,
    required String oldPath,
    required String newPath,
  });
  Future<Result<void>> deleteRemoteEntry({
    required String sftpId,
    required String remotePath,
    required bool isDir,
  });
  Future<Result<void>> chmodRemoteEntry({
    required String sftpId,
    required String remotePath,
    required int mode,
  });
}

class OpenSftpForHost {
  const OpenSftpForHost(this._repo);
  final SftpRepository _repo;
  Future<Result<SftpHandleEntity>> call(String hostId) =>
      _repo.openForHost(hostId);
}

class OpenSftpForSession {
  const OpenSftpForSession(this._repo);
  final SftpRepository _repo;
  Future<Result<SftpHandleEntity>> call(String sessionId) =>
      _repo.openForSession(sessionId);
}

class CloseSftpHandle {
  const CloseSftpHandle(this._repo);
  final SftpRepository _repo;
  Future<Result<void>> call(String sftpId) => _repo.close(sftpId);
}

class ListRemoteDirectory {
  const ListRemoteDirectory(this._repo);
  final SftpRepository _repo;
  Future<Result<DirectoryListingEntity>> call({
    required String sftpId,
    required String path,
  }) => _repo.listRemoteDir(sftpId: sftpId, path: path);
}

class ListLocalDirectory {
  const ListLocalDirectory(this._repo);
  final SftpRepository _repo;
  Future<Result<DirectoryListingEntity>> call(String path) =>
      _repo.listLocalDir(path);
}

class DownloadRemoteFile {
  const DownloadRemoteFile(this._repo);
  final SftpRepository _repo;
  Stream<TransferProgressEntity> call({
    required String sftpId,
    required String remotePath,
    required String localPath,
  }) => _repo.downloadFile(
    sftpId: sftpId,
    remotePath: remotePath,
    localPath: localPath,
  );
}

class UploadLocalFile {
  const UploadLocalFile(this._repo);
  final SftpRepository _repo;
  Stream<TransferProgressEntity> call({
    required String sftpId,
    required String localPath,
    required String remotePath,
  }) => _repo.uploadFile(
    sftpId: sftpId,
    localPath: localPath,
    remotePath: remotePath,
  );
}

class CancelSftpTransfer {
  const CancelSftpTransfer(this._repo);
  final SftpRepository _repo;
  Future<Result<bool>> call(String transferId) =>
      _repo.cancelTransfer(transferId);
}

class ReadRemoteTextFile {
  const ReadRemoteTextFile(this._repo);
  final SftpRepository _repo;
  Future<Result<String>> call({
    required String sftpId,
    required String remotePath,
  }) => _repo.readRemoteText(sftpId: sftpId, remotePath: remotePath);
}

class WriteRemoteTextFile {
  const WriteRemoteTextFile(this._repo);
  final SftpRepository _repo;
  Future<Result<void>> call({
    required String sftpId,
    required String remotePath,
    required String content,
  }) => _repo.writeRemoteText(
    sftpId: sftpId,
    remotePath: remotePath,
    content: content,
  );
}

class CreateRemoteDirectory {
  const CreateRemoteDirectory(this._repo);
  final SftpRepository _repo;
  Future<Result<void>> call({
    required String sftpId,
    required String remotePath,
  }) => _repo.createRemoteDir(sftpId: sftpId, remotePath: remotePath);
}

class RenameRemotePath {
  const RenameRemotePath(this._repo);
  final SftpRepository _repo;
  Future<Result<void>> call({
    required String sftpId,
    required String oldPath,
    required String newPath,
  }) => _repo.renameRemoteEntry(
    sftpId: sftpId,
    oldPath: oldPath,
    newPath: newPath,
  );
}

class DeleteRemotePath {
  const DeleteRemotePath(this._repo);
  final SftpRepository _repo;
  Future<Result<void>> call({
    required String sftpId,
    required String remotePath,
    required bool isDir,
  }) => _repo.deleteRemoteEntry(
    sftpId: sftpId,
    remotePath: remotePath,
    isDir: isDir,
  );
}

class ChangeRemotePermissions {
  const ChangeRemotePermissions(this._repo);
  final SftpRepository _repo;
  Future<Result<void>> call({
    required String sftpId,
    required String remotePath,
    required int mode,
  }) => _repo.chmodRemoteEntry(
    sftpId: sftpId,
    remotePath: remotePath,
    mode: mode,
  );
}
