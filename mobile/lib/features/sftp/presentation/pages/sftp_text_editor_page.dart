import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:sterm_mobile/core/widgets/destructive_confirm_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/core/widgets/data_state_views.dart';
import 'package:sterm_mobile/features/sftp/presentation/controllers/sftp_controller.dart';
import 'package:sterm_mobile/features/sftp/presentation/widgets/sftp_diff_sheet.dart';

/// Screen #12: Inline UTF-8 SFTP Config & Script Editor (5 MiB safety cap).
class SftpTextEditorPage extends ConsumerStatefulWidget {
  const SftpTextEditorPage({super.key, required this.remotePath});

  final String remotePath;

  @override
  ConsumerState<SftpTextEditorPage> createState() => _SftpTextEditorPageState();
}

class _SftpTextEditorPageState extends ConsumerState<SftpTextEditorPage> {
  final TextEditingController _editorCtrl = TextEditingController();
  String _originalText = '';
  bool _loading = true;
  bool _saving = false;
  bool _allowPop = false;
  String? _error;
  String? _sftpId;

  bool get _isDirty => _editorCtrl.text != _originalText;

  @override
  void initState() {
    super.initState();
    _sftpId = ref.read(sftpControllerProvider).handle?.sftpId;
    _loadFile();
  }

  @override
  void dispose() {
    _editorCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadFile() async {
    if (!_checkSession()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final res = await ref
        .read(sftpControllerProvider.notifier)
        .readText(widget.remotePath);
    if (!mounted) return;
    if (!_checkSession()) return;
    if (res is Success<String>) {
      _originalText = res.value;
      _editorCtrl.text = res.value;
      setState(() => _loading = false);
    } else if (res is Failure<String>) {
      setState(() {
        _loading = false;
        _error = res.failure.message;
      });
    }
  }

  Future<void> _reviewAndSave() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _saveReviewedContent();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveReviewedContent() async {
    if (!_checkSession()) return;
    final content = _editorCtrl.text;
    final latest = await ref
        .read(sftpControllerProvider.notifier)
        .readText(widget.remotePath);
    if (!mounted) return;
    if (latest is Failure<String>) {
      ref
          .read(appToastServiceProvider)
          .error(
            'Could not check remote file',
            description: latest.failure.message,
          );
      return;
    }
    final current = (latest as Success<String>).value;
    if (current != _originalText) {
      final replace = await DestructiveConfirmDialog.show(
        context,
        title: 'Remote file changed',
        targetLabel: widget.remotePath,
        impacts: const [
          'Another writer changed this file since you opened it. Review the latest remote version before replacing it.',
        ],
        confirmActionLabel: 'Review replacement',
      );
      if (!replace || !mounted) return;
    }
    final confirmed = await SftpDiffSheet.show(
      context,
      remotePath: widget.remotePath,
      originalText: current,
      modifiedText: content,
    );
    if (!confirmed || !mounted) return;
    if (!_checkSession()) return;

    final res = await ref
        .read(sftpControllerProvider.notifier)
        .writeText(widget.remotePath, content);
    if (!mounted) return;
    if (res is Success<void>) {
      setState(() => _originalText = content);
      ref
          .read(appToastServiceProvider)
          .success('Saved remote file', description: widget.remotePath);
    } else if (res is Failure<void>) {
      ref
          .read(appToastServiceProvider)
          .error(
            'Could not write remote file',
            description: res.failure.message,
          );
    }
  }

  bool _checkSession() {
    if (_sftpId != null &&
        ref.read(sftpControllerProvider).handle?.sftpId == _sftpId) {
      return true;
    }
    setState(() {
      _loading = false;
      _error = 'This SFTP session has closed. Reopen the file from its host.';
    });
    ref
        .read(appToastServiceProvider)
        .error('The SFTP session changed. No file was written.');
    return false;
  }

  Future<void> _compareLocal() async {
    try {
      final file = await FilePicker.pickFile(type: FileType.any);
      if (!mounted || file == null) return;
      if (file.path == null) return;
      final localFile = File(file.path!);
      if (await localFile.length() > 5 * 1024 * 1024) {
        if (!mounted) return;
        ref
            .read(appToastServiceProvider)
            .error('Choose a UTF-8 file smaller than 5 MiB');
        return;
      }
      final local = await localFile.readAsString();
      if (!mounted) return;
      final useLocal = await SftpDiffSheet.show(
        context,
        remotePath: widget.remotePath,
        originalText: _originalText,
        modifiedText: local,
        confirmLabel: 'Load into editor',
      );
      if (mounted && useLocal) setState(() => _editorCtrl.text = local);
    } on FormatException {
      if (!mounted) return;
      ref
          .read(appToastServiceProvider)
          .error('The selected file is not UTF-8 text');
    } on FileSystemException {
      if (!mounted) return;
      ref
          .read(appToastServiceProvider)
          .error('Could not read the selected file');
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    return PopScope(
      canPop: !_isDirty || _allowPop,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final discard = await DestructiveConfirmDialog.show(
          context,
          title: 'Discard unsaved edits?',
          targetLabel: widget.remotePath,
          impacts: const ['Edits have not been saved to the server.'],
          confirmActionLabel: 'Discard edits',
        );
        if (!mounted || !discard) return;
        setState(() => _allowPop = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.pop(context);
        });
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(widget.remotePath.split('/').last),
              Text(
                widget.remotePath,
                style: StermAppThemes.tabularMonoStyle.copyWith(
                  fontSize: 10.5,
                  color: tokens.textMuted,
                ),
              ),
            ],
          ),
          actions: <Widget>[
            IconButton(
              tooltip: 'Compare with local file',
              onPressed: _loading || _saving ? null : _compareLocal,
              icon: const Icon(Icons.compare_arrows),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                onPressed: _loading || _saving || !_isDirty
                    ? null
                    : _reviewAndSave,
                icon: const Icon(Icons.difference_outlined, size: 17),
                label: const Text('Review & Save'),
              ),
            ),
          ],
        ),
        body: _loading
            ? const LoadingStateView(label: 'Reading remote UTF-8 file...')
            : _error != null
            ? ErrorStateView(
                title: 'Cannot open file in editor',
                cause: _error!,
                retryLabel: 'Retry Read',
                onRetry: _loadFile,
              )
            : ColoredBox(
                color: tokens.terminalBg,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    readOnly: _saving,
                    controller: _editorCtrl,
                    expands: true,
                    maxLines: null,
                    minLines: null,
                    onChanged: (_) => setState(() {}),
                    style: StermAppThemes.tabularMonoStyle.copyWith(
                      fontSize: 13,
                      height: 1.45,
                      color: tokens.terminalFg,
                    ),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
