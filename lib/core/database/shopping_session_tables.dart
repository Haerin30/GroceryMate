import 'package:drift/drift.dart';

import 'grocery_tables.dart';
import 'product_tables.dart';
import 'shopping_session_status_converter.dart';

/// Header for one shopping trip started from a grocery list.
///
/// [groceryListId] uses `ON DELETE SET NULL` so deleting the source list never
/// destroys historical sessions. The list name is copied at creation time so
/// the session stays readable after that reference is cleared.
@DataClassName('ShoppingSessionRow')
@TableIndex(
  name: 'shopping_sessions_grocery_list_id',
  columns: {#groceryListId},
)
@TableIndex(name: 'shopping_sessions_status', columns: {#status})
@TableIndex(name: 'shopping_sessions_started_at', columns: {#startedAt})
@TableIndex.sql(
  'CREATE UNIQUE INDEX shopping_sessions_one_in_progress_per_list '
  'ON shopping_sessions (grocery_list_id) '
  "WHERE status = 'in_progress' AND grocery_list_id IS NOT NULL;",
)
class ShoppingSessions extends Table {
  TextColumn get id => text()();
  TextColumn get groceryListId => text().nullable().references(
    GroceryLists,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get groceryListNameSnapshot => text()();
  TextColumn get status => text().map(const ShoppingSessionStatusConverter())();
  DateTimeColumn get startedAt => dateTime()();
  DateTimeColumn get completedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => <String>[
    'CHECK (length(trim(grocery_list_name_snapshot)) > 0)',
    "CHECK (status IN ('in_progress', 'completed'))",
    'CHECK ((status = \'in_progress\' AND completed_at IS NULL) OR '
        '(status = \'completed\' AND completed_at IS NOT NULL))',
  ];
}

/// Independent snapshot of a planned grocery-list item.
///
/// Optional references use `ON DELETE SET NULL`; session items are removed only
/// when their parent session is deleted (`ON DELETE CASCADE`).
@DataClassName('ShoppingSessionItemRow')
@TableIndex(
  name: 'shopping_session_items_session_id',
  columns: {#shoppingSessionId},
)
@TableIndex(
  name: 'shopping_session_items_grocery_list_item_id',
  columns: {#groceryListItemId},
)
@TableIndex(name: 'shopping_session_items_product_id', columns: {#productId})
class ShoppingSessionItems extends Table {
  TextColumn get id => text()();
  TextColumn get shoppingSessionId =>
      text().references(ShoppingSessions, #id, onDelete: KeyAction.cascade)();
  TextColumn get groceryListItemId => text().nullable().references(
    GroceryListItems,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get productId => text().nullable().references(
    Products,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get productNameSnapshot => text()();
  TextColumn get productBrandSnapshot => text().nullable()();
  TextColumn get unitSnapshot => text().nullable()();
  TextColumn get notesSnapshot => text().nullable()();
  IntColumn get quantityPlanned => integer()();
  IntColumn get estimatedUnitPrice => integer().nullable()();
  IntColumn get actualQuantity => integer().nullable()();
  IntColumn get actualUnitPrice => integer().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get isUnplanned => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => <String>[
    'CHECK (length(trim(product_name_snapshot)) > 0)',
    'CHECK (quantity_planned > 0)',
    'CHECK (estimated_unit_price IS NULL OR estimated_unit_price >= 0)',
    'CHECK (actual_quantity IS NULL OR actual_quantity >= 0)',
    'CHECK (actual_unit_price IS NULL OR actual_unit_price >= 0)',
    'CHECK (is_unplanned IN (0, 1))',
  ];
}
