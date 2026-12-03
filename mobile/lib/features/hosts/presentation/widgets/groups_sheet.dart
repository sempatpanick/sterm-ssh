import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/widgets/destructive_confirm_dialog.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/hosts/presentation/controllers/hosts_controller.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';

class GroupsSheet extends ConsumerWidget {
  const GroupsSheet({super.key});
  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const GroupsSheet(),
  );
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups =
        ref.watch(vaultSnapshotControllerProvider).value?.groups ??
        const <GroupEntity>[];
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * .7,
      child: Material(
        child: Column(
          children: [
            ListTile(
              title: const Text('Host groups'),
              trailing: IconButton(
                tooltip: 'Add group',
                icon: const Icon(Icons.add),
                onPressed: () => _edit(context),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  if (groups.isEmpty)
                    const ListTile(
                      title: Text('No groups yet'),
                      subtitle: Text(
                        'Group hosts and share connection defaults.',
                      ),
                    ),
                  for (final group in groups)
                    ListTile(
                      title: Text(group.name),
                      subtitle: Text(
                        group.defaultUsername ?? 'Connection defaults',
                      ),
                      onTap: () => _edit(context, group),
                      trailing: IconButton(
                        tooltip: 'Delete ${group.name}',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () async {
                          final confirmed = await DestructiveConfirmDialog.show(
                            context,
                            title: 'Delete group',
                            targetLabel: group.name,
                            impacts: const [
                              'Hosts remain in the vault. Inherited group settings are removed.',
                            ],
                            confirmActionLabel: 'Delete group',
                          );
                          if (confirmed && context.mounted) {
                            final result = await ref
                                .read(hostsActionsControllerProvider)
                                .deleteGroup(group.id);
                            if (!result.isSuccess ||
                                !context.mounted ||
                                ref
                                        .read(hostsFilterControllerProvider)
                                        .selectedGroupId !=
                                    group.id) {
                              return;
                            }
                            ref
                                .read(hostsFilterControllerProvider.notifier)
                                .setSelectedGroup(null);
                          }
                        },
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _edit(BuildContext context, [GroupEntity? group]) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _GroupEditor(group: group),
      );
}

class _GroupEditor extends ConsumerStatefulWidget {
  const _GroupEditor({this.group});
  final GroupEntity? group;
  @override
  ConsumerState<_GroupEditor> createState() => _GroupEditorState();
}

class _GroupEditorState extends ConsumerState<_GroupEditor> {
  late final Map<String, TextEditingController> _fields;
  String? _parent, _credential, _jump;
  String? _error;
  bool _saving = false;
  @override
  void initState() {
    super.initState();
    final g = widget.group;
    _parent = g?.parentId;
    _credential = g?.defaultCredentialId;
    _jump = g?.defaults.jumpHostId;
    _fields = {
      'Name': TextEditingController(text: g?.name),
      'Default username': TextEditingController(text: g?.defaultUsername),
      'Proxy URL': TextEditingController(text: g?.defaults.proxyUrl),
      'Keepalive seconds': TextEditingController(
        text: g?.defaults.keepaliveSecs?.toString(),
      ),
      'Terminal theme': TextEditingController(text: g?.defaults.terminalTheme),
      'Color': TextEditingController(text: g?.color),
      'Log highlights (one per line)': TextEditingController(
        text: g?.defaults.logHighlights.join('\n'),
      ),
    };
  }

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  String? _value(String label) {
    final text = _fields[label]!.text.trim();
    return text.isEmpty ? null : text;
  }

  Future<void> _save() async {
    final seconds = _value('Keepalive seconds');
    if (_value('Name') == null ||
        (seconds != null &&
            (int.tryParse(seconds) == null ||
                int.parse(seconds) < 0 ||
                int.parse(seconds) > 3600))) {
      setState(
        () => _error = 'Enter a name and keepalive between 0 and 3600 seconds.',
      );
      return;
    }
    setState(() => _saving = true);
    final base =
        widget.group ??
        GroupEntity(
          id: 'grp-${DateTime.now().microsecondsSinceEpoch}',
          name: '',
          updatedAt: 0,
        );
    final result = await ref
        .read(hostsActionsControllerProvider)
        .saveGroup(
          base.copyWith(
            name: _value('Name'),
            parentId: _parent,
            defaultUsername: _value('Default username'),
            defaultCredentialId: _credential,
            color: _value('Color'),
            defaults: base.defaults.copyWith(
              jumpHostId: _jump,
              proxyUrl: _value('Proxy URL'),
              keepaliveSecs: seconds == null ? null : int.parse(seconds),
              terminalTheme: _value('Terminal theme'),
              logHighlights: _fields['Log highlights (one per line)']!.text
                  .split('\n')
                  .where((s) => s.isNotEmpty)
                  .toList(),
            ),
            updatedAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
          ),
        );
    if (!mounted) return;
    if (result is Success<GroupEntity>) {
      Navigator.pop(context);
    } else {
      setState(() {
        _saving = false;
        _error = (result as Failure<GroupEntity>).failure.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final snap = ref.watch(vaultSnapshotControllerProvider).value;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.group == null ? 'Add group' : 'Edit group',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          for (final entry in _fields.entries)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: TextField(
                controller: entry.value,
                decoration: InputDecoration(labelText: entry.key),
                maxLines: entry.key.startsWith('Log') ? 3 : 1,
                keyboardType: entry.key == 'Keepalive seconds'
                    ? TextInputType.number
                    : null,
              ),
            ),
          _dropdown('Parent group', _parent, {
            for (final g in snap?.groups ?? <GroupEntity>[])
              if (g.id != widget.group?.id) g.id: g.name,
          }, (v) => _parent = v),
          _dropdown('Default credential', _credential, {
            for (final c in snap?.credentials ?? []) c.id: c.label,
          }, (v) => _credential = v),
          _dropdown('Jump host', _jump, {
            for (final h in snap?.hosts ?? <HostEntity>[]) h.id: h.label,
          }, (v) => _jump = v),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving...' : 'Save group'),
          ),
        ],
      ),
    );
  }

  Widget _dropdown(
    String label,
    String? value,
    Map<String, String> entries,
    ValueChanged<String?> onChanged,
  ) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: DropdownButtonFormField<String>(
      initialValue: entries.containsKey(value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        const DropdownMenuItem(value: null, child: Text('None')),
        for (final e in entries.entries)
          DropdownMenuItem(
            value: e.key,
            child: Text(e.value, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => setState(() => onChanged(v)),
    ),
  );
}
