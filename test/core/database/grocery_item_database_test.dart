import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/core/database/app_database.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/products/domain/product_category.dart';

Future<AppDatabase> openMemoryDatabase() async {
  final AppDatabase database = AppDatabase(NativeDatabase.memory());
  addTearDown(() => database.close());
  // Force the migration/seeding callbacks to run before assertions.
  await database.select(database.categories).get();
  return database;
}

Future<ProductRow> insertProduct(
  AppDatabase database, {
  required String id,
  required String name,
}) async {
  final String categoryId =
      (await database.select(database.productCategories).get()).first.id;
  final DateTime now = DateTime.utc(2026, 11, 21);
  await database
      .into(database.products)
      .insert(
        ProductsCompanion.insert(
          id: id,
          name: name,
          categoryId: categoryId,
          unit: 'kg',
          brand: const Value('Farm Fresh'),
          createdAt: now,
          updatedAt: now,
        ),
      );
  return (database.select(
    database.products,
  )..where((table) => table.id.equals(id))).getSingle();
}

Future<GroceryListItemRow> insertItem(
  AppDatabase database, {
  required String id,
  required String listId,
  String? productId,
}) async {
  final DateTime now = DateTime.utc(2026, 11, 21);
  await database
      .into(database.groceryListItems)
      .insert(
        GroceryListItemsCompanion.insert(
          id: id,
          groceryListId: listId,
          itemName: 'Apples',
          quantityMilli: 1750,
          unit: const Value('kg'),
          estimatedUnitPrice: const Value(12345),
          notes: const Value('Pick the crisp ones'),
          sortOrder: const Value(3),
          productId: Value(productId),
          productNameSnapshot: const Value('Apples'),
          productBrandSnapshot: const Value('Farm Fresh'),
          unitSnapshot: const Value('kg'),
          createdAt: now,
          updatedAt: now,
        ),
      );
  return (database.select(
    database.groceryListItems,
  )..where((table) => table.id.equals(id))).getSingle();
}

