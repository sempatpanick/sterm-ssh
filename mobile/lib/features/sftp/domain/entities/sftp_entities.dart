class SftpHandleEntity {
  const SftpHandleEntity({
    required this.sftpId,
    required this.sessionId,
    required this.hostId,
    required this.hostLabel,
    required this.remoteCwd,
    required this.localCwd,
  });

  final String sftpId;
  final String sessionId;
  final String hostId;
  final String hostLabel;
  final String remoteCwd;
  final String localCwd;
}

class FileEntryEntity {
  const FileEntryEntity({
    required this.name,
    required this.path,
    required this.isDir,
    required this.isSymlink,
    required this.size,
    this.modifiedAt,
    this.permissions,
  });

  final String name;
  final String path;
  final bool isDir;
  final bool isSymlink;
  final int size;
  final int? modifiedAt;
  final int? permissions;
}

class DirectoryListingEntity {
  const DirectoryListingEntity({
    required this.resolvedPath,
    required this.entries,
  });

  final String resolvedPath;
  final List<FileEntryEntity> entries;
}

enum TransferDirection { upload, download }

enum TransferStatus { running, completed, cancelled, failed }

class TransferProgressEntity {
  const TransferProgressEntity({
    required this.transferId,
    required this.direction,
    required this.fileName,
    required this.localPath,
    required this.remotePath,
    required this.bytesTransferred,
    required this.totalBytes,
    required this.status,
    this.error,
  });

  final String transferId;
  final TransferDirection direction;
  final String fileName;
  final String localPath;
  final String remotePath;
  final int bytesTransferred;
  final int totalBytes;
  final TransferStatus status;
  final String? error;

  double get fraction =>
      totalBytes <= 0 ? 0 : (bytesTransferred / totalBytes).clamp(0.0, 1.0);
}
