import 'package:sterm_mobile/features/keys/domain/entities/key_entities.dart';
import 'package:sterm_mobile/src/rust/types.dart';

class KeyMapper {
  const KeyMapper._();

  static CredentialKind kindToDomain(CredentialKindDto dto) => switch (dto) {
    CredentialKindDto.password => CredentialKind.password,
    CredentialKindDto.privateKey => CredentialKind.privateKey,
    CredentialKindDto.certificate => CredentialKind.certificate,
    CredentialKindDto.sshAgent => CredentialKind.sshAgent,
    CredentialKindDto.keyboardInteractive => CredentialKind.keyboardInteractive,
  };

  static CredentialKindDto kindToDto(CredentialKind kind) => switch (kind) {
    CredentialKind.password => CredentialKindDto.password,
    CredentialKind.privateKey => CredentialKindDto.privateKey,
    CredentialKind.certificate => CredentialKindDto.certificate,
    CredentialKind.sshAgent => CredentialKindDto.sshAgent,
    CredentialKind.keyboardInteractive => CredentialKindDto.keyboardInteractive,
  };

  static CredentialEntity credentialToDomain(CredentialSummaryDto dto) {
    return CredentialEntity(
      id: dto.id,
      label: dto.label,
      kind: kindToDomain(dto.kind),
      username: dto.username,
      hasPassphrase: dto.hasPassphrase,
      hasCertificate: dto.hasCertificate,
      publicKeyOpenssh: dto.publicKeyOpenssh,
      fingerprintSha256: dto.fingerprintSha256,
      updatedAt: dto.updatedAt.toInt(),
    );
  }

  static CredentialInputDto credentialInputToDto(CredentialInput input) {
    return CredentialInputDto(
      id: input.id,
      label: input.label,
      kind: kindToDto(input.kind),
      username: input.username,
      password: input.password,
      privateKeyPem: input.privateKeyPem,
      passphrase: input.passphrase,
      certificateOpenssh: input.certificateOpenssh,
    );
  }

  static KnownHostEntity knownHostToDomain(KnownHostDto dto) {
    return KnownHostEntity(
      id: dto.id,
      hostname: dto.hostname,
      port: dto.port,
      keyAlgorithm: dto.keyAlgorithm,
      fingerprintSha256: dto.fingerprintSha256,
      publicKeyB64: dto.publicKeyB64,
      trustedAt: dto.trustedAt.toInt(),
    );
  }

  static GeneratedKeypairEntity generatedKeypairToDomain(
    GeneratedKeypairDto dto,
  ) {
    return GeneratedKeypairEntity(
      algorithm: dto.algorithm,
      privateKeyOpenssh: dto.privateKeyOpenssh,
      publicKeyOpenssh: dto.publicKeyOpenssh,
      fingerprintSha256: dto.fingerprintSha256,
    );
  }
}
