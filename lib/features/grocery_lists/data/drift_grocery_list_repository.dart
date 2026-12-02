import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/utils/id_generator.dart';
import '../../products/domain/product_unit.dart';
import '../domain/grocery_category.dart';
import '../domain/grocery_list.dart';
import '../domain/grocery_list_item.dart';
import '../domain/grocery_list_item_input.dart';
import '../domain/grocery_list_item_money.dart';
import '../domain/grocery_list_input.dart';
import 'grocery_list_repository.dart';

/// Drift-backed implementation of [GroceryListRepository].
class DriftGroceryListRepository implements GroceryListRepository {
  DriftGroceryListRepository(this._database, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final AppDatabase _database;
  final DateTime Function() _now;

  static const String _readOnlyMessage =
      'This list is no longer Active. Reactivate or duplicate it to change items.';

  @override
  Stream<List<GroceryList>> watchLists() => _listsSelectable().watch();

  @override
  Stream<List<GroceryCategory>> watchCategories() =>
      _categoriesSelectable().watch();

  @override
  Future<List<GroceryList>> getAllLists() => _listsSelectable().get();

  @override
  Future<GroceryList?> getList(String id) async {
    final List<GroceryList> matches = await _listsSelectable(id: id).get();
    return matches.isEmpty ? null : matches.first;
  }

  @override
  Future<GroceryList> createList({
    required String title,
    GroceryCategory? category,
    double? budget,
    String? newCategoryName,
  }) {
    final String cleanTitle = GroceryListInput.cleanTitle(title);
    final int? cents = GroceryListInput.budgetToCentavos(budget);

    return _database.transaction(() async {
      final CategoryRow? categoryRow = await _resolveCategoryRow(
        category,
        newCategoryName,
      );
      final DateTime now = _now().toUtc();
      final String id = IdGenerator.uuidV4();

      await _database
          .into(_database.groceryLists)
          .insert(
            GroceryListsCompanion.insert(
              id: id,
              name: cleanTitle,
              categoryId: Value(categoryRow?.id),
              budget: Value(cents),
              status: GroceryListStatus.active,
              createdAt: now,
              updatedAt: now,
            ),
          );

      return GroceryList(
        id: id,
        title: cleanTitle,
        category: categoryRow == null ? null : _mapCategory(categoryRow),
        status: GroceryListStatus.active,
        budget: GroceryListInput.budgetFromCentavos(cents),
        completedAt: null,
        updatedAt: now.toLocal(),
      );
    });
  }

  @override
  Future<GroceryList?> updateList(
    String id, {
    required String title,
    GroceryCategory? category,
    required double? budget,
    String? newCategoryName,
  }) {
    final String cleanTitle = GroceryListInput.cleanTitle(title);
    final int? cents = GroceryListInput.budgetToCentavos(budget);

    return _database.transaction(() async {
      final GroceryListRow? existing = await _listRow(id);
      if (existing == null) return null;

      final CategoryRow? categoryRow = await _resolveCategoryRow(
        category,
        newCategoryName,
      );
      final DateTime now = _now().toUtc();

      await (_database.update(
        _database.groceryLists,
      )..where((table) => table.id.equals(id))).write(
        GroceryListsCompanion(
          name: Value(cleanTitle),
          categoryId: Value(categoryRow?.id),
          budget: Value(cents),
          updatedAt: Value(now),
        ),
      );

      return GroceryList(
        id: id,
        title: cleanTitle,
        category: categoryRow == null ? null : _mapCategory(categoryRow),
        status: existing.status,
        budget: GroceryListInput.budgetFromCentavos(cents),
        completedAt: existing.completedAt?.toLocal(),
        updatedAt: now.toLocal(),
      );
    });
  }

  @override
  Future<bool> deleteList(String id) async {
    final int deleted = await (_database.delete(
      _database.groceryLists,
    )..where((table) => table.id.equals(id))).go();
    return deleted > 0;
  }

  @override
  Future<GroceryList?> setStatus(String id, GroceryListStatus status) async {
    final GroceryListRow? existing = await _listRow(id);
    if (existing == null) return null;
    if (existing.status == status) return getList(id);

    final DateTime now = _now().toUtc();
    final DateTime? completedAt = status == GroceryListStatus.completed
        ? now
        : null;
    await (_database.update(
      _database.groceryLists,
    )..where((table) => table.id.equals(id))).write(
      GroceryListsCompanion(
        status: Value(status),
        completedAt: Value(completedAt),
        updatedAt: Value(now),
      ),
    );

    return getList(id);
  }

  @override
  Future<GroceryList?> completeList(String id, {DateTime? completedAt}) async {
    final GroceryListRow? existing = await _listRow(id);
    if (existing == null) return null;
    if (existing.status == GroceryListStatus.completed) return getList(id);

    final DateTime finishedAt = (completedAt ?? _now()).toUtc();
    await (_database.update(
      _database.groceryLists,
    )..where((table) => table.id.equals(id))).write(
      GroceryListsCompanion(
        status: const Value(GroceryListStatus.completed),
        completedAt: Value(finishedAt),
        updatedAt: Value(finishedAt),
      ),
    );
    return getList(id);
  }

  @override
  Future<GroceryList> duplicateList(String sourceListId, {String? title}) {
    return _database.transaction(() async {
      final GroceryListRow? source = await _listRow(sourceListId);
      if (source == null) {
        throw ArgumentError.value(
          sourceListId,
          'sourceListId',
          'Unknown grocery list',
        );
      }

      final String cleanTitle = GroceryListInput.cleanTitle(
        title ?? '${source.name} (Copy)',
      );
      final DateTime now = _now().toUtc();
      final String newId = IdGenerator.uuidV4();

      // The category FK uses SET NULL, so any non-null id here is still valid.
      await _database
          .into(_database.groceryLists)
          .insert(
            GroceryListsCompanion.insert(
              id: newId,
              name: cleanTitle,
              categoryId: Value(source.categoryId),
              budget: Value(source.budget),
              status: GroceryListStatus.active,
              createdAt: now,
              updatedAt: now,
            ),
          );

      final List<GroceryListItem> sourceItems = await _itemsSelectable(
        listId: sourceListId,
      ).get();
      await _database.batch((Batch batch) {
        for (final GroceryListItem item in sourceItems) {
          batch.insert(
            _database.groceryListItems,
            GroceryListItemsCompanion.insert(
              id: IdGenerator.uuidV4(),
              groceryListId: newId,
              itemName: item.name,
              quantityMilli: GroceryListItemMoney.quantityToMilli(
                item.quantity,
              ),
              unit: Value(item.unit),
              estimatedUnitPrice: Value(
                GroceryListItemMoney.priceToCentavos(item.estimatedUnitPrice),
              ),
              notes: Value(item.notes),
              // A fresh trip starts with an empty checklist.
              isChecked: const Value(false),
              sortOrder: Value(item.sortOrder),
              productId: Value(item.productId),
              productNameSnapshot: Value(item.productNameSnapshot),
              productBrandSnapshot: Value(item.productBrandSnapshot),
              unitSnapshot: Value(item.unitSnapshot),
              createdAt: now,
              updatedAt: now,
            ),
          );
        }
      });

      final GroceryList? created = await getList(newId);
      if (created == null) {
        throw StateError('Duplicated grocery list $newId was not persisted');
      }
      return created;
    });
  }

  @override
  Future<GroceryCategory> addCustomCategory(String name) {
    final String? cleanName = GroceryCategory.cleanName(name);
    if (cleanName == null) {
      throw ArgumentError.value(name, 'name', 'Category name is required');
    }
    return _insertOrFindCustomCategory(cleanName).then(_mapCategory);
  }

  @override
  Stream<List<GroceryListItem>> watchItems({String? listId}) =>
      _itemsSelectable(listId: listId).watch();

  @override
  Future<List<GroceryListItem>> getItems({String? listId}) =>
      _itemsSelectable(listId: listId).get();

  @override
  Future<GroceryListItem?> getItem(String id) async {
    final List<GroceryListItem> matches = await _itemsSelectable(id: id).get();
    return matches.isEmpty ? null : matches.first;
  }

  @override
  Future<GroceryListItem> createItem(GroceryListItemInput input) {
    final GroceryListItemInput clean = input.cleaned();

    return _database.transaction(() async {
      await _requireEditableListRow(clean.groceryListId);
      final DateTime now = _now().toUtc();
      final String id = IdGenerator.uuidV4();
      final int sortOrder = await _nextSortOrder(clean.groceryListId);

      await _database
          .into(_database.groceryListItems)
          .insert(
            GroceryListItemsCompanion.insert(
              id: id,
              groceryListId: clean.groceryListId,
              itemName: clean.name,
              quantityMilli: GroceryListItemInput.quantityToMilli(
                clean.quantity,
              ),
              unit: Value(clean.unit.value),
              estimatedUnitPrice: Value(
                GroceryListItemInput.priceToCentavos(clean.estimatedUnitPrice),
              ),
              notes: Value(clean.notes),
              isChecked: Value(clean.isChecked),
              sortOrder: Value(sortOrder),
              productId: Value(clean.productId),
              productNameSnapshot: Value(clean.productNameSnapshot),
              productBrandSnapshot: Value(clean.productBrandSnapshot),
              unitSnapshot: Value(clean.unitSnapshot),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await _touchList(clean.groceryListId, now);
      return _getItemOrThrow(id);
    });
  }

  @override
  Future<GroceryListItem?> updateItem(String id, GroceryListItemInput input) {
    final GroceryListItemInput clean = input.cleaned();

    return _database.transaction(() async {
      final GroceryListItemRow? existing = await _itemRow(id);
      if (existing == null) return null;
      await _requireEditableListRow(existing.groceryListId);
      await _requireEditableListRow(clean.groceryListId);

      final DateTime now = _now().toUtc();
      await (_database.update(
        _database.groceryListItems,
      )..where((table) => table.id.equals(id))).write(
        GroceryListItemsCompanion(
          groceryListId: Value(clean.groceryListId),
          itemName: Value(clean.name),
          quantityMilli: Value(
            GroceryListItemInput.quantityToMilli(clean.quantity),
          ),
          unit: Value(clean.unit.value),
          estimatedUnitPrice: Value(
            GroceryListItemInput.priceToCentavos(clean.estimatedUnitPrice),
          ),
          notes: Value(clean.notes),
          isChecked: Value(clean.isChecked),
          productId: Value(clean.productId ?? existing.productId),
          productNameSnapshot: Value(
            clean.productNameSnapshot ?? existing.productNameSnapshot,
          ),
          productBrandSnapshot: Value(
            clean.productBrandSnapshot ?? existing.productBrandSnapshot,
          ),
          unitSnapshot: Value(clean.unitSnapshot ?? existing.unitSnapshot),
          updatedAt: Value(now),
        ),
      );
      await _touchList(clean.groceryListId, now);
      await _touchList(existing.groceryListId, now);
      return getItem(id);
    });
  }

  @override
  Future<bool> deleteItem(String id) async {
    final GroceryListItemRow? existing = await _itemRow(id);
    if (existing == null) return false;
    await _requireEditableListRow(existing.groceryListId);

    return _database.transaction(() async {
      await (_database.delete(
        _database.groceryListItems,
      )..where((table) => table.id.equals(id))).go();
      await _touchList(existing.groceryListId, _now().toUtc());
      return true;
    });
  }

  @override
  Future<GroceryListItem?> setItemChecked(
    String id, {
    required bool checked,
  }) async {
    final GroceryListItemRow? existing = await _itemRow(id);
    if (existing == null) return null;
    await _requireEditableListRow(existing.groceryListId);
    if (existing.isChecked == checked) return getItem(id);

    final DateTime now = _now().toUtc();
    await (_database.update(
      _database.groceryListItems,
    )..where((table) => table.id.equals(id))).write(
      GroceryListItemsCompanion(
        isChecked: Value(checked),
        updatedAt: Value(now),
      ),
    );
    await _touchList(existing.groceryListId, now);
    return getItem(id);
  }

  @override
  Future<GroceryListItem?> adjustItemQuantity(String id, {required double by}) {
    final int deltaMilli = GroceryListItemMoney.quantityDeltaToMilli(by);

    return _database.transaction(() async {
      final GroceryListItemRow? existing = await _itemRow(id);
      if (existing == null) return null;
      await _requireEditableListRow(existing.groceryListId);

      final int nextMilli = existing.quantityMilli + deltaMilli;
      if (nextMilli <= 0) return getItem(id);
      GroceryListItemMoney.cleanQuantity(
        GroceryListItemMoney.quantityFromMilli(nextMilli),
      );

      final DateTime now = _now().toUtc();
      await (_database.update(
        _database.groceryListItems,
      )..where((table) => table.id.equals(id))).write(
        GroceryListItemsCompanion(
          quantityMilli: Value(nextMilli),
          updatedAt: Value(now),
        ),
      );
      await _touchList(existing.groceryListId, now);
      return getItem(id);
    });
  }

  @override
  Future<GroceryListItem?> restoreItem(GroceryListItem item) {
    final String listId = GroceryListItemInput.cleanListId(item.groceryListId);
    final String name = GroceryListItemInput.cleanName(item.name);
    final int quantityMilli = GroceryListItemMoney.quantityToMilli(
      item.quantity,
    );
    final String unit =
        item.unit ?? item.unitSnapshot ?? ProductUnit.piece.value;

    return _database.transaction(() async {
      await _requireEditableListRow(listId);
      await _database
          .into(_database.groceryListItems)
          .insert(
            GroceryListItemsCompanion.insert(
              id: item.id,
              groceryListId: listId,
              itemName: name,
              quantityMilli: quantityMilli,
              unit: Value(unit),
              estimatedUnitPrice: Value(
                GroceryListItemMoney.priceToCentavos(item.estimatedUnitPrice),
              ),
              notes: Value(GroceryListItemInput.cleanNotes(item.notes)),
              isChecked: Value(item.isChecked),
              sortOrder: Value(item.sortOrder),
              productId: Value(item.productId),
              productNameSnapshot: Value(item.productNameSnapshot),
              productBrandSnapshot: Value(item.productBrandSnapshot),
              unitSnapshot: Value(item.unitSnapshot ?? unit),
              createdAt: item.createdAt.toUtc(),
              updatedAt: item.updatedAt.toUtc(),
            ),
            mode: InsertMode.insertOrReplace,
          );
      await _touchList(listId, _now().toUtc());
      return getItem(item.id);
    });
  }

  @override
  Future<GroceryListItem?> incrementProductItemQuantity(
    String listId,
    String productId, {
    double by = 1,
  }) {
    final String cleanListId = GroceryListItemInput.cleanListId(listId);
    final String cleanProductId = productId.trim();
    if (cleanProductId.isEmpty) {
      throw ArgumentError.value(
        productId,
        'productId',
        'Product id is required',
      );
    }
    final int incrementMilli = GroceryListItemInput.quantityToMilli(by);

    return _database.transaction(() async {
      await _requireEditableListRow(cleanListId);
      final GroceryListItemRow? existing = await _productItemRow(
        cleanListId,
        cleanProductId,
      );
      if (existing == null) return null;

      final int nextQuantityMilli = existing.quantityMilli + incrementMilli;
      GroceryListItemInput.cleanQuantity(
        GroceryListItemInput.quantityFromMilli(nextQuantityMilli),
      );
      final DateTime now = _now().toUtc();
      await (_database.update(
        _database.groceryListItems,
      )..where((table) => table.id.equals(existing.id))).write(
        GroceryListItemsCompanion(
          quantityMilli: Value(nextQuantityMilli),
          updatedAt: Value(now),
        ),
      );
      await _touchList(cleanListId, now);
      return getItem(existing.id);
    });
  }

  Selectable<GroceryList> _listsSelectable({String? id}) {
    final select = _database.select(_database.groceryLists);
    if (id != null) {
      select.where((table) => table.id.equals(id));
    }

    final query = select.join([
      leftOuterJoin(
        _database.categories,
        _database.categories.id.equalsExp(_database.groceryLists.categoryId),
      ),
    ]);
    return query.map((TypedResult row) {
      final GroceryListRow list = row.readTable(_database.groceryLists);
      final CategoryRow? category = row.readTableOrNull(_database.categories);
      return _mapList(list, category == null ? null : _mapCategory(category));
    });
  }

  Selectable<GroceryCategory> _categoriesSelectable() {
    final query = _database.select(_database.categories)
      ..orderBy([
        (table) => OrderingTerm.asc(table.sortOrder),
        (table) => OrderingTerm.asc(table.name),
      ]);
    return query.map(_mapCategory);
  }

  Future<GroceryListRow?> _listRow(String id) async {
    final List<GroceryListRow> rows = await (_database.select(
      _database.groceryLists,
    )..where((table) => table.id.equals(id))).get();
    return rows.isEmpty ? null : rows.first;
  }

  /// Guards item mutations so a completed or archived list cannot be changed
  /// through an Active-list operation that happens to survive in the UI.
  Future<GroceryListRow> _requireEditableListRow(String id) async {
    final GroceryListRow? row = await _listRow(id);
    if (row == null) {
      throw ArgumentError.value(id, 'groceryListId', 'Unknown grocery list');
    }
    if (row.status != GroceryListStatus.active) {
      throw StateError(_readOnlyMessage);
    }
    return row;
  }

  Future<CategoryRow?> _categoryByName(String name) async {
    final String key = GroceryCategory.normalizeName(name);
    final List<CategoryRow> rows = await _database
        .select(_database.categories)
        .get();
    for (final CategoryRow row in rows) {
      if (GroceryCategory.normalizeName(row.name) == key) return row;
    }
    return null;
  }

  Future<CategoryRow?> _resolveCategoryRow(
    GroceryCategory? category,
    String? newCategoryName,
  ) async {
    final String? cleanName = GroceryCategory.cleanName(newCategoryName ?? '');
    if (cleanName != null) {
      final CategoryRow? existing = await _categoryByName(cleanName);
      return existing ?? _insertOrFindCustomCategory(cleanName);
    }
    if (category == null) return null;

    final List<CategoryRow> rows = await (_database.select(
      _database.categories,
    )..where((table) => table.id.equals(category.id))).get();
    if (rows.isEmpty) {
      throw ArgumentError.value(
        category.id,
        'category',
        'Unknown grocery category',
      );
    }
    return rows.first;
  }

  Future<CategoryRow> _insertOrFindCustomCategory(String cleanName) async {
    final CategoryRow? existing = await _categoryByName(cleanName);
    if (existing != null) return existing;

    final List<CategoryRow> rows = await _database
        .select(_database.categories)
        .get();
    final int sortOrder =
        rows.fold<int>(0, (int max, CategoryRow row) {
          return row.sortOrder > max ? row.sortOrder : max;
        }) +
        1;
    final DateTime now = _now().toUtc();
    final String id = IdGenerator.uuidV4();

    await _database
        .into(_database.categories)
        .insert(
          CategoriesCompanion.insert(
            id: id,
            name: cleanName,
            isSystem: const Value(false),
            sortOrder: Value(sortOrder),
            createdAt: now,
          ),
        );

    return CategoryRow(
      id: id,
      name: cleanName,
      isSystem: false,
      sortOrder: sortOrder,
      createdAt: now,
    );
  }

  Selectable<GroceryListItem> _itemsSelectable({String? listId, String? id}) {
    final SimpleSelectStatement<$GroceryListItemsTable, GroceryListItemRow>
    select = _database.select(_database.groceryListItems)
      ..orderBy(<OrderingTerm Function($GroceryListItemsTable)>[
        (table) => OrderingTerm.asc(table.sortOrder),
        (table) => OrderingTerm.asc(table.createdAt),
        (table) => OrderingTerm.asc(table.id),
      ]);
    if (listId != null) {
      select.where((table) => table.groceryListId.equals(listId));
    }
    if (id != null) {
      select.where((table) => table.id.equals(id));
    }
    return select.map(_mapItem);
  }

  Future<GroceryListItemRow?> _itemRow(String id) async {
    final List<GroceryListItemRow> rows = await (_database.select(
      _database.groceryListItems,
    )..where((table) => table.id.equals(id))).get();
    return rows.isEmpty ? null : rows.first;
  }

  Future<GroceryListItemRow?> _productItemRow(
    String listId,
    String productId,
  ) async {
    final List<GroceryListItemRow> rows =
        await (_database.select(_database.groceryListItems)..where(
              (table) =>
                  table.groceryListId.equals(listId) &
                  table.productId.equals(productId),
            ))
            .get();
    if (rows.isEmpty) return null;
    rows.sort((GroceryListItemRow a, GroceryListItemRow b) {
      final int byOrder = a.sortOrder.compareTo(b.sortOrder);
      if (byOrder != 0) return byOrder;
      final int byCreated = a.createdAt.compareTo(b.createdAt);
      if (byCreated != 0) return byCreated;
      return a.id.compareTo(b.id);
    });
    return rows.first;
  }

  Future<GroceryListItem> _getItemOrThrow(String id) async {
    final GroceryListItem? item = await getItem(id);
    if (item == null) throw StateError('Grocery item $id was not persisted');
    return item;
  }

  Future<int> _nextSortOrder(String listId) async {
    final List<GroceryListItemRow> rows = await (_database.select(
      _database.groceryListItems,
    )..where((table) => table.groceryListId.equals(listId))).get();
    return rows.fold<int>(0, (int max, GroceryListItemRow row) {
          return row.sortOrder > max ? row.sortOrder : max;
        }) +
        1;
  }

  Future<void> _touchList(String listId, DateTime now) async {
    await (_database.update(_database.groceryLists)
          ..where((table) => table.id.equals(listId)))
        .write(GroceryListsCompanion(updatedAt: Value(now)));
  }

  GroceryCategory _mapCategory(CategoryRow row) => GroceryCategory(
    id: row.id,
    name: row.name,
    isPredefined: row.isSystem,
    sortOrder: row.sortOrder,
  );

  /// Dates are stored as UTC instants and converted to local time only here,
  /// at the boundary where the UI consumes them.
  GroceryList _mapList(GroceryListRow row, GroceryCategory? category) =>
      GroceryList(
        id: row.id,
        title: row.name,
        category: category,
        status: row.status,
        budget: GroceryListInput.budgetFromCentavos(row.budget),
        completedAt: row.completedAt?.toLocal(),
        updatedAt: row.updatedAt.toLocal(),
      );

  GroceryListItem _mapItem(GroceryListItemRow row) => GroceryListItem(
    id: row.id,
    groceryListId: row.groceryListId,
    name: row.itemName,
    quantity: GroceryListItemInput.quantityFromMilli(row.quantityMilli),
    unit: row.unit,
    estimatedUnitPrice: GroceryListItemInput.priceFromCentavos(
      row.estimatedUnitPrice,
    ),
    notes: row.notes,
    isChecked: row.isChecked,
    sortOrder: row.sortOrder,
    productId: row.productId,
    productNameSnapshot: row.productNameSnapshot,
    productBrandSnapshot: row.productBrandSnapshot,
    unitSnapshot: row.unitSnapshot,
    createdAt: row.createdAt.toLocal(),
    updatedAt: row.updatedAt.toLocal(),
  );
}
