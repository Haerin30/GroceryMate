import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../grocery_lists/data/grocery_list_repository.dart';
import '../../grocery_lists/data/sample_grocery_lists.dart';
import '../../grocery_lists/domain/grocery_list.dart';
import '../../grocery_lists/domain/grocery_list_item.dart';
import '../../products/data/product_repository.dart';
import '../../products/domain/product.dart';
import '../domain/spending_statistics.dart';

/// ChangeNotifier that derives [SpendingStatistics] from completed grocery
/// lists and their items.
///
/// When a [repository] is supplied, stream subscriptions keep the computed
/// metrics synchronized with SQLite. Without one, the controller operates on
/// in-memory data so widget and unit tests stay lightweight and deterministic.
class StatisticsController extends ChangeNotifier {
  StatisticsController({
    GroceryListRepository? repository,
    ProductRepository? productRepository,
    List<GroceryList>? initialLists,
    List<GroceryListItem>? initialItems,
    Set<String>? initialArchivedProductIds,
  }) : _lists = List<GroceryList>.of(
         initialLists ??
             (repository == null ? sampleGroceryLists : const <GroceryList>[]),
       ),
       _items = List<GroceryListItem>.of(
         initialItems ?? const <GroceryListItem>[],
       ),
       _archivedProductIds = <String>{...?initialArchivedProductIds} {
    _recompute();
    if (repository != null) {
      _listenToLists(repository);
    }
    if (productRepository != null) {
      _listenToProducts(productRepository);
    }
  }

  final List<GroceryList> _lists;
  final List<GroceryListItem> _items;
  final Set<String> _archivedProductIds;

  StreamSubscription<List<GroceryList>>? _listsSubscription;
  StreamSubscription<List<GroceryListItem>>? _itemsSubscription;
  StreamSubscription<List<Product>>? _activeProductsSubscription;
  StreamSubscription<List<Product>>? _archivedProductsSubscription;

  SpendingStatistics _statistics = SpendingStatistics.empty;
  bool _disposed = false;

  SpendingStatistics get statistics => _statistics;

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
    _statistics = SpendingStatistics.compute(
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
