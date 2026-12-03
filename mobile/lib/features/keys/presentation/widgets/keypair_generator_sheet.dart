import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/features/keys/domain/entities/key_entities.dart';
import 'package:sterm_mobile/features/keys/presentation/controllers/keys_controller.dart';

/// Screen #18: SSH Keypair Generator, PEM Key Importer, and Credential Creator Sheet.
class KeypairGeneratorSheet extends ConsumerStatefulWidget {
  const KeypairGeneratorSheet({super.key});

  static Future<CredentialEntity?> show(BuildContext context) {
    return showModalBottomSheet<CredentialEntity>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const KeypairGeneratorSheet(),
    );
  }

  @override
  ConsumerState<KeypairGeneratorSheet> createState() =>
      _KeypairGeneratorSheetState();
}

enum _CredentialSheetMode { generateEd25519, importPrivateKey, password }

class _KeypairGeneratorSheetState extends ConsumerState<KeypairGeneratorSheet> {
  _CredentialSheetMode _mode = _CredentialSheetMode.generateEd25519;
  final TextEditingController _labelController = TextEditingController();
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _commentController = TextEditingController(
    text: 'sterm-mobile',
  );
  final TextEditingController _passphraseController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _pemController = TextEditingController();
  final TextEditingController _certificateController = TextEditingController();

