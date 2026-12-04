import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/utils/id_generator.dart';
import '../../products/data/product_repository.dart';
import '../../products/domain/product.dart';
import '../../products/domain/product_unit.dart';
import '../data/grocery_list_repository.dart';
import '../data/sample_grocery_lists.dart';
import '../domain/grocery_category.dart';
import '../domain/grocery_list.dart';
import '../domain/grocery_list_item.dart';
import '../domain/grocery_list_item_input.dart';
import '../domain/grocery_list_item_money.dart';
import '../domain/grocery_list_input.dart';

/// ChangeNotifier used by the screens.
///
/// When a [repository] is supplied, stream subscriptions keep the visible data
/// in sync with SQLite and every mutation is delegated to the repository.
/// Without one, the controller keeps the same data in memory, which keeps the
/// focused widget tests lightweight and deterministic.
class GroceryListController extends ChangeNotifier {
  GroceryListController({
    GroceryListRepository? repository,
    ProductRepository? productRepository,
    List<GroceryList>? initialLists,
    List<GroceryCategory>? customCategories,
    List<GroceryListItem>? initialItems,
    Set<String>? initialArchivedProductIds,
    DateTime Function()? now,
  }) : _repository = repository,
       _lists = List<GroceryList>.of(
         initialLists ??
             (repository == null ? sampleGroceryLists : const <GroceryList>[]),
       ),
       _customCategories = List<GroceryCategory>.of(
         customCategories ?? const <GroceryCategory>[],
       ),
       _itemsByList = _groupItems(initialItems ?? const <GroceryListItem>[]),
       _archivedProductIds = <String>{...?initialArchivedProductIds},
       _now = now ?? DateTime.now,
       _categories = List<GroceryCategory>.of(GroceryCategory.predefined) {
    _recomputeItemSummaries();
    if (repository != null) {
      _listenTo(repository);
    }
    if (productRepository != null) {
      _listenToProducts(productRepository);
    }
  }

  final GroceryListRepository? _repository;
  final DateTime Function() _now;
  final List<GroceryList> _lists;
  final List<GroceryCategory> _customCategories;
  final Map<String, List<GroceryListItem>> _itemsByList;
  final Set<String> _archivedProductIds;
  List<GroceryCategory> _categories;
  StreamSubscription<List<GroceryList>>? _listsSubscription;
  StreamSubscription<List<GroceryCategory>>? _categoriesSubscription;
  StreamSubscription<List<GroceryListItem>>? _itemsSubscription;
  StreamSubscription<List<Product>>? _activeProductsSubscription;
  StreamSubscription<List<Product>>? _archivedProductsSubscription;
  bool _disposed = false;
  bool _isCompleting = false;
  bool _isDuplicating = false;
  Future<GroceryList?>? _completionFuture;
  Future<GroceryList?>? _duplicationFuture;

  List<GroceryList> get lists => List<GroceryList>.unmodifiable(_lists);

  /// Completed lists for Shopping History, newest completion first. Active and
  /// archived lists are never included, even if they have a stale timestamp.
  List<GroceryList> get completedLists {
    final List<GroceryList> completed = _lists
        .where((GroceryList list) => list.status == GroceryListStatus.completed)
        .toList();
    completed.sort((GroceryList a, GroceryList b) {
      final DateTime aDate = a.completedAt ?? a.updatedAt;
      final DateTime bDate = b.completedAt ?? b.updatedAt;
      final int byDate = bDate.compareTo(aDate);
      return byDate != 0 ? byDate : a.title.compareTo(b.title);
    });
    return List<GroceryList>.unmodifiable(completed);
  }

  /// True while a finish request is in flight; the UI uses this to disable the
  /// action and repeated taps return the same future.
  bool get isCompleting => _isCompleting;

  /// True while a duplicate request is in flight.
  bool get isDuplicating => _isDuplicating;

  List<GroceryListItem> get allItems => List<GroceryListItem>.unmodifiable(
    _itemsByList.values.expand((List<GroceryListItem> items) => items),
  );

  List<GroceryListItem> itemsForList(String listId) =>
      List<GroceryListItem>.unmodifiable(
        _itemsByList[listId] ?? const <GroceryListItem>[],
      );

