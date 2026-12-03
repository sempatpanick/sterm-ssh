import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/keys/domain/entities/key_entities.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';

final keysActionsControllerProvider = Provider<KeysActionsController>(
  KeysActionsController.new,
);

class KeysActionsController {
  KeysActionsController(this._ref);
  final Ref _ref;

  Future<Result<CredentialEntity>> saveCredential(CredentialInput input) async {
    final res = await _ref.read(upsertCredentialProvider)(input);
    if (res is Success<CredentialEntity>) {
      await _ref.read(vaultSnapshotControllerProvider.notifier).reload();
      _ref
          .read(appToastServiceProvider)
          .success('Credential stored in vault', description: res.value.label);
    } else if (res is Failure<CredentialEntity>) {
      _ref
          .read(appToastServiceProvider)
          .error(
            'Could not store credential',
            description: res.failure.message,
          );
    }
    return res;
  }

  Future<Result<void>> deleteCredential(CredentialEntity item) async {
    final res = await _ref.read(deleteCredentialProvider)(item.id);
    if (res is Success<void>) {
      await _ref.read(vaultSnapshotControllerProvider.notifier).reload();
      _ref
          .read(appToastServiceProvider)
          .info('Credential removed', description: item.label);
    }
    return res;
  }

  Future<Result<GeneratedKeypairEntity>> generateKeypair({
    required String comment,
    String? passphrase,
  }) => _ref.read(generateSshKeypairProvider)(
    comment: comment,
    passphrase: passphrase,
  );

  Future<Result<(String, String)>> inspectKey({
    required String privateKeyPem,
    String? passphrase,
  }) => _ref.read(inspectPrivateKeyProvider)(
    privateKeyPem: privateKeyPem,
    passphrase: passphrase,
  );

  Future<Result<void>> deleteKnownHost(KnownHostEntity item) async {
    final res = await _ref.read(deleteKnownHostProvider)(item.id);
    if (res is Success<void>) {
      await _ref.read(vaultSnapshotControllerProvider.notifier).reload();
      _ref
          .read(appToastServiceProvider)
          .info('Trusted host key removed', description: item.hostEndpoint);
    }
    return res;
  }
}