void main() {
  group('grocery item schema', () {
    test('stores centavos, quantity milli, and product snapshots', () async {
      final AppDatabase database = await openMemoryDatabase();
      final String listId =
          (await database.select(database.groceryLists).get()).first.id;
      final ProductRow product = await insertProduct(
        database,
        id: 'product-a',
        name: 'Apples',
      );

      final GroceryListItemRow row = await insertItem(
        database,
        id: 'item-a',
        listId: listId,
        productId: product.id,
      );

      expect(row.quantityMilli, 1750);
      expect(row.estimatedUnitPrice, 12345);
      expect(row.unit, 'kg');
      expect(row.sortOrder, 3);
      expect(row.isChecked, isFalse);
      expect(row.productId, product.id);
      expect(row.productNameSnapshot, 'Apples');
      expect(row.productBrandSnapshot, 'Farm Fresh');
      expect(row.unitSnapshot, 'kg');
      expect(row.createdAt.toUtc(), DateTime.utc(2026, 11, 21));
    });

    test('deleting a list cascades to its items', () async {
      final AppDatabase database = await openMemoryDatabase();
      final String listId =
          (await database.select(database.groceryLists).get()).first.id;
      await insertItem(database, id: 'item-cascade', listId: listId);

      expect(
        await database.select(database.groceryListItems).get(),
        hasLength(1),
      );

      await (database.delete(
        database.groceryLists,
      )..where((table) => table.id.equals(listId))).go();

      expect(await database.select(database.groceryListItems).get(), isEmpty);
    });

    test(
      'deleting a product nulls the item reference but keeps snapshots',
      () async {
        final AppDatabase database = await openMemoryDatabase();
        final String listId =
            (await database.select(database.groceryLists).get()).first.id;
        final ProductRow product = await insertProduct(
          database,
          id: 'product-b',
          name: 'Pears',
        );
        await insertItem(
          database,
          id: 'item-b',
          listId: listId,
          productId: product.id,
        );

        await (database.delete(
          database.products,
        )..where((table) => table.id.equals(product.id))).go();

        final GroceryListItemRow row = await (database.select(
          database.groceryListItems,
        )..where((table) => table.id.equals('item-b'))).getSingle();
        expect(row.productId, isNull);
        expect(row.productNameSnapshot, 'Apples');
        expect(row.productBrandSnapshot, 'Farm Fresh');
        expect(row.unitSnapshot, 'kg');
        expect(row.quantityMilli, 1750);
        expect(row.estimatedUnitPrice, 12345);
      },
    );

    test('rejects invalid quantities, prices, and units', () async {
      final AppDatabase database = await openMemoryDatabase();
      final String listId =
          (await database.select(database.groceryLists).get()).first.id;
      final DateTime now = DateTime.utc(2026, 11, 21);

      Future<void> insertInvalid(GroceryListItemsCompanion companion) =>
          database.into(database.groceryListItems).insert(companion);

      await expectLater(
        insertInvalid(
          GroceryListItemsCompanion.insert(
            id: 'zero-quantity',
            groceryListId: listId,
            itemName: 'Zero',
            quantityMilli: 0,
            createdAt: now,
            updatedAt: now,
          ),
        ),
        throwsA(isA<SqliteException>()),
      );
      await expectLater(
        insertInvalid(
          GroceryListItemsCompanion.insert(
            id: 'negative-quantity',
            groceryListId: listId,
            itemName: 'Negative',
            quantityMilli: -1,
            createdAt: now,
            updatedAt: now,
          ),
        ),
        throwsA(isA<SqliteException>()),
      );
      await expectLater(
        insertInvalid(
          GroceryListItemsCompanion.insert(
            id: 'negative-price',
            groceryListId: listId,
            itemName: 'Negative price',
            quantityMilli: 1000,
            estimatedUnitPrice: const Value(-1),
            createdAt: now,
            updatedAt: now,
          ),
        ),
        throwsA(isA<SqliteException>()),
      );
      await expectLater(
        insertInvalid(
          GroceryListItemsCompanion.insert(
            id: 'invalid-unit',
            groceryListId: listId,
            itemName: 'Invalid unit',
            quantityMilli: 1000,
            unit: const Value('furlong'),
            createdAt: now,
            updatedAt: now,
          ),
        ),
        throwsA(isA<SqliteException>()),
      );
      await expectLater(
        insertInvalid(
          GroceryListItemsCompanion.insert(
            id: 'invalid-unit-snapshot',
            groceryListId: listId,
            itemName: 'Invalid snapshot unit',
            quantityMilli: 1000,
            unitSnapshot: const Value('furlong'),
            createdAt: now,
            updatedAt: now,
          ),
        ),
        throwsA(isA<SqliteException>()),
      );
    });
  });

  group('migration', () {
    test('upgrades v2 item rows to v3 without losing data', () async {
      final Directory directory = await Directory.systemTemp.createTemp(
        'grocery_item_migration_test_',
      );
      final String path =
          '${directory.path}${Platform.pathSeparator}grocery_mate.sqlite';
      addTearDown(() {
        if (directory.existsSync()) {
          directory.deleteSync(recursive: true);
        }
      });

      final DateTime legacyDate = DateTime.utc(2026, 11, 1, 8, 30);
      final AppDatabase first = AppDatabase(NativeDatabase(File(path)));
      await first.select(first.categories).get();
      await first
          .into(first.groceryLists)
          .insert(
            GroceryListsCompanion.insert(
              id: 'legacy-list',
              name: 'Legacy list',
              status: GroceryListStatus.active,
              createdAt: legacyDate,
              updatedAt: legacyDate,
            ),
          );
      final String categoryId =
          (await first.select(first.productCategories).get()).first.id;
      await first
          .into(first.products)
          .insert(
            ProductsCompanion.insert(
              id: 'legacy-product',
              name: 'Legacy apples',
              categoryId: categoryId,
              unit: 'kg',
              brand: const Value('Orchard'),
              createdAt: legacyDate,
              updatedAt: legacyDate,
            ),
          );
      // A v2-shaped row: only the columns that existed before schema 3.
      await first
          .into(first.groceryListItems)
          .insert(
            GroceryListItemsCompanion.insert(
              id: 'legacy-item',
              groceryListId: 'legacy-list',
              itemName: 'Legacy apples',
              quantityMilli: 2500,
              unit: const Value('kg'),
              estimatedUnitPrice: const Value(1275),
              notes: const Value('from v2'),
              isChecked: const Value(true),
              sortOrder: const Value(4),
              productId: const Value('legacy-product'),
              createdAt: legacyDate,
              updatedAt: legacyDate,
            ),
          );

      // Rebuild the table with the exact v2 shape and downgrade the version.
      await first.customStatement(
        'DROP TABLE IF EXISTS grocery_list_items_v2;',
      );
      await first.customStatement('''
        CREATE TABLE grocery_list_items_v2 (
          id TEXT NOT NULL PRIMARY KEY,
          grocery_list_id TEXT NOT NULL
            REFERENCES grocery_lists (id) ON DELETE CASCADE,
          item_name TEXT NOT NULL CHECK (length(trim(item_name)) > 0),
          quantity_milli INTEGER NOT NULL CHECK (quantity_milli > 0),
          unit TEXT,
          estimated_unit_price INTEGER
            CHECK (estimated_unit_price IS NULL OR estimated_unit_price >= 0),
          notes TEXT,
          is_checked BOOLEAN NOT NULL DEFAULT 0 CHECK (is_checked IN (0, 1)),
          sort_order INTEGER NOT NULL DEFAULT 0,
          created_at DATETIME NOT NULL,
          updated_at DATETIME NOT NULL
        );
      ''');
      await first.customStatement('''
        INSERT INTO grocery_list_items_v2 (
          id, grocery_list_id, item_name, quantity_milli, unit,
          estimated_unit_price, notes, is_checked, sort_order,
          created_at, updated_at
        )
        SELECT
          id, grocery_list_id, item_name, quantity_milli, unit,
          estimated_unit_price, notes, is_checked, sort_order,
          created_at, updated_at
        FROM grocery_list_items;
      ''');
      await first.customStatement('DROP TABLE grocery_list_items;');
      await first.customStatement(
        'ALTER TABLE grocery_list_items_v2 RENAME TO grocery_list_items;',
      );
      await first.customStatement(
        'CREATE INDEX grocery_list_items_list_id '
        'ON grocery_list_items (grocery_list_id);',
      );
      // A real v2 database has no shopping-session tables. Remove the v4
      // objects created by the initial open so this exercises the true
      // v2 -> v5 upgrade path.
      await first.customStatement(
        'DROP TABLE IF EXISTS shopping_session_items;',
      );
      await first.customStatement('DROP TABLE IF EXISTS shopping_sessions;');
      await first.customStatement('PRAGMA user_version = 2;');

      final int versionBefore =
          (await first.customSelect('PRAGMA user_version;').get()).first
              .read<int>('user_version');
      expect(versionBefore, 2);
      await first.close();

      final AppDatabase reopened = AppDatabase(NativeDatabase(File(path)));
      addTearDown(() => reopened.close());
      await reopened.select(reopened.groceryListItems).get();

      final int versionAfter =
          (await reopened.customSelect('PRAGMA user_version;').get()).first
              .read<int>('user_version');
      expect(versionAfter, 5);

      final List<String> columns =
          (await reopened
                  .customSelect('PRAGMA table_info(grocery_list_items);')
                  .get())
              .map((QueryRow row) => row.read<String>('name'))
              .toList();
      expect(
        columns,
        containsAll(<String>[
          'id',
          'grocery_list_id',
          'item_name',
          'quantity_milli',
          'unit',
          'estimated_unit_price',
          'notes',
          'is_checked',
          'sort_order',
          'created_at',
          'updated_at',
          'product_id',
          'product_name_snapshot',
          'product_brand_snapshot',
          'unit_snapshot',
        ]),
      );

      final List<String> indexNames =
          (await reopened
                  .customSelect(
                    "SELECT name FROM sqlite_master WHERE type = 'index' "
                    "AND tbl_name = 'grocery_list_items'",
                  )
                  .get())
              .map((QueryRow row) => row.read<String>('name'))
              .toList();
      expect(
        indexNames,
        containsAll(<String>[
          'grocery_list_items_list_id',
          'grocery_list_items_product_id',
        ]),
      );

      final List<String> foreignKeyTables =
          (await reopened
                  .customSelect('PRAGMA foreign_key_list(grocery_list_items);')
                  .get())
              .map((QueryRow row) => row.read<String>('table'))
              .toList();
      expect(
        foreignKeyTables,
        containsAll(<String>['grocery_lists', 'products']),
      );

      final GroceryListItemRow item = await (reopened.select(
        reopened.groceryListItems,
      )..where((table) => table.id.equals('legacy-item'))).getSingle();
      expect(item.groceryListId, 'legacy-list');
      expect(item.itemName, 'Legacy apples');
      expect(item.quantityMilli, 2500);
      expect(item.estimatedUnitPrice, 1275);
      expect(item.notes, 'from v2');
      expect(item.isChecked, isTrue);
      expect(item.sortOrder, 4);
      expect(item.createdAt.toUtc(), legacyDate);
      // A v2 row has no product reference or snapshots, so the migration
      // preserves the row without inventing catalog values.
      expect(item.productId, isNull);
      expect(item.productNameSnapshot, isNull);
      expect(item.productBrandSnapshot, isNull);
      expect(item.unitSnapshot, isNull);

      await (reopened.update(
        reopened.groceryListItems,
      )..where((t) => t.id.equals('legacy-item'))).write(
        const GroceryListItemsCompanion(productId: Value('legacy-product')),
      );
      final GroceryListItemRow linked = await (reopened.select(
        reopened.groceryListItems,
      )..where((t) => t.id.equals('legacy-item'))).getSingle();
      expect(linked.productId, 'legacy-product');

      expect(
        (await reopened.select(reopened.groceryLists).get()).map(
          (GroceryListRow row) => row.id,
        ),
        contains('legacy-list'),
      );
      final ProductRow product = await (reopened.select(
        reopened.products,
      )..where((table) => table.id.equals('legacy-product'))).getSingle();
      expect(product.name, 'Legacy apples');
      expect(product.brand, 'Orchard');

      expect(
        await reopened.select(reopened.categories).get(),
        hasLength(6),
        reason: 'grocery categories must not be duplicated by the migration',
      );
      expect(
        await reopened.select(reopened.productCategories).get(),
        hasLength(ProductCategory.predefined.length),
        reason: 'product categories must not be duplicated by the migration',
      );
    });
  });
}
