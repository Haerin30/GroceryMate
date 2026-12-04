import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/core/utils/php_currency_formatter.dart';
import 'package:grocery_scan/features/budget/domain/budget_overview.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_category.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item.dart';

void main() {
  final DateTime baseTime = DateTime.utc(2026, 12, 1, 10);

  GroceryList buildList({
    required String id,
    required String title,
    required GroceryListStatus status,
    GroceryCategory? category,
    double? budget,
    DateTime? updatedAt,
  }) {
    final DateTime timestamp = updatedAt ?? baseTime;
    return GroceryList(
      id: id,
      title: title,
      category: category,
      status: status,
      budget: budget,
      completedAt: status == GroceryListStatus.completed ? timestamp : null,
      updatedAt: timestamp,
    );
  }

  GroceryListItem buildItem({
    required String id,
    required String listId,
    required double quantity,
    double? estimatedUnitPrice,
    String? productId,
  }) {
    return GroceryListItem(
      id: id,
      groceryListId: listId,
      name: 'Item $id',
      quantity: quantity,
      estimatedUnitPrice: estimatedUnitPrice,
      sortOrder: 1,
      productId: productId,
      createdAt: baseTime,
      updatedAt: baseTime,
    );
  }

  group('BudgetOverview.compute', () {
    test('returns empty when only archived lists exist', () {
      final BudgetOverview overview = BudgetOverview.compute(
        lists: <GroceryList>[
          buildList(
            id: 'arch-1',
            title: 'Archived',
            status: GroceryListStatus.archived,
            budget: 500,
          ),
        ],
        items: <GroceryListItem>[
          buildItem(
            id: 'i1',
            listId: 'arch-1',
            quantity: 2,
            estimatedUnitPrice: 100,
          ),
        ],
      );

      expect(overview.isEmpty, isTrue);
      expect(overview.activeLists, isEmpty);
      expect(overview.completedLists, isEmpty);
      expect(overview.totalActiveBudgetCentavos, 0);
      expect(overview.totalActiveEstimatedSpendingCentavos, 0);
    });

    test('computes Active and Completed budgets vs Estimated Spending in exact integer centavos', () {
      final BudgetOverview overview = BudgetOverview.compute(
        lists: <GroceryList>[
          buildList(
            id: 'active-under',
            title: 'Weekly run',
            status: GroceryListStatus.active,
            category: GroceryCategory.weekly,
            budget: 1000.00,
            updatedAt: baseTime.add(const Duration(hours: 2)),
          ),
          buildList(
            id: 'active-over',
            title: 'Quick snack',
            status: GroceryListStatus.active,
            category: GroceryCategory.personal,
            budget: 100.00,
            updatedAt: baseTime.add(const Duration(hours: 1)),
          ),
          buildList(
            id: 'active-nobudget',
            title: 'Unbudgeted active',
            status: GroceryListStatus.active,
            budget: null,
            updatedAt: baseTime,
          ),
          buildList(
            id: 'done-under',
            title: 'Party prep',
            status: GroceryListStatus.completed,
            category: GroceryCategory.party,
            budget: 500.00,
            updatedAt: baseTime.add(const Duration(hours: 3)),
          ),
          buildList(
            id: 'done-over',
            title: 'Weekend restock',
            status: GroceryListStatus.completed,
            category: GroceryCategory.monthly,
            budget: 200.00,
            updatedAt: baseTime.add(const Duration(hours: 2)),
          ),
          buildList(
            id: 'archived-ignored',
            title: 'Ignored archive',
            status: GroceryListStatus.archived,
            budget: 9999.00,
          ),
        ],
        items: <GroceryListItem>[
          // active-under: 800.00 (80% -> nearLimit)
          buildItem(
            id: 'a1',
            listId: 'active-under',
            quantity: 2,
            estimatedUnitPrice: 400.00,
          ),
          // active-over: 125.50 (over budget by 25.50)
          buildItem(
            id: 'a2',
            listId: 'active-over',
            quantity: 1,
            estimatedUnitPrice: 125.50,
          ),
          // active-nobudget: 50.25
          buildItem(
            id: 'a3',
            listId: 'active-nobudget',
            quantity: 1,
            estimatedUnitPrice: 50.25,
          ),
          // done-under: 450.00 <= 500.00
          buildItem(
            id: 'c1',
            listId: 'done-under',
            quantity: 3,
            estimatedUnitPrice: 150.00,
          ),
          // done-over: 250.00 > 200.00
          buildItem(
            id: 'c2',
            listId: 'done-over',
            quantity: 1,
            estimatedUnitPrice: 250.00,
          ),
          // archived item must be ignored
          buildItem(
            id: 'x1',
            listId: 'archived-ignored',
            quantity: 5,
            estimatedUnitPrice: 1000.00,
          ),
        ],
      );

      // Active totals: budget = 110000, spending = 80000 + 12550 + 5025 = 97575
      // Remaining = 12425
      expect(overview.activeLists, hasLength(3));
      expect(overview.budgetedActiveListsCount, 2);
      expect(overview.totalActiveBudgetCentavos, 110000);
      expect(overview.totalActiveEstimatedSpendingCentavos, 97575);
      expect(overview.activeRemainingCentavos, 12425);
      expect(overview.isActiveOverBudget, isFalse);

      final ListBudgetSummary underSummary = overview.activeLists[0];
      expect(underSummary.list.id, 'active-under');
      expect(underSummary.health, BudgetHealth.nearLimit);
      expect(underSummary.remainingCentavos, 20000);
      expect(underSummary.usedPercent, 80);

      final ListBudgetSummary overSummary = overview.activeLists[1];
      expect(overSummary.list.id, 'active-over');
      expect(overSummary.health, BudgetHealth.overBudget);
      expect(overSummary.isOverBudget, isTrue);
      expect(overSummary.overBudgetCentavos, 2550);

      final ListBudgetSummary noBudgetSummary = overview.activeLists[2];
      expect(noBudgetSummary.list.id, 'active-nobudget');
      expect(noBudgetSummary.health, BudgetHealth.noBudget);
      expect(noBudgetSummary.remainingCentavos, isNull);

      // Completed totals: budget = 70000, spending = 70000, 1 within, 1 over
      expect(overview.completedLists, hasLength(2));
      expect(overview.totalCompletedBudgetCentavos, 70000);
      expect(overview.totalCompletedEstimatedSpendingCentavos, 70000);
      expect(overview.completedWithinBudgetCount, 1);
      expect(overview.completedOverBudgetCount, 1);
      expect(overview.isCompletedOverBudget, isFalse);
    });

    test('excludes archived catalog products from Estimated Spending', () {
      final BudgetOverview overview = BudgetOverview.compute(
        lists: <GroceryList>[
          buildList(
            id: 'active-1',
            title: 'Weekly',
            status: GroceryListStatus.active,
            budget: 500,
          ),
        ],
        items: <GroceryListItem>[
          buildItem(
            id: 'i1',
            listId: 'active-1',
            quantity: 2,
            estimatedUnitPrice: 100,
            productId: 'prod-active',
          ),
          buildItem(
            id: 'i2',
            listId: 'active-1',
            quantity: 4,
            estimatedUnitPrice: 100,
            productId: 'prod-archived',
          ),
        ],
        archivedProductIds: const <String>{'prod-archived'},
      );

      expect(overview.totalActiveEstimatedSpendingCentavos, 20000);
      expect(overview.activeRemainingCentavos, 30000);
      expect(overview.isActiveOverBudget, isFalse);
    });
  });

  group('PhpCurrencyFormatter', () {
    test('parses valid peso strings directly into integer centavos', () {
      expect(PhpCurrencyFormatter.parseNonNegativeCentavos(''), isNull);
      expect(PhpCurrencyFormatter.parseNonNegativeCentavos('   '), isNull);
      expect(PhpCurrencyFormatter.parseNonNegativeCentavos('0'), 0);
      expect(PhpCurrencyFormatter.parseNonNegativeCentavos('1500'), 150000);
      expect(PhpCurrencyFormatter.parseNonNegativeCentavos('1,500.5'), 150050);
      expect(PhpCurrencyFormatter.parseNonNegativeCentavos('1500.05'), 150005);
      expect(PhpCurrencyFormatter.parseNonNegativeCentavos('.75'), 75);
      expect(PhpCurrencyFormatter.formatEditableCentavos(150005), '1500.05');
    });

    test('rejects negative, malformed, or >2 decimal inputs', () {
      expect(
        () => PhpCurrencyFormatter.parseNonNegativeCentavos('-10'),
        throwsFormatException,
      );
      expect(
        () => PhpCurrencyFormatter.parseNonNegativeCentavos('10.123'),
        throwsFormatException,
      );
      expect(
        () => PhpCurrencyFormatter.parseNonNegativeCentavos('abc'),
        throwsFormatException,
      );
      expect(
        () => PhpCurrencyFormatter.parseNonNegativeCentavos('12.3.4'),
        throwsFormatException,
      );
    });
  });
}
