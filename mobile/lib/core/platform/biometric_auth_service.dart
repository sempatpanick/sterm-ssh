import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:sterm_mobile/core/error/app_failure.dart';
import 'package:sterm_mobile/core/error/result.dart';

abstract interface class BiometricAuthService {
  Future<bool> isBiometricAvailable();
  Future<Result<bool>> authenticate({required String reason});
}

class LocalBiometricAuthService implements BiometricAuthService {
  LocalBiometricAuthService([LocalAuthentication? auth])
    : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<bool> isBiometricAvailable() async {
    try {
      final canCheck = await _auth.canCheckBiometrics;
      final isSupported = await _auth.isDeviceSupported();
      if (!canCheck && !isSupported) {
        return false;
      }
      final enrolled = await _auth.getAvailableBiometrics();
      return enrolled.isNotEmpty || isSupported;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<Result<bool>> authenticate({required String reason}) async {
    try {
      final available = await isBiometricAvailable();
      if (!available) {
        return const Failure<bool>(BiometricUnavailableFailure());
      }
      final ok = await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
        sensitiveTransaction: true,
        persistAcrossBackgrounding: true,
      );
      if (!ok) {
        return const Failure<bool>(BiometricCancelledFailure());
      }
      return const Success<bool>(true);
    } on LocalAuthException catch (e) {
      if (e.code == LocalAuthExceptionCode.userCanceled ||
          e.code == LocalAuthExceptionCode.systemCanceled) {
        return const Failure<bool>(BiometricCancelledFailure());
      }
      return Failure<bool>(
        BiometricUnavailableFailure(e.description ?? e.code.name),
      );
    } on PlatformException catch (e) {
      return Failure<bool>(
        BiometricUnavailableFailure(
          e.message ?? 'Biometric verification failed.',
        ),
      );
    } on MissingPluginException {
      return const Failure<bool>(BiometricUnavailableFailure());
    }
  }
}
