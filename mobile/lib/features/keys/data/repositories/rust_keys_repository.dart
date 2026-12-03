import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/platform/rust_error_mapper.dart';
import 'package:sterm_mobile/features/keys/data/mappers/key_mapper.dart';
import 'package:sterm_mobile/features/keys/domain/entities/key_entities.dart';
import 'package:sterm_mobile/features/keys/domain/repositories/keys_repository.dart';
import 'package:sterm_mobile/src/rust/api/vault.dart' as vault_api;

class RustKeysRepository implements KeysRepository {
  const RustKeysRepository();

  @override
  Future<Result<CredentialEntity>> upsertCredential(CredentialInput input) =>
      guardRustCall(() async {
        final dto = await vault_api.upsertCredential(
          credential: KeyMapper.credentialInputToDto(input),
        );
        return KeyMapper.credentialToDomain(dto);
      });

  @override
  Future<Result<void>> deleteCredential(String credentialId) => guardRustCall(
    () => vault_api.deleteCredential(credentialId: credentialId),
  );

  @override
  Future<Result<GeneratedKeypairEntity>> generateEd25519Keypair({
    required String comment,
    String? passphrase,
  }) => guardRustCall(() async {
    final dto = await vault_api.generateSshKey(
      comment: comment,
      passphrase: passphrase,
    );
    return KeyMapper.generatedKeypairToDomain(dto);
  });

  @override
  Future<Result<(String, String)>> inspectPrivateKey({
    required String privateKeyPem,
    String? passphrase,
  }) => guardRustCall(
    () => vault_api.inspectSshPrivateKey(
      privateKeyPem: privateKeyPem,
      passphrase: passphrase,
    ),
  );

  @override
  Future<Result<List<KnownHostEntity>>> listKnownHosts() =>
      guardRustCall(() async {
        final list = await vault_api.listKnownHosts();
        return list.map(KeyMapper.knownHostToDomain).toList(growable: false);
      });

  @override
  Future<Result<void>> deleteKnownHost(String knownHostId) =>
      guardRustCall(() => vault_api.deleteKnownHost(knownHostId: knownHostId));
}
