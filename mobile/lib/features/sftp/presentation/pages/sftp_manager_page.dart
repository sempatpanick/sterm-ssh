import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sterm_mobile/core/router/shell_navigation_intents.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/core/utils/formatters.dart';
import 'package:sterm_mobile/core/widgets/adaptive_shell_scaffold.dart';
import 'package:sterm_mobile/core/widgets/data_state_views.dart';
import 'package:sterm_mobile/core/widgets/destructive_confirm_dialog.dart';
import 'package:sterm_mobile/features/hosts/domain/entities/host_entity.dart';
import 'package:sterm_mobile/features/sftp/domain/entities/sftp_entities.dart';
import 'package:sterm_mobile/features/sftp/presentation/controllers/sftp_controller.dart';
import 'package:sterm_mobile/features/sftp/presentation/widgets/sftp_chmod_sheet.dart';
import 'package:sterm_mobile/features/vault/presentation/controllers/vault_controller.dart';

/// Screen #11: Responsive Dual-Pane / Toggleable SFTP File Manager & Transfer Queue.
class SftpManagerPage extends ConsumerStatefulWidget {
  const SftpManagerPage({super.key});

  @override
  ConsumerState<SftpManagerPage> createState() => _SftpManagerPageState();
}

class _SftpManagerPageState extends ConsumerState<SftpManagerPage> {
  bool _showLocalOnPhone = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _consumePendingIntent(),
    );
  }

  void _consumePendingIntent() {
    final intent = ref.read(shellNavigationIntentProvider);
    if (intent is OpenHostSftpIntent) {
      ref.read(shellNavigationIntentProvider.notifier).consume();
      ref.read(sftpControllerProvider.notifier).connectHost(intent.hostId);
    }
  }

  Future<void> _pickAndUpload() async {
    final handle = ref.read(sftpControllerProvider).handle;
    final file = await FilePicker.pickFile(type: FileType.any);
    if (!mounted ||
        file?.path == null ||
        handle != ref.read(sftpControllerProvider).handle) {
      return;
    }
    ref
        .read(sftpControllerProvider.notifier)
        .startUpload(file!.path!, file.name);
  }

  Future<void> _promptMkdir() async {
    final handle = ref.read(sftpControllerProvider).handle;
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Remote Directory'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Folder name'),
        ),
        actions: <Widget>[
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: const Text('Create Folder'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (mounted &&
        handle == ref.read(sftpControllerProvider).handle &&
        name != null &&
        name.trim().isNotEmpty) {
      await ref.read(sftpControllerProvider.notifier).mkdir(name);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<ShellNavigationIntent?>(shellNavigationIntentProvider, (
      _,
      next,
    ) {
      if (next is OpenHostSftpIntent) {
        _consumePendingIntent();
      }
    });

    final tokens = context.stermTokens;
    final sftp = ref.watch(sftpControllerProvider);
    final hosts =
        ref.watch(vaultSnapshotControllerProvider).value?.hosts ??
        const <HostEntity>[];

    if (sftp.connecting) {
      return const LoadingStateView(label: 'Opening SFTP subsystem channel...');
    }

    if (sftp.handle == null) {
      if (sftp.error != null) {
        return ErrorStateView(
          title: 'SFTP Connection Failed',
          cause: sftp.error!,
          retryLabel: 'Choose Host',
          onRetry: () => ref.read(sftpControllerProvider.notifier).disconnect(),
        );
      }
      return EmptyStateView(
        icon: Icons.folder_shared_outlined,
        title: 'Connect SFTP File Manager',
        description: hosts.isEmpty
            ? 'Add an SSH server first to browse remote directories, edit configs, and transfer files.'
            : 'Select a host to open an encrypted SFTP session (shares existing SSH transport automatically).',
        primaryActionLabel: hosts.isEmpty ? 'Go to Hosts' : 'Select SSH Host',
        onPrimaryAction: () async {
          if (hosts.isEmpty) {
            context.go('/hosts');
            return;
          }
          final chosen = await showModalBottomSheet<HostEntity>(
            context: context,
            useSafeArea: true,
            builder: (ctx) => ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                Text(
                  'Open SFTP Session',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                for (final h in hosts)
                  ListTile(
                    leading: const Icon(Icons.dns_outlined),
                    title: Text(h.label),
                    subtitle: Text(h.endpointDisplay),
                    onTap: () => Navigator.of(ctx).pop(h),
                  ),
              ],
            ),
          );
          if (chosen != null) {
            await ref
                .read(sftpControllerProvider.notifier)
                .connectHost(chosen.id);
          }
        },
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide =
            constraints.maxWidth >= AdaptiveShellScaffold.wideBreakpoint;
        return Column(
          children: <Widget>[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: tokens.card,
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.cloud_done_outlined,
                    color: tokens.accent,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      sftp.handle!.hostLabel,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  if (!isWide)
                    SegmentedButton<bool>(
                      segments: const <ButtonSegment<bool>>[
                        ButtonSegment<bool>(
                          value: false,
                          label: Text('Remote'),
                        ),
                        ButtonSegment<bool>(value: true, label: Text('Local')),
                      ],
                      selected: <bool>{_showLocalOnPhone},
                      onSelectionChanged: (s) =>
                          setState(() => _showLocalOnPhone = s.first),
                    ),
                  IconButton(
                    tooltip: 'Upload file to remote directory',
                    onPressed: _pickAndUpload,
                    icon: const Icon(Icons.upload_file_rounded),
                  ),
                  IconButton(
                    tooltip: 'New remote folder',
                    onPressed: _promptMkdir,
                    icon: const Icon(Icons.create_new_folder_outlined),
                  ),
                  IconButton(
                    tooltip: 'Close SFTP session',
                    onPressed: () =>
                        ref.read(sftpControllerProvider.notifier).disconnect(),
                    icon: const Icon(Icons.link_off_rounded),
                  ),
                ],
              ),
            ),
            Expanded(
              child: isWide
                  ? Row(
                      children: <Widget>[
                        Expanded(
                          child: _DirectoryPane(
                            title: 'REMOTE SERVER',
                            path: sftp.remotePath,
                            entries: sftp.remoteEntries,
                            loading: sftp.loadingRemote,
                            isRemote: true,
                            onNavigateUp: () =>
                                _goParentRemote(sftp.remotePath),
                            onRefresh: () => ref
                                .read(sftpControllerProvider.notifier)
                                .loadRemoteDirectory(sftp.remotePath),
                          ),
                        ),
                        VerticalDivider(
                          width: 1,
                          color: tokens.border.withValues(alpha: 0.55),
                        ),
                        Expanded(
                          child: _DirectoryPane(
                            title: 'LOCAL SANDBOX',
                            path: sftp.localPath,
                            entries: sftp.localEntries,
                            loading: sftp.loadingLocal,
                            isRemote: false,
                            onNavigateUp: () => ref
                                .read(sftpControllerProvider.notifier)
                                .loadLocalDirectory('${sftp.localPath}/..'),
                            onRefresh: () => ref
                                .read(sftpControllerProvider.notifier)
                                .loadLocalDirectory(sftp.localPath),
                          ),
                        ),
                      ],
                    )
                  : _showLocalOnPhone
                  ? _DirectoryPane(
                      title: 'LOCAL SANDBOX',
                      path: sftp.localPath,
                      entries: sftp.localEntries,
                      loading: sftp.loadingLocal,
                      isRemote: false,
                      onNavigateUp: () => ref
                          .read(sftpControllerProvider.notifier)
                          .loadLocalDirectory('${sftp.localPath}/..'),
                      onRefresh: () => ref
                          .read(sftpControllerProvider.notifier)
                          .loadLocalDirectory(sftp.localPath),
                    )
                  : _DirectoryPane(
                      title: 'REMOTE SERVER',
                      path: sftp.remotePath,
                      entries: sftp.remoteEntries,
                      loading: sftp.loadingRemote,
                      isRemote: true,
                      onNavigateUp: () => _goParentRemote(sftp.remotePath),
                      onRefresh: () => ref
                          .read(sftpControllerProvider.notifier)
                          .loadRemoteDirectory(sftp.remotePath),
                    ),
            ),
            if (sftp.transfers.isNotEmpty)
              Container(
                constraints: const BoxConstraints(maxHeight: 150),
                decoration: BoxDecoration(
                  color: tokens.card,
                  border: Border(top: BorderSide(color: tokens.border)),
                ),
                child: ListView.builder(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  itemCount: sftp.transfers.length,
                  itemBuilder: (context, index) {
                    final tr = sftp.transfers[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            tr.direction == TransferDirection.upload
                                ? Icons.north_east_rounded
                                : Icons.south_west_rounded,
                            size: 16,
                            color: tokens.accent,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  '${tr.fileName} (${formatBytes(tr.bytesTransferred)} / ${formatBytes(tr.totalBytes)})',
                                  style: StermAppThemes.tabularMonoStyle
                                      .copyWith(
                                        fontSize: 11.5,
                                        color: tokens.textPrimary,
                                      ),
                                ),
                                const SizedBox(height: 3),
                                LinearProgressIndicator(
                                  value: tr.status == TransferStatus.running
                                      ? tr.fraction
                                      : 1,
                                  minHeight: 4,
                                ),
                              ],
                            ),
                          ),
                          if (tr.status == TransferStatus.running)
                            IconButton(
                              tooltip: 'Cancel transfer',
                              onPressed: () => ref
                                  .read(sftpControllerProvider.notifier)
                                  .cancelTransfer(tr.transferId),
                              icon: const Icon(Icons.cancel_outlined, size: 18),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  void _goParentRemote(String current) {
    if (current == '/' || current.isEmpty) return;
    final trimmed = current.endsWith('/')
        ? current.substring(0, current.length - 1)
        : current;
    final idx = trimmed.lastIndexOf('/');
    final parent = idx <= 0 ? '/' : trimmed.substring(0, idx);
    ref.read(sftpControllerProvider.notifier).loadRemoteDirectory(parent);
  }
}

class _DirectoryPane extends ConsumerWidget {
  const _DirectoryPane({
    required this.title,
    required this.path,
    required this.entries,
    required this.loading,
    required this.isRemote,
    required this.onNavigateUp,
    required this.onRefresh,
  });

  final String title;
  final String path;
  final List<FileEntryEntity> entries;
  final bool loading;
  final bool isRemote;
  final VoidCallback onNavigateUp;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.stermTokens;
    return Column(
      children: <Widget>[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          color: tokens.elevated,
          child: Row(
            children: <Widget>[
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Parent directory',
                onPressed: onNavigateUp,
                icon: const Icon(Icons.arrow_upward_rounded, size: 17),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: StermAppThemes.tabularMonoStyle.copyWith(
                        fontSize: 10,
                        color: tokens.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      path,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: StermAppThemes.tabularMonoStyle.copyWith(
                        fontSize: 12,
                        color: tokens.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'Refresh directory',
                onPressed: onRefresh,
                icon: const Icon(Icons.refresh_rounded, size: 18),
              ),
            ],
          ),
        ),
        Expanded(
          child: loading
              ? const LoadingStateView(label: 'Listing directory...')
              : entries.isEmpty
              ? const EmptyStateView(
                  icon: Icons.folder_open_rounded,
                  title: 'Empty directory',
                  description: 'No files or subdirectories in this path.',
                )
              : ListView.separated(
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, idx) {
                    final item = entries[idx];
                    return ListTile(
                      dense: true,
                      leading: Icon(
                        item.isDir
                            ? Icons.folder_rounded
                            : Icons.insert_drive_file_outlined,
                        color: item.isDir
                            ? tokens.accent
                            : tokens.textSecondary,
                      ),
                      title: Text(
                        item.name,
                        style: StermAppThemes.tabularMonoStyle.copyWith(
                          fontSize: 12.5,
                          color: tokens.textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        item.isDir
                            ? 'DIR | ${formatUnixModeRwx(item.permissions)}'
                            : '${formatBytes(item.size)} | ${formatUnixModeRwx(item.permissions)}',
                        style: StermAppThemes.tabularMonoStyle.copyWith(
                          fontSize: 10.5,
                          color: tokens.textMuted,
                        ),
                      ),
                      onTap: () {
                        if (item.isDir) {
                          if (isRemote) {
                            ref
                                .read(sftpControllerProvider.notifier)
                                .loadRemoteDirectory(item.path);
                          } else {
                            ref
                                .read(sftpControllerProvider.notifier)
                                .loadLocalDirectory(item.path);
                          }
                        } else if (isRemote) {
                          context.push(
                            '/sftp/edit?path=${Uri.encodeComponent(item.path)}',
                          );
                        } else {
                          SharePlus.instance.share(
                            ShareParams(files: <XFile>[XFile(item.path)]),
                          );
                        }
                      },
                      trailing: isRemote
                          ? PopupMenuButton<String>(
                              tooltip: 'File actions',
                              onSelected: (action) async {
                                final handle = ref
                                    .read(sftpControllerProvider)
                                    .handle;
                                bool sameSession() =>
                                    context.mounted &&
                                    handle != null &&
                                    ref.read(sftpControllerProvider).handle ==
                                        handle;
                                switch (action) {
                                  case 'download':
                                    ref
                                        .read(sftpControllerProvider.notifier)
                                        .startDownload(item);
                                  case 'edit':
                                    context.push(
                                      '/sftp/edit?path=${Uri.encodeComponent(item.path)}',
                                    );
                                  case 'rename':
                                    final controller = TextEditingController(
                                      text: item.name,
                                    );
                                    final name = await showDialog<String>(
                                      context: context,
                                      builder: (ctx) => AlertDialog(
                                        title: const Text('Rename remote path'),
                                        content: TextField(
                                          controller: controller,
                                          autofocus: true,
                                          decoration: const InputDecoration(
                                            labelText: 'New name',
                                          ),
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () => Navigator.pop(ctx),
                                            child: const Text('Cancel'),
                                          ),
                                          FilledButton(
                                            onPressed: () => Navigator.pop(
                                              ctx,
                                              controller.text,
                                            ),
                                            child: const Text('Rename'),
                                          ),
                                        ],
                                      ),
                                    );
                                    controller.dispose();
                                    if (name != null && sameSession()) {
                                      await ref
                                          .read(sftpControllerProvider.notifier)
                                          .renameEntry(item, name);
                                    }
                                  case 'chmod':
                                    final mode = await SftpChmodSheet.show(
                                      context,
                                      fileName: item.name,
                                      initialMode: item.permissions ?? 0x1a4,
                                    );
                                    if (mode != null && sameSession()) {
                                      await ref
                                          .read(sftpControllerProvider.notifier)
                                          .chmodEntry(item, mode);
                                    }
                                  case 'delete':
                                    final ok =
                                        await DestructiveConfirmDialog.show(
                                          context,
                                          title: 'Delete Remote Path',
                                          targetLabel: item.path,
                                          impacts: const <String>[
                                            'Permanently deletes this remote file or empty directory over SFTP.',
                                          ],
                                          confirmActionLabel: 'Delete Remote',
                                        );
                                    if (ok && sameSession()) {
                                      await ref
                                          .read(sftpControllerProvider.notifier)
                                          .deleteEntry(item);
                                    }
                                }
                              },
                              itemBuilder: (_) => <PopupMenuEntry<String>>[
                                if (!item.isDir) ...<PopupMenuEntry<String>>[
                                  const PopupMenuItem<String>(
                                    value: 'download',
                                    child: Text('Download to Sandbox'),
                                  ),
                                  const PopupMenuItem<String>(
                                    value: 'edit',
                                    child: Text('Edit UTF-8 Text'),
                                  ),
                                ],
                                const PopupMenuItem<String>(
                                  value: 'rename',
                                  child: Text('Rename'),
                                ),
                                const PopupMenuItem<String>(
                                  value: 'chmod',
                                  child: Text('Permissions (chmod)'),
                                ),
                                const PopupMenuItem<String>(
                                  value: 'delete',
                                  child: Text('Delete'),
                                ),
                              ],
                            )
                          : IconButton(
                              tooltip: 'Upload to remote folder',
                              onPressed: item.isDir
                                  ? null
                                  : () => ref
                                        .read(sftpControllerProvider.notifier)
                                        .startUpload(item.path, item.name),
                              icon: const Icon(Icons.cloud_upload_outlined),
                            ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
