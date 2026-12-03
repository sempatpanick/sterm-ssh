import 'package:sterm_mobile/core/error/result.dart';
import 'package:sterm_mobile/features/settings/domain/entities/app_preferences_entity.dart';

abstract interface class SettingsRepository {
  Future<Result<AppPreferencesEntity>> loadPreferences();
  Future<Result<AppPreferencesEntity>> savePreferences(
    AppPreferencesEntity preferences,
  );
}

class LoadAppPreferences {
  const LoadAppPreferences(this._repo);
  final SettingsRepository _repo;

  Future<Result<AppPreferencesEntity>> call() => _repo.loadPreferences();
}

class SaveAppPreferences {
  const SaveAppPreferences(this._repo);
  final SettingsRepository _repo;

  Future<Result<AppPreferencesEntity>> call(AppPreferencesEntity preferences) =>
      _repo.savePreferences(preferences);
}
