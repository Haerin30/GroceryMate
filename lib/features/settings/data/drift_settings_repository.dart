import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../domain/app_theme_preference.dart';
import 'settings_repository.dart';

/// SQLite-backed implementation of [SettingsRepository] using Drift.
class DriftSettingsRepository implements SettingsRepository {
  DriftSettingsRepository(this._database, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  static const String themeModeKey = 'theme_mode';

  final AppDatabase _database;
  final DateTime Function() _now;

  @override
  Stream<AppThemePreference> watchThemePreference() {
    final SimpleSelectStatement<$AppSettingsTable, AppSettingRow> query =
        _database.select(_database.appSettings)..where(
          ($AppSettingsTable tbl) => tbl.settingKey.equals(themeModeKey),
        );
    return query.watchSingleOrNull().map(
      (AppSettingRow? row) => AppThemePreferenceX.fromStorageValue(row?.value),
    );
  }

  @override
  Future<AppThemePreference> getThemePreference() async {
    final AppSettingRow? row =
        await (_database.select(_database.appSettings)..where(
              ($AppSettingsTable tbl) => tbl.settingKey.equals(themeModeKey),
            ))
            .getSingleOrNull();
    return AppThemePreferenceX.fromStorageValue(row?.value);
  }

  @override
  Future<void> setThemePreference(AppThemePreference preference) async {
    await _database
        .into(_database.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            settingKey: themeModeKey,
            value: preference.storageValue,
            updatedAt: _now().toUtc(),
          ),
        );
  }
}
