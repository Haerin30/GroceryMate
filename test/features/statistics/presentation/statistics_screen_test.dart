import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/app/theme/app_theme.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_category.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item.dart';
import 'package:grocery_scan/features/statistics/presentation/statistics_screen.dart';
import 'package:grocery_scan/features/statistics/state/statistics_controller.dart';

void main() {
  final DateTime fixedTime = DateTime.utc(2026, 11, 20, 12);

  Widget wrap(Widget child) {
    return MaterialApp(theme: AppTheme.light, home: child);
  }

  testWidgets('renders clean empty state when no lists are completed', (
    WidgetTester tester,
  ) async {
    final StatisticsController controller = StatisticsController(
      initialLists: <GroceryList>[
        GroceryList(
          id: 'active-1',
          title: 'Weekly run',
          category: GroceryCategory.weekly,
          status: GroceryListStatus.active,
          updatedAt: fixedTime,
        ),
        GroceryList(
          id: 'archived-1',
          title: 'Old archive',
          category: GroceryCategory.other,
          status: GroceryListStatus.archived,
          updatedAt: fixedTime,
        ),
      ],
      initialItems: <GroceryListItem>[
        GroceryListItem(
          id: 'i-active',
          groceryListId: 'active-1',
          name: 'Rice',
          quantity: 2,
          estimatedUnitPrice: 250,
          sortOrder: 1,
          createdAt: fixedTime,
          updatedAt: fixedTime,
        ),
      ],
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(wrap(StatisticsScreen(controller: controller)));

    expect(find.text('Statistics'), findsOneWidget);
    expect(find.text('No statistics yet'), findsOneWidget);
    expect(
      find.text(
        'Finish a grocery list to see your Estimated Spending statistics here.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Actual Spending'), findsNothing);
  });

  testWidgets(
    'displays Estimated Spending totals, trip count, average, and category breakdown',
    (WidgetTester tester) async {
      final StatisticsController controller = StatisticsController(
        initialLists: <GroceryList>[
          GroceryList(
            id: 'done-1',
            title: 'Weekly market',
            category: GroceryCategory.weekly,
            status: GroceryListStatus.completed,
            completedAt: fixedTime,
            updatedAt: fixedTime,
          ),
          GroceryList(
            id: 'done-2',
            title: 'Birthday BBQ',
            category: GroceryCategory.party,
            status: GroceryListStatus.completed,
            completedAt: fixedTime,
            updatedAt: fixedTime,
          ),
          GroceryList(
            id: 'active-ignored',
            title: 'Active cart',
            category: GroceryCategory.weekly,
            status: GroceryListStatus.active,
            updatedAt: fixedTime,
          ),
        ],
        initialItems: <GroceryListItem>[
          GroceryListItem(
            id: 'i1',
            groceryListId: 'done-1',
            name: 'Eggs',
            quantity: 2,
            estimatedUnitPrice: 120.50,
            sortOrder: 1,
            createdAt: fixedTime,
            updatedAt: fixedTime,
          ),
          GroceryListItem(
            id: 'i2',
            groceryListId: 'done-2',
            name: 'Pork Belly',
            quantity: 1.5,
            estimatedUnitPrice: 360.00,
            sortOrder: 1,
            createdAt: fixedTime,
            updatedAt: fixedTime,
          ),
          GroceryListItem(
            id: 'i-ignored',
            groceryListId: 'active-ignored',
            name: 'Expensive active item',
            quantity: 5,
            estimatedUnitPrice: 1000,
            sortOrder: 1,
            createdAt: fixedTime,
            updatedAt: fixedTime,
          ),
        ],
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(wrap(StatisticsScreen(controller: controller)));

      // Weekly = 241.00, Party = 540.00 -> Total = 781.00, Avg = 390.50, Trips = 2.
      expect(find.text('Total Estimated Spending'), findsOneWidget);
      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('statistics-total-estimated-spending')),
            )
            .data,
        '₱781.00',
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('statistics-completed-trips-count')),
            )
            .data,
        '2',
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('statistics-average-estimated-spending')),
            )
            .data,
        '₱390.50',
      );

      expect(find.text('Estimated Spending by Category'), findsOneWidget);
      expect(find.text('Party'), findsOneWidget);
      expect(find.text('Weekly'), findsOneWidget);
      expect(
        tester
            .widget<Text>(
              find.byKey(
                Key('statistics-category-amount-${GroceryCategory.party.id}'),
              ),
            )
            .data,
        '₱540.00',
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(
                Key('statistics-category-amount-${GroceryCategory.weekly.id}'),
              ),
            )
            .data,
        '₱241.00',
      );

      // Terminology rule: never show "Actual Spending".
      expect(find.textContaining('Actual Spending'), findsNothing);
    },
  );
}
