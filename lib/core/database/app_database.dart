import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../features/grocery_lists/data/sample_grocery_lists.dart';
import '../../features/grocery_lists/domain/grocery_category.dart';
import '../../features/grocery_lists/domain/grocery_list.dart';
import '../../features/grocery_lists/domain/grocery_list_input.dart';
import '../../features/products/domain/product_category.dart';
import 'grocery_status_converter.dart';
import 'grocery_tables.dart';
import 'product_tables.dart';
import 'shopping_session_status.dart';
import 'shopping_session_status_converter.dart';
import 'shopping_session_tables.dart';
import 'store_tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Categories,
    GroceryLists,
    GroceryListItems,
    ProductCategories,
    Products,
    ProductBarcodes,
    ShoppingSessions,
    ShoppingSessionItems,
    Stores,
    StoreBranches,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Production constructor. `driftDatabase` resolves the platform-specific
  /// application documents directory on native platforms, uses IndexedDB/OPFS
  /// on the web, and opens SQLite in a background isolate.
  AppDatabase([QueryExecutor? executor])
    : super(
        executor ??
            driftDatabase(
              name: _databaseName,
              web: DriftWebOptions(
                sqlite3Wasm: Uri.parse('sqlite3.wasm'),
                driftWorker: Uri.parse('drift_worker.js'),
              ),
            ),
      );

  static const String _databaseName = 'grocery_mate';

  /// Fixed timestamp keeps first-run seeding deterministic.
  static final DateTime _seedCreatedAt = DateTime.utc(2026, 10, 1);

  @override
  int get schemaVersion => 6;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator migrator) async {
      await migrator.createAll();
      await _seedFirstRun();
      await _seedProductCategories();
    },
    onUpgrade: (Migrator migrator, int from, int to) async {
      // Schema 2 adds the product catalog without altering existing tables.
      if (from < 2) {
        await migrator.createTable(productCategories);
        await migrator.createTable(products);
        await migrator.createTable(productBarcodes);
        await migrator.createIndex(productCategoriesNormalizedNameUnique);
        await migrator.createIndex(productsCategoryId);
        await migrator.createIndex(productsIsArchived);
        await migrator.createIndex(productsName);
        await migrator.createIndex(productsCreatedAt);
        await migrator.createIndex(productsUpdatedAt);
        await migrator.createIndex(productBarcodesProductIdUnique);
        await migrator.createIndex(productBarcodesValueUnique);
        await _seedProductCategories();
      }

      // Schema 3 extends the existing item table with optional catalog
      // references and snapshots. SQLite cannot add a foreign key with
      // ALTER TABLE ADD COLUMN, so the child table is rebuilt while every
      // existing column value is copied across. No parent data is touched.
      if (from < 3) {
        await _migrateGroceryListItemsToV3();
      }

      // Schema 4 adds shopping-session snapshots without altering existing
      // rows. Deleting a grocery list clears the optional session reference
      // (SET NULL), so historical sessions survive list deletion; deleting a
      // session cascades only to its own copied items.
      if (from < 4) {
        await migrator.createTable(shoppingSessions);
        await migrator.createIndex(shoppingSessionsGroceryListId);
        await migrator.createIndex(shoppingSessionsStatus);
        await migrator.createIndex(shoppingSessionsStartedAt);
        await migrator.createIndex(shoppingSessionsOneInProgressPerList);
        await migrator.createTable(shoppingSessionItems);
        await migrator.createIndex(shoppingSessionItemsSessionId);
        await migrator.createIndex(shoppingSessionItemsGroceryListItemId);
        await migrator.createIndex(shoppingSessionItemsProductId);
      }

      // Schema 5 adds a completion timestamp to grocery lists. Shopping
      // History reuses completed lists directly, so no historical rows are
      // copied or deleted; existing lists simply start with a null timestamp.
      if (from < 5) {
        await _addGroceryListCompletionColumn(migrator);
      }

      // Schema 6 adds store and store-branch tables without altering any
      // existing tables or user data. Deleting a store cascades only to its
      // child branches.
      if (from < 6) {
        await _createStoreTables(migrator);
      }
    },
    beforeOpen: (OpeningDetails details) async {
      // SQLite does not enable foreign keys by default.
      await customStatement('PRAGMA foreign_keys = ON;');
    },
  );

  Future<void> _migrateGroceryListItemsToV3() async {
    const String unitValues =
        "'piece', 'kg', 'g', 'l', 'ml', 'pack', 'box', 'bottle', 'can', "
        "'dozen', 'bundle'";

    await customStatement('DROP TABLE IF EXISTS grocery_list_items_v3;');
    await customStatement('''
      CREATE TABLE grocery_list_items_v3 (
        id TEXT NOT NULL PRIMARY KEY,
        grocery_list_id TEXT NOT NULL
          REFERENCES grocery_lists (id) ON DELETE CASCADE,
        item_name TEXT NOT NULL CHECK (length(trim(item_name)) > 0),
        quantity_milli INTEGER NOT NULL CHECK (quantity_milli > 0),
        unit TEXT CHECK (unit IS NULL OR unit IN ($unitValues)),
        estimated_unit_price INTEGER
          CHECK (estimated_unit_price IS NULL OR estimated_unit_price >= 0),
        notes TEXT,
        is_checked BOOLEAN NOT NULL DEFAULT 0 CHECK (is_checked IN (0, 1)),
        sort_order INTEGER NOT NULL DEFAULT 0,
        product_id TEXT REFERENCES products (id) ON DELETE SET NULL,
        product_name_snapshot TEXT,
        product_brand_snapshot TEXT,
        unit_snapshot TEXT
          CHECK (unit_snapshot IS NULL OR unit_snapshot IN ($unitValues)),
        created_at DATETIME NOT NULL,
        updated_at DATETIME NOT NULL
      );
    ''');
    await customStatement('''
      INSERT INTO grocery_list_items_v3 (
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
    await customStatement('DROP TABLE grocery_list_items;');
    await customStatement(
      'ALTER TABLE grocery_list_items_v3 RENAME TO grocery_list_items;',
    );
    await customStatement(
      'CREATE INDEX grocery_list_items_list_id '
      'ON grocery_list_items (grocery_list_id);',
    );
    await customStatement(
      'CREATE INDEX grocery_list_items_product_id '
      'ON grocery_list_items (product_id);',
    );
  }

  /// Adds the v5 column and index only when they are missing. Keeping this
  /// idempotent protects databases that were opened by an interim build and
  /// already contain the column but still carry an older user_version.
  Future<void> _addGroceryListCompletionColumn(Migrator migrator) async {
    final List<QueryRow> columns = (await customSelect(
      'PRAGMA table_info(grocery_lists);',
    ).get()).toList();
    final bool hasColumn = columns.any(
      (QueryRow row) => row.read<String>('name') == 'completed_at',
    );
    if (!hasColumn) {
      await migrator.addColumn(groceryLists, groceryLists.completedAt);
    }

    final List<QueryRow> indexes = (await customSelect(
      "SELECT name FROM sqlite_master WHERE type = 'index' "
      "AND name = 'grocery_lists_completed_at'",
    ).get()).toList();
    if (indexes.isEmpty) {
      await migrator.createIndex(groceryListsCompletedAt);
    }
  }

  /// Creates the v6 store and branch tables and indexes only when missing so
  /// upgrades remain forward-only, non-destructive, and idempotent.
  Future<void> _createStoreTables(Migrator migrator) async {
    final Set<String> existingTables = (await customSelect(
      "SELECT name FROM sqlite_master WHERE type = 'table' "
      "AND name IN ('stores', 'store_branches')",
    ).get()).map((QueryRow row) => row.read<String>('name')).toSet();

    if (!existingTables.contains('stores')) {
      await migrator.createTable(stores);
    }
    if (!existingTables.contains('store_branches')) {
      await migrator.createTable(storeBranches);
    }

    final Set<String> existingIndexes = (await customSelect(
      "SELECT name FROM sqlite_master WHERE type = 'index' "
      "AND name IN ("
      "'stores_name', 'stores_updated_at', "
      "'store_branches_store_id', 'store_branches_branch_name', "
      "'store_branches_updated_at')",
    ).get()).map((QueryRow row) => row.read<String>('name')).toSet();

    if (!existingIndexes.contains('stores_name')) {
      await migrator.createIndex(storesName);
    }
    if (!existingIndexes.contains('stores_updated_at')) {
      await migrator.createIndex(storesUpdatedAt);
    }
    if (!existingIndexes.contains('store_branches_store_id')) {
      await migrator.createIndex(storeBranchesStoreId);
    }
    if (!existingIndexes.contains('store_branches_branch_name')) {
      await migrator.createIndex(storeBranchesBranchName);
    }
    if (!existingIndexes.contains('store_branches_updated_at')) {
      await migrator.createIndex(storeBranchesUpdatedAt);
    }
  }

  Future<void> _seedFirstRun() async {
    await transaction(() async {
      final List<CategoryRow> existingCategories = await select(categories)
          .get();
      if (existingCategories.isNotEmpty) return;

      await batch((Batch batch) {
        batch.insertAll(categories, <CategoriesCompanion>[
          for (final GroceryCategory category in GroceryCategory.predefined)
            CategoriesCompanion.insert(
              id: category.id,
              name: category.name,
              isSystem: const Value(true),
              sortOrder: Value(category.sortOrder),
              createdAt: _seedCreatedAt,
            ),
        ]);
        batch.insertAll(groceryLists, <GroceryListsCompanion>[
          for (final GroceryList list in sampleGroceryLists)
            GroceryListsCompanion.insert(
              id: list.id,
              name: list.title,
              categoryId: Value(list.category?.id),
              budget: Value(GroceryListInput.budgetToCentavos(list.budget)),
              status: list.status,
              completedAt: list.status == GroceryListStatus.completed
                  ? Value(list.updatedAt.toUtc())
                  : const Value(null),
              createdAt: list.updatedAt.toUtc(),
              updatedAt: list.updatedAt.toUtc(),
            ),
        ]);
      });
    });
  }

  /// Product categories are seeded only by [MigrationStrategy.onCreate] or the
  /// 1 → 2 upgrade, never by a routine app launch.
  Future<void> _seedProductCategories() async {
    await transaction(() async {
      final List<ProductCategoryRow> existing = await select(productCategories)
          .get();
      if (existing.isNotEmpty) return;

      await batch((Batch batch) {
        batch.insertAll(productCategories, <ProductCategoriesCompanion>[
          for (final ProductCategory category in ProductCategory.predefined)
            ProductCategoriesCompanion.insert(
              id: category.id,
              name: category.name,
              isPredefined: const Value(true),
              sortOrder: Value(category.sortOrder),
              createdAt: _seedCreatedAt,
              updatedAt: _seedCreatedAt,
            ),
        ]);
      });
    });
  }
}
