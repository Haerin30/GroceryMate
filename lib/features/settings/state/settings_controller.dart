import 'dart:async';

import 'package:flutter/material.dart';

import '../data/settings_repository.dart';
import '../domain/app_theme_preference.dart';

/// ChangeNotifier owning local app preferences (such as theme selection).
class SettingsController extends ChangeNotifier {
  SettingsController({
    SettingsRepository? repository,
    AppThemePreference initialThemePreference = AppThemePreference.system,
  }) : _repository = repository,
       _themePreference = initialThemePreference {
    if (repository != null) {
      _listenToRepository(repository);
    }
  }

  final SettingsRepository? _repository;
  AppThemePreference _themePreference;
  StreamSubscription<AppThemePreference>? _themeSubscription;
  bool _disposed = false;

  AppThemePreference get themePreference => _themePreference;
  ThemeMode get themeMode => _themePreference.themeMode;

  Future<void> setThemePreference(AppThemePreference preference) async {
    if (_themePreference != preference) {
      _themePreference = preference;
      _notify();
    }
    final SettingsRepository? repository = _repository;
    if (repository != null) {
      await repository.setThemePreference(preference);
    }
  }

  void _listenToRepository(SettingsRepository repository) {
    _themeSubscription = repository.watchThemePreference().listen((
      AppThemePreference preference,
    ) {
      if (_themePreference == preference) return;
      _themePreference = preference;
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
    super.dispose();
  }
}
