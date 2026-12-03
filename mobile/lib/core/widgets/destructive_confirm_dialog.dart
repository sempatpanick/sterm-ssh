import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';

/// Shared destructive confirmation modal (Screen #21) with explicit impact list
/// and optional type-to-confirm guard for high-blast-radius actions.
class DestructiveConfirmDialog extends StatefulWidget {
  const DestructiveConfirmDialog({
    super.key,
    required this.title,
    required this.targetLabel,
    required this.impacts,
    required this.confirmActionLabel,
    this.requireTypedConfirmation = false,
  });

  final String title;
  final String targetLabel;
  final List<String> impacts;
  final String confirmActionLabel;
  final bool requireTypedConfirmation;

  static Future<bool> show(
    BuildContext context, {
    required String title,
    required String targetLabel,
    required List<String> impacts,
    required String confirmActionLabel,
    bool requireTypedConfirmation = false,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => DestructiveConfirmDialog(
        title: title,
        targetLabel: targetLabel,
        impacts: impacts,
        confirmActionLabel: confirmActionLabel,
        requireTypedConfirmation: requireTypedConfirmation,
      ),
    );
    return confirmed ?? false;
  }

  @override
  State<DestructiveConfirmDialog> createState() =>
      _DestructiveConfirmDialogState();
}

class _DestructiveConfirmDialogState extends State<DestructiveConfirmDialog> {
  final TextEditingController _typedController = TextEditingController();

  bool get _canConfirm {
    if (!widget.requireTypedConfirmation) {
      return true;
    }
    return _typedController.text.trim() == widget.targetLabel.trim();
  }

  @override
  void dispose() {
    _typedController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).pop(false),
      },
      child: AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        title: Row(
          children: <Widget>[
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: tokens.statusDanger.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(tokens.controlRadius),
              ),
              child: Icon(
                Icons.warning_amber_rounded,
                color: tokens.statusDanger,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                widget.title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.ground,
                    borderRadius: BorderRadius.circular(tokens.controlRadius),
                    border: Border.all(color: tokens.border),
                  ),
                  child: Text(
                    widget.targetLabel,
                    style: StermAppThemes.tabularMonoStyle.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                ...widget.impacts.map(
                  (impact) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: tokens.statusDanger,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            impact,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (widget.requireTypedConfirmation) ...<Widget>[
                  const SizedBox(height: 12),
                  Text(
                    'Type "${widget.targetLabel}" to confirm:',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: tokens.textSecondary),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('destructive_confirm_input'),
                    controller: _typedController,
                    autofocus: true,
                    style: StermAppThemes.tabularMonoStyle.copyWith(
                      fontSize: 13,
                      color: tokens.textPrimary,
                    ),
                    decoration: InputDecoration(hintText: widget.targetLabel),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) {
                      if (_canConfirm) {
                        Navigator.of(context).pop(true);
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: <Widget>[
          OutlinedButton(
            key: const Key('destructive_cancel_btn'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep It'),
          ),
          FilledButton(
            key: const Key('destructive_confirm_btn'),
            style: FilledButton.styleFrom(
              backgroundColor: tokens.statusDanger,
              foregroundColor: tokens.variant == StermThemeVariant.obsidianDark
                  ? const Color(0xFF280505)
                  : Colors.white,
            ),
            onPressed: _canConfirm
                ? () => Navigator.of(context).pop(true)
                : null,
            child: Text(widget.confirmActionLabel),
          ),
        ],
      ),
    );
  }
}
