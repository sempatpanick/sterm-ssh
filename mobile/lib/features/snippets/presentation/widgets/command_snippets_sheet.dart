import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/core/widgets/destructive_confirm_dialog.dart';
import 'package:sterm_mobile/features/snippets/domain/entities/command_snippet_entity.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';

/// Screen #10: Command Snippets Library & Quick-Insert Sheet.
class CommandSnippetsSheet extends ConsumerStatefulWidget {
  const CommandSnippetsSheet({
    super.key,
    this.activeHostId,
    required this.onRunSnippet,
  });

  final String? activeHostId;
  final void Function(String command, {required bool executeImmediately})
  onRunSnippet;

  static Future<void> show(
    BuildContext context, {
    String? activeHostId,
    required void Function(String command, {required bool executeImmediately})
    onRunSnippet,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CommandSnippetsSheet(
        activeHostId: activeHostId,
        onRunSnippet: onRunSnippet,
      ),
    );
  }

  @override
  ConsumerState<CommandSnippetsSheet> createState() =>
      _CommandSnippetsSheetState();
}

class _CommandSnippetsSheetState extends ConsumerState<CommandSnippetsSheet> {
  String _query = '';

  Future<void> _openEditor([CommandSnippetEntity? existing]) async {
    final labelCtrl = TextEditingController(text: existing?.label ?? '');
    final groupCtrl = TextEditingController(text: existing?.group ?? '');
    final cmdCtrl = TextEditingController(text: existing?.command ?? '');
    var pinned = existing?.pinned ?? false;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(
            existing == null ? 'New Command Snippet' : 'Edit Snippet',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextField(
                  controller: labelCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Label',
                    hintText: 'Tail Kubernetes pod logs',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: groupCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Category (optional)',
                    hintText: 'Kubernetes',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: cmdCtrl,
                  maxLines: 3,
                  style: StermAppThemes.tabularMonoStyle.copyWith(
                    fontSize: 12.5,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Shell command',
                    hintText: 'kubectl get pods -A -o wide',
                  ),
                ),
                const SizedBox(height: 6),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: pinned,
                  onChanged: (v) => setModalState(() => pinned = v ?? false),
                  title: const Text('Pin to top of snippets'),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            OutlinedButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save Snippet'),
            ),
          ],
        ),
      ),
    );

    final label = labelCtrl.text.trim();
    final group = groupCtrl.text.trim();
    final cmd = cmdCtrl.text.trim();
    labelCtrl.dispose();
    groupCtrl.dispose();
    cmdCtrl.dispose();
    if (saved != true || cmd.isEmpty) return;

    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final entity = CommandSnippetEntity(
      id: existing?.id ?? 'snip-${DateTime.now().microsecondsSinceEpoch}',
      label: label.isEmpty ? null : label,
      group: group.isEmpty ? null : group,
      command: cmd,
      hostId: existing?.hostId,
      pinned: pinned,
      useCount: existing?.useCount ?? 0,
      lastUsedAt: existing?.lastUsedAt ?? now,
      updatedAt: now,
    );
    final res = await ref.read(upsertSnippetProvider)(entity);
    if (res is Success<CommandSnippetEntity>) {
      await ref.read(vaultSnapshotControllerProvider.notifier).reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    final snap = ref.watch(vaultSnapshotControllerProvider).value;
    final all = snap?.commands ?? const <CommandSnippetEntity>[];
    final q = _query.trim().toLowerCase();
    final filtered =
        all.where((s) {
          if (q.isEmpty) return true;
          return s.command.toLowerCase().contains(q) ||
              (s.label?.toLowerCase().contains(q) ?? false) ||
              (s.group?.toLowerCase().contains(q) ?? false);
        }).toList()..sort((a, b) {
          if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
          return b.useCount.compareTo(a.useCount);
        });

    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.code_rounded, color: tokens.accent, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Command Snippets (${all.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _openEditor(),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('New Snippet'),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: 'Filter snippets by command or category...',
                prefixIcon: Icon(Icons.search_rounded, size: 18),
              ),
            ),
            const SizedBox(height: 12),
            if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Text(
                  all.isEmpty
                      ? 'Save reusable systemctl, kubectl, or docker commands to run with one tap.'
                      : 'No snippets matched "$_query".',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    return Container(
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
                                Row(
                                  children: <Widget>[
                                    if (item.pinned) ...<Widget>[
                                      Icon(
                                        Icons.push_pin_rounded,
                                        size: 14,
                                        color: tokens.accent,
                                      ),
                                      const SizedBox(width: 4),
                                    ],
                                    Expanded(
                                      child: Text(
                                        item.displayTitle,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  item.command,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: StermAppThemes.tabularMonoStyle
                                      .copyWith(
                                        fontSize: 11.5,
                                        color: tokens.accent,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Insert without newline',
                            onPressed: () {
                              ref.read(recordSnippetUsageProvider)(
                                command: item.command,
                                hostId: widget.activeHostId,
                              );
                              Navigator.of(context).pop();
                              widget.onRunSnippet(
                                item.command,
                                executeImmediately: false,
                              );
                            },
                            icon: const Icon(Icons.input_rounded, size: 19),
                          ),
                          IconButton(
                            tooltip: 'Run snippet now',
                            onPressed: () {
                              ref.read(recordSnippetUsageProvider)(
                                command: item.command,
                                hostId: widget.activeHostId,
                              );
                              Navigator.of(context).pop();
                              widget.onRunSnippet(
                                item.command,
                                executeImmediately: true,
                              );
                            },
                            icon: Icon(
                              Icons.play_arrow_rounded,
                              color: tokens.statusOnline,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Delete snippet',
                            onPressed: () async {
                              final ok = await DestructiveConfirmDialog.show(
                                context,
                                title: 'Delete Snippet',
                                targetLabel: item.displayTitle,
                                impacts: const <String>[
                                  'Removes this command snippet from your vault.',
                                ],
                                confirmActionLabel: 'Delete Snippet',
                              );
                              if (ok) {
                                await ref.read(deleteSnippetProvider)(item.id);
                                await ref
                                    .read(
                                      vaultSnapshotControllerProvider.notifier,
                                    )
                                    .reload();
                              }
                            },
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 19,
                              color: tokens.statusDanger,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
