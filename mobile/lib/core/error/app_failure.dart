/// Typed domain failure hierarchy shared across all Clean Architecture features.
/// Contains zero Flutter, FFI, or plugin imports.
sealed class AppFailure {
  const AppFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

final class VaultLockedFailure extends AppFailure {
  const VaultLockedFailure([
    super.message = 'Vault is locked. Unlock it to continue.',
  ]);
}

final class VaultNotInitializedFailure extends AppFailure {
  const VaultNotInitializedFailure([
    super.message = 'Vault has not been initialized on this device yet.',
  ]);
}

final class VaultAlreadyInitializedFailure extends AppFailure {
  const VaultAlreadyInitializedFailure([
    super.message = 'A local vault already exists on this device.',
  ]);
}

final class InvalidMasterPasswordFailure extends AppFailure {
  const InvalidMasterPasswordFailure([
    super.message = 'Master password did not match the encrypted vault key.',
  ]);
}

final class SshConnectionFailure extends AppFailure {
  const SshConnectionFailure({
    required this.stage,
    required this.endpoint,
    required this.redactedReport,
    required String message,
  }) : super(message);

  final String stage;
  final String endpoint;
  final String redactedReport;
}

final class SshAuthFailure extends AppFailure {
  const SshAuthFailure({
    required this.stage,
    required this.endpoint,
    required this.redactedReport,
    required String message,
  }) : super(message);

  final String stage;
  final String endpoint;
  final String redactedReport;
}

final class HostKeyRejectedFailure extends AppFailure {
  const HostKeyRejectedFailure({
    required this.endpoint,
    required this.redactedReport,
    required String message,
  }) : super(message);

  final String endpoint;
  final String redactedReport;
}

final class SftpTransferFailure extends AppFailure {
  const SftpTransferFailure(super.message);
}

final class SftpCancelledFailure extends AppFailure {
  const SftpCancelledFailure([super.message = 'File transfer was cancelled.']);
}

final class SftpFileTooLargeFailure extends AppFailure {
  const SftpFileTooLargeFailure([
    super.message =
        'File exceeds the 5 MiB inline text editor limit. Download it instead.',
  ]);
}

final class SyncNetworkFailure extends AppFailure {
  const SyncNetworkFailure(super.message);
}

final class SyncAuthFailure extends AppFailure {
  const SyncAuthFailure(super.message);
}

final class SyncConflictFailure extends AppFailure {
  const SyncConflictFailure(super.message);
}

final class BiometricUnavailableFailure extends AppFailure {
  const BiometricUnavailableFailure([
    super.message =
        'Biometric authentication is not enrolled or supported on this device.',
  ]);
}

final class BiometricCancelledFailure extends AppFailure {
  const BiometricCancelledFailure([
    super.message = 'Biometric prompt was cancelled.',
  ]);
}

final class NotFoundFailure extends AppFailure {
  const NotFoundFailure(super.message);
}

final class InvalidBackupFailure extends AppFailure {
  const InvalidBackupFailure(super.message);
}

final class CryptoFailure extends AppFailure {
  const CryptoFailure(super.message);
}

final class UnexpectedFailure extends AppFailure {
  const UnexpectedFailure(super.message);
}
