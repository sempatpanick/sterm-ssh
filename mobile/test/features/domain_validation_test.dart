import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/error/app_failure.dart';
import 'package:sterm_mobile/features/keys/domain/entities/key_entities.dart';
import 'package:sterm_mobile/features/keys/domain/repositories/keys_repository.dart';
import 'package:sterm_mobile/features/keys/domain/usecases/keys_usecases.dart';
import 'package:sterm_mobile/features/vault/domain/entities/vault_entities.dart';
import 'package:sterm_mobile/features/vault/domain/repositories/vault_repository.dart';
import 'package:sterm_mobile/features/vault/domain/usecases/vault_usecases.dart';
import 'package:sterm_mobile/features/sync/domain/entities/sync_entities.dart';
import 'package:sterm_mobile/features/sync/domain/repositories/sync_repository.dart';
import 'package:sterm_mobile/features/sync/domain/usecases/sync_usecases.dart';

class _Keys extends Mock implements KeysRepository {}

class _Vault extends Mock implements VaultRepository {}

class _Sync extends Mock implements SyncRepository {}

void main() {
  test('invalid credential variants never reach encrypted storage', () async {
    final repo = _Keys();
    final save = UpsertCredential(repo);
    for (final input in [
      const CredentialInput(
        id: 'x',
        label: ' ',
        kind: CredentialKind.password,
        password: 'secret',
      ),
      const CredentialInput(
        id: 'x',
        label: 'password',
        kind: CredentialKind.password,
      ),
      const CredentialInput(
        id: 'x',
        label: 'key',
        kind: CredentialKind.privateKey,
        privateKeyPem: ' ',
      ),
      const CredentialInput(
        id: 'x',
        label: 'cert',
        kind: CredentialKind.certificate,
        privateKeyPem: 'key',
      ),
      const CredentialInput(
        id: 'x',
        label: 'cert',
        kind: CredentialKind.certificate,
        certificateOpenssh: 'cert',
      ),
    ]) {
      expect(await save(input), isA<Failure<CredentialEntity>>());
    }
    verifyZeroInteractions(repo);
  });
  test(
    'key generation normalizes metadata but retains passphrase whitespace',
    () async {
      final repo = _Keys();
      const failure = Failure<GeneratedKeypairEntity>(
        UnexpectedFailure('generation failed'),
      );
      when(
        () => repo.generateEd25519Keypair(
          comment: 'sterm-mobile',
          passphrase: ' phrase ',
        ),
      ).thenAnswer((_) async => failure);
      expect(
        await GenerateSshKeypair(repo)(comment: ' ', passphrase: ' phrase '),
        same(failure),
      );
      verify(
        () => repo.generateEd25519Keypair(
          comment: 'sterm-mobile',
          passphrase: ' phrase ',
        ),
      ).called(1);
    },
  );
  test('empty unlock and weak replacement/backup passwords do not call native storage', () async {
    final repo = _Vault();
    expect(
      await UnlockVaultWithPassword(repo)(
        masterPassword: '',
        enableBiometrics: false,
      ),
      isA<Failure<VaultStatusEntity>>(),
    );
    expect(
      await ChangeMasterPassword(repo)(
        currentPassword: 'old',
        newPassword: ' short ',
      ),
      isA<Failure<VaultStatusEntity>>(),
    );
    expect(
      await ExportEncryptedBackup(repo)(
        backupPassphrase: 'short',
        destPath: '/backup',
      ),
      isA<Failure<void>>(),
    );
    verifyZeroInteractions(repo);
  });
  test(
    'backup failure propagates and valid password bytes are not trimmed',
    () async {
      final repo = _Vault();
      const failure = Failure<void>(UnexpectedFailure('disk full'));
      when(
        () => repo.exportBackup(
          backupPassphrase: ' password ',
          destPath: '/backup',
        ),
      ).thenAnswer((_) async => failure);
      expect(
        await ExportEncryptedBackup(repo)(
          backupPassphrase: ' password ',
          destPath: '/backup',
        ),
        same(failure),
      );
    },
  );
  test('sync validation blocks missing account/relay and preserves server failures', () async {
    final repo = _Sync();
    final register = RegisterSyncAccount(repo);
    final login = LoginSyncAccount(repo);
    for (final call in [register.call, login.call]) {
      expect(
        await call(
          serverUrl: '',
          email: 'ops@example.test',
          masterPassword: 'password',
        ),
        isA<Failure<SyncStatusEntity>>(),
      );
      expect(
        await call(
          serverUrl: 'https://relay.example.test',
          email: 'invalid',
          masterPassword: 'password',
        ),
        isA<Failure<SyncStatusEntity>>(),
      );
    }
    verifyZeroInteractions(repo);
    const failure = Failure<SyncStatusEntity>(
      SyncAuthFailure('Credentials rejected'),
    );
    when(
      () => repo.login(
        serverUrl: 'https://relay.example.test',
        email: 'ops@example.test',
        masterPassword: ' password ',
      ),
    ).thenAnswer((_) async => failure);
    expect(
      await login(
        serverUrl: ' https://relay.example.test ',
        email: ' ops@example.test ',
        masterPassword: ' password ',
      ),
      same(failure),
    );
  });
}
