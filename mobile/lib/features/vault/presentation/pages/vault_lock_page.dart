import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/core/widgets/data_state_views.dart';
import 'package:sterm_mobile/features/vault/domain/entities/vault_entities.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';

/// Screen #1: Vault Lock & First-Run Initialization Gate.
class VaultLockPage extends ConsumerStatefulWidget {
  const VaultLockPage({super.key});

  @override
  ConsumerState<VaultLockPage> createState() => _VaultLockPageState();
}

class _VaultLockPageState extends ConsumerState<VaultLockPage> {
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  bool _obscurePassword = true;
  bool _enableBiometrics = true;
  bool _submitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submitPassword(VaultStatusEntity status) async {
    final password = _passwordController.text;
    if (!status.initialized && password != _confirmController.text) {
      setState(() {
        _errorMessage = 'Master password confirmation does not match.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    final notifier = ref.read(vaultStatusControllerProvider.notifier);
    final res = status.initialized
        ? await notifier.unlockWithPassword(
            masterPassword: password,
            enableBiometrics: _enableBiometrics,
          )
        : await notifier.initialize(
            masterPassword: password,
            enableBiometrics: _enableBiometrics,
          );

    if (!mounted) return;
    setState(() {
      _submitting = false;
      if (res is Failure<VaultStatusEntity>) {
        _errorMessage = res.failure.message;
      } else {
        _passwordController.clear();
        _confirmController.clear();
      }
    });
  }

  Future<void> _unlockBiometric() async {
    setState(() {
      _submitting = true;
      _errorMessage = null;
    });
    final res = await ref
        .read(vaultStatusControllerProvider.notifier)
        .unlockWithBiometrics();
    if (!mounted) return;
    setState(() {
      _submitting = false;
      if (res is Failure<VaultStatusEntity>) {
        _errorMessage = res.failure.message;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    final asyncStatus = ref.watch(vaultStatusControllerProvider);

    return Scaffold(
      body: SafeArea(
        child: asyncStatus.when(
          loading: () => const LoadingStateView(
            label: 'Checking local encrypted vault status...',
          ),
          error: (err, _) => ErrorStateView(
            title: 'Vault Unavailable',
            cause: err.toString(),
            retryLabel: 'Retry Vault Check',
            onRetry: () => ref.invalidate(vaultStatusControllerProvider),
          ),
          data: (status) => Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: tokens.accent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(
                              tokens.cardRadius,
                            ),
                            border: Border.all(
                              color: tokens.accent.withValues(alpha: 0.5),
                            ),
                          ),
                          child: Icon(
                            Icons.lock_person_outlined,
                            color: tokens.accent,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                status.initialized
                                    ? 'Vault Locked'
                                    : 'Create Local Vault',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineMedium,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'AES-256-GCM + Argon2id (64 MiB)',
                                style: StermAppThemes.tabularMonoStyle.copyWith(
                                  fontSize: 11.5,
                                  color: tokens.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      status.initialized
                          ? 'Enter your master password or verify biometrics to decrypt SSH credentials and host configs.'
                          : 'Set a master password to encrypt your SSH hosts, keys, known hosts, and port tunnels locally on this device.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: tokens.card,
                        borderRadius: BorderRadius.circular(tokens.cardRadius),
                        border: Border.all(color: tokens.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          TextField(
                            key: const Key('vault_master_password_field'),
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            enabled: !_submitting,
                            autofocus: true,
                            textInputAction: status.initialized
                                ? TextInputAction.done
                                : TextInputAction.next,
                            onSubmitted: status.initialized
                                ? (_) => _submitPassword(status)
                                : null,
                            decoration: InputDecoration(
                              labelText: 'Master password',
                              hintText: status.initialized
                                  ? 'Enter master password'
                                  : 'At least 8 characters',
                              suffixIcon: IconButton(
                                tooltip: _obscurePassword
                                    ? 'Show password'
                                    : 'Hide password',
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  size: 20,
                                ),
                              ),
                            ),
                          ),
                          if (!status.initialized) ...<Widget>[
                            const SizedBox(height: 14),
                            TextField(
                              key: const Key('vault_confirm_password_field'),
                              controller: _confirmController,
                              obscureText: _obscurePassword,
                              enabled: !_submitting,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => _submitPassword(status),
                              decoration: const InputDecoration(
                                labelText: 'Confirm master password',
                                hintText: 'Re-enter master password',
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Material(
                            type: MaterialType.transparency,
                            child: CheckboxListTile(
                              key: const Key(
                                'vault_enable_biometrics_checkbox',
                              ),
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              controlAffinity: ListTileControlAffinity.leading,
                              value: _enableBiometrics,
                              onChanged: _submitting
                                  ? null
                                  : (val) => setState(
                                      () => _enableBiometrics = val ?? false,
                                    ),
                              title: Text(
                                'Save vault key in secure storage for quick unlock',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: tokens.textSecondary),
                              ),
                            ),
                          ),
                          if (_errorMessage != null) ...<Widget>[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: tokens.statusDanger.withValues(
                                  alpha: 0.12,
                                ),
                                borderRadius: BorderRadius.circular(
                                  tokens.controlRadius,
                                ),
                                border: Border.all(
                                  color: tokens.statusDanger.withValues(
                                    alpha: 0.5,
                                  ),
                                ),
                              ),
                              child: Text(
                                _errorMessage!,
                                key: const Key('vault_error_banner'),
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: tokens.statusDanger),
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            key: const Key('vault_primary_submit_btn'),
                            onPressed: _submitting
                                ? null
                                : () => _submitPassword(status),
                            icon: _submitting
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Icon(
                                    status.initialized
                                        ? Icons.lock_open_rounded
                                        : Icons.enhanced_encryption_outlined,
                                    size: 18,
                                  ),
                            label: Text(
                              status.initialized
                                  ? 'Unlock Vault'
                                  : 'Initialize Encrypted Vault',
                            ),
                          ),
                          if (status.initialized &&
                              status.biometricEnabled) ...<Widget>[
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              key: const Key('vault_biometric_unlock_btn'),
                              onPressed: _submitting ? null : _unlockBiometric,
                              icon: const Icon(
                                Icons.fingerprint_rounded,
                                size: 20,
                              ),
                              label: const Text('Unlock with Biometrics'),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (status.vaultId != null) ...<Widget>[
                      const SizedBox(height: 16),
                      Text(
                        'Vault ID: ${status.vaultId}',
                        textAlign: TextAlign.center,
                        style: StermAppThemes.tabularMonoStyle.copyWith(
                          fontSize: 11,
                          color: tokens.textMuted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
