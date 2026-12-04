import '../domain/app_color_theme.dart';
import '../domain/app_theme_preference.dart';

/// Persistence contract for local app preferences.
abstract class SettingsRepository {
  Stream<AppThemePreference> watchThemePreference();
  Future<AppThemePreference> getThemePreference();
  Future<void> setThemePreference(AppThemePreference preference);

  Stream<AppColorTheme> watchColorTheme();
  Future<AppColorTheme> getColorTheme();
  Future<void> setColorTheme(AppColorTheme theme);
}
