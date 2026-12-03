import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/theme/app_themes.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/features/settings/domain/entities/app_preferences_entity.dart';
import 'package:sterm_mobile/features/settings/presentation/controllers/settings_controller.dart';

/// Screen #20: Appearance, Terminal Typography, and Security Preferences Page.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.stermTokens;
    final prefs =
        ref.watch(settingsControllerProvider).value ??
        const AppPreferencesEntity();
    final ctrl = ref.read(settingsControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings & Appearance')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tokens.card,
              borderRadius: BorderRadius.circular(tokens.cardRadius),
              border: Border.all(color: tokens.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Design System Palette',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Terminal viewports stay dark in both themes to preserve ANSI 256-color contrast.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                SegmentedButton<AppThemeChoice>(
                  key: const Key('settings_theme_selector'),
                  segments: const <ButtonSegment<AppThemeChoice>>[
                    ButtonSegment<AppThemeChoice>(
                      value: AppThemeChoice.obsidianDark,
                      icon: Icon(Icons.dark_mode_outlined, size: 17),
                      label: Text('Obsidian Dark'),
                    ),
                    ButtonSegment<AppThemeChoice>(
                      value: AppThemeChoice.studioLight,
                      icon: Icon(Icons.light_mode_outlined, size: 17),
                      label: Text('Studio Light'),
                    ),
                  ],
                  selected: <AppThemeChoice>{prefs.themeChoice},
                  onSelectionChanged: (sel) => ctrl.updatePreferences(
                    (c) => c.copyWith(themeChoice: sel.first),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tokens.card,
              borderRadius: BorderRadius.circular(tokens.cardRadius),
              border: Border.all(color: tokens.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Terminal Emulation',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    const Expanded(child: Text('JetBrains Mono Font Size')),
                    const SizedBox(width: 12),
                    Text(
                      '${prefs.terminalFontSize.toStringAsFixed(1)} pt',
                      style: StermAppThemes.tabularMonoStyle.copyWith(
                        fontSize: 13,
                        color: tokens.accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                Slider(
                  min: 10,
                  max: 24,
                  divisions: 24,
                  value: prefs.terminalFontSize,
                  onChanged: (v) => ctrl.updatePreferences(
                    (c) => c.copyWith(terminalFontSize: v),
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: prefs.cursorBlink,
                    onChanged: (v) => ctrl.updatePreferences(
                      (c) => c.copyWith(cursorBlink: v),
                    ),
                    title: const Text('Always Show Terminal Cursor'),
                    subtitle: const Text(
                      'Keep block cursor visible when hardware keyboard is detached',
                    ),
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: prefs.autoReconnect,
                    onChanged: (v) => ctrl.updatePreferences(
                      (c) => c.copyWith(autoReconnect: v),
                    ),
                    title: const Text('Reconnect automatically'),
                    subtitle: const Text(
                      'Retry dropped sessions when the vault is unlocked. Typed commands are not replayed.',
                    ),
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: prefs.autoReconnectBanner,
                    onChanged: (v) => ctrl.updatePreferences(
                      (c) => c.copyWith(autoReconnectBanner: v),
                    ),
                    title: const Text('Session Reconnect Banner'),
                    subtitle: const Text(
                      'Show one-tap Reconnect bar when backgrounded sockets drop',
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tokens.card,
              borderRadius: BorderRadius.circular(tokens.cardRadius),
              border: Border.all(color: tokens.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'App & Screen Security',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<AutoLockTimeout>(
                  isExpanded: true,
                  initialValue: prefs.autoLockTimeout,
                  decoration: const InputDecoration(
                    labelText: 'Background Vault Auto-Lock',
                  ),
                  items: AutoLockTimeout.values
                      .map(
                        (item) => DropdownMenuItem<AutoLockTimeout>(
                          value: item,
                          child: Text(
                            item.displayLabel,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      ctrl.updatePreferences(
                        (c) => c.copyWith(autoLockTimeout: v),
                      );
                    }
                  },
                ),
                const SizedBox(height: 10),
                Material(
                  type: MaterialType.transparency,
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: prefs.screenSecurity,
                    onChanged: (v) => ctrl.updatePreferences(
                      (c) => c.copyWith(screenSecurity: v),
                    ),
                    title: const Text(
                      'Task Switcher Privacy Shield & FLAG_SECURE',
                    ),
                    subtitle: const Text(
                      'Block OS task-switcher screenshots and blur inactive frames',
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: tokens.card,
              borderRadius: BorderRadius.circular(tokens.cardRadius),
              border: Border.all(color: tokens.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Runtime Architecture',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 6),
                Text(
                  'Shared Rust Core: core-crypto | core-vault | core-ssh (russh 0.65) | core-sftp | core-sync',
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
    );
  }
}
