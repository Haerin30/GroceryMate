import 'dart:async';

import 'package:flutter/material.dart';

import '../data/settings_repository.dart';
import '../domain/app_color_theme.dart';
import '../domain/app_theme_preference.dart';

/// ChangeNotifier owning local app preferences (theme mode and color palette).
class SettingsController extends ChangeNotifier {
  SettingsController({
    SettingsRepository? repository,
    AppThemePreference initialThemePreference = AppThemePreference.system,
    AppColorTheme initialColorTheme = AppColorTheme.monochrome,
  }) : _repository = repository,
       _themePreference = initialThemePreference,
       _colorTheme = initialColorTheme {
    if (repository != null) {
      _listenToRepository(repository);
    }
  }

  final SettingsRepository? _repository;
  AppThemePreference _themePreference;
  AppColorTheme _colorTheme;
  StreamSubscription<AppThemePreference>? _themeSubscription;
  StreamSubscription<AppColorTheme>? _colorThemeSubscription;
  int _pendingThemePreferenceWrites = 0;
  int _pendingColorThemeWrites = 0;
  bool _disposed = false;

  AppThemePreference get themePreference => _themePreference;
  ThemeMode get themeMode => _themePreference.themeMode;
  AppColorTheme get colorTheme => _colorTheme;

  Future<void> setThemePreference(AppThemePreference preference) async {
    if (_themePreference != preference) {
      _themePreference = preference;
      _notify();
    }
    final SettingsRepository? repository = _repository;
    if (repository != null) {
      _pendingThemePreferenceWrites++;
      try {
        await repository.setThemePreference(preference);
      } finally {
        _pendingThemePreferenceWrites--;
      }
    }
  }

  Future<void> updateColorTheme(AppColorTheme theme) async {
    if (_colorTheme != theme) {
      _colorTheme = theme;
      _notify();
    }
    final SettingsRepository? repository = _repository;
    if (repository != null) {
      _pendingColorThemeWrites++;
      try {
        await repository.setColorTheme(theme);
      } finally {
        _pendingColorThemeWrites--;
      }
    }
  }

  void _listenToRepository(SettingsRepository repository) {
    _themeSubscription = repository.watchThemePreference().listen((
      AppThemePreference preference,
    ) {
      if (_pendingThemePreferenceWrites > 0) return;
      if (_themePreference == preference) return;
      _themePreference = preference;
      _notify();
    });
    _colorThemeSubscription = repository.watchColorTheme().listen((
      AppColorTheme theme,
    ) {
      if (_pendingColorThemeWrites > 0) return;
      if (_colorTheme == theme) return;
      _colorTheme = theme;
      _notify();
    });
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _themeSubscription?.cancel();
    _colorThemeSubscription?.cancel();
    super.dispose();
  }
}
