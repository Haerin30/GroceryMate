import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item.dart';
import 'package:grocery_scan/features/grocery_lists/presentation/grocery_list_detail_screen.dart';
import 'package:grocery_scan/features/grocery_lists/presentation/shopping_history_screen.dart';
import 'package:grocery_scan/features/grocery_lists/state/grocery_list_controller.dart';
import 'package:grocery_scan/features/products/state/product_controller.dart';

void main() {
  const String listId = 'list-1';
  final DateTime fixedNow = DateTime(2026, 11, 21, 9);
  final DateTime completedAt = DateTime(2026, 11, 21, 11);

  late GroceryListController controller;
  late ProductController productController;

  GroceryList buildList({
    GroceryListStatus status = GroceryListStatus.active,
  }) => GroceryList(
    id: listId,
    title: 'Weekly shop',
    status: status,
    completedAt: status == GroceryListStatus.completed ? completedAt : null,
    updatedAt: DateTime(2026, 11, 20),
  );

  GroceryListItem buildItem({
    required String id,
    required String name,
    required bool checked,
  }) => GroceryListItem(
    id: id,
    groceryListId: listId,
    name: name,
    quantity: 1,
    unit: 'piece',
    isChecked: checked,
    sortOrder: id == 'checked' ? 1 : 2,
    createdAt: fixedNow,
    updatedAt: fixedNow,
  );

  setUp(() {
    controller = GroceryListController(
      initialLists: <GroceryList>[buildList()],
      initialItems: <GroceryListItem>[
        buildItem(id: 'checked', name: 'Milk', checked: true),
        buildItem(id: 'unchecked', name: 'Bread', checked: false),
      ],
      now: () => fixedNow,
    );
    productController = ProductController(now: () => fixedNow);
  });

  tearDown(() {
    controller.dispose();
    productController.dispose();
  });

  Future<void> pumpScreen(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: GroceryListDetailScreen(
          listId: listId,
          controller: controller,
          productController: productController,
          enableScannerCamera: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('finishes an active list without changing its items', (
    WidgetTester tester,
  ) async {
    await pumpScreen(tester);

    expect(find.byKey(const Key('finish-grocery-list-button')), findsOneWidget);
    expect(
      find.byKey(const Key('start-shopping-session-button')),
      findsNothing,
    );

    await tester.tap(find.byKey(const Key('finish-grocery-list-button')));
    await tester.pumpAndSettle();
    expect(find.text('Finish grocery list?'), findsOneWidget);
    await tester.tap(find.text('Finish List'));
    await tester.pumpAndSettle();

    final GroceryList list = controller.lists.single;
    expect(list.status, GroceryListStatus.completed);
    expect(list.completedAt, isNotNull);
    expect(
      controller.itemsForList(listId).map((GroceryListItem item) => item.id),
      <String>['checked', 'unchecked'],
    );
    expect(controller.itemsForList(listId).first.isChecked, isTrue);
    expect(controller.itemsForList(listId).last.isChecked, isFalse);

    expect(find.byKey(const Key('finish-grocery-list-button')), findsNothing);
    expect(
      find.byKey(const Key('duplicate-list-button-detail')),
      findsOneWidget,
    );
    expect(find.text('Purchased (1)'), findsOneWidget);
    expect(find.text('Unpurchased (1)'), findsOneWidget);
    expect(find.textContaining('Shopping Session'), findsNothing);
  });

  testWidgets(
    'completed lists show purchased and unpurchased groups read-only',
    (WidgetTester tester) async {
      controller = GroceryListController(
        initialLists: <GroceryList>[
          buildList(status: GroceryListStatus.completed),
        ],
        initialItems: <GroceryListItem>[
          buildItem(id: 'checked', name: 'Milk', checked: true),
          buildItem(id: 'unchecked', name: 'Bread', checked: false),
        ],
        now: () => fixedNow,
      );
      await pumpScreen(tester);

      expect(find.text('Purchased (1)'), findsOneWidget);
      expect(find.text('Unpurchased (1)'), findsOneWidget);
      expect(
        find.byKey(const Key('grocery-item-name-checked')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('grocery-item-name-unchecked')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Checkbox>(
              find.byKey(const Key('grocery-item-check-checked')),
            )
            .onChanged,
        isNull,
      );
      expect(find.byKey(const Key('grocery-add-item-button')), findsNothing);
      expect(find.byKey(const Key('grocery-edit-items-button')), findsNothing);
      expect(find.textContaining('Completed '), findsWidgets);
    },
  );

  testWidgets('rapid duplicate taps create only one new list', (
    WidgetTester tester,
  ) async {
    controller = GroceryListController(
      initialLists: <GroceryList>[
        buildList(status: GroceryListStatus.completed),
      ],
      initialItems: <GroceryListItem>[
        buildItem(id: 'checked', name: 'Milk', checked: true),
      ],
      now: () => fixedNow,
    );
    await pumpScreen(tester);

    final Finder button = find.byKey(const Key('duplicate-list-button-detail'));
    await tester.tap(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(controller.lists, hasLength(2));
    expect(
      controller.lists
          .lastWhere((GroceryList list) => list.id != listId)
          .status,
      GroceryListStatus.active,
    );
  });

  testWidgets(
    'finishing a list with mixed checked and unchecked items shows View History action that opens Shopping History',
    (WidgetTester tester) async {
      await pumpScreen(tester);

      expect(find.byType(BackButton), findsOneWidget);
      expect(find.byIcon(Icons.menu), findsNothing);
      final Scaffold detailScaffold = tester.widget<Scaffold>(
        find.byType(Scaffold),
      );
      expect(detailScaffold.drawer, isNull);

      await tester.tap(find.byKey(const Key('finish-grocery-list-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finish List'));
      await tester.pumpAndSettle();

      // Preserves both checked and unchecked items cleanly.
      expect(find.text('Purchased (1)'), findsOneWidget);
      expect(find.text('Unpurchased (1)'), findsOneWidget);
      expect(find.text('List finished.'), findsOneWidget);
      final Finder viewHistoryAction = find.widgetWithText(
        SnackBarAction,
        'View History',
      );
      expect(viewHistoryAction, findsOneWidget);

      await tester.tap(viewHistoryAction);
      await tester.pumpAndSettle();

      expect(find.byType(ShoppingHistoryScreen), findsOneWidget);
      expect(find.text('Shopping History'), findsOneWidget);
      expect(
        find.byKey(const Key('shopping-history-card-list-1')),
        findsOneWidget,
      );
    },
  );
}
