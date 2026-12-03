import 'package:flutter/foundation.dart';

import '../../grocery_lists/domain/grocery_category.dart';
import '../../grocery_lists/domain/grocery_list.dart';
import '../../grocery_lists/domain/grocery_list_item.dart';

/// Estimated Spending totals for one grocery list category across completed
/// shopping trips.
@immutable
class CategorySpendingBreakdown {
  const CategorySpendingBreakdown({
    required this.categoryId,
    required this.categoryName,
    required this.completedTripsCount,
    required this.estimatedSpendingCentavos,
  });

  final String categoryId;
  final String categoryName;
  final int completedTripsCount;
  final int estimatedSpendingCentavos;

  /// Whole-number share of [totalEstimatedSpendingCentavos] using integer
  /// half-up rounding, or `0` when the overall total is zero.
  int sharePercent(int totalEstimatedSpendingCentavos) {
    if (totalEstimatedSpendingCentavos <= 0 || estimatedSpendingCentavos <= 0) {
      return 0;
    }
    return (estimatedSpendingCentavos * 100 +
            totalEstimatedSpendingCentavos ~/ 2) ~/
        totalEstimatedSpendingCentavos;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CategorySpendingBreakdown &&
          other.categoryId == categoryId &&
          other.categoryName == categoryName &&
          other.completedTripsCount == completedTripsCount &&
          other.estimatedSpendingCentavos == estimatedSpendingCentavos;

  @override
  int get hashCode => Object.hash(
    categoryId,
    categoryName,
    completedTripsCount,
    estimatedSpendingCentavos,
  );
}

/// Aggregated Estimated Spending metrics computed strictly from Completed
/// grocery lists.
///
/// All monetary calculations remain in integer PHP centavos (`int`) to prevent
/// floating-point rounding drift.
@immutable
class SpendingStatistics {
  const SpendingStatistics({
    required this.completedTripsCount,
    required this.totalEstimatedSpendingCentavos,
    required this.averageEstimatedSpendingCentavos,
    required this.categoryBreakdown,
  });

  static const String uncategorizedLabel = 'Uncategorized';

  static const SpendingStatistics empty = SpendingStatistics(
    completedTripsCount: 0,
    totalEstimatedSpendingCentavos: 0,
    averageEstimatedSpendingCentavos: 0,
    categoryBreakdown: <CategorySpendingBreakdown>[],
  );

  final int completedTripsCount;
  final int totalEstimatedSpendingCentavos;
  final int averageEstimatedSpendingCentavos;
  final List<CategorySpendingBreakdown> categoryBreakdown;

  bool get isEmpty => completedTripsCount == 0;

  /// Computes Estimated Spending metrics strictly from lists whose status is
  /// [GroceryListStatus.completed]. Active and Archived lists are excluded.
  ///
  /// Archived catalog products are excluded from item totals to stay
  /// consistent with `GroceryListController` summaries.
  factory SpendingStatistics.compute({
    required Iterable<GroceryList> lists,
    required Iterable<GroceryListItem> items,
    Set<String> archivedProductIds = const <String>{},
  }) {
    final List<GroceryList> completedLists = lists
        .where((GroceryList list) => list.status == GroceryListStatus.completed)
        .toList();
    if (completedLists.isEmpty) {
      return SpendingStatistics.empty;
    }

    final Map<String, List<GroceryListItem>> itemsByListId =
        <String, List<GroceryListItem>>{};
    for (final GroceryListItem item in items) {
      itemsByListId
          .putIfAbsent(item.groceryListId, () => <GroceryListItem>[])
          .add(item);
    }

    int totalCentavos = 0;
    final Map<String, _CategoryAccumulator> byCategory =
        <String, _CategoryAccumulator>{};

    for (final GroceryList list in completedLists) {
      final List<GroceryListItem> listItems =
          itemsByListId[list.id] ?? const <GroceryListItem>[];
      final int listCentavos = listItems.fold<int>(
        0,
        (int sum, GroceryListItem item) =>
            sum +
            (item.isArchivedProduct(archivedProductIds)
                ? 0
                : item.estimatedTotalCentavos),
      );
      totalCentavos += listCentavos;

      final String categoryId = list.category?.id ?? GroceryCategory.noneId;
      final String categoryName = list.category?.name ?? uncategorizedLabel;
      final _CategoryAccumulator bucket = byCategory.putIfAbsent(
        categoryId,
        () => _CategoryAccumulator(id: categoryId, name: categoryName),
      );
      bucket.completedTripsCount += 1;
      bucket.estimatedSpendingCentavos += listCentavos;
    }

    final int tripsCount = completedLists.length;
    final int averageCentavos = (totalCentavos + tripsCount ~/ 2) ~/ tripsCount;

    final List<CategorySpendingBreakdown> breakdown =
        byCategory.values
            .map(
              (_CategoryAccumulator bucket) => CategorySpendingBreakdown(
                categoryId: bucket.id,
                categoryName: bucket.name,
                completedTripsCount: bucket.completedTripsCount,
                estimatedSpendingCentavos: bucket.estimatedSpendingCentavos,
              ),
            )
            .toList()
          ..sort((CategorySpendingBreakdown a, CategorySpendingBreakdown b) {
            final int bySpending = b.estimatedSpendingCentavos.compareTo(
              a.estimatedSpendingCentavos,
            );
            if (bySpending != 0) return bySpending;
            final int byTrips = b.completedTripsCount.compareTo(
              a.completedTripsCount,
            );
            if (byTrips != 0) return byTrips;
            return a.categoryName.toLowerCase().compareTo(
              b.categoryName.toLowerCase(),
            );
          });

    return SpendingStatistics(
      completedTripsCount: tripsCount,
      totalEstimatedSpendingCentavos: totalCentavos,
      averageEstimatedSpendingCentavos: averageCentavos,
      categoryBreakdown: List<CategorySpendingBreakdown>.unmodifiable(
        breakdown,
      ),
    );
  }

  /// Formats integer PHP centavos as `₱0.00` without floating-point math.
  static String formatCentavos(int centavos) {
    final bool isNegative = centavos < 0;
    final int absolute = centavos.abs();
    final int pesos = absolute ~/ 100;
    final int remainder = absolute % 100;
    final String paddedCentavos = remainder.toString().padLeft(2, '0');
    return '${isNegative ? '-' : ''}₱$pesos.$paddedCentavos';
  }
}

class _CategoryAccumulator {
  _CategoryAccumulator({required this.id, required this.name});

  final String id;
  final String name;
  int completedTripsCount = 0;
  int estimatedSpendingCentavos = 0;
}
