import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/core/database/app_database.dart';
import 'package:grocery_scan/core/utils/id_generator.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';

Future<AppDatabase> openMemoryDatabase() async {
  final AppDatabase database = AppDatabase(NativeDatabase.memory());
  addTearDown(() => database.close());
  await database.select(database.stores).get();
  return database;
}

Future<({AppDatabase database, Directory directory, String path})>
openFileDatabase() async {
  final Directory directory = await Directory.systemTemp.createTemp(
    'store_schema_migration_test_',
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
  await database.select(database.stores).get();
  return (database: database, directory: directory, path: path);
}

void main() {
  group('store and branch schema (v6)', () {
    test(
      'fresh databases create stores, store_branches, and indexes',
      () async {
        final AppDatabase database = await openMemoryDatabase();

        final int version =
            (await database.customSelect('PRAGMA user_version;').get()).first
                .read<int>('user_version');
        expect(version, 6);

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
            'stores',
            'store_branches',
            'stores_name',
            'stores_updated_at',
            'store_branches_store_id',
            'store_branches_branch_name',
            'store_branches_updated_at',
          ]),
        );

        final List<String> storeColumns =
            (await database.customSelect('PRAGMA table_info(stores);').get())
                .map((QueryRow row) => row.read<String>('name'))
                .toList();
        expect(storeColumns, <String>[
          'id',
          'name',
          'notes',
          'created_at',
          'updated_at',
        ]);

        final List<String> branchColumns =
            (await database
                    .customSelect('PRAGMA table_info(store_branches);')
                    .get())
                .map((QueryRow row) => row.read<String>('name'))
                .toList();
        expect(branchColumns, <String>[
          'id',
          'store_id',
          'branch_name',
          'address',
          'created_at',
          'updated_at',
        ]);
      },
    );

    test(
      'enforces non-empty names, foreign keys, and cascade deletes on branches',
      () async {
        final AppDatabase database = await openMemoryDatabase();
        final DateTime now = DateTime.utc(2026, 12, 3, 1);

        final String smId = IdGenerator.uuidV4();
        final String robinsonsId = IdGenerator.uuidV4();
        final String smCebuId = IdGenerator.uuidV4();
        final String smSeasideId = IdGenerator.uuidV4();
        final String robinsonsGalleriaId = IdGenerator.uuidV4();

        await database
            .into(database.stores)
            .insert(
              StoresCompanion.insert(
                id: smId,
                name: 'SM Supermarket',
                notes: const Value('Primary weekly chain'),
                createdAt: now,
                updatedAt: now,
              ),
            );
        await database
            .into(database.stores)
            .insert(
              StoresCompanion.insert(
                id: robinsonsId,
                name: 'Robinsons Supermarket',
                createdAt: now,
                updatedAt: now,
              ),
            );

        await database
            .into(database.storeBranches)
            .insert(
              StoreBranchesCompanion.insert(
                id: smCebuId,
                storeId: smId,
                branchName: 'SM City Cebu',
                address: const Value('North Reclamation Area, Cebu City'),
                createdAt: now,
                updatedAt: now,
              ),
            );
        await database
            .into(database.storeBranches)
            .insert(
              StoreBranchesCompanion.insert(
                id: smSeasideId,
                storeId: smId,
                branchName: 'SM Seaside',
                createdAt: now,
                updatedAt: now,
              ),
            );
        await database
            .into(database.storeBranches)
            .insert(
              StoreBranchesCompanion.insert(
                id: robinsonsGalleriaId,
                storeId: robinsonsId,
                branchName: 'Robinsons Galleria Cebu',
                createdAt: now,
                updatedAt: now,
              ),
            );

        // Blank store name rejected by CHECK constraint.
        await expectLater(
          database
              .into(database.stores)
              .insert(
                StoresCompanion.insert(
                  id: IdGenerator.uuidV4(),
                  name: '   ',
                  createdAt: now,
                  updatedAt: now,
                ),
              ),
          throwsA(isA<SqliteException>()),
        );

        // Blank branch name rejected by CHECK constraint.
        await expectLater(
          database
              .into(database.storeBranches)
              .insert(
                StoreBranchesCompanion.insert(
                  id: IdGenerator.uuidV4(),
                  storeId: smId,
                  branchName: '  ',
                  createdAt: now,
                  updatedAt: now,
                ),
              ),
          throwsA(isA<SqliteException>()),
        );

        // Unknown parent store rejected by FK constraint.
        await expectLater(
          database
              .into(database.storeBranches)
              .insert(
                StoreBranchesCompanion.insert(
                  id: IdGenerator.uuidV4(),
                  storeId: IdGenerator.uuidV4(),
                  branchName: 'Orphan Branch',
                  createdAt: now,
                  updatedAt: now,
                ),
              ),
          throwsA(isA<SqliteException>()),
        );

        // Deleting a store cascades to all of its branches only.
        await (database.delete(
          database.stores,
        )..where((table) => table.id.equals(smId))).go();

        final List<StoreRow> remainingStores = await database
            .select(database.stores)
            .get();
        expect(remainingStores.map((StoreRow row) => row.id), <String>[
          robinsonsId,
        ]);

        final List<StoreBranchRow> remainingBranches = await database
            .select(database.storeBranches)
            .get();
        expect(remainingBranches.map((StoreBranchRow row) => row.id), <String>[
          robinsonsGalleriaId,
        ]);
      },
    );

    test(
      'upgrades a v5 database to v6 without losing existing user data',
      () async {
        final ({AppDatabase database, Directory directory, String path})
        opened = await openFileDatabase();
        final AppDatabase first = opened.database;
        final DateTime now = DateTime.utc(2026, 12, 3, 2);

        final String customListId = IdGenerator.uuidV4();
        final String customItemId = IdGenerator.uuidV4();
        final String productId = IdGenerator.uuidV4();
        final String productCategoryId =
            (await first.select(first.productCategories).get()).first.id;

        await first
            .into(first.products)
            .insert(
              ProductsCompanion.insert(
                id: productId,
                name: 'Calamansi Juice',
                categoryId: productCategoryId,
                unit: 'bottle',
                brand: const Value('Island Fresh'),
                createdAt: now,
                updatedAt: now,
              ),
            );
        await first
            .into(first.groceryLists)
            .insert(
              GroceryListsCompanion.insert(
                id: customListId,
                name: 'Pre-v6 Completed Trip',
                status: GroceryListStatus.completed,
                budget: const Value(150000),
                completedAt: Value(now),
                createdAt: now,
                updatedAt: now,
              ),
            );
        await first
            .into(first.groceryListItems)
            .insert(
              GroceryListItemsCompanion.insert(
                id: customItemId,
                groceryListId: customListId,
                itemName: 'Calamansi Juice',
                quantityMilli: 2000,
                unit: const Value('bottle'),
                estimatedUnitPrice: const Value(8550),
                isChecked: const Value(true),
                sortOrder: const Value(1),
                productId: Value(productId),
                productNameSnapshot: const Value('Calamansi Juice'),
                productBrandSnapshot: const Value('Island Fresh'),
                unitSnapshot: const Value('bottle'),
                createdAt: now,
                updatedAt: now,
              ),
            );

        // Simulate a true v5 database file that predates stores/store_branches.
        await first.customStatement('DROP TABLE IF EXISTS store_branches;');
        await first.customStatement('DROP TABLE IF EXISTS stores;');
        await first.customStatement('PRAGMA user_version = 5;');
        await first.close();

        final AppDatabase reopened = AppDatabase(
          NativeDatabase(File(opened.path)),
        );
        addTearDown(() => reopened.close());
        await reopened.select(reopened.stores).get();

        final int version =
            (await reopened.customSelect('PRAGMA user_version;').get()).first
                .read<int>('user_version');
        expect(version, 6);

        // Existing user data is completely preserved.
        final GroceryListRow preservedList = await (reopened.select(
          reopened.groceryLists,
        )..where((table) => table.id.equals(customListId))).getSingle();
        expect(preservedList.name, 'Pre-v6 Completed Trip');
        expect(preservedList.status, GroceryListStatus.completed);
        expect(preservedList.budget, 150000);
        expect(preservedList.completedAt?.toUtc(), now);

        final GroceryListItemRow preservedItem = await (reopened.select(
          reopened.groceryListItems,
        )..where((table) => table.id.equals(customItemId))).getSingle();
        expect(preservedItem.itemName, 'Calamansi Juice');
        expect(preservedItem.quantityMilli, 2000);
        expect(preservedItem.estimatedUnitPrice, 8550);
        expect(preservedItem.isChecked, isTrue);
        expect(preservedItem.productNameSnapshot, 'Calamansi Juice');
        expect(preservedItem.productBrandSnapshot, 'Island Fresh');
        expect(preservedItem.unitSnapshot, 'bottle');

        final ProductRow preservedProduct = await (reopened.select(
          reopened.products,
        )..where((table) => table.id.equals(productId))).getSingle();
        expect(preservedProduct.name, 'Calamansi Juice');

        // New v6 tables and cascade delete work immediately after upgrade.
        final String storeId = IdGenerator.uuidV4();
        final String branchId = IdGenerator.uuidV4();
        await reopened
            .into(reopened.stores)
            .insert(
              StoresCompanion.insert(
                id: storeId,
                name: 'Metro Supermarket',
                notes: const Value('Near office'),
                createdAt: now,
                updatedAt: now,
              ),
            );
        await reopened
            .into(reopened.storeBranches)
            .insert(
              StoreBranchesCompanion.insert(
                id: branchId,
                storeId: storeId,
                branchName: 'Ayala Center Cebu',
                address: const Value('Cebu Business Park'),
                createdAt: now,
                updatedAt: now,
              ),
            );

        expect(await reopened.select(reopened.stores).get(), hasLength(1));
        expect(
          await reopened.select(reopened.storeBranches).get(),
          hasLength(1),
        );

        await (reopened.delete(
          reopened.stores,
        )..where((table) => table.id.equals(storeId))).go();
        expect(await reopened.select(reopened.storeBranches).get(), isEmpty);
      },
    );
  });
}
