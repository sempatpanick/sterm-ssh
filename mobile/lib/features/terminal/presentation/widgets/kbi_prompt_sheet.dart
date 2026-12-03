import 'package:flutter/material.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/features/terminal/domain/entities/terminal_entities.dart';

/// Screen #8: Multi-Prompt Keyboard-Interactive (TOTP / PAM / Duo 2FA) Challenge Sheet.
class KbiPromptSheet extends StatefulWidget {
  const KbiPromptSheet({
    super.key,
    required this.challenge,
    required this.onSubmit,
  });

  final KbiChallengeEntity challenge;
  final ValueChanged<List<String>?> onSubmit;

  @override
  State<KbiPromptSheet> createState() => _KbiPromptSheetState();
}

class _KbiPromptSheetState extends State<KbiPromptSheet> {
  late List<TextEditingController> _controllers;

  @override
  void initState() {
    super.initState();
    _initControllers();
  }

  @override
  void didUpdateWidget(covariant KbiPromptSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.challenge.challengeId != widget.challenge.challengeId) {
      for (final c in _controllers) {
        c.dispose();
      }
      _initControllers();
    }
  }

  void _initControllers() {
    _controllers = List<TextEditingController>.generate(
      widget.challenge.prompts.length,
      (_) => TextEditingController(),
    );
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    widget.onSubmit(_controllers.map((c) => c.text).toList(growable: false));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.stermTokens;
    final c = widget.challenge;

    return Container(
      key: const Key('kbi_prompt_sheet'),
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: tokens.elevated,
        borderRadius: BorderRadius.circular(tokens.sheetRadius),
        border: Border.all(color: tokens.accent),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.phonelink_lock_rounded,
                color: tokens.accent,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  c.name.isNotEmpty
                      ? c.name
                      : 'Interactive Authentication (${c.endpointDisplay})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          if (c.instructions.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(c.instructions, style: Theme.of(context).textTheme.bodyMedium),
          ],
          const SizedBox(height: 14),
          for (var i = 0; i < c.prompts.length; i++) ...<Widget>[
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                key: Key('kbi_prompt_input_$i'),
                controller: _controllers[i],
                autofocus: i == 0,
                obscureText: !c.prompts[i].echo,
                style: StermAppThemes.tabularMonoStyle.copyWith(
                  fontSize: 13.5,
                  color: tokens.textPrimary,
                ),
                textInputAction: i == c.prompts.length - 1
                    ? TextInputAction.done
                    : TextInputAction.next,
                onSubmitted: i == c.prompts.length - 1
                    ? (_) => _submit()
                    : null,
                decoration: InputDecoration(labelText: c.prompts[i].prompt),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Expanded(
                child: OutlinedButton(
                  key: const Key('kbi_cancel_btn'),
                  onPressed: () => widget.onSubmit(null),
                  child: const Text('Cancel Login'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  key: const Key('kbi_submit_btn'),
                  onPressed: _submit,
                  child: const Text('Submit Verification'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
