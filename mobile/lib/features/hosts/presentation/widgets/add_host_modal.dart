import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/hosts/presentation/controllers/hosts_controller.dart';
import 'package:sterm_mobile/features/keys/presentation/widgets/keypair_generator_sheet.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';

/// Screen #3: Lossless Host Create / Edit Modal preserving all 21 desktop sync fields.
class AddHostModal extends ConsumerStatefulWidget {
  const AddHostModal({super.key, this.existingHost, this.draftHost});

  final HostEntity? existingHost;
  final HostEntity? draftHost;

  static Future<HostEntity?> show(
    BuildContext context, {
    HostEntity? existingHost,
    HostEntity? draftHost,
  }) {
    return showModalBottomSheet<HostEntity>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) =>
          AddHostModal(existingHost: existingHost, draftHost: draftHost),
    );
  }

  @override
  ConsumerState<AddHostModal> createState() => _AddHostModalState();
}

class _AddHostModalState extends ConsumerState<AddHostModal> {
  late final TextEditingController _labelCtrl;
  late final TextEditingController _hostnameCtrl;
  late final TextEditingController _portCtrl;
  late final TextEditingController _usernameCtrl;
  late final TextEditingController _tagsCtrl;
  late final TextEditingController _startupCmdCtrl;
  late final TextEditingController _proxyUrlCtrl;
  late final TextEditingController _keepaliveCtrl;
  late final TextEditingController _notesCtrl;

