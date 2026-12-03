import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/keys/domain/entities/key_entities.dart';

abstract interface class KeysRepository {
  Future<Result<CredentialEntity>> upsertCredential(CredentialInput input);
  Future<Result<void>> deleteCredential(String credentialId);
  Future<Result<GeneratedKeypairEntity>> generateEd25519Keypair({
    required String comment,
    String? passphrase,
  });
  Future<Result<(String publicKeyOpenssh, String fingerprintSha256)>>
  inspectPrivateKey({required String privateKeyPem, String? passphrase});
  Future<Result<List<KnownHostEntity>>> listKnownHosts();
  Future<Result<void>> deleteKnownHost(String knownHostId);
}
