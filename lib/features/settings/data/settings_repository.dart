import '../domain/app_theme_preference.dart';

/// Persistence contract for local app preferences.
abstract class SettingsRepository {
  Stream<AppThemePreference> watchThemePreference();
  Future<AppThemePreference> getThemePreference();
  Future<void> setThemePreference(AppThemePreference preference);
}