  String? _groupId;
  HostAuthMode _authMode = HostAuthMode.credential;
  String? _credentialId;
  String? _jumpHostId;
  bool _forwardAgent = false;
  bool _inheritKeepalive = true;
  late final TextEditingController _themeCtrl;
  late final TextEditingController _highlightsCtrl;
  bool _favorite = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final h = widget.existingHost ?? widget.draftHost;
    _labelCtrl = TextEditingController(text: h?.label ?? '');
    _hostnameCtrl = TextEditingController(text: h?.hostname ?? '');
    _portCtrl = TextEditingController(text: '${h?.port ?? 22}');
    _usernameCtrl = TextEditingController(text: h?.username ?? 'root');
    _tagsCtrl = TextEditingController(text: h?.tags.join(', ') ?? '');
    _startupCmdCtrl = TextEditingController(text: h?.startupCommand ?? '');
    _proxyUrlCtrl = TextEditingController(text: h?.proxyUrl ?? '');
    _keepaliveCtrl = TextEditingController(text: '${h?.keepaliveSecs ?? 30}');
    _notesCtrl = TextEditingController(text: h?.notes ?? '');
    _themeCtrl = TextEditingController(text: h?.terminalTheme ?? '');
    _highlightsCtrl = TextEditingController(
      text: h?.logHighlights.join('\n') ?? '',
    );
    _inheritKeepalive = h?.inheritKeepalive ?? true;
    _groupId = h?.groupId;
    _authMode = h?.authMode ?? HostAuthMode.credential;
    _credentialId = h?.credentialId;
    _jumpHostId = h?.jumpHostId;
    _forwardAgent = h?.forwardAgent ?? false;
    _favorite = h?.favorite ?? false;
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _hostnameCtrl.dispose();
    _portCtrl.dispose();
    _usernameCtrl.dispose();
    _tagsCtrl.dispose();
    _startupCmdCtrl.dispose();
    _proxyUrlCtrl.dispose();
    _keepaliveCtrl.dispose();
    _notesCtrl.dispose();
    _themeCtrl.dispose();
    _highlightsCtrl.dispose();
    super.dispose();
  }

  Future<void> _promptNewGroup() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Host Group'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Group name',
            hintText: 'Production EU',
          ),
        ),
        actions: <Widget>[
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: const Text('Create Group'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.trim().isEmpty) return;

    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final res = await ref
        .read(hostsActionsControllerProvider)
        .saveGroup(
          GroupEntity(
            id: 'grp-${DateTime.now().microsecondsSinceEpoch}',
            name: name.trim(),
            updatedAt: now,
          ),
        );
    if (res is Success<GroupEntity> && mounted) {
      setState(() => _groupId = res.value.id);
    }
  }

  Future<void> _save() async {
    final port = int.tryParse(_portCtrl.text.trim()) ?? -1;
    final keepalive = int.tryParse(_keepaliveCtrl.text.trim()) ?? 30;
    final tags = _tagsCtrl.text
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    final base =
        widget.existingHost ??
        widget.draftHost ??
        HostEntity(
          id: 'host-${DateTime.now().microsecondsSinceEpoch}',
          label: '',
          hostname: '',
          username: '',
          updatedAt: now,
        );

    final candidate = base.copyWith(
      label: _labelCtrl.text,
      hostname: _hostnameCtrl.text,
      port: port,
      username: _usernameCtrl.text,
      groupId: _groupId,
      tags: tags,
      authMode: _authMode,
      credentialId: _authMode == HostAuthMode.credential ? _credentialId : null,
      jumpHostId: _jumpHostId,
      keepaliveSecs: keepalive.clamp(0, 3600),
      inheritKeepalive: _inheritKeepalive,
      terminalTheme: _themeCtrl.text.trim().isEmpty
          ? null
          : _themeCtrl.text.trim(),
      logHighlights: _highlightsCtrl.text
          .split('\n')
          .where((s) => s.isNotEmpty)
          .toList(),
      startupCommand: _startupCmdCtrl.text.trim().isEmpty
          ? null
          : _startupCmdCtrl.text.trim(),
      proxyUrl: _proxyUrlCtrl.text.trim().isEmpty
          ? null
          : _proxyUrlCtrl.text.trim(),
      notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      forwardAgent: _forwardAgent,
      favorite: _favorite,
      updatedAt: now,
    );

    setState(() {
      _saving = true;
      _error = null;
    });
    final res = await ref
        .read(hostsActionsControllerProvider)
        .saveHost(candidate);
    if (!mounted) return;
    setState(() => _saving = false);
    if (res is Success<HostEntity>) {
      Navigator.of(context).pop(res.value);
    } else if (res is Failure<HostEntity>) {
      setState(() => _error = res.failure.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    final snapshot = ref.watch(vaultSnapshotControllerProvider).value;
    final groups = snapshot?.groups ?? const <GroupEntity>[];
    final credentials = snapshot?.credentials ?? const [];
    final otherHosts = (snapshot?.hosts ?? const <HostEntity>[])
        .where((h) => h.id != widget.existingHost?.id)
        .toList();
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
                    widget.existingHost == null
                        ? 'Add SSH Host'
                        : 'Edit SSH Host',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: _favorite ? 'Unpin favorite' : 'Pin as favorite',
                  onPressed: () => setState(() => _favorite = !_favorite),
                  icon: Icon(
                    _favorite ? Icons.star_rounded : Icons.star_border_rounded,
                    color: _favorite ? tokens.statusWarning : tokens.textMuted,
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
            TextField(
              key: const Key('host_label_field'),
              controller: _labelCtrl,
              decoration: const InputDecoration(
                labelText: 'Display label',
                hintText: 'prod-k8s-control-01',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  flex: 3,
                  child: TextField(
                    key: const Key('host_hostname_field'),
                    controller: _hostnameCtrl,
                    style: StermAppThemes.tabularMonoStyle.copyWith(
                      fontSize: 13,
                      color: tokens.textPrimary,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Hostname or IP',
                      hintText: '10.24.0.12',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    key: const Key('host_port_field'),
                    controller: _portCtrl,
                    keyboardType: TextInputType.number,
                    style: StermAppThemes.tabularMonoStyle.copyWith(
                      fontSize: 13,
                      color: tokens.textPrimary,
                    ),
                    decoration: const InputDecoration(labelText: 'Port'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('host_username_field'),
              controller: _usernameCtrl,
              style: StermAppThemes.tabularMonoStyle.copyWith(
                fontSize: 13,
                color: tokens.textPrimary,
              ),
              decoration: const InputDecoration(
                labelText: 'SSH username',
                helperText: 'Leave blank to use the group username.',
                hintText: 'ubuntu',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: DropdownButtonFormField<String?>(
                    initialValue: groups.any((g) => g.id == _groupId)
                        ? _groupId
                        : null,
                    decoration: const InputDecoration(labelText: 'Host group'),
                    items: <DropdownMenuItem<String?>>[
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Ungrouped'),
                      ),
                      ...groups.map(
                        (g) => DropdownMenuItem<String?>(
                          value: g.id,
                          child: Text(g.name),
                        ),
                      ),
                    ],
                    onChanged: (v) => setState(() => _groupId = v),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Create group',
                  onPressed: _promptNewGroup,
                  icon: const Icon(Icons.create_new_folder_outlined),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<HostAuthMode>(
              initialValue: _authMode,
              decoration: const InputDecoration(
                labelText: 'Authentication mode',
              ),
              items: const <DropdownMenuItem<HostAuthMode>>[
                DropdownMenuItem<HostAuthMode>(
                  value: HostAuthMode.credential,
                  child: Text('Vault Credential (SSH Key / Password)'),
                ),
                DropdownMenuItem<HostAuthMode>(
                  value: HostAuthMode.keyboardInteractive,
                  child: Text('Keyboard-Interactive (TOTP / PAM 2FA)'),
                ),
                DropdownMenuItem<HostAuthMode>(
                  value: HostAuthMode.sshAgent,
                  child: Text('Desktop SSH Agent (Desktop Sync)'),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _authMode = v);
              },
            ),
            if (_authMode == HostAuthMode.credential) ...<Widget>[
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: DropdownButtonFormField<String?>(
                      initialValue:
                          credentials.any((c) => c.id == _credentialId)
                          ? _credentialId
                          : null,
                      decoration: const InputDecoration(
                        labelText: 'Vault credential',
                      ),
                      items: <DropdownMenuItem<String?>>[
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Prompt password on connect'),
                        ),
                        ...credentials.map(
                          (c) => DropdownMenuItem<String?>(
                            value: c.id,
                            child: Text(c.label),
                          ),
                        ),
                      ],
                      onChanged: (v) => setState(() => _credentialId = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Add key or password',
                    onPressed: () async {
                      final created = await KeypairGeneratorSheet.show(context);
                      if (created != null && mounted) {
                        setState(() => _credentialId = created.id);
                      }
                    },
                    icon: const Icon(Icons.vpn_key_outlined),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              initialValue: otherHosts.any((h) => h.id == _jumpHostId)
                  ? _jumpHostId
                  : null,
              decoration: const InputDecoration(
                labelText: 'ProxyJump bastion (optional)',
              ),
              items: <DropdownMenuItem<String?>>[
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Direct connection'),
                ),
                ...otherHosts.map(
                  (h) => DropdownMenuItem<String?>(
                    value: h.id,
                    child: Text('${h.label} (${h.endpointDisplay})'),
                  ),
                ),
              ],
              onChanged: (v) => setState(() => _jumpHostId = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _tagsCtrl,
              decoration: const InputDecoration(
                labelText: 'Tags (comma-separated)',
                hintText: 'prod, k8s, us-east',
              ),
            ),
            const SizedBox(height: 12),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                'Advanced Routing & Startup Options',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              children: <Widget>[
                const SizedBox(height: 8),
                TextField(
                  controller: _startupCmdCtrl,
                  style: StermAppThemes.tabularMonoStyle.copyWith(
                    fontSize: 12.5,
                    color: tokens.textPrimary,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Startup command',
                    hintText: 'tmux attach || tmux new -s ops',
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _proxyUrlCtrl,
                        style: StermAppThemes.tabularMonoStyle.copyWith(
                          fontSize: 12.5,
                          color: tokens.textPrimary,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'SOCKS5 / HTTP proxy URL',
                          hintText: 'socks5://127.0.0.1:1080',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        key: const Key('host_keepalive_seconds'),
                        controller: _keepaliveCtrl,
                        enabled: !_inheritKeepalive,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Keepalive (s)',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  key: const Key('host_inherit_keepalive'),
                  contentPadding: EdgeInsets.zero,
                  value: _inheritKeepalive,
                  onChanged: (value) =>
                      setState(() => _inheritKeepalive = value),
                  title: const Text('Inherit keepalive from group'),
                  subtitle: const Text(
                    'Turn off to use this host interval. Zero disables keepalive.',
                  ),
                ),
                TextField(
                  key: const Key('host_terminal_theme'),
                  controller: _themeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Terminal theme',
                    helperText: 'Blank inherits the group or app theme.',
                    hintText: 'obsidian, nord, tokyo-night, catppuccin',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('host_log_highlights'),
                  controller: _highlightsCtrl,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Log highlights (one per line)',
                    helperText:
                        'Case-sensitive text. Blank inherits group highlights.',
                  ),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: _forwardAgent,
                  onChanged: (v) => setState(() => _forwardAgent = v),
                  title: const Text('Forward SSH Agent'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Operator notes',
                  ),
                ),
                const SizedBox(height: 8),
              ],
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
              key: const Key('save_host_btn'),
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.check_rounded, size: 18),
              label: Text(
                widget.existingHost == null ? 'Save Host' : 'Update Host',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
