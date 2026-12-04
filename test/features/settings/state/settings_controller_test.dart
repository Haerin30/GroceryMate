import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/core/database/app_database.dart';
import 'package:grocery_scan/features/settings/data/drift_settings_repository.dart';
import 'package:grocery_scan/features/settings/domain/app_color_theme.dart';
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

  test('defaults to sageGreen color theme and persists changes across database reopen', () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'color_theme_persistence_test_',
    );
    addTearDown(() {
      if (directory.existsSync()) {
        directory.deleteSync(recursive: true);
      }
    });
    final String path =
        '${directory.path}${Platform.pathSeparator}grocery_mate.sqlite';

    // Verify fallback and round-trip parsing for all palettes.
    expect(AppColorThemeX.fromStorageValue(null), AppColorTheme.sageGreen);
    expect(
      AppColorThemeX.fromStorageValue('unknown_palette'),
      AppColorTheme.sageGreen,
    );
    for (final AppColorTheme palette in AppColorTheme.values) {
      expect(AppColorThemeX.fromStorageValue(palette.storageValue), palette);
    }

    final AppDatabase firstDb = AppDatabase(NativeDatabase(File(path)));
    final DriftSettingsRepository firstRepo = DriftSettingsRepository(firstDb);
    final SettingsController firstController = SettingsController(
      repository: firstRepo,
    );

    expect(firstController.colorTheme, AppColorTheme.sageGreen);
    expect(await firstRepo.getColorTheme(), AppColorTheme.sageGreen);

    await firstController.updateColorTheme(AppColorTheme.slateBlue);
    expect(firstController.colorTheme, AppColorTheme.slateBlue);
    expect(await firstRepo.getColorTheme(), AppColorTheme.slateBlue);
    // Ensure theme mode setting remains untouched.
    expect(await firstRepo.getThemePreference(), AppThemePreference.system);

    firstController.dispose();
    await firstDb.close();

    // Reopen database and confirm persisted color theme restores automatically.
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
      () => secondController.colorTheme == AppColorTheme.slateBlue,
    );
    expect(await secondRepo.getColorTheme(), AppColorTheme.slateBlue);

    await secondController.updateColorTheme(AppColorTheme.warmSand);
    expect(secondController.colorTheme, AppColorTheme.warmSand);
    expect(await secondRepo.getColorTheme(), AppColorTheme.warmSand);

    await secondController.updateColorTheme(AppColorTheme.eucalyptusTeal);
    expect(secondController.colorTheme, AppColorTheme.eucalyptusTeal);
    expect(await secondRepo.getColorTheme(), AppColorTheme.eucalyptusTeal);
  });

  test('defaults to sageGreen color theme and persists changes across database reopen', () async {
    final Directory directory = await Directory.systemTemp.createTemp(
      'color_theme_persistence_test_',
    );
    addTearDown(() {
      if (directory.existsSync()) {
        directory.deleteSync(recursive: true);
      }
    });
    final String path =
        '${directory.path}${Platform.pathSeparator}grocery_mate.sqlite';

    // Verify fallback and round-trip parsing for all palettes.
    expect(AppColorThemeX.fromStorageValue(null), AppColorTheme.sageGreen);
    expect(
      AppColorThemeX.fromStorageValue('unknown_palette'),
      AppColorTheme.sageGreen,
    );
    for (final AppColorTheme palette in AppColorTheme.values) {
      expect(AppColorThemeX.fromStorageValue(palette.storageValue), palette);
    }

    final AppDatabase firstDb = AppDatabase(NativeDatabase(File(path)));
    final DriftSettingsRepository firstRepo = DriftSettingsRepository(firstDb);
    final SettingsController firstController = SettingsController(
      repository: firstRepo,
    );

    expect(firstController.colorTheme, AppColorTheme.sageGreen);
    expect(await firstRepo.getColorTheme(), AppColorTheme.sageGreen);

    await firstController.updateColorTheme(AppColorTheme.slateBlue);
    expect(firstController.colorTheme, AppColorTheme.slateBlue);
    expect(await firstRepo.getColorTheme(), AppColorTheme.slateBlue);
    // Ensure theme mode setting remains untouched.
    expect(await firstRepo.getThemePreference(), AppThemePreference.system);

    firstController.dispose();
    await firstDb.close();

    // Reopen database and confirm persisted color theme restores automatically.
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
      () => secondController.colorTheme == AppColorTheme.slateBlue,
    );
    expect(await secondRepo.getColorTheme(), AppColorTheme.slateBlue);

    await secondController.updateColorTheme(AppColorTheme.warmSand);
    expect(secondController.colorTheme, AppColorTheme.warmSand);
    expect(await secondRepo.getColorTheme(), AppColorTheme.warmSand);

    await secondController.updateColorTheme(AppColorTheme.eucalyptusTeal);
    expect(secondController.colorTheme, AppColorTheme.eucalyptusTeal);
    expect(await secondRepo.getColorTheme(), AppColorTheme.eucalyptusTeal);
  });
}
