import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/core/utils/extra_keys_encoder.dart';
import 'package:sterm_mobile/features/terminal/presentation/controllers/terminal_sessions_controller.dart';

/// Docked 44px touch modifier and VT100 control bar above the IME keyboard.
class ExtraKeysBar extends ConsumerWidget {
  const ExtraKeysBar({super.key, required this.onOpenSnippets});

  final VoidCallback onOpenSnippets;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.stermTokens;
    final mods = ref.watch(extraKeysControllerProvider);
    final sessionsCtrl = ref.read(terminalSessionsControllerProvider.notifier);

    return Container(
      key: const Key('terminal_extra_keys_bar'),
      height: 52,
      decoration: BoxDecoration(
        color: const Color(0xFF0E1726),
        border: Border(
          top: BorderSide(color: tokens.border.withValues(alpha: 0.7)),
        ),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        children: <Widget>[
          _KeyCap(
            key: const Key('extra_key_esc'),
            label: 'ESC',
            onTap: () => sessionsCtrl.sendExtraKey(ExtraKeyAction.escape),
          ),
          _KeyCap(
            key: const Key('extra_key_tab'),
            label: 'TAB',
            onTap: () => sessionsCtrl.sendExtraKey(ExtraKeyAction.tab),
          ),
          _KeyCap(
            key: const Key('extra_key_ctrl'),
            label: 'CTRL',
            latched: mods.ctrlLocked,
            onTap: () =>
                ref.read(extraKeysControllerProvider.notifier).toggleCtrl(),
          ),
          _KeyCap(
            key: const Key('extra_key_alt'),
            label: 'ALT',
            latched: mods.altLocked,
            onTap: () =>
                ref.read(extraKeysControllerProvider.notifier).toggleAlt(),
          ),
          _KeyCap(
            key: const Key('extra_key_ctrl_c'),
            label: '^C',
            onTap: () => sessionsCtrl.sendExtraKey(ExtraKeyAction.ctrlC),
          ),
          _KeyCap(
            label: '^D',
            onTap: () => sessionsCtrl.sendExtraKey(ExtraKeyAction.ctrlD),
          ),
          _KeyCap(
            label: '/',
            onTap: () => sessionsCtrl.sendExtraKey(ExtraKeyAction.slash),
          ),
          _KeyCap(
            label: '-',
            onTap: () => sessionsCtrl.sendExtraKey(ExtraKeyAction.dash),
          ),
          _KeyCap(
            label: '|',
            onTap: () => sessionsCtrl.sendExtraKey(ExtraKeyAction.pipe),
          ),
          _KeyCap(
            label: '~',
            onTap: () => sessionsCtrl.sendExtraKey(ExtraKeyAction.tilde),
          ),
          _KeyCap(
            label: 'UP',
            icon: Icons.keyboard_arrow_up_rounded,
            onTap: () => sessionsCtrl.sendExtraKey(ExtraKeyAction.arrowUp),
          ),
          _KeyCap(
            label: 'DOWN',
            icon: Icons.keyboard_arrow_down_rounded,
            onTap: () => sessionsCtrl.sendExtraKey(ExtraKeyAction.arrowDown),
          ),
          _KeyCap(
            label: 'LEFT',
            icon: Icons.keyboard_arrow_left_rounded,
            onTap: () => sessionsCtrl.sendExtraKey(ExtraKeyAction.arrowLeft),
          ),
          _KeyCap(
            label: 'RIGHT',
            icon: Icons.keyboard_arrow_right_rounded,
            onTap: () => sessionsCtrl.sendExtraKey(ExtraKeyAction.arrowRight),
          ),
          _KeyCap(
            label: 'HOME',
            onTap: () => sessionsCtrl.sendExtraKey(ExtraKeyAction.home),
          ),
          _KeyCap(
            label: 'END',
            onTap: () => sessionsCtrl.sendExtraKey(ExtraKeyAction.end),
          ),
          _KeyCap(
            label: 'PGUP',
            onTap: () => sessionsCtrl.sendExtraKey(ExtraKeyAction.pageUp),
          ),
          _KeyCap(
            label: 'PGDN',
            onTap: () => sessionsCtrl.sendExtraKey(ExtraKeyAction.pageDown),
          ),
          _KeyCap(
            label: 'PASTE',
            onTap: () async {
              final clip = await Clipboard.getData(Clipboard.kTextPlain);
              if (clip?.text != null && clip!.text!.isNotEmpty) {
                await sessionsCtrl.sendRawString(clip.text!);
              }
            },
          ),
          _KeyCap(
            key: const Key('extra_key_snippets'),
            label: 'SNIP',
            onTap: onOpenSnippets,
          ),
        ],
      ),
    );
  }
}

class _KeyCap extends StatelessWidget {
  const _KeyCap({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.latched = false,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool latched;

  @override
  Widget build(BuildContext context) {
    const cyan = Color(0xFF38BDF8);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2.5),
      child: Semantics(
        button: true,
        toggled: latched,
        label: 'Terminal key $label',
        child: Material(
          color: latched ? cyan : const Color(0xFF161F30),
          borderRadius: BorderRadius.circular(4),
          child: InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Center(
                  child: icon != null
                      ? Icon(
                          icon,
                          size: 18,
                          color: latched
                              ? const Color(0xFF00283B)
                              : const Color(0xFFF8FAFC),
                        )
                      : Text(
                          label,
                          style: StermAppThemes.tabularMonoStyle.copyWith(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: latched
                                ? const Color(0xFF00283B)
                                : const Color(0xFFF8FAFC),
                          ),
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
