import 'package:flutter/material.dart';

/// User-selectable app theme preference persisted locally in SQLite.
enum AppThemePreference { system, light, dark }

extension AppThemePreferenceX on AppThemePreference {
  String get storageValue => switch (this) {
    AppThemePreference.system => 'system',
    AppThemePreference.light => 'light',
    AppThemePreference.dark => 'dark',
  };

  ThemeMode get themeMode => switch (this) {
    AppThemePreference.system => ThemeMode.system,
    AppThemePreference.light => ThemeMode.light,
    AppThemePreference.dark => ThemeMode.dark,
  };

  String get label => switch (this) {
    AppThemePreference.system => 'System Default',
    AppThemePreference.light => 'Light',
    AppThemePreference.dark => 'Dark',
  };

  String get description => switch (this) {
    AppThemePreference.system => 'Matches your device appearance setting.',
    AppThemePreference.light => 'Always use the light green theme.',
    AppThemePreference.dark => 'Always use the dark theme.',
  };

  IconData get icon => switch (this) {
    AppThemePreference.system => Icons.brightness_auto_outlined,
    AppThemePreference.light => Icons.light_mode_outlined,
    AppThemePreference.dark => Icons.dark_mode_outlined,
  };

  static AppThemePreference fromStorageValue(String? value) {
    return switch (value?.trim().toLowerCase()) {
      'light' => AppThemePreference.light,
      'dark' => AppThemePreference.dark,
      _ => AppThemePreference.system,
    };
  }
}
