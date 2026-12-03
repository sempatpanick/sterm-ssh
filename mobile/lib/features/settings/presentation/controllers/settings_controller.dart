import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sterm_mobile/core/di/providers.dart';
import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/theme/design_tokens.dart';
import 'package:sterm_mobile/features/settings/domain/entities/app_preferences_entity.dart';

final settingsControllerProvider =
    AsyncNotifierProvider<SettingsController, AppPreferencesEntity>(
      SettingsController.new,
    );

class SettingsController extends AsyncNotifier<AppPreferencesEntity> {
  @override
  Future<AppPreferencesEntity> build() async {
    final result = await ref.watch(loadAppPreferencesProvider)();
    final prefs = switch (result) {
      Success<AppPreferencesEntity>(:final value) => value,
      Failure<AppPreferencesEntity>() => const AppPreferencesEntity(),
    };
    await ref
        .read(sensitiveClipboardServiceProvider)
        .setSecureScreen(enabled: prefs.screenSecurity);
    return prefs;
  }

  StermThemeVariant get themeVariant {
    final choice = state.value?.themeChoice ?? AppThemeChoice.obsidianDark;
    return choice == AppThemeChoice.studioLight
        ? StermThemeVariant.studioLight
        : StermThemeVariant.obsidianDark;
  }

  Future<void> updatePreferences(
    AppPreferencesEntity Function(AppPreferencesEntity current) updater,
  ) async {
    final current = state.value ?? const AppPreferencesEntity();
    final updated = updater(current);
    state = AsyncData<AppPreferencesEntity>(updated);
    await ref.read(saveAppPreferencesProvider)(updated);
    if (updated.screenSecurity != current.screenSecurity) {
      await ref
          .read(sensitiveClipboardServiceProvider)
          .setSecureScreen(enabled: updated.screenSecurity);
    }
  }
}
