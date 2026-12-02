import 'package:drift/drift.dart';

import 'grocery_status_converter.dart';
import 'product_tables.dart';

/// Persisted system and user-created categories.
@DataClassName('CategoryRow')
@TableIndex.sql(
  'CREATE UNIQUE INDEX categories_normalized_name_unique '
  'ON categories (lower(trim(name)));',
)
class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  BoolColumn get isSystem => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => <String>[
    'CHECK (length(trim(name)) > 0)',
  ];
}

/// Grocery list metadata. Monetary values are integer centavos.
@DataClassName('GroceryListRow')
@TableIndex(name: 'grocery_lists_category_id', columns: {#categoryId})
@TableIndex(name: 'grocery_lists_status', columns: {#status})
@TableIndex(name: 'grocery_lists_completed_at', columns: {#completedAt})
@TableIndex(name: 'grocery_lists_updated_at', columns: {#updatedAt})
class GroceryLists extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get categoryId => text().nullable().references(
    Categories,
    #id,
    onDelete: KeyAction.setNull,
  )();
  IntColumn get budget => integer().nullable()();
  TextColumn get status => text().map(const GroceryListStatusConverter())();

  /// Set when a list is finished. Completed lists are the basis of Shopping
  /// History; active and archived lists keep this value null.
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => <String>[
    'CHECK (length(trim(name)) > 0)',
    "CHECK (status IN ('active', 'completed', 'archived'))",
    'CHECK (budget IS NULL OR budget >= 0)',
  ];
}

/// Items belonging to a grocery list.
///
/// Catalog references are nullable and are paired with name/unit snapshots so
/// later catalog edits never rewrite an existing list item.
@DataClassName('GroceryListItemRow')
@TableIndex(name: 'grocery_list_items_list_id', columns: {#groceryListId})
@TableIndex(name: 'grocery_list_items_product_id', columns: {#productId})
class GroceryListItems extends Table {
  TextColumn get id => text()();
  TextColumn get groceryListId =>
      text().references(GroceryLists, #id, onDelete: KeyAction.cascade)();
  TextColumn get itemName => text()();
  IntColumn get quantityMilli => integer()();
  TextColumn get unit => text().nullable()();
  IntColumn get estimatedUnitPrice => integer().nullable()();
  TextColumn get notes => text().nullable()();
  BoolColumn get isChecked => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  TextColumn get productId => text().nullable().references(
    Products,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get productNameSnapshot => text().nullable()();
  TextColumn get productBrandSnapshot => text().nullable()();
  TextColumn get unitSnapshot => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => <String>[
    'CHECK (length(trim(item_name)) > 0)',
    'CHECK (quantity_milli > 0)',
    "CHECK (unit IS NULL OR unit IN ('piece', 'kg', 'g', 'l', 'ml', 'pack', "
        "'box', 'bottle', 'can', 'dozen', 'bundle'))",
    'CHECK (estimated_unit_price IS NULL OR estimated_unit_price >= 0)',
    "CHECK (unit_snapshot IS NULL OR unit_snapshot IN ('piece', 'kg', 'g', "
        "'l', 'ml', 'pack', 'box', 'bottle', 'can', 'dozen', 'bundle'))",
  ];
}
