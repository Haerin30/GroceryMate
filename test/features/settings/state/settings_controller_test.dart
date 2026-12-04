import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/core/database/app_database.dart';
import 'package:grocery_scan/features/settings/data/drift_settings_repository.dart';
import 'package:grocery_scan/features/settings/domain/app_theme_preference.dart';
import 'package:grocery_scan/features/settings/state/settings_controller.dart';

Future<void> _waitFor(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 3),
}) async {
  final DateTime deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out waiting for SettingsController to sync.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  test(
    'defaults to system theme and persists changes across database reopen',
    () async {
      final Directory directory = await Directory.systemTemp.createTemp(
        'settings_persistence_test_',
      );
      addTearDown(() {
        if (directory.existsSync()) {
          directory.deleteSync(recursive: true);
        }
      });
      final String path =
          '${directory.path}${Platform.pathSeparator}grocery_mate.sqlite';

      final AppDatabase firstDb = AppDatabase(NativeDatabase(File(path)));
      final DriftSettingsRepository firstRepo = DriftSettingsRepository(
        firstDb,
      );
      final SettingsController firstController = SettingsController(
        repository: firstRepo,
      );

      expect(firstController.themePreference, AppThemePreference.system);
      expect(firstController.themeMode, ThemeMode.system);

      await firstController.setThemePreference(AppThemePreference.dark);
      expect(firstController.themePreference, AppThemePreference.dark);
      expect(firstController.themeMode, ThemeMode.dark);
      expect(await firstRepo.getThemePreference(), AppThemePreference.dark);

      firstController.dispose();
      await firstDb.close();

      // Reopen database and confirm persisted theme restores automatically.
      final AppDatabase secondDb = AppDatabase(NativeDatabase(File(path)));
      addTearDown(() => secondDb.close());
      final DriftSettingsRepository secondRepo = DriftSettingsRepository(
        secondDb,
      );
      final SettingsController secondController = SettingsController(
        repository: secondRepo,
      );
      addTearDown(secondController.dispose);

      await _waitFor(
        () => secondController.themePreference == AppThemePreference.dark,
      );
      expect(secondController.themeMode, ThemeMode.dark);

      await secondController.setThemePreference(AppThemePreference.light);
      expect(await secondRepo.getThemePreference(), AppThemePreference.light);
    },
  );
}
