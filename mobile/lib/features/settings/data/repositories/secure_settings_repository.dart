import 'dart:convert';

import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/core/platform/secure_key_store.dart';
import 'package:sterm_mobile/features/settings/domain/entities/app_preferences_entity.dart';
import 'package:sterm_mobile/features/settings/domain/repositories/settings_repository.dart';

class SecureSettingsRepository implements SettingsRepository {
  const SecureSettingsRepository(this._keyStore);

  final SecureKeyStore _keyStore;

  @override
  Future<Result<AppPreferencesEntity>> loadPreferences() async {
    try {
      final raw = await _keyStore.read(FlutterSecureKeyStore.appPrefsSlot);
      if (raw == null || raw.isEmpty) {
        return const Success<AppPreferencesEntity>(AppPreferencesEntity());
      }
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return Success<AppPreferencesEntity>(
        AppPreferencesEntity(
          themeChoice: AppThemeChoice.values.firstWhere(
            (e) => e.name == map['themeChoice'],
            orElse: () => AppThemeChoice.obsidianDark,
          ),
          terminalFontSize:
              ((map['terminalFontSize'] as num?)?.toDouble() ?? 13.5).clamp(
                10.0,
                24.0,
              ),
          cursorBlink: map['cursorBlink'] as bool? ?? false,
          autoLockTimeout: AutoLockTimeout.values.firstWhere(
            (e) => e.name == map['autoLockTimeout'],
            orElse: () => AutoLockTimeout.fiveMinutes,
          ),
          autoReconnectBanner: map['autoReconnectBanner'] as bool? ?? true,
          autoReconnect: map['autoReconnect'] as bool? ?? false,
          screenSecurity: map['screenSecurity'] as bool? ?? true,
        ),
      );
    } catch (_) {
      return const Success<AppPreferencesEntity>(AppPreferencesEntity());
    }
  }

  @override
  Future<Result<AppPreferencesEntity>> savePreferences(
    AppPreferencesEntity preferences,
  ) async {
    final encoded = jsonEncode(<String, Object?>{
      'themeChoice': preferences.themeChoice.name,
      'terminalFontSize': preferences.terminalFontSize,
      'cursorBlink': preferences.cursorBlink,
      'autoLockTimeout': preferences.autoLockTimeout.name,
      'autoReconnectBanner': preferences.autoReconnectBanner,
      'autoReconnect': preferences.autoReconnect,
      'screenSecurity': preferences.screenSecurity,
    });
    await _keyStore.write(FlutterSecureKeyStore.appPrefsSlot, encoded);
    return Success<AppPreferencesEntity>(preferences);
  }
}