  /// Product ids whose current catalog entry is archived. Item snapshots are
  /// left intact; this set only drives labels and active-total calculations.
  Set<String> get archivedProductIds =>
      Set<String>.unmodifiable(_archivedProductIds);

  /// Updates archived status from a product-aware screen or repository stream.
  void setArchivedProductIds(Iterable<String> productIds) {
    final Set<String> next = productIds
        .where((String id) => id.isNotEmpty)
        .toSet();
    if (_setEquals(next, _archivedProductIds)) return;
    _archivedProductIds
      ..clear()
      ..addAll(next);
    _recomputeItemSummaries();
    _notify();
  }

  List<GroceryCategory> get customCategories =>
      List<GroceryCategory>.unmodifiable(_customCategories);

  List<GroceryCategory> get availableCategories => List<GroceryCategory>.of(
    _repository == null
        ? <GroceryCategory>[...GroceryCategory.predefined, ..._customCategories]
        : _categories,
  );

  /// Finds a predefined or custom category by name, ignoring case and
  /// surrounding whitespace. Used to prevent duplicate categories.
  GroceryCategory? findCategory(String name) {
    final String key = GroceryCategory.normalizeName(name);
    if (key.isEmpty) return null;
    for (final GroceryCategory category in availableCategories) {
      if (GroceryCategory.normalizeName(category.name) == key) {
        return category;
      }
    }
    return null;
  }

  /// Adds a custom category, or returns the existing match when the name is a
  /// duplicate (case- and whitespace-insensitive).
  Future<GroceryCategory> addCustomCategory(String name) async {
    final String cleanName =
        GroceryCategory.cleanName(name) ??
        (throw ArgumentError.value(name, 'name', 'Category name is required'));

    if (_repository != null) {
      return _repository.addCustomCategory(cleanName);
    }

    final GroceryCategory? existing = findCategory(cleanName);
    if (existing != null) return existing;

    final GroceryCategory category = _makeCustomCategory(cleanName);
    _customCategories.add(category);
    _notify();
    return category;
  }

  /// Creates a new active list and returns it.
  Future<GroceryList> addList({
    required String title,
    GroceryCategory? category,
    double? budget,
    String? newCategoryName,
  }) async {
    if (_repository != null) {
      return _repository.createList(
        title: title,
        category: category,
        budget: budget,
        newCategoryName: newCategoryName,
      );
    }

    final GroceryList list = GroceryList(
      id: IdGenerator.uuidV4(),
      title: GroceryListInput.cleanTitle(title),
      category: _resolveLocalCategory(category, newCategoryName),
      status: GroceryListStatus.active,
      budget: GroceryListInput.cleanBudget(budget),
      completedAt: null,
      updatedAt: _now(),
    );
    _lists.add(list);
    _notify();
    return list;
  }

  /// Edits name/category/budget while keeping the id, status, and item data.
  /// Returns `null` when the id is unknown.
  Future<GroceryList?> updateList(
    String id, {
    required String title,
    GroceryCategory? category,
    required double? budget,
    String? newCategoryName,
  }) async {
    if (_repository != null) {
      return _repository.updateList(
        id,
        title: title,
        category: category,
        budget: budget,
        newCategoryName: newCategoryName,
      );
    }

    final int index = _indexOf(id);
    if (index == -1) return null;

    final GroceryList previous = _lists[index];
    final GroceryList updated = GroceryList(
      id: previous.id,
      title: GroceryListInput.cleanTitle(title),
      category: _resolveLocalCategory(category, newCategoryName),
      status: previous.status,
      itemCount: previous.itemCount,
      estimatedTotal: previous.estimatedTotal,
      budget: GroceryListInput.cleanBudget(budget),
      completedAt: previous.completedAt,
      updatedAt: _now(),
    );
    _lists[index] = updated;
    _notify();
    return updated;
  }

