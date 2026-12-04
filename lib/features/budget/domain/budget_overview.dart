import 'package:flutter/foundation.dart';

import '../../../core/utils/php_currency_formatter.dart';
import '../../grocery_lists/domain/grocery_list.dart';
import '../../grocery_lists/domain/grocery_list_input.dart';
import '../../grocery_lists/domain/grocery_list_item.dart';

/// Budget status classification derived strictly from integer PHP centavos.
enum BudgetHealth { noBudget, onTrack, nearLimit, overBudget }

/// Budget vs. Estimated Spending summary for a single grocery list.
///
/// All monetary values are stored and calculated strictly in integer PHP
/// centavos (`int`).
@immutable
class ListBudgetSummary {
  const ListBudgetSummary({
    required this.list,
    required this.itemCount,
    required this.budgetCentavos,
    required this.estimatedSpendingCentavos,
  });

  final GroceryList list;
  final int itemCount;
  final int? budgetCentavos;
  final int estimatedSpendingCentavos;

  bool get hasBudget => budgetCentavos != null;

  /// Remaining budget in integer centavos (negative when over budget), or
  /// `null` when no budget is configured on the list.
  int? get remainingCentavos => budgetCentavos == null
      ? null
      : budgetCentavos! - estimatedSpendingCentavos;

  bool get isOverBudget =>
      budgetCentavos != null && estimatedSpendingCentavos > budgetCentavos!;

  int get overBudgetCentavos =>
      isOverBudget ? estimatedSpendingCentavos - budgetCentavos! : 0;

  /// Whole-number percent of budget used (integer half-up rounding).
  int get usedPercent {
    final int? budget = budgetCentavos;
    if (budget == null) return 0;
    if (budget == 0) return estimatedSpendingCentavos > 0 ? 100 : 0;
    return (estimatedSpendingCentavos * 100 + budget ~/ 2) ~/ budget;
  }

  BudgetHealth get health {
    final int? budget = budgetCentavos;
    if (budget == null) return BudgetHealth.noBudget;
    if (estimatedSpendingCentavos > budget) return BudgetHealth.overBudget;
    if (budget > 0 && estimatedSpendingCentavos * 100 >= budget * 80) {
      return BudgetHealth.nearLimit;
    }
    return BudgetHealth.onTrack;
  }
}

/// Aggregated Budget vs. Estimated Spending overview across Active and
/// Completed grocery lists. Archived lists are excluded.
@immutable
class BudgetOverview {
  const BudgetOverview({
    required this.activeLists,
    required this.totalActiveBudgetCentavos,
    required this.totalActiveEstimatedSpendingCentavos,
    required this.budgetedActiveListsCount,
    required this.completedLists,
    required this.totalCompletedBudgetCentavos,
    required this.totalCompletedEstimatedSpendingCentavos,
    required this.budgetedCompletedListsCount,
    required this.completedWithinBudgetCount,
    required this.completedOverBudgetCount,
  });

  static const BudgetOverview empty = BudgetOverview(
    activeLists: <ListBudgetSummary>[],
    totalActiveBudgetCentavos: 0,
    totalActiveEstimatedSpendingCentavos: 0,
    budgetedActiveListsCount: 0,
    completedLists: <ListBudgetSummary>[],
    totalCompletedBudgetCentavos: 0,
    totalCompletedEstimatedSpendingCentavos: 0,
    budgetedCompletedListsCount: 0,
    completedWithinBudgetCount: 0,
    completedOverBudgetCount: 0,
  );

  final List<ListBudgetSummary> activeLists;
  final int totalActiveBudgetCentavos;
  final int totalActiveEstimatedSpendingCentavos;
  final int budgetedActiveListsCount;

  final List<ListBudgetSummary> completedLists;
  final int totalCompletedBudgetCentavos;
  final int totalCompletedEstimatedSpendingCentavos;
  final int budgetedCompletedListsCount;
  final int completedWithinBudgetCount;
  final int completedOverBudgetCount;

  bool get isEmpty => activeLists.isEmpty && completedLists.isEmpty;

  bool get hasActiveBudget => budgetedActiveListsCount > 0;

  /// Remaining active budget in integer centavos (negative when over budget).
  int get activeRemainingCentavos =>
      totalActiveBudgetCentavos - totalActiveEstimatedSpendingCentavos;

  bool get isActiveOverBudget =>
      hasActiveBudget &&
      totalActiveEstimatedSpendingCentavos > totalActiveBudgetCentavos;

  int get activeOverBudgetCentavos => isActiveOverBudget
      ? totalActiveEstimatedSpendingCentavos - totalActiveBudgetCentavos
      : 0;

  int get activeUsedPercent {
    if (!hasActiveBudget) return 0;
    if (totalActiveBudgetCentavos == 0) {
      return totalActiveEstimatedSpendingCentavos > 0 ? 100 : 0;
    }
    return (totalActiveEstimatedSpendingCentavos * 100 +
            totalActiveBudgetCentavos ~/ 2) ~/
        totalActiveBudgetCentavos;
  }

