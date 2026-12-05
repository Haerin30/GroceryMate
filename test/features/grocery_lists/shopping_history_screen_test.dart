import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/app/router/app_routes.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item.dart';
import 'package:grocery_scan/features/grocery_lists/presentation/shopping_history_screen.dart';
import 'package:grocery_scan/features/grocery_lists/state/grocery_list_controller.dart';

void main() {
  final DateTime fixedNow = DateTime(2026, 11, 21, 9);

  GroceryList list({
    required String id,
    required String title,
    required GroceryListStatus status,
    DateTime? completedAt,
  }) => GroceryList(
    id: id,
    title: title,
    status: status,
    completedAt: completedAt,
    updatedAt: DateTime(2026, 11, 20),
  );

  late GroceryListController controller;

  setUp(() {
    controller = GroceryListController(
      initialLists: <GroceryList>[
        list(
          id: 'active',
          title: 'Active list',
          status: GroceryListStatus.active,
        ),
        list(
          id: 'oldest',
          title: 'Older trip',
          status: GroceryListStatus.completed,
          completedAt: DateTime(2026, 11, 18),
        ),
        list(
          id: 'newest',
          title: 'Recent trip',
          status: GroceryListStatus.completed,
          completedAt: DateTime(2026, 11, 21),
        ),
        list(
          id: 'archived',
          title: 'Archived list',
          status: GroceryListStatus.archived,
        ),
      ],
      initialItems: <GroceryListItem>[
        GroceryListItem(
          id: 'oldest-item',
          groceryListId: 'oldest',
          name: 'Milk',
          quantity: 1,
          unit: 'bottle',
          isChecked: true,
          sortOrder: 1,
          createdAt: fixedNow,
          updatedAt: fixedNow,
        ),
      ],
      now: () => fixedNow,
    );
  });

  tearDown(() => controller.dispose());

  Future<void> pumpScreen(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ShoppingHistoryScreen(controller: controller),
        routes: <String, WidgetBuilder>{
          AppRoutes.groceryListDetail: (_) =>
              const Scaffold(body: Text('detail opened')),
        },
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows only completed lists with completion dates', (
    WidgetTester tester,
  ) async {
    await pumpScreen(tester);

    expect(find.text('Shopping History'), findsOneWidget);
    expect(
      find.byKey(const Key('shopping-history-card-newest')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('shopping-history-card-oldest')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('shopping-history-card-active')), findsNothing);
    expect(
      find.byKey(const Key('shopping-history-card-archived')),
      findsNothing,
    );
    expect(find.text('Recent trip'), findsOneWidget);
    expect(find.text('Older trip'), findsOneWidget);
    expect(find.text('Active list'), findsNothing);
    expect(find.text('Archived list'), findsNothing);
    expect(find.textContaining('Completed '), findsNWidgets(2));

    final List<Element> cards = tester
        .elementList<Element>(find.byType(Card))
        .where((Element element) {
          final Key? key = element.widget.key;
          return key is ValueKey<String> &&
              key.value.startsWith('shopping-history-card-');
        })
        .toList();
    final String firstKey = (cards.first.widget.key! as ValueKey<String>).value;
    expect(firstKey, 'shopping-history-card-newest');
  });

  testWidgets('opens a completed list from history', (
    WidgetTester tester,
  ) async {
    await pumpScreen(tester);

    await tester.tap(find.byKey(const Key('shopping-history-card-oldest')));
    await tester.pumpAndSettle();

    expect(find.text('detail opened'), findsOneWidget);
  });

  testWidgets('duplicates a completed list from history', (
    WidgetTester tester,
  ) async {
    await pumpScreen(tester);

    await tester.tap(
      find.byKey(const Key('duplicate-history-list-button-oldest')),
    );
    await tester.pumpAndSettle();

    expect(controller.lists, hasLength(5));
    final GroceryList copy = controller.lists.lastWhere(
      (GroceryList list) => list.title == 'Older trip (Copy)',
    );
    expect(copy.status, GroceryListStatus.active);
    expect(controller.itemsForList(copy.id), hasLength(1));
    expect(controller.itemsForList(copy.id).single.isChecked, isFalse);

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
  });
}
