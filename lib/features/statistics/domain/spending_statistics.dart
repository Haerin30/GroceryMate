import 'package:flutter/foundation.dart';

import '../../../core/utils/php_currency_formatter.dart';
import '../../grocery_lists/domain/grocery_category.dart';
import '../../grocery_lists/domain/grocery_list.dart';
import '../../grocery_lists/domain/grocery_list_item.dart';

/// Time-period filter for the Statistics Estimated Spending bar graph.
enum StatisticsTimePeriod { weekly, monthly, yearly }

extension StatisticsTimePeriodX on StatisticsTimePeriod {
  String get label => switch (this) {
    StatisticsTimePeriod.weekly => 'Weekly',
    StatisticsTimePeriod.monthly => 'Monthly',
    StatisticsTimePeriod.yearly => 'Yearly',
  };

  String get periodSubtitle => switch (this) {
    StatisticsTimePeriod.weekly => 'Completed lists by week (recent 6 weeks)',
    StatisticsTimePeriod.monthly =>
      'Completed lists by month (recent 6 months)',
    StatisticsTimePeriod.yearly => 'Completed lists by year (recent 5 years)',
  };
}

/// Comparison mode selector for the Statistics Estimated Spending pie chart.
enum StatisticsPieComparison { historyByCategory, allListsEstimatedSpend }

extension StatisticsPieComparisonX on StatisticsPieComparison {
  String get shortLabel => switch (this) {
    StatisticsPieComparison.historyByCategory => 'History by Category',
    StatisticsPieComparison.allListsEstimatedSpend => 'All Lists',
  };

  String get title => switch (this) {
    StatisticsPieComparison.historyByCategory => 'History by Category',
    StatisticsPieComparison.allListsEstimatedSpend =>
      'All Lists Estimated Spend',
  };

  String get subtitle => switch (this) {
    StatisticsPieComparison.historyByCategory =>
      'Estimated Spending across Completed lists in Shopping History.',
    StatisticsPieComparison.allListsEstimatedSpend =>
      'Estimated Spending across all Active and Completed lists (Archived '
          'excluded).',
  };
}

/// One bar column in the time-period Estimated Spending bar graph.
@immutable
class SpendingBarBucket {
  const SpendingBarBucket({
    required this.key,
    required this.label,
    required this.estimatedSpendingCentavos,
    required this.completedTripsCount,
  });

  final String key;
  final String label;
  final int estimatedSpendingCentavos;
  final int completedTripsCount;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpendingBarBucket &&
          other.key == key &&
          other.label == label &&
          other.estimatedSpendingCentavos == estimatedSpendingCentavos &&
          other.completedTripsCount == completedTripsCount;

  @override
  int get hashCode =>
      Object.hash(key, label, estimatedSpendingCentavos, completedTripsCount);
}

/// One slice in the Estimated Spending comparison pie chart.
@immutable
class SpendingPieSlice {
  const SpendingPieSlice({
    required this.id,
    required this.label,
    required this.estimatedSpendingCentavos,
    this.badge,
  });

  final String id;
  final String label;
  final int estimatedSpendingCentavos;
  final String? badge;

  /// Whole-number percentage share of [totalCentavos] using integer half-up
  /// rounding, or `0` when the total is zero.
  int sharePercent(int totalCentavos) {
    if (totalCentavos <= 0 || estimatedSpendingCentavos <= 0) {
      return 0;
    }
    return (estimatedSpendingCentavos * 100 + totalCentavos ~/ 2) ~/
        totalCentavos;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpendingPieSlice &&
          other.id == id &&
          other.label == label &&
          other.estimatedSpendingCentavos == estimatedSpendingCentavos &&
          other.badge == badge;

  @override
  int get hashCode => Object.hash(id, label, estimatedSpendingCentavos, badge);
}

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

    final Map<String, List<GroceryListItem>> itemsByListId = _groupItemsByList(
      items,
    );

    int totalCentavos = 0;
    final Map<String, _CategoryAccumulator> byCategory =
        <String, _CategoryAccumulator>{};

