import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/core/utils/formatters.dart';
import 'package:sterm_mobile/core/widgets/data_state_views.dart';
import 'package:sterm_mobile/core/widgets/destructive_confirm_dialog.dart';
import 'package:sterm_mobile/features/keys/domain/entities/key_entities.dart';
import 'package:sterm_mobile/features/keys/presentation/controllers/keys_controller.dart';
import 'package:sterm_mobile/features/keys/presentation/widgets/keypair_generator_sheet.dart';
import 'package:sterm_mobile/features/sync/presentation/widgets/account_sync_sheet.dart';
import 'package:sterm_mobile/features/vault/domain/entities/vault_entities.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';

/// Screen #17: Vault & Security Management Tab.
class VaultSecurityPage extends ConsumerWidget {
  const VaultSecurityPage({super.key});

  Future<void> _promptExportBackup(BuildContext context, WidgetRef ref) async {
    final passCtrl = TextEditingController();
    final passphrase = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Export Encrypted Backup'),
        content: TextField(
          controller: passCtrl,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Backup passphrase (min 8 chars)',
          ),
        ),
        actions: <Widget>[
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(passCtrl.text),
            child: const Text('Encrypt & Export'),
          ),
        ],
      ),
    );
    passCtrl.dispose();
    if (passphrase == null || passphrase.isEmpty) return;

    final sandbox = ref.read(appSandboxDirectoryProvider);
    final ts = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final destPath = '$sandbox/sterm-vault-backup-$ts.stermvault';
    final res = await ref
        .read(vaultStatusControllerProvider.notifier)
        .exportEncryptedBackup(passphrase: passphrase, destPath: destPath);
    if (res is Success<void>) {
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[XFile(destPath)],
          text: 'STerm SSH Encrypted Vault Backup',
        ),
      );
      ref.read(appToastServiceProvider).success('Encrypted backup exported');
    } else if (res is Failure<void>) {
      ref
          .read(appToastServiceProvider)
          .error('Backup export failed', description: res.failure.message);
    }
  }

  Future<void> _promptImportBackup(BuildContext context, WidgetRef ref) async {
    final picked = await FilePicker.pickFile(type: FileType.any);
    final srcPath = picked?.path;
    if (srcPath == null || !context.mounted) return;

    final passCtrl = TextEditingController();
    final passphrase = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import Encrypted Backup'),
        content: TextField(
          controller: passCtrl,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Backup passphrase'),
        ),
        actions: <Widget>[
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(passCtrl.text),
            child: const Text('Decrypt & Merge'),
          ),
        ],
      ),
    );
    passCtrl.dispose();
    if (passphrase == null || passphrase.isEmpty) return;

    final res = await ref
        .read(vaultStatusControllerProvider.notifier)
        .importEncryptedBackup(passphrase: passphrase, srcPath: srcPath);
    if (res is Success<BackupImportReportEntity>) {
      ref
          .read(appToastServiceProvider)
          .success(
            'Backup imported',
            description:
                '${res.value.hosts} hosts, ${res.value.credentials} credentials, ${res.value.portForwards} tunnels',
          );
    } else if (res is Failure<BackupImportReportEntity>) {
      ref
          .read(appToastServiceProvider)
          .error('Backup import failed', description: res.failure.message);
    }
  }

  Future<void> _promptChangeMasterPassword(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final currentCtrl = TextEditingController();
    final nextCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rotate Master Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Text(
              'For a linked sync account, this also changes the password used on your other devices.',
            ),
            TextField(
              controller: currentCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Current master password',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: nextCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'New master password (min 8 chars)',
              ),
            ),
          ],
        ),
        actions: <Widget>[
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Rotate Password'),
          ),
        ],
      ),
    );
    final currentPw = currentCtrl.text;
    final nextPw = nextCtrl.text;
    currentCtrl.dispose();
    nextCtrl.dispose();
    if (ok != true) return;

    final res = await ref
        .read(vaultStatusControllerProvider.notifier)
        .changeMasterPassword(currentPassword: currentPw, newPassword: nextPw);
    if (res is Success<VaultStatusEntity>) {
      ref.read(appToastServiceProvider).success('Master password rotated');
    } else if (res is Failure<VaultStatusEntity>) {
      ref
          .read(appToastServiceProvider)
          .error('Password rotation failed', description: res.failure.message);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.stermTokens;
    final statusAsync = ref.watch(vaultStatusControllerProvider);
    final snapshotAsync = ref.watch(vaultSnapshotControllerProvider);

    return snapshotAsync.when(
      loading: () =>
          const LoadingStateView(label: 'Loading encrypted vault inventory...'),
      error: (err, _) => ErrorStateView(
        title: 'Could not read vault inventory',
        cause: err.toString(),
        retryLabel: 'Reload Vault',
        onRetry: () =>
            ref.read(vaultSnapshotControllerProvider.notifier).reload(),
      ),
      data: (snapshot) {
        final status = statusAsync.value;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: tokens.card,
                borderRadius: BorderRadius.circular(tokens.cardRadius),
                border: Border.all(color: tokens.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        Icons.verified_user_outlined,
                        color: tokens.statusOnline,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Local Vault Unlocked',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => ref
                            .read(vaultStatusControllerProvider.notifier)
                            .lock(),
                        icon: const Icon(Icons.lock_outline_rounded, size: 16),
                        label: const Text('Lock Now'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Cipher: AES-256-GCM | KDF: Argon2id (64 MiB)',
                    style: StermAppThemes.tabularMonoStyle.copyWith(
                      fontSize: 11.5,
                      color: tokens.textMuted,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Material(
                    type: MaterialType.transparency,
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: status?.biometricEnabled ?? false,
                      onChanged: (enabled) async {
                        final res = await ref
                            .read(vaultStatusControllerProvider.notifier)
                            .setBiometricEnabled(enabled);
                        if (res is Failure<VaultStatusEntity>) {
                          ref
                              .read(appToastServiceProvider)
                              .error(
                                'Biometric setting unchanged',
                                description: res.failure.message,
                              );
                        }
                      },
                      title: const Text('Biometric Quick Unlock'),
                      subtitle: const Text(
                        'Save the vault key in platform secure storage',
                      ),
                    ),
                  ),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: <Widget>[
                      OutlinedButton.icon(
                        onPressed: () => _promptExportBackup(context, ref),
                        icon: const Icon(Icons.upload_file_rounded, size: 18),
                        label: const Text('Export Backup'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _promptImportBackup(context, ref),
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: const Text('Import Backup'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () =>
                            _promptChangeMasterPassword(context, ref),
                        icon: const Icon(Icons.password_rounded, size: 18),
                        label: const Text('Rotate Password'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => AccountSyncSheet.show(context),
                        icon: const Icon(Icons.cloud_sync_outlined, size: 18),
                        label: const Text('Cloud Sync'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'SSH Keys & Credentials (${snapshot.credentials.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                FilledButton.icon(
                  key: const Key('vault_add_credential_btn'),
                  onPressed: () => KeypairGeneratorSheet.show(context),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add Key / Secret'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (snapshot.credentials.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: tokens.card,
                  borderRadius: BorderRadius.circular(tokens.cardRadius),
                  border: Border.all(color: tokens.border),
                ),
                child: Text(
                  'No credentials stored yet. Generate an Ed25519 keypair or import an OpenSSH PEM key.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              )
            else
              ...snapshot.credentials.map(
                (cred) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: tokens.card,
                      borderRadius: BorderRadius.circular(tokens.cardRadius),
                      border: Border.all(color: tokens.border),
                    ),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          cred.kind == CredentialKind.password
                              ? Icons.password_rounded
                              : Icons.vpn_key_outlined,
                          color: tokens.accent,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                cred.label,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              Text(
                                cred.fingerprintSha256 ?? cred.kindDisplay,
                                style: StermAppThemes.tabularMonoStyle.copyWith(
                                  fontSize: 11,
                                  color: tokens.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (cred.publicKeyOpenssh != null)
                          IconButton(
                            tooltip: 'Copy OpenSSH public key',
                            onPressed: () {
                              ref
                                  .read(sensitiveClipboardServiceProvider)
                                  .copyPublic(cred.publicKeyOpenssh!);
                              ref
                                  .read(appToastServiceProvider)
                                  .success('Public key copied');
                            },
                            icon: const Icon(Icons.copy_rounded, size: 18),
                          ),
                        IconButton(
                          tooltip: 'Delete credential',
                          onPressed: () async {
                            final ok = await DestructiveConfirmDialog.show(
                              context,
                              title: 'Delete Credential',
                              targetLabel: cred.label,
                              impacts: const <String>[
                                'Permanently removes this encrypted secret from the vault.',
                                'Hosts referencing this credential will require re-assignment.',
                              ],
                              confirmActionLabel: 'Delete Credential',
                            );
                            if (ok) {
                              await ref
                                  .read(keysActionsControllerProvider)
                                  .deleteCredential(cred);
                            }
                          },
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            color: tokens.statusDanger,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 20),
            Text(
              'Trusted Known Hosts (${snapshot.knownHosts.length})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 10),
            if (snapshot.knownHosts.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: tokens.card,
                  borderRadius: BorderRadius.circular(tokens.cardRadius),
                  border: Border.all(color: tokens.border),
                ),
                child: Text(
                  'Trusted server fingerprints appear here automatically when you accept TOFU host keys.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              )
            else
              ...snapshot.knownHosts.map(
                (kh) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: tokens.card,
                      borderRadius: BorderRadius.circular(tokens.cardRadius),
                      border: Border.all(color: tokens.border),
                    ),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                '${kh.hostEndpoint} (${kh.keyAlgorithm})',
                                style: StermAppThemes.tabularMonoStyle.copyWith(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: tokens.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                kh.fingerprintSha256,
                                style: StermAppThemes.tabularMonoStyle.copyWith(
                                  fontSize: 11,
                                  color: tokens.textMuted,
                                ),
                              ),
                              Text(
                                'Trusted ${formatRelativeEpochSeconds(kh.trustedAt)}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Forget known host key',
                          onPressed: () async {
                            final ok = await DestructiveConfirmDialog.show(
                              context,
                              title: 'Forget Known Host Key',
                              targetLabel: kh.hostEndpoint,
                              impacts: const <String>[
                                'Next SSH connection to this server will prompt for TOFU verification again.',
                              ],
                              confirmActionLabel: 'Forget Host Key',
                            );
                            if (ok) {
                              await ref
                                  .read(keysActionsControllerProvider)
                                  .deleteKnownHost(kh);
                            }
                          },
                          icon: Icon(
                            Icons.remove_moderator_outlined,
                            color: tokens.statusDanger,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: tokens.card,
                borderRadius: BorderRadius.circular(tokens.cardRadius),
                border: Border.all(
                  color: tokens.statusDanger.withValues(alpha: 0.55),
                ),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Danger Zone',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(color: tokens.statusDanger),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Wipe the local SQLite vault and saved quick-unlock key on this device.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: tokens.statusDanger,
                      side: BorderSide(color: tokens.statusDanger),
                    ),
                    onPressed: () async {
                      final ok = await DestructiveConfirmDialog.show(
                        context,
                        title: 'Reset Local Vault',
                        targetLabel: 'RESET VAULT',
                        impacts: const <String>[
                          'Deletes all local hosts, private keys, snippets, known hosts, and saved tunnels.',
                          'Clears biometric quick-unlock keys and saved sync tokens from secure storage.',
                        ],
                        confirmActionLabel: 'Wipe Local Vault',
                        requireTypedConfirmation: true,
                      );
                      if (ok) {
                        await ref
                            .read(vaultStatusControllerProvider.notifier)
                            .resetVault();
                      }
                    },
                    child: const Text('Reset Vault'),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
