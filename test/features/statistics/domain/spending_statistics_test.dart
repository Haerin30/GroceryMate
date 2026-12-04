import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_category.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item.dart';
import 'package:grocery_scan/features/statistics/domain/spending_statistics.dart';

void main() {
  final DateTime baseTime = DateTime.utc(2026, 11, 20, 10);

  GroceryList buildList({
    required String id,
    required GroceryListStatus status,
    GroceryCategory? category,
    String title = 'List',
  }) {
    return GroceryList(
      id: id,
      title: title,
      category: category,
      status: status,
      completedAt: status == GroceryListStatus.completed ? baseTime : null,
      updatedAt: baseTime,
    );
  }

  GroceryListItem buildItem({
    required String id,
    required String listId,
    required double quantity,
    double? estimatedUnitPrice,
    String? productId,
    bool isChecked = true,
  }) {
    return GroceryListItem(
      id: id,
      groceryListId: listId,
      name: 'Item $id',
      quantity: quantity,
      estimatedUnitPrice: estimatedUnitPrice,
      isChecked: isChecked,
      sortOrder: 1,
      productId: productId,
      createdAt: baseTime,
      updatedAt: baseTime,
    );
  }

  group('SpendingStatistics.compute', () {
    test('returns empty when no lists are completed', () {
      final SpendingStatistics stats = SpendingStatistics.compute(
        lists: <GroceryList>[
          buildList(
            id: 'active-1',
            status: GroceryListStatus.active,
            category: GroceryCategory.weekly,
          ),
          buildList(
            id: 'archived-1',
            status: GroceryListStatus.archived,
            category: GroceryCategory.monthly,
          ),
        ],
        items: <GroceryListItem>[
          buildItem(
            id: 'i1',
            listId: 'active-1',
            quantity: 2,
            estimatedUnitPrice: 120.50,
          ),
          buildItem(
            id: 'i2',
            listId: 'archived-1',
            quantity: 1,
            estimatedUnitPrice: 500,
          ),
        ],
      );

      expect(stats.isEmpty, isTrue);
      expect(stats.completedTripsCount, 0);
      expect(stats.totalEstimatedSpendingCentavos, 0);
      expect(stats.averageEstimatedSpendingCentavos, 0);
      expect(stats.categoryBreakdown, isEmpty);
    });

    test('sums only Completed lists using exact integer centavos and excludes Active and Archived lists', () {
      final SpendingStatistics stats = SpendingStatistics.compute(
        lists: <GroceryList>[
          buildList(
            id: 'completed-1',
            status: GroceryListStatus.completed,
            category: GroceryCategory.weekly,
          ),
          buildList(
            id: 'completed-2',
            status: GroceryListStatus.completed,
            category: GroceryCategory.weekly,
          ),
          buildList(
            id: 'completed-3',
            status: GroceryListStatus.completed,
            category: GroceryCategory.party,
          ),
          buildList(
            id: 'active-ignored',
            status: GroceryListStatus.active,
            category: GroceryCategory.weekly,
          ),
          buildList(
            id: 'archived-ignored',
            status: GroceryListStatus.archived,
            category: GroceryCategory.party,
          ),
        ],
        items: <GroceryListItem>[
          // 0.10 + 0.20 classic float precision trap -> exact 30 centavos.
          buildItem(
            id: 'c1-a',
            listId: 'completed-1',
            quantity: 1,
            estimatedUnitPrice: 0.10,
          ),
          buildItem(
            id: 'c1-b',
            listId: 'completed-1',
            quantity: 1,
            estimatedUnitPrice: 0.20,
          ),
          // 1.5 * 33.33 = 49.995 -> rounds once to 5000 centavos.
          buildItem(
            id: 'c2-a',
            listId: 'completed-2',
            quantity: 1.5,
            estimatedUnitPrice: 33.33,
          ),
          // Null price contributes 0 centavos.
          buildItem(
            id: 'c2-b',
            listId: 'completed-2',
            quantity: 3,
            estimatedUnitPrice: null,
          ),
          // Party trip: 2 * 150.00 = 30000 centavos.
          buildItem(
            id: 'c3-a',
            listId: 'completed-3',
            quantity: 2,
            estimatedUnitPrice: 150.00,
            isChecked: false,
          ),
          // Active & archived items must be completely ignored.
          buildItem(
            id: 'active-item',
            listId: 'active-ignored',
            quantity: 10,
            estimatedUnitPrice: 999.99,
          ),
          buildItem(
            id: 'archived-item',
            listId: 'archived-ignored',
            quantity: 10,
            estimatedUnitPrice: 888.88,
          ),
        ],
      );

      // Total = 30 + 5000 + 30000 = 35030 centavos across 3 completed trips.
      // Average = (35030 + 1) ~/ 3 = 11677 centavos (₱116.77).
      expect(stats.isEmpty, isFalse);
      expect(stats.completedTripsCount, 3);
      expect(stats.totalEstimatedSpendingCentavos, 35030);
      expect(stats.averageEstimatedSpendingCentavos, 11677);

      // Breakdown sorted descending by Estimated Spending: Party (30000), Weekly (5030).
      expect(stats.categoryBreakdown, hasLength(2));
      expect(stats.categoryBreakdown[0].categoryId, GroceryCategory.party.id);
      expect(stats.categoryBreakdown[0].categoryName, 'Party');
      expect(stats.categoryBreakdown[0].completedTripsCount, 1);
      expect(stats.categoryBreakdown[0].estimatedSpendingCentavos, 30000);
      expect(stats.categoryBreakdown[0].sharePercent(35030), 86);

      expect(stats.categoryBreakdown[1].categoryId, GroceryCategory.weekly.id);
      expect(stats.categoryBreakdown[1].categoryName, 'Weekly');
      expect(stats.categoryBreakdown[1].completedTripsCount, 2);
      expect(stats.categoryBreakdown[1].estimatedSpendingCentavos, 5030);
      expect(stats.categoryBreakdown[1].sharePercent(35030), 14);
    });

    test('groups completed lists without a category under Uncategorized', () {
      final SpendingStatistics stats = SpendingStatistics.compute(
        lists: <GroceryList>[
          buildList(
            id: 'no-cat',
            status: GroceryListStatus.completed,
            category: null,
          ),
        ],
        items: <GroceryListItem>[
          buildItem(
            id: 'i1',
            listId: 'no-cat',
            quantity: 2,
            estimatedUnitPrice: 45.25,
          ),
        ],
      );

      expect(stats.completedTripsCount, 1);
      expect(stats.totalEstimatedSpendingCentavos, 9050);
      expect(stats.averageEstimatedSpendingCentavos, 9050);
      expect(stats.categoryBreakdown, hasLength(1));
      expect(stats.categoryBreakdown.single.categoryId, GroceryCategory.noneId);
      expect(
        stats.categoryBreakdown.single.categoryName,
        SpendingStatistics.uncategorizedLabel,
      );
      expect(stats.categoryBreakdown.single.estimatedSpendingCentavos, 9050);
    });

    test('excludes archived catalog products from Estimated Spending', () {
      final SpendingStatistics stats = SpendingStatistics.compute(
        lists: <GroceryList>[
          buildList(
            id: 'completed-1',
            status: GroceryListStatus.completed,
            category: GroceryCategory.family,
          ),
        ],
        items: <GroceryListItem>[
          buildItem(
            id: 'active-prod',
            listId: 'completed-1',
            quantity: 2,
            estimatedUnitPrice: 50,
            productId: 'prod-active',
          ),
          buildItem(
            id: 'archived-prod',
            listId: 'completed-1',
            quantity: 3,
            estimatedUnitPrice: 100,
            productId: 'prod-archived',
          ),
        ],
        archivedProductIds: const <String>{'prod-archived'},
      );

      expect(stats.totalEstimatedSpendingCentavos, 10000);
      expect(stats.averageEstimatedSpendingCentavos, 10000);
      expect(stats.categoryBreakdown.single.estimatedSpendingCentavos, 10000);
    });

    test('rounds average centavos half-up using integer math', () {
      // 200 centavos across 3 trips -> 66.666... -> 67 centavos.
      final SpendingStatistics stats = SpendingStatistics.compute(
        lists: <GroceryList>[
          buildList(id: 'c1', status: GroceryListStatus.completed),
          buildList(id: 'c2', status: GroceryListStatus.completed),
          buildList(id: 'c3', status: GroceryListStatus.completed),
        ],
        items: <GroceryListItem>[
          buildItem(id: 'i1', listId: 'c1', quantity: 1, estimatedUnitPrice: 2),
        ],
      );

      expect(stats.totalEstimatedSpendingCentavos, 200);
      expect(stats.averageEstimatedSpendingCentavos, 67);
    });
  });

  group('SpendingStatistics.formatCentavos', () {
    test('formats PHP integer centavos accurately', () {
      expect(SpendingStatistics.formatCentavos(0), '₱0.00');
      expect(SpendingStatistics.formatCentavos(5), '₱0.05');
      expect(SpendingStatistics.formatCentavos(99), '₱0.99');
      expect(SpendingStatistics.formatCentavos(100), '₱1.00');
      expect(SpendingStatistics.formatCentavos(125050), '₱1250.50');
    });
  });

  group('SpendingStatistics.computeBarBuckets', () {
    GroceryList timedList({
      required String id,
      required GroceryListStatus status,
      required DateTime completedAt,
      GroceryCategory? category,
    }) {
      return GroceryList(
        id: id,
        title: 'List $id',
        category: category,
        status: status,
        completedAt: status == GroceryListStatus.completed ? completedAt : null,
        updatedAt: completedAt,
      );
    }

    test('returns empty buckets when no completed lists exist', () {
      final List<SpendingBarBucket> buckets =
          SpendingStatistics.computeBarBuckets(
            lists: <GroceryList>[
              timedList(
                id: 'a1',
                status: GroceryListStatus.active,
                completedAt: DateTime(2026, 11, 20),
              ),
            ],
            items: <GroceryListItem>[
              buildItem(
                id: 'i1',
                listId: 'a1',
                quantity: 2,
                estimatedUnitPrice: 100,
              ),
            ],
            period: StatisticsTimePeriod.weekly,
          );
      expect(buckets, isEmpty);
    });

    test('groups Completed lists across Weekly, Monthly, and Yearly buckets while excluding Active, Archived, and archived products', () {
      final List<GroceryList> lists = <GroceryList>[
        timedList(
          id: 'c-nov18',
          status: GroceryListStatus.completed,
          completedAt: DateTime(2026, 11, 18, 10),
        ),
        timedList(
          id: 'c-nov11',
          status: GroceryListStatus.completed,
          completedAt: DateTime(2026, 11, 11, 10),
        ),
        timedList(
          id: 'c-oct05',
          status: GroceryListStatus.completed,
          completedAt: DateTime(2026, 10, 5, 10),
        ),
        timedList(
          id: 'c-2025',
          status: GroceryListStatus.completed,
          completedAt: DateTime(2025, 6, 15, 10),
        ),
        timedList(
          id: 'active-ignored',
          status: GroceryListStatus.active,
          completedAt: DateTime(2026, 11, 19, 10),
        ),
        timedList(
          id: 'archived-ignored',
          status: GroceryListStatus.archived,
          completedAt: DateTime(2026, 11, 19, 10),
        ),
      ];

      final List<GroceryListItem> items = <GroceryListItem>[
        buildItem(
          id: 'i1',
          listId: 'c-nov18',
          quantity: 2,
          estimatedUnitPrice: 150.50,
          productId: 'p-ok',
        ),
        buildItem(
          id: 'i1-arch',
          listId: 'c-nov18',
          quantity: 3,
          estimatedUnitPrice: 500.00,
          productId: 'p-archived',
        ),
        buildItem(
          id: 'i2',
          listId: 'c-nov11',
          quantity: 1,
          estimatedUnitPrice: 200.00,
        ),
        buildItem(
          id: 'i3',
          listId: 'c-oct05',
          quantity: 1,
          estimatedUnitPrice: 400.00,
        ),
        buildItem(
          id: 'i4',
          listId: 'c-2025',
          quantity: 1,
          estimatedUnitPrice: 750.00,
        ),
        buildItem(
          id: 'i-active',
          listId: 'active-ignored',
          quantity: 5,
          estimatedUnitPrice: 999.00,
        ),
        buildItem(
          id: 'i-archived',
          listId: 'archived-ignored',
          quantity: 5,
          estimatedUnitPrice: 888.00,
        ),
      ];

      // Weekly: 6 weeks ending on week of Nov 16, 2026 (Mon).
      final List<SpendingBarBucket> weekly =
          SpendingStatistics.computeBarBuckets(
            lists: lists,
            items: items,
            period: StatisticsTimePeriod.weekly,
            archivedProductIds: const <String>{'p-archived'},
          );
      expect(weekly, hasLength(6));
      expect(weekly.last.key, '2026-11-16');
      expect(weekly.last.estimatedSpendingCentavos, 30100);
      expect(weekly[4].key, '2026-11-09');
      expect(weekly[4].estimatedSpendingCentavos, 20000);

      // Monthly: 6 months ending on Nov 2026.
      final List<SpendingBarBucket> monthly =
          SpendingStatistics.computeBarBuckets(
            lists: lists,
            items: items,
            period: StatisticsTimePeriod.monthly,
            archivedProductIds: const <String>{'p-archived'},
          );
      expect(monthly, hasLength(6));
      expect(monthly.last.key, '2026-11');
      expect(monthly.last.estimatedSpendingCentavos, 50100);
      expect(monthly[4].key, '2026-10');
      expect(monthly[4].estimatedSpendingCentavos, 40000);

      // Yearly: 5 years ending on 2026.
      final List<SpendingBarBucket> yearly =
          SpendingStatistics.computeBarBuckets(
            lists: lists,
            items: items,
            period: StatisticsTimePeriod.yearly,
            archivedProductIds: const <String>{'p-archived'},
          );
      expect(yearly, hasLength(5));
      expect(yearly.last.key, '2026');
      expect(yearly.last.estimatedSpendingCentavos, 90100);
      expect(yearly[3].key, '2025');
      expect(yearly[3].estimatedSpendingCentavos, 75000);
    });
  });

  group('SpendingStatistics.computePieSlices', () {
    test('computes History by Category (Completed only) and All Lists (Active + Completed, Archived excluded)', () {
      final List<GroceryList> lists = <GroceryList>[
        buildList(
          id: 'done-party',
          title: 'Weekend BBQ',
          status: GroceryListStatus.completed,
          category: GroceryCategory.party,
        ),
        buildList(
          id: 'done-uncat',
          title: 'Quick Errand',
          status: GroceryListStatus.completed,
          category: null,
        ),
        buildList(
          id: 'active-weekly',
          title: 'Current Weekly Cart',
          status: GroceryListStatus.active,
          category: GroceryCategory.weekly,
        ),
        buildList(
          id: 'archived-old',
          title: 'Old Archive',
          status: GroceryListStatus.archived,
          category: GroceryCategory.other,
        ),
      ];

      final List<GroceryListItem> items = <GroceryListItem>[
        buildItem(
          id: 'i1',
          listId: 'done-party',
          quantity: 1,
          estimatedUnitPrice: 300,
        ),
        buildItem(
          id: 'i2',
          listId: 'done-uncat',
          quantity: 1,
          estimatedUnitPrice: 100,
        ),
        buildItem(
          id: 'i3',
          listId: 'active-weekly',
          quantity: 1,
          estimatedUnitPrice: 600,
        ),
        buildItem(
          id: 'i4',
          listId: 'archived-old',
          quantity: 1,
          estimatedUnitPrice: 900,
        ),
      ];

      final List<SpendingPieSlice> byCategory =
          SpendingStatistics.computePieSlices(
            lists: lists,
            items: items,
            comparison: StatisticsPieComparison.historyByCategory,
          );
      expect(byCategory, hasLength(2));
      expect(byCategory[0].label, 'Party');
      expect(byCategory[0].estimatedSpendingCentavos, 30000);
      expect(byCategory[0].sharePercent(40000), 75);
      expect(byCategory[1].label, SpendingStatistics.uncategorizedLabel);
      expect(byCategory[1].estimatedSpendingCentavos, 10000);
      expect(byCategory[1].sharePercent(40000), 25);

      final List<SpendingPieSlice> allLists =
          SpendingStatistics.computePieSlices(
            lists: lists,
            items: items,
            comparison: StatisticsPieComparison.allListsEstimatedSpend,
          );
      expect(allLists, hasLength(3));
      expect(allLists[0].id, 'active-weekly');
      expect(allLists[0].label, 'Current Weekly Cart');
      expect(allLists[0].badge, 'Active');
      expect(allLists[0].estimatedSpendingCentavos, 60000);
      expect(allLists[0].sharePercent(100000), 60);
      expect(allLists[1].id, 'done-party');
      expect(allLists[1].badge, 'Completed');
      expect(allLists[2].id, 'done-uncat');
      expect(
        allLists.any((SpendingPieSlice s) => s.id == 'archived-old'),
        isFalse,
      );
    });
  });

  group('SpendingStatistics.computeBarBuckets', () {
    GroceryList timedList({
      required String id,
      required GroceryListStatus status,
      required DateTime completedAt,
      GroceryCategory? category,
    }) {
      return GroceryList(
        id: id,
        title: 'List $id',
        category: category,
        status: status,
        completedAt: status == GroceryListStatus.completed ? completedAt : null,
        updatedAt: completedAt,
      );
    }

    test('returns empty buckets when no completed lists exist', () {
      final List<SpendingBarBucket> buckets =
          SpendingStatistics.computeBarBuckets(
            lists: <GroceryList>[
              timedList(
                id: 'a1',
                status: GroceryListStatus.active,
                completedAt: DateTime(2026, 11, 20),
              ),
            ],
            items: <GroceryListItem>[
              buildItem(
                id: 'i1',
                listId: 'a1',
                quantity: 2,
                estimatedUnitPrice: 100,
              ),
            ],
            period: StatisticsTimePeriod.weekly,
          );
      expect(buckets, isEmpty);
    });

    test('groups Completed lists across Weekly, Monthly, and Yearly buckets while excluding Active, Archived, and archived products', () {
      final List<GroceryList> lists = <GroceryList>[
        timedList(
          id: 'c-nov18',
          status: GroceryListStatus.completed,
          completedAt: DateTime(2026, 11, 18, 10),
        ),
        timedList(
          id: 'c-nov11',
          status: GroceryListStatus.completed,
          completedAt: DateTime(2026, 11, 11, 10),
        ),
        timedList(
          id: 'c-oct05',
          status: GroceryListStatus.completed,
          completedAt: DateTime(2026, 10, 5, 10),
        ),
        timedList(
          id: 'c-2025',
          status: GroceryListStatus.completed,
          completedAt: DateTime(2025, 6, 15, 10),
        ),
        timedList(
          id: 'active-ignored',
          status: GroceryListStatus.active,
          completedAt: DateTime(2026, 11, 19, 10),
        ),
        timedList(
          id: 'archived-ignored',
          status: GroceryListStatus.archived,
          completedAt: DateTime(2026, 11, 19, 10),
        ),
      ];

      final List<GroceryListItem> items = <GroceryListItem>[
        buildItem(
          id: 'i1',
          listId: 'c-nov18',
          quantity: 2,
          estimatedUnitPrice: 150.50,
          productId: 'p-ok',
        ),
        buildItem(
          id: 'i1-arch',
          listId: 'c-nov18',
          quantity: 3,
          estimatedUnitPrice: 500.00,
          productId: 'p-archived',
        ),
        buildItem(
          id: 'i2',
          listId: 'c-nov11',
          quantity: 1,
          estimatedUnitPrice: 200.00,
        ),
        buildItem(
          id: 'i3',
          listId: 'c-oct05',
          quantity: 1,
          estimatedUnitPrice: 400.00,
        ),
        buildItem(
          id: 'i4',
          listId: 'c-2025',
          quantity: 1,
          estimatedUnitPrice: 750.00,
        ),
        buildItem(
          id: 'i-active',
          listId: 'active-ignored',
          quantity: 5,
          estimatedUnitPrice: 999.00,
        ),
        buildItem(
          id: 'i-archived',
          listId: 'archived-ignored',
          quantity: 5,
          estimatedUnitPrice: 888.00,
        ),
      ];

      // Weekly: 6 weeks ending on week of Nov 16, 2026 (Mon).
      final List<SpendingBarBucket> weekly =
          SpendingStatistics.computeBarBuckets(
            lists: lists,
            items: items,
            period: StatisticsTimePeriod.weekly,
            archivedProductIds: const <String>{'p-archived'},
          );
      expect(weekly, hasLength(6));
      expect(weekly.last.key, '2026-11-16');
      expect(weekly.last.estimatedSpendingCentavos, 30100);
      expect(weekly[4].key, '2026-11-09');
      expect(weekly[4].estimatedSpendingCentavos, 20000);

      // Monthly: 6 months ending on Nov 2026.
      final List<SpendingBarBucket> monthly =
          SpendingStatistics.computeBarBuckets(
            lists: lists,
            items: items,
            period: StatisticsTimePeriod.monthly,
            archivedProductIds: const <String>{'p-archived'},
          );
      expect(monthly, hasLength(6));
      expect(monthly.last.key, '2026-11');
      expect(monthly.last.estimatedSpendingCentavos, 50100);
      expect(monthly[4].key, '2026-10');
      expect(monthly[4].estimatedSpendingCentavos, 40000);

      // Yearly: 5 years ending on 2026.
      final List<SpendingBarBucket> yearly =
          SpendingStatistics.computeBarBuckets(
            lists: lists,
            items: items,
            period: StatisticsTimePeriod.yearly,
            archivedProductIds: const <String>{'p-archived'},
          );
      expect(yearly, hasLength(5));
      expect(yearly.last.key, '2026');
      expect(yearly.last.estimatedSpendingCentavos, 90100);
      expect(yearly[3].key, '2025');
      expect(yearly[3].estimatedSpendingCentavos, 75000);
    });
  });

  group('SpendingStatistics.computePieSlices', () {
    test('computes History by Category (Completed only) and All Lists (Active + Completed, Archived excluded)', () {
      final List<GroceryList> lists = <GroceryList>[
        buildList(
          id: 'done-party',
          title: 'Weekend BBQ',
          status: GroceryListStatus.completed,
          category: GroceryCategory.party,
        ),
        buildList(
          id: 'done-uncat',
          title: 'Quick Errand',
          status: GroceryListStatus.completed,
          category: null,
        ),
        buildList(
          id: 'active-weekly',
          title: 'Current Weekly Cart',
          status: GroceryListStatus.active,
          category: GroceryCategory.weekly,
        ),
        buildList(
          id: 'archived-old',
          title: 'Old Archive',
          status: GroceryListStatus.archived,
          category: GroceryCategory.other,
        ),
      ];

      final List<GroceryListItem> items = <GroceryListItem>[
        buildItem(
          id: 'i1',
          listId: 'done-party',
          quantity: 1,
          estimatedUnitPrice: 300,
        ),
        buildItem(
          id: 'i2',
          listId: 'done-uncat',
          quantity: 1,
          estimatedUnitPrice: 100,
        ),
        buildItem(
          id: 'i3',
          listId: 'active-weekly',
          quantity: 1,
          estimatedUnitPrice: 600,
        ),
        buildItem(
          id: 'i4',
          listId: 'archived-old',
          quantity: 1,
          estimatedUnitPrice: 900,
        ),
      ];

      final List<SpendingPieSlice> byCategory =
          SpendingStatistics.computePieSlices(
            lists: lists,
            items: items,
            comparison: StatisticsPieComparison.historyByCategory,
          );
      expect(byCategory, hasLength(2));
      expect(byCategory[0].label, 'Party');
      expect(byCategory[0].estimatedSpendingCentavos, 30000);
      expect(byCategory[0].sharePercent(40000), 75);
      expect(byCategory[1].label, SpendingStatistics.uncategorizedLabel);
      expect(byCategory[1].estimatedSpendingCentavos, 10000);
      expect(byCategory[1].sharePercent(40000), 25);

      final List<SpendingPieSlice> allLists =
          SpendingStatistics.computePieSlices(
            lists: lists,
            items: items,
            comparison: StatisticsPieComparison.allListsEstimatedSpend,
          );
      expect(allLists, hasLength(3));
      expect(allLists[0].id, 'active-weekly');
      expect(allLists[0].label, 'Current Weekly Cart');
      expect(allLists[0].badge, 'Active');
      expect(allLists[0].estimatedSpendingCentavos, 60000);
      expect(allLists[0].sharePercent(100000), 60);
      expect(allLists[1].id, 'done-party');
      expect(allLists[1].badge, 'Completed');
      expect(allLists[2].id, 'done-uncat');
      expect(
        allLists.any((SpendingPieSlice s) => s.id == 'archived-old'),
        isFalse,
      );
    });
  });
}
