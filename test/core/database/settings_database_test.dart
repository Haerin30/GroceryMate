import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/core/database/app_database.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';

Future<AppDatabase> _openMemoryDatabase() async {
  final AppDatabase database = AppDatabase(NativeDatabase.memory());
  addTearDown(() => database.close());
  await database.select(database.appSettings).get();
  return database;
}

void main() {
  group('app_settings schema and v5 -> v6 migration', () {
    test('fresh databases create app_settings at schemaVersion 6 and reject blank keys', () async {
      final AppDatabase database = await _openMemoryDatabase();

      final int version =
          (await database.customSelect('PRAGMA user_version;').get()).first
              .read<int>('user_version');
      expect(version, 6);

      final List<String> columns =
          (await database
                  .customSelect('PRAGMA table_info(app_settings);')
                  .get())
              .map((QueryRow row) => row.read<String>('name'))
              .toList();
      expect(
        columns,
        containsAll(<String>['setting_key', 'value', 'updated_at']),
      );

      await expectLater(
        database
            .into(database.appSettings)
            .insert(
              AppSettingsCompanion.insert(
                settingKey: '   ',
                value: 'dark',
                updatedAt: DateTime.utc(2026, 12, 4),
              ),
            ),
        throwsA(isA<SqliteException>()),
      );
    });

    test(
      'upgrades a v5 database to v6 without losing lists or items',
      () async {
        final Directory directory = await Directory.systemTemp.createTemp(
          'settings_migration_v5_v6_',
        );
        addTearDown(() {
          if (directory.existsSync()) {
            directory.deleteSync(recursive: true);
          }
        });
        final String path =
            '${directory.path}${Platform.pathSeparator}grocery_mate.sqlite';

        final AppDatabase first = AppDatabase(NativeDatabase(File(path)));
        final DateTime now = DateTime.utc(2026, 12, 1, 9);
        await first
            .into(first.groceryLists)
            .insert(
              GroceryListsCompanion.insert(
                id: 'existing-v5-list',
                name: 'Keep this list',
                budget: const Value(125000),
                status: GroceryListStatus.active,
                createdAt: now,
                updatedAt: now,
              ),
            );
        await first
            .into(first.groceryListItems)
            .insert(
              GroceryListItemsCompanion.insert(
                id: 'existing-v5-item',
                groceryListId: 'existing-v5-list',
                itemName: 'Brown Rice',
                quantityMilli: 2000,
                estimatedUnitPrice: const Value(7500),
                createdAt: now,
                updatedAt: now,
              ),
            );

        // Simulate an existing v5 database predating app_settings.
        await first.customStatement('DROP TABLE IF EXISTS app_settings;');
        await first.customStatement('PRAGMA user_version = 5;');
        await first.close();

        final AppDatabase reopened = AppDatabase(NativeDatabase(File(path)));
        addTearDown(() => reopened.close());
        await reopened.select(reopened.appSettings).get();

        final int versionAfter =
            (await reopened.customSelect('PRAGMA user_version;').get()).first
                .read<int>('user_version');
        expect(versionAfter, 6);

        // Existing v5 user data must remain intact.
        final GroceryListRow? list =
            await (reopened.select(reopened.groceryLists)..where(
                  ($GroceryListsTable t) => t.id.equals('existing-v5-list'),
                ))
                .getSingleOrNull();
        expect(list, isNotNull);
        expect(list!.name, 'Keep this list');
        expect(list.budget, 125000);

        final GroceryListItemRow? item =
            await (reopened.select(reopened.groceryListItems)..where(
                  ($GroceryListItemsTable t) => t.id.equals('existing-v5-item'),
                ))
                .getSingleOrNull();
        expect(item, isNotNull);
        expect(item!.itemName, 'Brown Rice');
        expect(item.estimatedUnitPrice, 7500);

        // New app_settings table is writable after upgrade.
        await reopened
            .into(reopened.appSettings)
            .insert(
              AppSettingsCompanion.insert(
                settingKey: 'theme_mode',
                value: 'dark',
                updatedAt: now,
              ),
            );
        final AppSettingRow setting =
            await (reopened.select(reopened.appSettings)..where(
                  ($AppSettingsTable t) => t.settingKey.equals('theme_mode'),
                ))
                .getSingle();
        expect(setting.value, 'dark');
      },
    );
  });
}
