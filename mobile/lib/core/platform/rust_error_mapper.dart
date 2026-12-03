import 'package:sterm_mobile/core/error/app_failure.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/src/rust/error.dart';

/// Maps FFI exceptions into sealed domain `AppFailure` types strictly inside `data/` repositories.
AppFailure mapRustException(Object error) {
  if (error is AppFailure) {
    return error;
  }
  if (error is MobileErrorDto) {
    return switch (error.kind) {
      MobileErrorKind.runtimeNotInitialized => UnexpectedFailure(error.message),
      MobileErrorKind.vaultLocked => VaultLockedFailure(error.message),
      MobileErrorKind.vaultNotInitialized => VaultNotInitializedFailure(
        error.message,
      ),
      MobileErrorKind.vaultAlreadyInitialized => VaultAlreadyInitializedFailure(
        error.message,
      ),
      MobileErrorKind.invalidMasterPassword => InvalidMasterPasswordFailure(
        error.message,
      ),
      MobileErrorKind.notFound => NotFoundFailure(error.message),
      MobileErrorKind.invalidBackup => InvalidBackupFailure(error.message),
      MobileErrorKind.sshConnection => SshConnectionFailure(
        stage: error.stage ?? 'connect',
        endpoint: error.endpoint ?? 'destination',
        redactedReport: error.redactedReport ?? error.message,
        message: error.message,
      ),
      MobileErrorKind.sshAuth => SshAuthFailure(
        stage: error.stage ?? 'auth',
        endpoint: error.endpoint ?? 'destination',
        redactedReport: error.redactedReport ?? error.message,
        message: error.message,
      ),
      MobileErrorKind.hostKeyRejected => HostKeyRejectedFailure(
        endpoint: error.endpoint ?? 'destination',
        redactedReport: error.redactedReport ?? error.message,
        message: error.message,
      ),
      MobileErrorKind.sftpTransfer => SftpTransferFailure(error.message),
      MobileErrorKind.sftpCancelled => SftpCancelledFailure(error.message),
      MobileErrorKind.sftpFileTooLarge => SftpFileTooLargeFailure(
        error.message,
      ),
      MobileErrorKind.syncNetwork => SyncNetworkFailure(error.message),
      MobileErrorKind.syncAuth => SyncAuthFailure(error.message),
      MobileErrorKind.syncConflict => SyncConflictFailure(error.message),
      MobileErrorKind.crypto => CryptoFailure(error.message),
      MobileErrorKind.internal => UnexpectedFailure(error.message),
    };
  }
  return UnexpectedFailure(error.toString());
}

Future<Result<T>> guardRustCall<T>(Future<T> Function() action) async {
  try {
    final value = await action();
    return Success<T>(value);
  } catch (e) {
    return Failure<T>(mapRustException(e));
  }
}
