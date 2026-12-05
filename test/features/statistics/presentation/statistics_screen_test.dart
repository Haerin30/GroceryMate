import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/app/theme/app_theme.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_category.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item.dart';
import 'package:grocery_scan/features/statistics/domain/spending_statistics.dart';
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

      await tester.scrollUntilVisible(
        find.text('Estimated Spending by Category'),
        200,
      );
      expect(find.text('Estimated Spending by Category'), findsOneWidget);
      expect(find.text('Party'), findsWidgets);
      expect(find.text('Weekly'), findsWidgets);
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

  testWidgets(
    'switches Bar Graph periods (Weekly/Monthly/Yearly) and Pie Chart modes (History by Category / All Lists)',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final StatisticsController controller = StatisticsController(
        initialLists: <GroceryList>[
          GroceryList(
            id: 'done-nov',
            title: 'November Market',
            category: GroceryCategory.weekly,
            status: GroceryListStatus.completed,
            completedAt: DateTime(2026, 11, 18, 10),
            updatedAt: DateTime(2026, 11, 18, 10),
          ),
          GroceryList(
            id: 'done-2025',
            title: 'Last Year Party',
            category: GroceryCategory.party,
            status: GroceryListStatus.completed,
            completedAt: DateTime(2025, 11, 10, 10),
            updatedAt: DateTime(2025, 11, 10, 10),
          ),
          GroceryList(
            id: 'active-cart',
            title: 'Current Active Cart',
            category: GroceryCategory.monthly,
            status: GroceryListStatus.active,
            updatedAt: DateTime(2026, 11, 20, 10),
          ),
          GroceryList(
            id: 'archived-cart',
            title: 'Archived Old List',
            category: GroceryCategory.other,
            status: GroceryListStatus.archived,
            updatedAt: DateTime(2026, 10, 1, 10),
          ),
        ],
        initialItems: <GroceryListItem>[
          GroceryListItem(
            id: 'i-nov',
            groceryListId: 'done-nov',
            name: 'Rice',
            quantity: 1,
            estimatedUnitPrice: 300,
            sortOrder: 1,
            createdAt: fixedTime,
            updatedAt: fixedTime,
          ),
          GroceryListItem(
            id: 'i-2025',
            groceryListId: 'done-2025',
            name: 'Cake',
            quantity: 1,
            estimatedUnitPrice: 200,
            sortOrder: 1,
            createdAt: fixedTime,
            updatedAt: fixedTime,
          ),
          GroceryListItem(
            id: 'i-active',
            groceryListId: 'active-cart',
            name: 'Detergent',
            quantity: 1,
            estimatedUnitPrice: 500,
            sortOrder: 1,
            createdAt: fixedTime,
            updatedAt: fixedTime,
          ),
          GroceryListItem(
            id: 'i-archived',
            groceryListId: 'archived-cart',
            name: 'Archived Item',
            quantity: 1,
            estimatedUnitPrice: 900,
            sortOrder: 1,
            createdAt: fixedTime,
            updatedAt: fixedTime,
          ),
        ],
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(wrap(StatisticsScreen(controller: controller)));

      // Bar Graph defaults to Weekly (only Nov 2026 falls in recent 6 weeks -> ₱300.00).
      expect(
        find.byKey(const Key('statistics-bar-chart-canvas')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('statistics-bar-period-total')))
            .data,
        '₱300.00',
      );

      // Switch Bar Graph to Monthly -> still ₱300.00 (2025 list is outside 6 months).
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('statistics-period-selector')),
          matching: find.text('Monthly'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Completed lists by month (recent 6 months)'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('statistics-bar-period-total')))
            .data,
        '₱300.00',
      );

      // Switch Bar Graph to Yearly -> includes both 2026 (₱300.00) and 2025 (₱200.00) = ₱500.00.
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('statistics-period-selector')),
          matching: find.text('Yearly'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const Key('statistics-bar-period-total')))
            .data,
        '₱500.00',
      );
      expect(
        find.byKey(const Key('statistics-bar-label-2026')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('statistics-bar-label-2025')),
        findsOneWidget,
      );

      // Pie Chart defaults to History by Category (Completed only -> ₱500.00).
      expect(
        find.byKey(const Key('statistics-pie-chart-canvas')),
        findsOneWidget,
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('statistics-pie-total'))).data,
        '₱500.00',
      );
      expect(
        find.byKey(Key('statistics-pie-legend-${GroceryCategory.weekly.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(Key('statistics-pie-legend-${GroceryCategory.party.id}')),
        findsOneWidget,
      );

      // Switch Pie Chart to All Lists -> includes Active (₱500) + Completed (₱300 + ₱200) = ₱1000.00; excludes Archived.
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('statistics-pie-selector')),
          matching: find.text('All Lists'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.widget<Text>(find.byKey(const Key('statistics-pie-total'))).data,
        '₱1000.00',
      );
      expect(find.text('Current Active Cart'), findsOneWidget);
      expect(find.text('November Market'), findsOneWidget);
      expect(find.text('Last Year Party'), findsOneWidget);
      expect(find.text('Archived Old List'), findsNothing);

      // Tapping a legend row focuses the center readout on that slice.
      final Finder activeLegend = find.byKey(
        const Key('statistics-pie-legend-active-cart'),
      );
      await tester.ensureVisible(activeLegend);
      await tester.pumpAndSettle();
      await tester.tap(activeLegend);
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('statistics-pie-total'))).data,
        '₱500.00',
      );

      expect(find.textContaining('Actual Spending'), findsNothing);
    },
  );

  testWidgets(
    'exposes chart Semantics, readable 12sp bar value labels, and SafeArea(top: false)',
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
        ],
        initialItems: <GroceryListItem>[
          GroceryListItem(
            id: 'i1',
            groceryListId: 'done-1',
            name: 'Eggs',
            quantity: 2,
            estimatedUnitPrice: 120.00,
            sortOrder: 1,
            createdAt: fixedTime,
            updatedAt: fixedTime,
          ),
        ],
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(wrap(StatisticsScreen(controller: controller)));
      await tester.pumpAndSettle();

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

      // Bar chart Semantics summary & 12sp responsive bar value label.
      final Semantics barSemantics = tester.widget<Semantics>(
        find.byKey(const Key('statistics-bar-chart-semantics')),
      );
      expect(
        barSemantics.properties.label,
        contains('Estimated Spending bar chart'),
      );
      expect(barSemantics.properties.label, contains('₱240.00'));

      final String activeBucketKey = controller.barBuckets
          .firstWhere(
            (SpendingBarBucket bucket) => bucket.estimatedSpendingCentavos > 0,
          )
          .key;
      final Finder barValueFinder = find.byKey(
        Key('statistics-bar-value-$activeBucketKey'),
      );
      expect(barValueFinder, findsOneWidget);
      expect(tester.widget<Text>(barValueFinder).style?.fontSize, 12);

      // Pie chart Semantics summary & selected legend semantics.
      await tester.scrollUntilVisible(
        find.byKey(const Key('statistics-pie-chart-semantics')),
        200,
      );
      final Semantics pieSemantics = tester.widget<Semantics>(
        find.byKey(const Key('statistics-pie-chart-semantics')),
      );
      expect(
        pieSemantics.properties.label,
        contains('Estimated Spending comparison chart'),
      );
      expect(pieSemantics.properties.label, contains('Weekly'));
      expect(pieSemantics.properties.label, contains('100%'));
    },
  );
}