  /// Changes a list's status and refreshes its last-modified timestamp.
  /// Completing stamps [completedAt]; leaving Completed clears it so archived
  /// or reactivated lists never leak into Shopping History.
  Future<GroceryList?> setStatus(String id, GroceryListStatus status) async {
    if (_repository != null) {
      return _repository.setStatus(id, status);
    }

    final int index = _indexOf(id);
    if (index == -1) return null;

    final GroceryList previous = _lists[index];
    if (previous.status == status) return previous;

    final DateTime now = _now();
    final GroceryList updated = GroceryList(
      id: previous.id,
      title: previous.title,
      category: previous.category,
      status: status,
      itemCount: previous.itemCount,
      estimatedTotal: previous.estimatedTotal,
      budget: previous.budget,
      completedAt: status == GroceryListStatus.completed ? now : null,
      updatedAt: now,
    );
    _lists[index] = updated;
    _notify();
    return updated;
  }

  /// Finishes a list without touching its items. Repeated calls while a finish
  /// is in flight share the same future, which protects double taps.
  Future<GroceryList?> completeList(String id, {DateTime? completedAt}) {
    final Future<GroceryList?>? pending = _completionFuture;
    if (pending != null) return pending;

    _isCompleting = true;
    _notify();
    final Future<GroceryList?> future =
        _completeListInternal(id, completedAt: completedAt).whenComplete(() {
          _completionFuture = null;
          _isCompleting = false;
          _notify();
        });
    _completionFuture = future;
    return future;
  }

  Future<GroceryList?> _completeListInternal(
    String id, {
    DateTime? completedAt,
  }) async {
    final GroceryListRepository? repository = _repository;
    if (repository != null) {
      return repository.completeList(id, completedAt: completedAt);
    }

    final int index = _indexOf(id);
    if (index == -1) return null;
    final GroceryList previous = _lists[index];
    if (previous.status == GroceryListStatus.completed) return previous;

    final DateTime finishedAt = (completedAt ?? _now()).toLocal();
    final GroceryList updated = GroceryList(
      id: previous.id,
      title: previous.title,
      category: previous.category,
      status: GroceryListStatus.completed,
      itemCount: previous.itemCount,
      estimatedTotal: previous.estimatedTotal,
      budget: previous.budget,
      completedAt: finishedAt,
      updatedAt: finishedAt,
    );
    _lists[index] = updated;
    _notify();
    return updated;
  }

  /// Duplicates a list and all of its items. The guard makes rapid repeated
  /// taps safe: only one new list is created for a burst of calls.
  Future<GroceryList?> duplicateList(String id, {String? title}) {
    final Future<GroceryList?>? pending = _duplicationFuture;
    if (pending != null) return pending;

    _isDuplicating = true;
    _notify();
    final Future<GroceryList?> future = _duplicateListInternal(id, title: title)
        .whenComplete(() {
          _duplicationFuture = null;
          _isDuplicating = false;
          _notify();
        });
    _duplicationFuture = future;
    return future;
  }

  Future<GroceryList?> _duplicateListInternal(
    String id, {
    String? title,
  }) async {
    final GroceryListRepository? repository = _repository;
    if (repository != null) {
      return repository.duplicateList(id, title: title);
    }

    // Keep the in-memory path asynchronous too, so a second tap lands while
    // the in-flight guard is still active instead of creating another copy.
    await Future<void>.delayed(Duration.zero);

    final int index = _indexOf(id);
    if (index == -1) return null;
    final GroceryList source = _lists[index];
    final DateTime now = _now();
    final GroceryList copy = GroceryList(
      id: IdGenerator.uuidV4(),
      title: GroceryListInput.cleanTitle(title ?? '${source.title} (Copy)'),
      category: source.category,
      status: GroceryListStatus.active,
      budget: source.budget,
      completedAt: null,
      updatedAt: now,
    );

    final List<GroceryListItem> copiedItems = itemsForList(id)
        .map((GroceryListItem item) {
          return GroceryListItem(
            id: IdGenerator.uuidV4(),
            groceryListId: copy.id,
            name: item.name,
            quantity: item.quantity,
            unit: item.unit,
            estimatedUnitPrice: item.estimatedUnitPrice,
            notes: item.notes,
            isChecked: false,
            sortOrder: item.sortOrder,
            productId: item.productId,
            productNameSnapshot: item.productNameSnapshot,
            productBrandSnapshot: item.productBrandSnapshot,
            unitSnapshot: item.unitSnapshot,
            createdAt: now,
            updatedAt: now,
          );
        })
        .toList();

    _lists.add(copy);
    _itemsByList[copy.id] = copiedItems;
    _recomputeItemSummaries();
    _notify();
    return copy;
  }

