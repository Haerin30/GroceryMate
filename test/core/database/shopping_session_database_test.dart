import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/core/database/app_database.dart';
import 'package:grocery_scan/core/database/shopping_session_status.dart';

Future<AppDatabase> openMemoryDatabase() async {
  final AppDatabase database = AppDatabase(NativeDatabase.memory());
  addTearDown(() => database.close());
  await database.select(database.categories).get();
  return database;
}

Future<({AppDatabase database, Directory directory, String path})>
openFileDatabase() async {
  final Directory directory = await Directory.systemTemp.createTemp(
    'shopping_session_migration_test_',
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
  await database.select(database.categories).get();
  return (database: database, directory: directory, path: path);
}

Future<String> insertProduct(AppDatabase database) async {
  final String categoryId =
      (await database.select(database.productCategories).get()).first.id;
  final DateTime now = DateTime.utc(2026, 11, 20);
  await database
      .into(database.products)
      .insert(
        ProductsCompanion.insert(
          id: 'session-product',
          name: 'Shelf milk',
          categoryId: categoryId,
          unit: 'bottle',
          brand: const Value('Fresh Co'),
          createdAt: now,
          updatedAt: now,
        ),
      );
  return categoryId;
}

Future<void> insertSession(
  AppDatabase database, {
  required String id,
  required String listId,
  ShoppingSessionStatus status = ShoppingSessionStatus.inProgress,
  DateTime? completedAt,
}) => database
    .into(database.shoppingSessions)
    .insert(
      ShoppingSessionsCompanion.insert(
        id: id,
        groceryListId: Value(listId),
        groceryListNameSnapshot: 'Weekly groceries',
        status: status,
        startedAt: DateTime.utc(2026, 11, 21, 9),
        completedAt: completedAt == null
            ? const Value.absent()
            : Value(completedAt),
        createdAt: DateTime.utc(2026, 11, 21, 9),
        updatedAt: DateTime.utc(2026, 11, 21, 9),
      ),
    );

Future<void> insertSessionItem(
  AppDatabase database, {
  required String id,
  required String sessionId,
  String? groceryListItemId,
  String? productId,
  String name = 'Shelf milk',
}) => database
    .into(database.shoppingSessionItems)
    .insert(
      ShoppingSessionItemsCompanion.insert(
        id: id,
        shoppingSessionId: sessionId,
        groceryListItemId: Value(groceryListItemId),
        productId: Value(productId),
        productNameSnapshot: name,
        productBrandSnapshot: const Value('Fresh Co'),
        unitSnapshot: const Value('bottle'),
        quantityPlanned: 1500,
        estimatedUnitPrice: const Value(7550),
        sortOrder: const Value(1),
        isUnplanned: const Value(false),
      ),
    );

void main() {
  group('legacy schema-v4 shopping-session tables', () {
    test('creates shopping session tables and indexes', () async {
      final AppDatabase database = await openMemoryDatabase();

      final int version =
          (await database.customSelect('PRAGMA user_version;').get()).first
              .read<int>('user_version');
      expect(version, 5);

      final List<String> objects =
          (await database
                  .customSelect(
                    "SELECT name FROM sqlite_master WHERE type IN ('table', 'index')",
                  )
                  .get())
              .map((QueryRow row) => row.read<String>('name'))
              .toList();
      expect(
        objects,
        containsAll(<String>[
          'shopping_sessions',
          'shopping_session_items',
          'shopping_sessions_grocery_list_id',
          'shopping_sessions_status',
          'shopping_sessions_started_at',
          'shopping_sessions_one_in_progress_per_list',
          'shopping_session_items_session_id',
          'shopping_session_items_grocery_list_item_id',
          'shopping_session_items_product_id',
        ]),
      );
    });

    test(
      'enforces one unfinished session per list and status consistency',
      () async {
        final AppDatabase database = await openMemoryDatabase();
        final String listId =
            (await database.select(database.groceryLists).get()).first.id;
        final DateTime now = DateTime.utc(2026, 11, 21, 9);

        await insertSession(database, id: 'session-1', listId: listId);

        await expectLater(
          insertSession(database, id: 'session-2', listId: listId),
          throwsA(isA<SqliteException>()),
          reason: 'two in-progress sessions for one list must be rejected',
        );
        await expectLater(
          insertSession(
            database,
            id: 'session-bad-status',
            listId: listId,
            status: ShoppingSessionStatus.completed,
          ),
          throwsA(isA<SqliteException>()),
          reason: 'completed sessions require completed_at',
        );

        await insertSession(
          database,
          id: 'session-completed',
          listId: listId,
          status: ShoppingSessionStatus.completed,
          completedAt: now,
        );
        await (database.update(
          database.shoppingSessions,
        )..where((table) => table.id.equals('session-1'))).write(
          ShoppingSessionsCompanion(
            status: const Value(ShoppingSessionStatus.completed),
            completedAt: Value(now),
            updatedAt: Value(now),
          ),
        );
        await insertSession(
          database,
          id: 'session-new-in-progress',
          listId: listId,
        );

        expect(
          await database.select(database.shoppingSessions).get(),
          hasLength(3),
        );
      },
    );

    test(
      'keeps historical sessions when source entities are deleted',
      () async {
        final AppDatabase database = await openMemoryDatabase();
        final String listId =
            (await database.select(database.groceryLists).get()).first.id;
        await insertProduct(database);
        final DateTime now = DateTime.utc(2026, 11, 20);

        await database
            .into(database.groceryListItems)
            .insert(
              GroceryListItemsCompanion.insert(
                id: 'source-item',
                groceryListId: listId,
                itemName: 'Shelf milk',
                quantityMilli: 1500,
                estimatedUnitPrice: const Value(7550),
                productId: const Value('session-product'),
                productNameSnapshot: const Value('Shelf milk'),
                productBrandSnapshot: const Value('Fresh Co'),
                unitSnapshot: const Value('bottle'),
                createdAt: now,
                updatedAt: now,
              ),
            );
        await insertSession(database, id: 'session-1', listId: listId);
        await insertSessionItem(
          database,
          id: 'snapshot-1',
          sessionId: 'session-1',
          groceryListItemId: 'source-item',
          productId: 'session-product',
        );

        await (database.delete(
          database.groceryLists,
        )..where((table) => table.id.equals(listId))).go();
        final ShoppingSessionRow session =
            (await database.select(database.shoppingSessions).get()).single;
        ShoppingSessionItemRow snapshot =
            (await database.select(database.shoppingSessionItems).get()).single;
        expect(session.groceryListId, isNull);
        expect(session.groceryListNameSnapshot, 'Weekly groceries');
        expect(snapshot.groceryListItemId, isNull);

        await (database.delete(
          database.products,
        )..where((table) => table.id.equals('session-product'))).go();
        snapshot =
            (await database.select(database.shoppingSessionItems).get()).single;
        expect(snapshot.productId, isNull);
        expect(snapshot.productNameSnapshot, 'Shelf milk');

        await (database.delete(
          database.shoppingSessions,
        )..where((table) => table.id.equals('session-1'))).go();
        expect(
          await database.select(database.shoppingSessionItems).get(),
          isEmpty,
        );
        expect(await database.select(database.shoppingSessions).get(), isEmpty);
      },
    );

    test(
      'keeps legacy tables and data when upgrading a v3 database to v5',
      () async {
        final ({AppDatabase database, Directory directory, String path})
        opened = await openFileDatabase();
        final AppDatabase first = opened.database;
        final String listId =
            (await first.select(first.groceryLists).get()).first.id;
        final int productCount =
            (await first.select(first.products).get()).length;
        await insertProduct(first);

        await first.customStatement(
          'DROP TABLE IF EXISTS shopping_session_items;',
        );
        await first.customStatement('DROP TABLE IF EXISTS shopping_sessions;');
        await first.customStatement('PRAGMA user_version = 3;');
        await first.close();

        final AppDatabase reopened = AppDatabase(
          NativeDatabase(File(opened.path)),
        );
        addTearDown(() => reopened.close());
        await reopened.select(reopened.shoppingSessions).get();

        final int version =
            (await reopened.customSelect('PRAGMA user_version;').get()).first
                .read<int>('user_version');
        expect(version, 5);
        expect(
          (await reopened
                  .customSelect(
                    "SELECT name FROM sqlite_master WHERE "
                    "type = 'table' AND name LIKE 'shopping_session%'",
                  )
                  .get())
              .map((QueryRow row) => row.read<String>('name')),
          containsAll(<String>['shopping_sessions', 'shopping_session_items']),
        );
        expect(
          (await reopened.select(reopened.groceryLists).get()).first.id,
          listId,
        );
        expect(
          await reopened.select(reopened.products).get(),
          hasLength(productCount + 1),
        );
        expect(
          (await reopened
              .customSelect(
                "SELECT name FROM sqlite_master WHERE "
                "type = 'index' AND name = "
                "'shopping_sessions_one_in_progress_per_list'",
              )
              .get()),
          hasLength(1),
        );
      },
    );
  });
}
