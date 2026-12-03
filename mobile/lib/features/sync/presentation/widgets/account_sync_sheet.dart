import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/core/utils/formatters.dart';
import 'package:sterm_mobile/core/widgets/destructive_confirm_dialog.dart';
import 'package:sterm_mobile/features/sync/domain/entities/sync_entities.dart';
import 'package:sterm_mobile/features/sync/presentation/controllers/sync_controller.dart';

/// Screen #19: Zero-Knowledge E2EE Cloud Sync Sheet.
class AccountSyncSheet extends ConsumerStatefulWidget {
  const AccountSyncSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const AccountSyncSheet(),
    );
  }

  @override
  ConsumerState<AccountSyncSheet> createState() => _AccountSyncSheetState();
}

class _AccountSyncSheetState extends ConsumerState<AccountSyncSheet> {
  final TextEditingController _serverController = TextEditingController(
    text: 'https://sterm-sync.panick.my.id',
  );
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _registerMode = false;
  bool _busy = false;
  String? _error;
  SyncRunReportEntity? _lastReport;
  List<PeerDeviceEntity>? _peers;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadPeersIfSignedIn());
  }

  @override
  void dispose() {
    _serverController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loadPeersIfSignedIn() async {
    final status = ref.read(syncControllerProvider).value;
    if (status == null || !status.signedIn) return;
    _serverController.text = status.serverUrl ?? _serverController.text;
    _emailController.text = status.email ?? _emailController.text;
    final res = await ref.read(syncControllerProvider.notifier).listPeers();
    if (!mounted) return;
    if (res is Success<List<PeerDeviceEntity>>) {
      setState(() => _peers = res.value);
    }
  }

  Future<void> _authenticate() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final notifier = ref.read(syncControllerProvider.notifier);
    final res = _registerMode
        ? await notifier.register(
            serverUrl: _serverController.text,
            email: _emailController.text,
            masterPassword: _passwordController.text,
          )
        : await notifier.login(
            serverUrl: _serverController.text,
            email: _emailController.text,
            masterPassword: _passwordController.text,
          );
    if (!mounted) return;
    setState(() => _busy = false);
    if (res is Success<SyncStatusEntity>) {
      _passwordController.clear();
      await _loadPeersIfSignedIn();
      if (!mounted) return;
      ref
          .read(appToastServiceProvider)
          .success(
            _registerMode ? 'Sync account created' : 'Signed in to Cloud Sync',
            description: res.value.email,
          );
    } else if (res is Failure<SyncStatusEntity>) {
      setState(() => _error = res.failure.message);
    }
  }

  Future<void> _syncNow() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final res = await ref.read(syncControllerProvider.notifier).syncNow();
    if (!mounted) return;
    setState(() => _busy = false);
    if (res is Success<SyncRunReportEntity>) {
      setState(() => _lastReport = res.value);
      await _loadPeersIfSignedIn();
      if (!mounted) return;
      ref
          .read(appToastServiceProvider)
          .success(
            'Vault synchronized',
            description:
                'Pulled ${res.value.pulled}, pushed ${res.value.pushed}',
          );
    } else if (res is Failure<SyncRunReportEntity>) {
      setState(() => _error = res.failure.message);
    }
  }

  Future<void> _revokeDevice(PeerDeviceEntity peer) async {
    final ok = await DestructiveConfirmDialog.show(
      context,
      title: 'Revoke Peer Device',
      targetLabel: peer.name,
      impacts: const <String>[
        'Immediately invalidates this device sync token on the relay server.',
        'Local encrypted vault items on that device remain intact offline.',
      ],
      confirmActionLabel: 'Revoke Device',
    );
    if (!ok || !mounted) return;
    final res = await ref
        .read(syncControllerProvider.notifier)
        .revokePeer(peer.id);
    if (!mounted) return;
    if (res is Success<void>) {
      await _loadPeersIfSignedIn();
      if (!mounted) return;
      ref
          .read(appToastServiceProvider)
          .info('Device revoked', description: peer.name);
    }
  }

  Future<void> _signOut() async {
    final confirmed = await DestructiveConfirmDialog.show(
      context,
      title: 'Sign out of sync?',
      targetLabel:
          ref.read(syncControllerProvider).value?.email ?? 'Sync account',
      impacts: const [
        'Stops syncing this device. Your local encrypted vault stays available.',
      ],
      confirmActionLabel: 'Sign out',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref.read(syncControllerProvider.notifier).logout();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (result is Failure<SyncStatusEntity>) _error = result.failure.message;
      if (result is Success<SyncStatusEntity>) {
        _peers = null;
        _lastReport = null;
      }
    });
  }

  Future<void> _deleteAccount() async {
    final email =
        ref.read(syncControllerProvider).value?.email ?? 'DELETE ACCOUNT';
    final confirmed = await DestructiveConfirmDialog.show(
      context,
      title: 'Delete sync account?',
      targetLabel: email,
      impacts: const [
        'Permanently removes the account and encrypted items from the relay.',
        'Revokes all device sessions. Local vault copies remain on their devices.',
      ],
      confirmActionLabel: 'Continue',
      requireTypedConfirmation: true,
    );
    if (!confirmed || !mounted) return;
    final password = await showDialog<String>(
      context: context,
      builder: (_) => const _DeleteAccountPasswordDialog(),
    );
    if (password == null || password.isEmpty || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(syncControllerProvider.notifier)
        .deleteAccount(password);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (result is Failure<void>) _error = result.failure.message;
      if (result is Success<void>) {
        _peers = null;
        _lastReport = null;
      }
    });
    if (result is Success<void>) {
      ref.read(appToastServiceProvider).info('Sync account deleted');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    final syncState = ref.watch(syncControllerProvider);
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
                Icon(Icons.cloud_sync_outlined, color: tokens.accent, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Zero-Knowledge Cloud Sync',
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
            Text(
              'AES-256-GCM + HKDF-SHA256 + TLS 1.3 (server sees ciphertext only)',
              style: StermAppThemes.tabularMonoStyle.copyWith(
                fontSize: 11,
                color: tokens.textMuted,
              ),
            ),
            const SizedBox(height: 16),
            syncState.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => Text(
                err.toString(),
                style: TextStyle(color: tokens.statusDanger),
              ),
              data: (status) {
                if (!status.signedIn) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      SegmentedButton<bool>(
                        segments: const <ButtonSegment<bool>>[
                          ButtonSegment<bool>(
                            value: false,
                            label: Text('Sign In'),
                          ),
                          ButtonSegment<bool>(
                            value: true,
                            label: Text('Register Account'),
                          ),
                        ],
                        selected: <bool>{_registerMode},
                        onSelectionChanged: (s) =>
                            setState(() => _registerMode = s.first),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _serverController,
                        decoration: const InputDecoration(
                          labelText: 'Sync relay URL',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Account email',
                          hintText: 'ops@example.com',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _passwordController,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Vault master password',
                        ),
                      ),
                      if (_error != null) ...<Widget>[
                        const SizedBox(height: 10),
                        Text(
                          _error!,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: tokens.statusDanger),
                        ),
                      ],
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _busy ? null : _authenticate,
                        icon: const Icon(Icons.login_rounded, size: 18),
                        label: Text(
                          _registerMode
                              ? 'Create E2EE Sync Account'
                              : 'Sign In & Merge Vault',
                        ),
                      ),
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.all(14),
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
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: tokens.statusOnline,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  status.email ?? 'Signed in',
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Relay: ${status.serverUrl ?? "default"}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          Text(
                            'Last synced: ${formatRelativeEpochSeconds(status.lastSyncedAt)}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (_lastReport != null) ...<Widget>[
                            const SizedBox(height: 6),
                            Text(
                              'Seq #${_lastReport!.serverSeq} | Pulled ${_lastReport!.pulled} | Pushed ${_lastReport!.pushed}',
                              style: StermAppThemes.tabularMonoStyle.copyWith(
                                fontSize: 11,
                                color: tokens.accent,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (_error != null) ...<Widget>[
                      const SizedBox(height: 10),
                      Text(
                        _error!,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: tokens.statusDanger),
                      ),
                    ],
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      key: const Key('sync_now_btn'),
                      onPressed: _busy ? null : _syncNow,
                      icon: const Icon(Icons.sync_rounded, size: 18),
                      label: const Text('Sync Vault Now'),
                    ),
                    if (_peers != null && _peers!.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 18),
                      Text(
                        'Authorized Devices (${_peers!.length})',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      ..._peers!.map(
                        (peer) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          leading: Icon(
                            peer.current
                                ? Icons.smartphone_rounded
                                : Icons.devices_rounded,
                            color: peer.current
                                ? tokens.accent
                                : tokens.textSecondary,
                          ),
                          title: Text(
                            peer.current
                                ? '${peer.name} (this device)'
                                : peer.name,
                          ),
                          subtitle: Text(
                            'Last active ${formatRelativeEpochSeconds(peer.lastSeen)}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          trailing: peer.current
                              ? null
                              : IconButton(
                                  tooltip: 'Revoke device',
                                  onPressed: () => _revokeDevice(peer),
                                  icon: Icon(
                                    Icons.link_off_rounded,
                                    color: tokens.statusDanger,
                                  ),
                                ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _signOut,
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: const Text('Sign Out of Cloud Sync'),
                    ),
                    TextButton.icon(
                      key: const Key('delete_sync_account_btn'),
                      onPressed: _busy ? null : _deleteAccount,
                      style: TextButton.styleFrom(
                        foregroundColor: tokens.statusDanger,
                      ),
                      icon: const Icon(Icons.delete_forever_outlined),
                      label: const Text('Delete sync account'),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _DeleteAccountPasswordDialog extends StatefulWidget {
  const _DeleteAccountPasswordDialog();
  @override
  State<_DeleteAccountPasswordDialog> createState() =>
      _DeleteAccountPasswordDialogState();
}

class _DeleteAccountPasswordDialogState
    extends State<_DeleteAccountPasswordDialog> {
  final _password = TextEditingController();
  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Confirm account password'),
    content: TextField(
      key: const Key('delete_account_password'),
      controller: _password,
      autofocus: true,
      obscureText: true,
      autocorrect: false,
      enableSuggestions: false,
      decoration: const InputDecoration(labelText: 'Current account password'),
      onChanged: (_) => setState(() {}),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('confirm_delete_account'),
        onPressed: _password.text.isEmpty
            ? null
            : () => Navigator.pop(context, _password.text),
        child: const Text('Delete account'),
      ),
    ],
  );
}