  /// Removes a list. Returns `false` when the id is unknown.
  Future<bool> deleteList(String id) async {
    if (_repository != null) {
      return _repository.deleteList(id);
    }

    final int before = _lists.length;
    _lists.removeWhere((GroceryList list) => list.id == id);
    final bool removed = _lists.length < before;
    if (removed) {
      _itemsByList.remove(id);
      _notify();
    }
    return removed;
  }

  Future<GroceryListItem> addItem(GroceryListItemInput input) async {
    final GroceryListItemInput clean = input.cleaned();
    final GroceryListRepository? repository = _repository;
    if (repository != null) return repository.createItem(clean);

    _requireEditableLocalList(clean.groceryListId);
    final DateTime now = _now();
    final List<GroceryListItem> items = _itemsByList.putIfAbsent(
      clean.groceryListId,
      () => <GroceryListItem>[],
    );
    final GroceryListItem item = GroceryListItem(
      id: IdGenerator.uuidV4(),
      groceryListId: clean.groceryListId,
      name: clean.name,
      quantity: clean.quantity,
      unit: clean.unit.value,
      estimatedUnitPrice: clean.estimatedUnitPrice,
      notes: clean.notes,
      isChecked: clean.isChecked,
      sortOrder: items.length + 1,
      productId: clean.productId,
      productNameSnapshot: clean.productNameSnapshot,
      productBrandSnapshot: clean.productBrandSnapshot,
      unitSnapshot: clean.unitSnapshot,
      createdAt: now,
      updatedAt: now,
    );
    items.add(item);
    _touchLocalList(clean.groceryListId, now);
    _recomputeItemSummaries();
    _notify();
    return item;
  }

  Future<GroceryListItem?> updateItem(
    String id,
    GroceryListItemInput input,
  ) async {
    final GroceryListItemInput clean = input.cleaned();
    final GroceryListRepository? repository = _repository;
    if (repository != null) return repository.updateItem(id, clean);

    final String? listId = _listIdForItem(id);
    if (listId == null) return null;
    _requireEditableLocalList(listId);
    _requireEditableLocalList(clean.groceryListId);

    final List<GroceryListItem> items = _itemsByList[listId]!;
    final int index = items.indexWhere((GroceryListItem item) => item.id == id);
    if (index < 0) return null;

    final GroceryListItem previous = items[index];
    final DateTime now = _now();
    final GroceryListItem updated = GroceryListItem(
      id: previous.id,
      groceryListId: clean.groceryListId,
      name: clean.name,
      quantity: clean.quantity,
      unit: clean.unit.value,
      estimatedUnitPrice: clean.estimatedUnitPrice,
      notes: clean.notes,
      isChecked: clean.isChecked,
      sortOrder: previous.sortOrder,
      productId: clean.productId ?? previous.productId,
      productNameSnapshot:
          clean.productNameSnapshot ?? previous.productNameSnapshot,
      productBrandSnapshot:
          clean.productBrandSnapshot ?? previous.productBrandSnapshot,
      unitSnapshot: clean.unitSnapshot ?? previous.unitSnapshot,
      createdAt: previous.createdAt,
      updatedAt: now,
    );

    if (listId == clean.groceryListId) {
      items[index] = updated;
    } else {
      items.removeAt(index);
      _itemsByList
          .putIfAbsent(clean.groceryListId, () => <GroceryListItem>[])
          .add(updated);
    }
    _touchLocalList(clean.groceryListId, now);
    if (listId != clean.groceryListId) _touchLocalList(listId, now);
    _recomputeItemSummaries();
    _notify();
    return updated;
  }

