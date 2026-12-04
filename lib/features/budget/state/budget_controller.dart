import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../grocery_lists/data/grocery_list_repository.dart';
import '../../grocery_lists/data/sample_grocery_lists.dart';
import '../../grocery_lists/domain/grocery_list.dart';
import '../../grocery_lists/domain/grocery_list_input.dart';
import '../../grocery_lists/domain/grocery_list_item.dart';
import '../../products/data/product_repository.dart';
import '../../products/domain/product.dart';
import '../domain/budget_overview.dart';

/// ChangeNotifier that tracks Active and Completed grocery list budgets vs.
/// Estimated Spending and lets users set or edit budgets on Active lists.
class BudgetController extends ChangeNotifier {
  BudgetController({
    GroceryListRepository? repository,
    ProductRepository? productRepository,
    List<GroceryList>? initialLists,
    List<GroceryListItem>? initialItems,
    Set<String>? initialArchivedProductIds,
    DateTime Function()? now,
  }) : _repository = repository,
       _lists = List<GroceryList>.of(
         initialLists ??
             (repository == null ? sampleGroceryLists : const <GroceryList>[]),
       ),
       _items = List<GroceryListItem>.of(
         initialItems ?? const <GroceryListItem>[],
       ),
       _archivedProductIds = <String>{...?initialArchivedProductIds},
       _now = now ?? DateTime.now {
    _recompute();
    if (repository != null) {
      _listenToLists(repository);
    }
    if (productRepository != null) {
      _listenToProducts(productRepository);
    }
  }

  final GroceryListRepository? _repository;
  final DateTime Function() _now;
  final List<GroceryList> _lists;
  final List<GroceryListItem> _items;
  final Set<String> _archivedProductIds;

  StreamSubscription<List<GroceryList>>? _listsSubscription;
  StreamSubscription<List<GroceryListItem>>? _itemsSubscription;
  StreamSubscription<List<Product>>? _activeProductsSubscription;
  StreamSubscription<List<Product>>? _archivedProductsSubscription;

  BudgetOverview _overview = BudgetOverview.empty;
  bool _disposed = false;

  BudgetOverview get overview => _overview;

  /// Sets, updates, or clears (`null`) the budget of an **Active** grocery list
  /// using integer PHP centavos.
  ///
  /// Throws [StateError] if the list is Completed or Archived (read-only), and
  /// [ArgumentError] if [budgetCentavos] is negative.
  Future<GroceryList?> updateActiveListBudget(
    String listId, {
    required int? budgetCentavos,
  }) async {
    if (budgetCentavos != null && budgetCentavos < 0) {
      throw ArgumentError.value(
        budgetCentavos,
        'budgetCentavos',
        'Budget must be zero or more',
      );
    }

    final int index = _lists.indexWhere(
      (GroceryList list) => list.id == listId,
    );
    if (index < 0) return null;

    final GroceryList target = _lists[index];
    if (target.status != GroceryListStatus.active) {
      throw StateError(
        'Cannot modify budget on a ${target.status.label.toLowerCase()} list.',
      );
    }

    final double? budgetPesos = GroceryListInput.budgetFromCentavos(
      budgetCentavos,
    );

    final GroceryListRepository? repository = _repository;
    if (repository != null) {
      return repository.updateList(
        target.id,
        title: target.title,
        category: target.category,
        budget: budgetPesos,
      );
    }

    final GroceryList updated = GroceryList(
      id: target.id,
      title: target.title,
      category: target.category,
      status: target.status,
      itemCount: target.itemCount,
      estimatedTotal: target.estimatedTotal,
      budget: budgetPesos,
      completedAt: target.completedAt,
      updatedAt: _now(),
    );
    _lists[index] = updated;
    _recompute();
    _notify();
    return updated;
  }

  void _listenToLists(GroceryListRepository repository) {
    _listsSubscription = repository.watchLists().listen((
      List<GroceryList> lists,
    ) {
      _lists
        ..clear()
        ..addAll(lists);
      _recompute();
      _notify();
    });
    _itemsSubscription = repository.watchItems().listen((
      List<GroceryListItem> items,
    ) {
      _items
        ..clear()
        ..addAll(items);
      _recompute();
      _notify();
    });
  }

  void _listenToProducts(ProductRepository repository) {
    _activeProductsSubscription = repository
        .watchProducts(archived: false)
        .listen((List<Product> products) {
          if (products.isEmpty) return;
          _setArchivedProductIds(
            _archivedProductIds.where(
              (String id) =>
                  !products.any((Product product) => product.id == id),
            ),
          );
        });
    _archivedProductsSubscription = repository
        .watchProducts(archived: true)
        .listen((List<Product> products) {
          _setArchivedProductIds(products.map((Product product) => product.id));
        });
  }

  void _setArchivedProductIds(Iterable<String> productIds) {
    final Set<String> next = productIds
        .where((String id) => id.isNotEmpty)
        .toSet();
    if (setEquals(next, _archivedProductIds)) return;
    _archivedProductIds
      ..clear()
      ..addAll(next);
    _recompute();
    _notify();
  }

  void _recompute() {
    _overview = BudgetOverview.compute(
      lists: _lists,
      items: _items,
      archivedProductIds: _archivedProductIds,
    );
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _listsSubscription?.cancel();
    _itemsSubscription?.cancel();
    _activeProductsSubscription?.cancel();
    _archivedProductsSubscription?.cancel();
    super.dispose();
  }
}
