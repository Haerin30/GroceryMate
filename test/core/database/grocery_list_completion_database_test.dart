import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/core/database/app_database.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';

Future<AppDatabase> openMemoryDatabase() async {
  final AppDatabase database = AppDatabase(NativeDatabase.memory());
  addTearDown(() => database.close());
  await database.select(database.groceryLists).get();
  return database;
}

Future<({AppDatabase database, Directory directory, String path})>
openFileDatabase() async {
  final Directory directory = await Directory.systemTemp.createTemp(
    'grocery_list_completion_test_',
  );
  final String path =
      '${directory.path}${Platform.pathSeparator}grocery_mate.sqlite';
  final AppDatabase database = AppDatabase(NativeDatabase(File(path)));
  addTearDown(() async {
    await database.close();
    if (directory.existsSync()) {
      directory.deleteSync(recursive: true);
    }
  });
  await database.select(database.groceryLists).get();
  return (database: database, directory: directory, path: path);
}

void main() {
  group('grocery list completion schema', () {
    test('fresh databases stamp seeded completed lists', () async {
      final AppDatabase database = await openMemoryDatabase();

      final GroceryListRow completed =
          (await database.select(database.groceryLists).get()).firstWhere(
            (GroceryListRow row) => row.status == GroceryListStatus.completed,
          );

      expect(completed.completedAt, isNotNull);
      expect(completed.completedAt!.toUtc(), DateTime.utc(2026, 11, 10));
    });

    test('upgrades a v4 database without losing lists or their items', () async {
      final ({AppDatabase database, Directory directory, String path}) opened =
          await openFileDatabase();
      final AppDatabase first = opened.database;
      final DateTime now = DateTime.utc(2026, 11, 21, 9, 30);
      final GroceryListRow seeded =
          (await first.select(first.groceryLists).get()).first;

      await (first.update(
        first.groceryLists,
      )..where((table) => table.id.equals(seeded.id))).write(
        GroceryListsCompanion(
          status: const Value(GroceryListStatus.completed),
          updatedAt: Value(now),
        ),
      );
      await first
          .into(first.groceryListItems)
          .insert(
            GroceryListItemsCompanion.insert(
              id: 'legacy-item',
              groceryListId: seeded.id,
              itemName: 'Legacy apples',
              quantityMilli: 2500,
              estimatedUnitPrice: const Value(1275),
              isChecked: const Value(true),
              sortOrder: const Value(1),
              createdAt: now,
              updatedAt: now,
            ),
          );

      // Simulate a real v4 file: no grocery_lists.completed_at column and no
      // completion index, but all earlier tables and rows are present.
      await first.customStatement('PRAGMA foreign_keys = OFF;');
      await first.customStatement(
        'DROP INDEX IF EXISTS grocery_lists_completed_at;',
      );
      await first.customStatement(
        'DROP INDEX IF EXISTS grocery_lists_category_id;',
      );
      await first.customStatement('DROP INDEX IF EXISTS grocery_lists_status;');
      await first.customStatement(
        'DROP INDEX IF EXISTS grocery_lists_updated_at;',
      );
      await first.customStatement('DROP TABLE IF EXISTS grocery_lists_v4;');
      await first.customStatement('''
          CREATE TABLE grocery_lists_v4 (
            id TEXT NOT NULL PRIMARY KEY,
            name TEXT NOT NULL CHECK (length(trim(name)) > 0),
            category_id TEXT REFERENCES categories (id) ON DELETE SET NULL,
            budget INTEGER CHECK (budget IS NULL OR budget >= 0),
            status TEXT NOT NULL
              CHECK (status IN ('active', 'completed', 'archived')),
            created_at DATETIME NOT NULL,
            updated_at DATETIME NOT NULL
          );
        ''');
      await first.customStatement('''
          INSERT INTO grocery_lists_v4 (
            id, name, category_id, budget, status, created_at, updated_at
          )
          SELECT id, name, category_id, budget, status, created_at, updated_at
          FROM grocery_lists;
        ''');
      await first.customStatement('DROP TABLE grocery_lists;');
      await first.customStatement(
        'ALTER TABLE grocery_lists_v4 RENAME TO grocery_lists;',
      );
      await first.customStatement(
        'CREATE INDEX grocery_lists_category_id '
        'ON grocery_lists (category_id);',
      );
      await first.customStatement(
        'CREATE INDEX grocery_lists_status ON grocery_lists (status);',
      );
      await first.customStatement(
        'CREATE INDEX grocery_lists_updated_at ON grocery_lists (updated_at);',
      );
      await first.customStatement('PRAGMA foreign_keys = ON;');
      await first.customStatement('PRAGMA user_version = 4;');
      await first.close();

      final AppDatabase reopened = AppDatabase(
        NativeDatabase(File(opened.path)),
      );
      addTearDown(() => reopened.close());
      await reopened.select(reopened.groceryLists).get();

      final int version =
          (await reopened.customSelect('PRAGMA user_version;').get()).first
              .read<int>('user_version');
      expect(version, 5);

      final List<String> columns =
          (await reopened
                  .customSelect('PRAGMA table_info(grocery_lists);')
                  .get())
              .map((QueryRow row) => row.read<String>('name'))
              .toList();
      expect(columns, contains('completed_at'));

      expect(
        (await reopened
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type = 'index' "
              "AND name = 'grocery_lists_completed_at'",
            )
            .get()),
        hasLength(1),
      );

      final GroceryListRow migrated = await (reopened.select(
        reopened.groceryLists,
      )..where((table) => table.id.equals(seeded.id))).getSingle();
      expect(migrated.status, GroceryListStatus.completed);
      expect(migrated.completedAt, isNull);
      expect(migrated.updatedAt.toUtc(), now);

      final GroceryListItemRow item = await (reopened.select(
        reopened.groceryListItems,
      )..where((table) => table.id.equals('legacy-item'))).getSingle();
      expect(item.itemName, 'Legacy apples');
      expect(item.quantityMilli, 2500);
      expect(item.isChecked, isTrue);
    });
  });
}