  Future<bool> deleteItem(String id) async {
    final GroceryListRepository? repository = _repository;
    if (repository != null) return repository.deleteItem(id);

    final String? listId = _listIdForItem(id);
    if (listId == null) return false;
    _requireEditableLocalList(listId);
    final List<GroceryListItem> items = _itemsByList[listId]!;
    final int before = items.length;
    items.removeWhere((GroceryListItem item) => item.id == id);
    final bool removed = items.length < before;
    if (removed) {
      _touchLocalList(listId, _now());
      _recomputeItemSummaries();
      _notify();
    }
    return removed;
  }

  Future<GroceryListItem?> setItemChecked(
    String id, {
    required bool checked,
  }) async {
    final GroceryListRepository? repository = _repository;
    if (repository != null) {
      return repository.setItemChecked(id, checked: checked);
    }

    final String? listId = _listIdForItem(id);
    if (listId == null) return null;
    _requireEditableLocalList(listId);
    final List<GroceryListItem> items = _itemsByList[listId]!;
    final int index = items.indexWhere((GroceryListItem item) => item.id == id);
    if (index < 0) return null;

    final GroceryListItem previous = items[index];
    if (previous.isChecked == checked) return previous;
    final GroceryListItem updated = GroceryListItem(
      id: previous.id,
      groceryListId: previous.groceryListId,
      name: previous.name,
      quantity: previous.quantity,
      unit: previous.unit,
      estimatedUnitPrice: previous.estimatedUnitPrice,
      notes: previous.notes,
      isChecked: checked,
      sortOrder: previous.sortOrder,
      productId: previous.productId,
      productNameSnapshot: previous.productNameSnapshot,
      productBrandSnapshot: previous.productBrandSnapshot,
      unitSnapshot: previous.unitSnapshot,
      createdAt: previous.createdAt,
      updatedAt: _now(),
    );
    items[index] = updated;
    _touchLocalList(listId, updated.updatedAt);
    _recomputeItemSummaries();
    _notify();
    return updated;
  }

  /// Changes one item's quantity while preserving every other field.
  /// Values that would make the quantity zero or negative are ignored.
  Future<GroceryListItem?> adjustItemQuantity(
    String id, {
    required double by,
  }) async {
    final int deltaMilli = GroceryListItemMoney.quantityDeltaToMilli(by);
    final GroceryListRepository? repository = _repository;
    if (repository != null) return repository.adjustItemQuantity(id, by: by);

    final String? listId = _listIdForItem(id);
    if (listId == null) return null;
    _requireEditableLocalList(listId);
    final List<GroceryListItem> items = _itemsByList[listId]!;
    final int index = items.indexWhere((GroceryListItem item) => item.id == id);
    if (index < 0) return null;

    final GroceryListItem previous = items[index];
    final int nextMilli =
        GroceryListItemMoney.quantityToMilli(previous.quantity) + deltaMilli;
    if (nextMilli <= 0) return previous;
    final double nextQuantity = GroceryListItemMoney.quantityFromMilli(
      nextMilli,
    );
    GroceryListItemMoney.cleanQuantity(nextQuantity);
    final DateTime now = _now();
    final GroceryListItem updated = GroceryListItem(
      id: previous.id,
      groceryListId: previous.groceryListId,
      name: previous.name,
      quantity: nextQuantity,
      unit: previous.unit,
      estimatedUnitPrice: previous.estimatedUnitPrice,
      notes: previous.notes,
      isChecked: previous.isChecked,
      sortOrder: previous.sortOrder,
      productId: previous.productId,
      productNameSnapshot: previous.productNameSnapshot,
      productBrandSnapshot: previous.productBrandSnapshot,
      unitSnapshot: previous.unitSnapshot,
      createdAt: previous.createdAt,
      updatedAt: now,
    );
    items[index] = updated;
    _touchLocalList(listId, now);
    _recomputeItemSummaries();
    _notify();
    return updated;
  }