  GeneratedKeypairEntity? _generated;
  String? _inspectedPublicKey;
  String? _inspectedFingerprint;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _labelController.dispose();
    _usernameController.dispose();
    _commentController.dispose();
    _passphraseController.dispose();
    _passwordController.dispose();
    _pemController.dispose();
    _certificateController.dispose();
    super.dispose();
  }

  Future<void> _generateKeypair() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final res = await ref
        .read(keysActionsControllerProvider)
        .generateKeypair(
          comment: _commentController.text,
          passphrase: _passphraseController.text.isEmpty
              ? null
              : _passphraseController.text,
        );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (res is Success<GeneratedKeypairEntity>) {
        _generated = res.value;
        if (_labelController.text.trim().isEmpty) {
          _labelController.text = 'Ed25519 (${_commentController.text.trim()})';
        }
      } else if (res is Failure<GeneratedKeypairEntity>) {
        _error = res.failure.message;
      }
    });
  }

  Future<void> _pickKeyFile() async {
    try {
      final picked = await FilePicker.pickFile(type: FileType.any);
      final path = picked?.path;
      if (path == null) return;
      final file = File(path);
      if (await file.length() > 1024 * 1024) {
        throw const FormatException('Key file exceeds 1 MiB.');
      }
      final content = await file.readAsString();
      if (!mounted) return;
      _pemController.text = content;
      await _inspectImportedKey();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Could not read the key. Choose a PEM or OpenSSH text file under 1 MiB.',
        );
      }
    }
  }

  Future<void> _inspectImportedKey() async {
    if (_pemController.text.trim().isEmpty) return;
    final res = await ref
        .read(keysActionsControllerProvider)
        .inspectKey(
          privateKeyPem: _pemController.text,
          passphrase: _passphraseController.text.isEmpty
              ? null
              : _passphraseController.text,
        );
    if (!mounted) return;
    setState(() {
      if (res is Success<(String, String)>) {
        _inspectedPublicKey = res.value.$1;
        _inspectedFingerprint = res.value.$2;
        _error = null;
      } else if (res is Failure<(String, String)>) {
        _inspectedPublicKey = null;
        _inspectedFingerprint = null;
        _error = res.failure.message;
      }
    });
  }

  Future<void> _saveToVault() async {
    setState(() {
      _busy = true;
      _error = null;
    });

    final id = 'cred-${DateTime.now().microsecondsSinceEpoch}';
    final CredentialInput input;
    switch (_mode) {
      case _CredentialSheetMode.generateEd25519:
        if (_generated == null) {
          await _generateKeypair();
          if (!mounted) return;
          if (_generated == null) {
            setState(() => _busy = false);
            return;
          }
        }
        input = CredentialInput(
          id: id,
          label: _labelController.text.trim(),
          kind: CredentialKind.privateKey,
          username: _usernameController.text.trim().isEmpty
              ? null
              : _usernameController.text.trim(),
          privateKeyPem: _generated!.privateKeyOpenssh,
          passphrase: _passphraseController.text.isEmpty
              ? null
              : _passphraseController.text,
        );
      case _CredentialSheetMode.importPrivateKey:
        input = CredentialInput(
          id: id,
          label: _labelController.text.trim(),
          kind: _certificateController.text.trim().isEmpty
              ? CredentialKind.privateKey
              : CredentialKind.certificate,
          certificateOpenssh: _certificateController.text.trim().isEmpty
              ? null
              : _certificateController.text.trim(),
          username: _usernameController.text.trim().isEmpty
              ? null
              : _usernameController.text.trim(),
          privateKeyPem: _pemController.text,
          passphrase: _passphraseController.text.isEmpty
              ? null
              : _passphraseController.text,
        );
      case _CredentialSheetMode.password:
        input = CredentialInput(
          id: id,
          label: _labelController.text.trim(),
          kind: CredentialKind.password,
          username: _usernameController.text.trim().isEmpty
              ? null
              : _usernameController.text.trim(),
          password: _passwordController.text,
        );
    }

    final res = await ref
        .read(keysActionsControllerProvider)
        .saveCredential(input);
    if (!mounted) return;
    setState(() => _busy = false);
    if (res is Success<CredentialEntity>) {
      Navigator.of(context).pop(res.value);
    } else if (res is Failure<CredentialEntity>) {
      setState(() => _error = res.failure.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Add Vault Credential',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SegmentedButton<_CredentialSheetMode>(
              segments: const <ButtonSegment<_CredentialSheetMode>>[
                ButtonSegment<_CredentialSheetMode>(
                  value: _CredentialSheetMode.generateEd25519,
                  label: Text('Generate Key'),
                  icon: Icon(Icons.key_rounded, size: 16),
                ),
                ButtonSegment<_CredentialSheetMode>(
                  value: _CredentialSheetMode.importPrivateKey,
                  label: Text('Import PEM'),
                  icon: Icon(Icons.file_open_outlined, size: 16),
                ),
                ButtonSegment<_CredentialSheetMode>(
                  value: _CredentialSheetMode.password,
                  label: Text('Password'),
                  icon: Icon(Icons.password_rounded, size: 16),
                ),
              ],
              selected: <_CredentialSheetMode>{_mode},
              onSelectionChanged: (sel) => setState(() {
                _mode = sel.first;
                _error = null;
              }),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('credential_label_field'),
              controller: _labelController,
              decoration: const InputDecoration(
                labelText: 'Credential label',
                hintText: 'Prod Bastion Key',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _usernameController,
              decoration: const InputDecoration(
                labelText: 'Default SSH username (optional)',
                hintText: 'ubuntu',
              ),
            ),
            const SizedBox(height: 12),
            if (_mode == _CredentialSheetMode.generateEd25519) ...<Widget>[
              TextField(
                controller: _commentController,
                decoration: const InputDecoration(
                  labelText: 'Public key comment',
                  hintText: 'ops@sterm-mobile',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passphraseController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Key passphrase (optional)',
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                key: const Key('generate_ed25519_btn'),
                onPressed: _busy ? null : _generateKeypair,
                icon: const Icon(Icons.auto_fix_high_rounded, size: 18),
                label: const Text('Generate Ed25519 Keypair'),
              ),
              if (_generated != null) ...<Widget>[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: tokens.ground,
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    border: Border.all(color: tokens.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        _generated!.fingerprintSha256,
                        style: StermAppThemes.tabularMonoStyle.copyWith(
                          fontSize: 11.5,
                          color: tokens.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SelectableText(
                        _generated!.publicKeyOpenssh,
                        maxLines: 3,
                        style: StermAppThemes.tabularMonoStyle.copyWith(
                          fontSize: 11,
                          color: tokens.textSecondary,
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: () {
                            ref
                                .read(sensitiveClipboardServiceProvider)
                                .copyPublic(_generated!.publicKeyOpenssh);
                            ref
                                .read(appToastServiceProvider)
                                .success(
                                  'Public key copied',
                                  description:
                                      'Paste into ~/.ssh/authorized_keys',
                                );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('Copy Public Key'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
            if (_mode == _CredentialSheetMode.importPrivateKey) ...<Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'OpenSSH / PEM private key',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _pickKeyFile,
                    icon: const Icon(Icons.folder_open_rounded, size: 16),
                    label: const Text('Choose Key File'),
                  ),
                ],
              ),
              TextField(
                controller: _pemController,
                maxLines: 5,
                style: StermAppThemes.tabularMonoStyle.copyWith(
                  fontSize: 11.5,
                  color: tokens.textPrimary,
                ),
                decoration: const InputDecoration(
                  hintText: '-----BEGIN OPENSSH PRIVATE KEY-----',
                ),
                onChanged: (_) => _inspectImportedKey(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _passphraseController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Decryption passphrase (if encrypted)',
                ),
                onChanged: (_) => _inspectImportedKey(),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _certificateController,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'OpenSSH certificate (optional)',
                  hintText: 'ssh-ed25519-cert-v01@openssh.com ...',
                ),
              ),
              TextButton.icon(
                onPressed: () async {
                  final file = await FilePicker.pickFile(type: FileType.any);
                  if (file == null || !mounted) return;
                  if (file.path == null) return;
                  try {
                    final input = File(file.path!);
                    if (await input.length() > 1024 * 1024) {
                      throw const FormatException('Certificate is too large');
                    }
                    final content = await input.readAsString();
                    if (mounted) _certificateController.text = content;
                  } catch (_) {
                    if (mounted) {
                      setState(
                        () => _error =
                            'Could not read the certificate as UTF-8 text.',
                      );
                    }
                  }
                },
                icon: const Icon(Icons.file_open_outlined),
                label: const Text('Choose certificate file'),
              ),
              if (_inspectedFingerprint != null) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  'Verified key: $_inspectedFingerprint',
                  style: StermAppThemes.tabularMonoStyle.copyWith(
                    fontSize: 11.5,
                    color: tokens.statusOnline,
                  ),
                ),
                if (_inspectedPublicKey != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: SelectableText(
                      _inspectedPublicKey!,
                      maxLines: 2,
                      style: StermAppThemes.tabularMonoStyle.copyWith(
                        fontSize: 10.5,
                        color: tokens.textMuted,
                      ),
                    ),
                  ),
              ],
            ],
            if (_mode == _CredentialSheetMode.password)
              TextField(
                key: const Key('credential_secret_password_field'),
                controller: _passwordController,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'SSH password'),
              ),
            if (_error != null) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: tokens.statusDanger),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              key: const Key('save_credential_btn'),
              onPressed: _busy ? null : _saveToVault,
              icon: const Icon(Icons.save_outlined, size: 18),
              label: const Text('Save to Encrypted Vault'),
            ),
          ],
        ),
      ),
    );
  }
}
