import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/app/app.dart';
import 'package:grocery_scan/features/budget/presentation/budget_screen.dart';
import 'package:grocery_scan/features/grocery_lists/presentation/grocery_lists_screen.dart';
import 'package:grocery_scan/features/grocery_lists/presentation/shopping_history_screen.dart';
import 'package:grocery_scan/features/products/presentation/products_screen.dart';
import 'package:grocery_scan/features/statistics/presentation/statistics_screen.dart';

void main() {
  testWidgets(
    'floating pill bottom bar navigates between Home, Catalog, Budget, and History without stacking routes',
    (WidgetTester tester) async {
      await tester.pumpWidget(const GroceryScanApp());
      await tester.pumpAndSettle();

      expect(find.byType(GroceryListsScreen), findsOneWidget);
      expect(find.byKey(const Key('app-floating-nav-bar')), findsOneWidget);
      expect(find.text('Home'), findsOneWidget);

      await tester.tap(find.byKey(const Key('floating-nav-product-catalog')));
      await tester.pumpAndSettle();
      expect(find.byType(ProductsScreen), findsOneWidget);
      expect(find.text('Catalog'), findsOneWidget);

      await tester.tap(find.byKey(const Key('floating-nav-budget')));
      await tester.pumpAndSettle();
      expect(find.byType(BudgetScreen), findsOneWidget);
      expect(find.text('Budgets'), findsOneWidget);

      await tester.tap(find.byKey(const Key('floating-nav-shopping-history')));
      await tester.pumpAndSettle();
      expect(find.byType(ShoppingHistoryScreen), findsOneWidget);
      expect(find.text('History'), findsOneWidget);

      // Single system Back returns straight to Home (no stacked history).
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(GroceryListsScreen), findsOneWidget);
      expect(find.byType(ShoppingHistoryScreen), findsNothing);
    },
  );

  testWidgets(
    'Home hero summary card, pill search bar, and Statistics shortcut work cleanly',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(const GroceryScanApp());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home-hero-summary-card')), findsOneWidget);
      expect(find.text('Active Estimated Spending'), findsOneWidget);
      expect(
        find.byKey(const Key('home-hero-new-list-button')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('home-hero-scan-button')), findsOneWidget);
      expect(find.byKey(const Key('home-hero-calc-button')), findsOneWidget);

      // Search filters visible lists live and clears cleanly.
      await tester.enterText(
        find.byKey(const Key('grocery-list-search-field')),
        'BBQ',
      );
      await tester.pumpAndSettle();
      expect(find.text('Weekend BBQ'), findsOneWidget);
      expect(find.text('Weekly groceries'), findsNothing);

      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(find.text('Weekly groceries'), findsOneWidget);

      // Top-right shortcut opens Statistics directly.
      await tester.tap(find.byKey(const Key('home-statistics-shortcut')));
      await tester.pumpAndSettle();
      expect(find.byType(StatisticsScreen), findsOneWidget);
    },
  );
}