  /// Puts a deleted item back with its original id and field values.
  Future<GroceryListItem?> restoreItem(GroceryListItem item) async {
    final GroceryListRepository? repository = _repository;
    if (repository != null) return repository.restoreItem(item);

    _requireEditableLocalList(item.groceryListId);
    final List<GroceryListItem> items = _itemsByList.putIfAbsent(
      item.groceryListId,
      () => <GroceryListItem>[],
    );
    items.removeWhere((GroceryListItem existing) => existing.id == item.id);
    items.add(item);
    items.sort((GroceryListItem a, GroceryListItem b) {
      final int byOrder = a.sortOrder.compareTo(b.sortOrder);
      if (byOrder != 0) return byOrder;
      final int byCreated = a.createdAt.compareTo(b.createdAt);
      if (byCreated != 0) return byCreated;
      return a.id.compareTo(b.id);
    });
    _touchLocalList(item.groceryListId, _now());
    _recomputeItemSummaries();
    _notify();
    return item;
  }

  /// Increments the quantity of the product-backed item in [listId].
  ///
  /// Returns `null` when the product is not in that list, which lets a scan
  /// fall back to the normal add-item form. All editable item fields stay as
  /// they were; only quantity, timestamp, and derived totals change.
  Future<GroceryListItem?> incrementProductItemQuantity(
    String listId,
    String productId, {
    double by = 1,
  }) async {
    final String cleanListId = GroceryListItemInput.cleanListId(listId);
    final String cleanProductId = productId.trim();
    if (cleanProductId.isEmpty) {
      throw ArgumentError.value(
        productId,
        'productId',
        'Product id is required',
      );
    }
    final double cleanBy = GroceryListItemInput.cleanQuantity(by);

    final GroceryListRepository? repository = _repository;
    if (repository != null) {
      return repository.incrementProductItemQuantity(
        cleanListId,
        cleanProductId,
        by: cleanBy,
      );
    }

    _requireEditableLocalList(cleanListId);
    final List<GroceryListItem>? items = _itemsByList[cleanListId];
    if (items == null) return null;
    final int index = items.indexWhere(
      (GroceryListItem item) => item.productId == cleanProductId,
    );
    if (index < 0) return null;

    final GroceryListItem previous = items[index];
    final double nextQuantity = previous.quantity + cleanBy;
    GroceryListItemInput.cleanQuantity(nextQuantity);
    final DateTime now = _now();
    final GroceryListItem updated = GroceryListItem(
      id: previous.id,
      groceryListId: previous.groceryListId,
      name: previous.name,
      quantity: nextQuantity,
      unit: previous.unit,
      estimatedUnitPrice: previous.estimatedUnitPrice,
      notes: previous.notes,
      isChecked: previous.isChecked,
      sortOrder: previous.sortOrder,
      productId: previous.productId,
      productNameSnapshot: previous.productNameSnapshot,
      productBrandSnapshot: previous.productBrandSnapshot,
      unitSnapshot: previous.unitSnapshot,
      createdAt: previous.createdAt,
      updatedAt: now,
    );
    items[index] = updated;
    _touchLocalList(cleanListId, now);
    _recomputeItemSummaries();
    _notify();
    return updated;
  }

  void _listenTo(GroceryListRepository repository) {
    _listsSubscription = repository.watchLists().listen((
      List<GroceryList> lists,
    ) {
      _lists
        ..clear()
        ..addAll(lists);
      _recomputeItemSummaries();
      _notify();
    });
    _categoriesSubscription = repository.watchCategories().listen((
      List<GroceryCategory> categories,
    ) {
      _categories = List<GroceryCategory>.of(categories);
      _customCategories
        ..clear()
        ..addAll(
          categories.where(
            (GroceryCategory category) => !category.isPredefined,
          ),
        );
      _notify();
    });
    _itemsSubscription = repository.watchItems().listen((
      List<GroceryListItem> items,
    ) {
      _itemsByList
        ..clear()
        ..addAll(_groupItems(items));
      _recomputeItemSummaries();
      _notify();
    });
  }

  void _listenToProducts(ProductRepository repository) {
    _activeProductsSubscription = repository
        .watchProducts(archived: false)
        .listen((List<Product> products) {
          // A restored product must stop being treated as archived even if the
          // archived stream has not emitted yet.
          if (products.isEmpty) return;
          setArchivedProductIds(
            _archivedProductIds.where(
              (String id) =>
                  !products.any((Product product) => product.id == id),
            ),
          );
        });
    _archivedProductsSubscription = repository
        .watchProducts(archived: true)
        .listen((List<Product> products) {
          setArchivedProductIds(products.map((Product product) => product.id));
        });
  }