    for (final GroceryList list in completedLists) {
      final int listCentavos = _sumListCentavos(
        itemsByListId[list.id] ?? const <GroceryListItem>[],
        archivedProductIds,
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

  /// Computes time-period Estimated Spending buckets strictly from Completed
  /// grocery lists (excluding Active and Archived lists, and excluding archived
  /// catalog products).
  static List<SpendingBarBucket> computeBarBuckets({
    required Iterable<GroceryList> lists,
    required Iterable<GroceryListItem> items,
    required StatisticsTimePeriod period,
    Set<String> archivedProductIds = const <String>{},
  }) {
    final List<GroceryList> completedLists = lists
        .where((GroceryList list) => list.status == GroceryListStatus.completed)
        .toList();
    if (completedLists.isEmpty) {
      return const <SpendingBarBucket>[];
    }

    final Map<String, List<GroceryListItem>> itemsByListId = _groupItemsByList(
      items,
    );

    DateTime latestDate =
        (completedLists.first.completedAt ?? completedLists.first.updatedAt)
            .toLocal();
    for (final GroceryList list in completedLists) {
      final DateTime stamp = (list.completedAt ?? list.updatedAt).toLocal();
      if (stamp.isAfter(latestDate)) {
        latestDate = stamp;
      }
    }

    final List<_BucketSlot> slots = _buildBucketSlots(period, latestDate);
    final Map<String, _BucketSlot> slotsByKey = <String, _BucketSlot>{
      for (final _BucketSlot slot in slots) slot.key: slot,
    };

    for (final GroceryList list in completedLists) {
      final DateTime stamp = (list.completedAt ?? list.updatedAt).toLocal();
      final String bucketKey = _bucketKeyForDate(period, stamp);
      final _BucketSlot? slot = slotsByKey[bucketKey];
      if (slot == null) continue;
      slot.estimatedSpendingCentavos += _sumListCentavos(
        itemsByListId[list.id] ?? const <GroceryListItem>[],
        archivedProductIds,
      );
      slot.completedTripsCount += 1;
    }

    return List<SpendingBarBucket>.unmodifiable(
      slots.map(
        (_BucketSlot slot) => SpendingBarBucket(
          key: slot.key,
          label: slot.label,
          estimatedSpendingCentavos: slot.estimatedSpendingCentavos,
          completedTripsCount: slot.completedTripsCount,
        ),
      ),
    );
  }

  /// Computes pie chart slices for either Shopping History categories
  /// (`Completed` lists only) or all non-archived grocery lists (`Active` and
  /// `Completed` lists; `Archived` excluded).
  static List<SpendingPieSlice> computePieSlices({
    required Iterable<GroceryList> lists,
    required Iterable<GroceryListItem> items,
    required StatisticsPieComparison comparison,
    Set<String> archivedProductIds = const <String>{},
  }) {
    if (comparison == StatisticsPieComparison.historyByCategory) {
      final SpendingStatistics stats = SpendingStatistics.compute(
        lists: lists,
        items: items,
        archivedProductIds: archivedProductIds,
      );
      return List<SpendingPieSlice>.unmodifiable(
        stats.categoryBreakdown.map(
          (CategorySpendingBreakdown entry) => SpendingPieSlice(
            id: entry.categoryId,
            label: entry.categoryName,
            badge:
                '${entry.completedTripsCount} '
                '${entry.completedTripsCount == 1 ? 'trip' : 'trips'}',
            estimatedSpendingCentavos: entry.estimatedSpendingCentavos,
          ),
        ),
      );
    }

    final List<GroceryList> nonArchivedLists = lists
        .where((GroceryList list) => list.status != GroceryListStatus.archived)
        .toList();
    if (nonArchivedLists.isEmpty) {
      return const <SpendingPieSlice>[];
    }

    final Map<String, List<GroceryListItem>> itemsByListId = _groupItemsByList(
      items,
    );

    final List<SpendingPieSlice> slices =
        nonArchivedLists
            .map(
              (GroceryList list) => SpendingPieSlice(
                id: list.id,
                label: list.title,
                badge: list.status.label,
                estimatedSpendingCentavos: _sumListCentavos(
                  itemsByListId[list.id] ?? const <GroceryListItem>[],
                  archivedProductIds,
                ),
              ),
            )
            .toList()
          ..sort((SpendingPieSlice a, SpendingPieSlice b) {
            final int bySpending = b.estimatedSpendingCentavos.compareTo(
              a.estimatedSpendingCentavos,
            );
            if (bySpending != 0) return bySpending;
            return a.label.toLowerCase().compareTo(b.label.toLowerCase());
          });

    return List<SpendingPieSlice>.unmodifiable(slices);
  }

  /// Formats integer PHP centavos as `₱0.00` without floating-point math.
  static String formatCentavos(int centavos) =>
      PhpCurrencyFormatter.formatCentavos(centavos);

  static Map<String, List<GroceryListItem>> _groupItemsByList(
    Iterable<GroceryListItem> items,
  ) {
    final Map<String, List<GroceryListItem>> itemsByListId =
        <String, List<GroceryListItem>>{};
    for (final GroceryListItem item in items) {
      itemsByListId
          .putIfAbsent(item.groceryListId, () => <GroceryListItem>[])
          .add(item);
    }
    return itemsByListId;
  }

  static int _sumListCentavos(
    List<GroceryListItem> listItems,
    Set<String> archivedProductIds,
  ) {
    return listItems.fold<int>(
      0,
      (int sum, GroceryListItem item) =>
          sum +
          (item.isArchivedProduct(archivedProductIds)
              ? 0
              : item.estimatedTotalCentavos),
    );
  }

  static DateTime _startOfWeek(DateTime date) {
    final DateTime day = DateTime(date.year, date.month, date.day);
    return day.subtract(Duration(days: day.weekday - DateTime.monday));
  }

  static String _bucketKeyForDate(StatisticsTimePeriod period, DateTime date) {
    return switch (period) {
      StatisticsTimePeriod.weekly => () {
        final DateTime weekStart = _startOfWeek(date);
        return '${weekStart.year}-'
            '${weekStart.month.toString().padLeft(2, '0')}-'
            '${weekStart.day.toString().padLeft(2, '0')}';
      }(),
      StatisticsTimePeriod.monthly =>
        '${date.year}-${date.month.toString().padLeft(2, '0')}',
      StatisticsTimePeriod.yearly => '${date.year}',
    };
  }

  static List<_BucketSlot> _buildBucketSlots(
    StatisticsTimePeriod period,
    DateTime anchor,
  ) {
    switch (period) {
      case StatisticsTimePeriod.weekly:
        final DateTime latestWeek = _startOfWeek(anchor);
        return List<_BucketSlot>.generate(6, (int index) {
          final DateTime weekStart = latestWeek.subtract(
            Duration(days: (5 - index) * 7),
          );
          return _BucketSlot(
            key: _bucketKeyForDate(period, weekStart),
            label: '${_shortMonth(weekStart.month)} ${weekStart.day}',
          );
        });
      case StatisticsTimePeriod.monthly:
        return List<_BucketSlot>.generate(6, (int index) {
          final DateTime monthStart = DateTime(
            anchor.year,
            anchor.month - (5 - index),
            1,
          );
          return _BucketSlot(
            key: _bucketKeyForDate(period, monthStart),
            label: _shortMonth(monthStart.month),
          );
        });
      case StatisticsTimePeriod.yearly:
        return List<_BucketSlot>.generate(5, (int index) {
          final int year = anchor.year - (4 - index);
          return _BucketSlot(key: '$year', label: '$year');
        });
    }
  }

  static String _shortMonth(int month) {
    const List<String> months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return months[(month - 1).clamp(0, 11)];
  }
}

class _CategoryAccumulator {
  _CategoryAccumulator({required this.id, required this.name});

  final String id;
  final String name;
  int completedTripsCount = 0;
  int estimatedSpendingCentavos = 0;
}

class _BucketSlot {
  _BucketSlot({required this.key, required this.label});

  final String key;
  final String label;
  int estimatedSpendingCentavos = 0;
  int completedTripsCount = 0;
}
