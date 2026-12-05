import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/app/theme/app_theme.dart';
import 'package:grocery_scan/features/budget/presentation/budget_screen.dart';
import 'package:grocery_scan/features/budget/state/budget_controller.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_category.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item.dart';

void main() {
  final DateTime fixedTime = DateTime.utc(2026, 12, 2, 10);

  Widget wrap(Widget child) {
    return MaterialApp(theme: AppTheme.light, home: child);
  }

  testWidgets(
    'renders clean empty state when no active or completed lists exist',
    (WidgetTester tester) async {
      final BudgetController controller = BudgetController(
        initialLists: <GroceryList>[
          GroceryList(
            id: 'arch-1',
            title: 'Archived only',
            status: GroceryListStatus.archived,
            budget: 500,
            updatedAt: fixedTime,
          ),
        ],
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(wrap(BudgetScreen(controller: controller)));

      expect(find.text('Budget'), findsOneWidget);
      expect(find.text('No grocery lists to budget yet'), findsOneWidget);
      expect(find.textContaining('Actual Spending'), findsNothing);
    },
  );

  testWidgets(
    'displays active overview, edits active list budget, and shows completed summary',
    (WidgetTester tester) async {
      final BudgetController controller = BudgetController(
        initialLists: <GroceryList>[
          GroceryList(
            id: 'active-1',
            title: 'Weekly groceries',
            category: GroceryCategory.weekly,
            status: GroceryListStatus.active,
            budget: 1000,
            updatedAt: fixedTime.add(const Duration(hours: 1)),
          ),
          GroceryList(
            id: 'active-2',
            title: 'Meal prep',
            category: GroceryCategory.personal,
            status: GroceryListStatus.active,
            budget: null,
            updatedAt: fixedTime,
          ),
          GroceryList(
            id: 'done-1',
            title: 'Weekend BBQ',
            category: GroceryCategory.party,
            status: GroceryListStatus.completed,
            budget: 1500,
            completedAt: fixedTime,
            updatedAt: fixedTime,
          ),
        ],
        initialItems: <GroceryListItem>[
          GroceryListItem(
            id: 'i1',
            groceryListId: 'active-1',
            name: 'Milk',
            quantity: 2,
            estimatedUnitPrice: 120.50,
            sortOrder: 1,
            createdAt: fixedTime,
            updatedAt: fixedTime,
          ),
          GroceryListItem(
            id: 'i2',
            groceryListId: 'done-1',
            name: 'Charcoal',
            quantity: 3,
            estimatedUnitPrice: 200,
            sortOrder: 1,
            createdAt: fixedTime,
            updatedAt: fixedTime,
          ),
        ],
        now: () => fixedTime,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(wrap(BudgetScreen(controller: controller)));

      expect(
        tester
            .widget<Text>(find.byKey(const Key('budget-active-total-budget')))
            .data,
        '₱1000.00',
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('budget-active-estimated-spending')),
            )
            .data,
        '₱241.00',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('budget-active-status'))).data,
        'Remaining: ₱759.00',
      );

      // Quick action: Set budget on unbudgeted active list "Meal prep" to ₱500.50.
      await tester.tap(find.byKey(const Key('budget-edit-button-active-2')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('budget-dialog-input')),
        '500.50',
      );
      await tester.tap(find.byKey(const Key('budget-dialog-save')));
      await tester.pumpAndSettle();

      // Active budget total increases from ₱1000.00 to ₱1500.50.
      expect(
        tester
            .widget<Text>(find.byKey(const Key('budget-active-total-budget')))
            .data,
        '₱1500.50',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('budget-active-status'))).data,
        'Remaining: ₱1259.50',
      );

      // Scroll down to verify Completed Lists Summary.
      await tester.scrollUntilVisible(
        find.byKey(const Key('budget-completed-row-done-1')),
        200,
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('budget-completed-total-budget')),
            )
            .data,
        '₱1500.00',
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('budget-completed-estimated-spending')),
            )
            .data,
        '₱600.00',
      );
      expect(find.text('Weekend BBQ'), findsOneWidget);

      // Terminology rule: never show "Actual Spending".
      expect(find.textContaining('Actual Spending'), findsNothing);

      // Body uses SafeArea(top: false) for bottom gesture bar clearance.
      final SafeArea safeArea = tester.widget<SafeArea>(
        find
            .descendant(
              of: find.byType(Scaffold),
              matching: find.byType(SafeArea),
            )
            .first,
      );
      expect(safeArea.top, isFalse);
      expect(safeArea.bottom, isTrue);
    },
  );
}