  static Map<String, List<GroceryListItem>> _groupItems(
    Iterable<GroceryListItem> items,
  ) {
    final Map<String, List<GroceryListItem>> grouped =
        <String, List<GroceryListItem>>{};
    for (final GroceryListItem item in items) {
      grouped
          .putIfAbsent(item.groceryListId, () => <GroceryListItem>[])
          .add(item);
    }
    return grouped;
  }

  void _recomputeItemSummaries() {
    for (int index = 0; index < _lists.length; index++) {
      final GroceryList list = _lists[index];
      final List<GroceryListItem> items =
          _itemsByList[list.id] ?? const <GroceryListItem>[];
      final int totalCentavos = items.fold<int>(
        0,
        (int sum, GroceryListItem item) =>
            sum +
            (item.isArchivedProduct(_archivedProductIds)
                ? 0
                : item.estimatedTotalCentavos),
      );
      final double total = totalCentavos / 100;
      if (list.itemCount != items.length ||
          list.estimatedTotal != total ||
          list.estimatedTotalCentavos != totalCentavos) {
        _lists[index] = list.copyWith(
          itemCount: items.length,
          estimatedTotal: total,
          estimatedTotalCentavos: totalCentavos,
        );
      }
    }
  }

  String? _listIdForItem(String itemId) {
    for (final MapEntry<String, List<GroceryListItem>> entry
        in _itemsByList.entries) {
      if (entry.value.any((GroceryListItem item) => item.id == itemId)) {
        return entry.key;
      }
    }
    return null;
  }

  void _requireEditableLocalList(String listId) {
    final int index = _indexOf(listId);
    if (index < 0) {
      throw ArgumentError.value(
        listId,
        'groceryListId',
        'Unknown grocery list',
      );
    }
    if (_lists[index].status != GroceryListStatus.active) {
      throw StateError(
        'This list is no longer Active. Reactivate or duplicate it to '
        'change items.',
      );
    }
  }

  void _touchLocalList(String listId, DateTime now) {
    final int index = _indexOf(listId);
    if (index < 0) return;
    final GroceryList list = _lists[index];
    _lists[index] = GroceryList(
      id: list.id,
      title: list.title,
      category: list.category,
      status: list.status,
      itemCount: list.itemCount,
      estimatedTotal: list.estimatedTotal,
      budget: list.budget,
      completedAt: list.completedAt,
      updatedAt: now,
    );
  }

  int _indexOf(String id) =>
      _lists.indexWhere((GroceryList list) => list.id == id);

  GroceryCategory _makeCustomCategory(String cleanName) {
    final int nextSortOrder = _categories.fold<int>(
      0,
      (int max, GroceryCategory category) =>
          category.sortOrder > max ? category.sortOrder : max,
    );
    return GroceryCategory(
      id: IdGenerator.uuidV4(),
      name: cleanName,
      sortOrder: nextSortOrder + 1,
    );
  }

  /// Resolves the form's category choice. A new category name wins over an
  /// existing selection, mirroring what the form shows to the user.
  GroceryCategory? _resolveLocalCategory(
    GroceryCategory? category,
    String? newCategoryName,
  ) {
    final String? cleanName = GroceryCategory.cleanName(newCategoryName ?? '');
    if (cleanName == null) return category;

    final GroceryCategory? existing = findCategory(cleanName);
    if (existing != null) return existing;

    final GroceryCategory created = _makeCustomCategory(cleanName);
    _customCategories.add(created);
    return created;
  }

  bool _setEquals(Set<String> a, Set<String> b) {
    if (a.length != b.length) return false;
    return a.every(b.contains);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _listsSubscription?.cancel();
    _categoriesSubscription?.cancel();
    _itemsSubscription?.cancel();
    _activeProductsSubscription?.cancel();
    _archivedProductsSubscription?.cancel();
    super.dispose();
  }
}
