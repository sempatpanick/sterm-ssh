enum CredentialKind {
  password,
  privateKey,
  certificate,
  sshAgent,
  keyboardInteractive,
}

class CredentialEntity {
  const CredentialEntity({
    required this.id,
    required this.label,
    required this.kind,
    this.username,
    required this.hasPassphrase,
    required this.hasCertificate,
    this.publicKeyOpenssh,
    this.fingerprintSha256,
    required this.updatedAt,
  });

  final String id;
  final String label;
  final CredentialKind kind;
  final String? username;
  final bool hasPassphrase;
  final bool hasCertificate;
  final String? publicKeyOpenssh;
  final String? fingerprintSha256;
  final int updatedAt;

  String get kindDisplay => switch (kind) {
    CredentialKind.password => 'Password',
    CredentialKind.privateKey => 'SSH Private Key',
    CredentialKind.certificate => 'OpenSSH Certificate',
    CredentialKind.sshAgent => 'Desktop SSH Agent',
    CredentialKind.keyboardInteractive => 'Keyboard-Interactive (2FA)',
  };
}

class CredentialInput {
  const CredentialInput({
    required this.id,
    required this.label,
    required this.kind,
    this.username,
    this.password,
    this.privateKeyPem,
    this.passphrase,
    this.certificateOpenssh,
  });

  final String id;
  final String label;
  final CredentialKind kind;
  final String? username;
  final String? password;
  final String? privateKeyPem;
  final String? passphrase;
  final String? certificateOpenssh;
}

class KnownHostEntity {
  const KnownHostEntity({
    required this.id,
    required this.hostname,
    required this.port,
    required this.keyAlgorithm,
    required this.fingerprintSha256,
    required this.publicKeyB64,
    required this.trustedAt,
  });

  final String id;
  final String hostname;
  final int port;
  final String keyAlgorithm;
  final String fingerprintSha256;
  final String publicKeyB64;
  final int trustedAt;

  String get hostEndpoint => port == 22 ? hostname : '$hostname:$port';
}

class GeneratedKeypairEntity {
  const GeneratedKeypairEntity({
    required this.algorithm,
    required this.privateKeyOpenssh,
    required this.publicKeyOpenssh,
    required this.fingerprintSha256,
  });

  final String algorithm;
  final String privateKeyOpenssh;
  final String publicKeyOpenssh;
  final String fingerprintSha256;
}