  bool get hasCompletedBudget => budgetedCompletedListsCount > 0;

  /// Remaining/saved amount across completed lists in integer centavos
  /// (negative when completed Estimated Spending exceeded total completed
  /// budgets).
  int get completedRemainingCentavos =>
      totalCompletedBudgetCentavos - totalCompletedEstimatedSpendingCentavos;

  bool get isCompletedOverBudget =>
      hasCompletedBudget &&
      totalCompletedEstimatedSpendingCentavos > totalCompletedBudgetCentavos;

  int get completedOverBudgetCentavos => isCompletedOverBudget
      ? totalCompletedEstimatedSpendingCentavos - totalCompletedBudgetCentavos
      : 0;

  /// Computes budget metrics strictly in PHP integer centavos.
  ///
  /// Archived lists are excluded. Archived catalog products are excluded from
  /// item totals to stay consistent with `GroceryListController`.
  factory BudgetOverview.compute({
    required Iterable<GroceryList> lists,
    required Iterable<GroceryListItem> items,
    Set<String> archivedProductIds = const <String>{},
  }) {
    final Map<String, List<GroceryListItem>> itemsByListId =
        <String, List<GroceryListItem>>{};
    for (final GroceryListItem item in items) {
      itemsByListId
          .putIfAbsent(item.groceryListId, () => <GroceryListItem>[])
          .add(item);
    }

    int sumListCentavos(List<GroceryListItem> listItems) {
      return listItems.fold<int>(
        0,
        (int sum, GroceryListItem item) =>
            sum +
            (item.isArchivedProduct(archivedProductIds)
                ? 0
                : item.estimatedTotalCentavos),
      );
    }

    final List<ListBudgetSummary> activeSummaries = <ListBudgetSummary>[];
    int totalActiveBudget = 0;
    int totalActiveSpending = 0;
    int budgetedActiveCount = 0;

    final List<ListBudgetSummary> completedSummaries = <ListBudgetSummary>[];
    int totalCompletedBudget = 0;
    int totalCompletedSpending = 0;
    int budgetedCompletedCount = 0;
    int completedWithinBudget = 0;
    int completedOverBudget = 0;

    for (final GroceryList list in lists) {
      if (list.status == GroceryListStatus.archived) continue;

      final List<GroceryListItem> listItems =
          itemsByListId[list.id] ?? const <GroceryListItem>[];
      final int spendingCentavos = sumListCentavos(listItems);
      final int? budgetCentavos = GroceryListInput.budgetToCentavos(
        list.budget,
      );

      final ListBudgetSummary summary = ListBudgetSummary(
        list: list,
        itemCount: listItems.length,
        budgetCentavos: budgetCentavos,
        estimatedSpendingCentavos: spendingCentavos,
      );

      if (list.status == GroceryListStatus.active) {
        activeSummaries.add(summary);
        totalActiveSpending += spendingCentavos;
        if (budgetCentavos != null) {
          totalActiveBudget += budgetCentavos;
          budgetedActiveCount += 1;
        }
      } else if (list.status == GroceryListStatus.completed) {
        completedSummaries.add(summary);
        totalCompletedSpending += spendingCentavos;
        if (budgetCentavos != null) {
          totalCompletedBudget += budgetCentavos;
          budgetedCompletedCount += 1;
          if (spendingCentavos > budgetCentavos) {
            completedOverBudget += 1;
          } else {
            completedWithinBudget += 1;
          }
        }
      }
    }

    activeSummaries.sort((ListBudgetSummary a, ListBudgetSummary b) {
      final int byUpdated = b.list.updatedAt.compareTo(a.list.updatedAt);
      return byUpdated != 0 ? byUpdated : a.list.title.compareTo(b.list.title);
    });

    completedSummaries.sort((ListBudgetSummary a, ListBudgetSummary b) {
      final DateTime aDate = a.list.completedAt ?? a.list.updatedAt;
      final DateTime bDate = b.list.completedAt ?? b.list.updatedAt;
      final int byDate = bDate.compareTo(aDate);
      return byDate != 0 ? byDate : a.list.title.compareTo(b.list.title);
    });

    return BudgetOverview(
      activeLists: List<ListBudgetSummary>.unmodifiable(activeSummaries),
      totalActiveBudgetCentavos: totalActiveBudget,
      totalActiveEstimatedSpendingCentavos: totalActiveSpending,
      budgetedActiveListsCount: budgetedActiveCount,
      completedLists: List<ListBudgetSummary>.unmodifiable(completedSummaries),
      totalCompletedBudgetCentavos: totalCompletedBudget,
      totalCompletedEstimatedSpendingCentavos: totalCompletedSpending,
      budgetedCompletedListsCount: budgetedCompletedCount,
      completedWithinBudgetCount: completedWithinBudget,
      completedOverBudgetCount: completedOverBudget,
    );
  }

  static String formatCentavos(int centavos) =>
      PhpCurrencyFormatter.formatCentavos(centavos);
}
