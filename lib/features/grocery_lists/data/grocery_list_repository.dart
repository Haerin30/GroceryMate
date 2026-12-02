import '../domain/grocery_category.dart';
import '../domain/grocery_list.dart';
import '../domain/grocery_list_item.dart';
import '../domain/grocery_list_item_input.dart';

/// Persistence boundary used by the state controller.
///
/// Presentation code never talks to Drift directly, so the repository can be
/// backed by SQLite in the app and by a fake in isolated tests.
abstract class GroceryListRepository {
  Stream<List<GroceryList>> watchLists();
  Stream<List<GroceryCategory>> watchCategories();

  Future<List<GroceryList>> getAllLists();
  Future<GroceryList?> getList(String id);

  Future<GroceryList> createList({
    required String title,
    GroceryCategory? category,
    double? budget,
    String? newCategoryName,
  });

  Future<GroceryList?> updateList(
    String id, {
    required String title,
    GroceryCategory? category,
    required double? budget,
    String? newCategoryName,
  });

  Future<bool> deleteList(String id);

  Future<GroceryList?> setStatus(String id, GroceryListStatus status);

  /// Finishes an Active list in one write. Items are never touched, so the
  /// checked/unchecked split becomes the historical purchased/unpurchased
  /// split. Completing twice is idempotent.
  Future<GroceryList?> completeList(String id, {DateTime? completedAt});

  /// Creates a new Active list with independent copies of every item. Copied
  /// items always start unchecked; snapshots and estimated values are kept.
  Future<GroceryList> duplicateList(String sourceListId, {String? title});

  Future<GroceryCategory> addCustomCategory(String name);

  Stream<List<GroceryListItem>> watchItems({String? listId});
  Future<List<GroceryListItem>> getItems({String? listId});
  Future<GroceryListItem?> getItem(String id);

  Future<GroceryListItem> createItem(GroceryListItemInput input);
  Future<GroceryListItem?> updateItem(String id, GroceryListItemInput input);
  Future<bool> deleteItem(String id);
  Future<GroceryListItem?> setItemChecked(String id, {required bool checked});

  /// Changes quantity by [by] using integer thousandths. A change that would
  /// make the quantity zero or negative leaves the item untouched.
  Future<GroceryListItem?> adjustItemQuantity(String id, {required double by});

  /// Restores a previously deleted item with its original id and field values.
  Future<GroceryListItem?> restoreItem(GroceryListItem item);

  /// Increments a product-backed item in one list by [by], without overwriting
  /// its price, notes, unit, or snapshots. Returns `null` when that list has no
  /// item for [productId], so callers can use the normal add path.
  Future<GroceryListItem?> incrementProductItemQuantity(
    String listId,
    String productId, {
    double by = 1,
  });
}
