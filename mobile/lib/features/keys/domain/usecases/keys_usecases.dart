import 'package:sterm_mobile/core/error/app_failure.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/keys/domain/entities/key_entities.dart';
import 'package:sterm_mobile/features/keys/domain/repositories/keys_repository.dart';

class UpsertCredential {
  const UpsertCredential(this._repo);
  final KeysRepository _repo;

  Future<Result<CredentialEntity>> call(CredentialInput input) async {
    if (input.label.trim().isEmpty) {
      return const Failure<CredentialEntity>(
        UnexpectedFailure('Credential label is required.'),
      );
    }
    if (input.kind == CredentialKind.password &&
        (input.password == null || input.password!.isEmpty)) {
      return const Failure<CredentialEntity>(
        UnexpectedFailure('Password cannot be empty.'),
      );
    }
    if ((input.kind == CredentialKind.privateKey ||
            input.kind == CredentialKind.certificate) &&
        (input.privateKeyPem == null || input.privateKeyPem!.trim().isEmpty)) {
      return const Failure<CredentialEntity>(
        UnexpectedFailure('Private key PEM content is required.'),
      );
    }
    if (input.kind == CredentialKind.certificate &&
        (input.certificateOpenssh?.trim().isEmpty ?? true)) {
      return const Failure<CredentialEntity>(
        UnexpectedFailure('OpenSSH certificate is required.'),
      );
    }
    return _repo.upsertCredential(input);
  }
}

class DeleteCredential {
  const DeleteCredential(this._repo);
  final KeysRepository _repo;

  Future<Result<void>> call(String credentialId) =>
      _repo.deleteCredential(credentialId);
}

class GenerateSshKeypair {
  const GenerateSshKeypair(this._repo);
  final KeysRepository _repo;

  Future<Result<GeneratedKeypairEntity>> call({
    required String comment,
    String? passphrase,
  }) => _repo.generateEd25519Keypair(
    comment: comment.trim().isEmpty ? 'sterm-mobile' : comment.trim(),
    passphrase: passphrase != null && passphrase.isEmpty ? null : passphrase,
  );
}

class InspectPrivateKey {
  const InspectPrivateKey(this._repo);
  final KeysRepository _repo;

  Future<Result<(String, String)>> call({
    required String privateKeyPem,
    String? passphrase,
  }) => _repo.inspectPrivateKey(
    privateKeyPem: privateKeyPem,
    passphrase: passphrase != null && passphrase.isEmpty ? null : passphrase,
  );
}

class ListKnownHosts {
  const ListKnownHosts(this._repo);
  final KeysRepository _repo;

  Future<Result<List<KnownHostEntity>>> call() => _repo.listKnownHosts();
}

class DeleteKnownHost {
  const DeleteKnownHost(this._repo);
  final KeysRepository _repo;

  Future<Result<void>> call(String knownHostId) =>
      _repo.deleteKnownHost(knownHostId);
}
