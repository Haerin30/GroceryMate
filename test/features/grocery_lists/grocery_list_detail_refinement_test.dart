import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/app/theme/app_theme.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_category.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item.dart';
import 'package:grocery_scan/features/grocery_lists/presentation/grocery_list_detail_screen.dart';
import 'package:grocery_scan/features/grocery_lists/state/grocery_list_controller.dart';
import 'package:grocery_scan/features/products/domain/product.dart';
import 'package:grocery_scan/features/products/domain/product_category.dart';
import 'package:grocery_scan/features/products/domain/product_unit.dart';
import 'package:grocery_scan/features/products/state/product_controller.dart';

void main() {
  const String listId = 'detail-list';
  final DateTime now = DateTime(2026, 11, 21, 10);

  late GroceryListController listController;
  late ProductController productController;
  late Product milk;
  late Product bread;
  late ProductCategory produce;

  setUp(() {
    produce = ProductCategory.predefined.firstWhere(
      (ProductCategory category) => category.name == 'Produce',
    );
    final ProductCategory bakery = ProductCategory.predefined.firstWhere(
      (ProductCategory category) => category.name == 'Bakery',
    );
    milk = Product(
      id: 'p-milk',
      name: 'Milk',
      categoryId: produce.id,
      categoryName: produce.name,
      unit: ProductUnit.bottle,
      brand: 'Fresh Co',
      barcode: '111',
      isArchived: false,
      createdAt: DateTime(2026, 11, 1),
      updatedAt: DateTime(2026, 11, 10),
    );
    bread = Product(
      id: 'p-bread',
      name: 'Bread',
      categoryId: bakery.id,
      categoryName: bakery.name,
      unit: ProductUnit.pack,
      isArchived: false,
      createdAt: DateTime(2026, 11, 1),
      updatedAt: DateTime(2026, 11, 10),
    );
    productController = ProductController(
      initialProducts: <Product>[milk, bread],
      initialCategories: ProductCategory.predefined,
      now: () => now,
    );
    listController = GroceryListController(
      initialLists: <GroceryList>[
        GroceryList(
          id: listId,
          title: 'Weekly shop',
          category: GroceryCategory.weekly,
          updatedAt: now,
        ),
      ],
      now: () => now,
    );
  });

  tearDown(() {
    listController.dispose();
    productController.dispose();
  });

  GroceryListItem buildItem(
    String id, {
    required String name,
    required ProductUnit unit,
    required double quantity,
    required double price,
    String? productId,
    String? notes,
    bool isChecked = false,
  }) => GroceryListItem(
    id: id,
    groceryListId: listId,
    name: name,
    quantity: quantity,
    unit: unit.value,
    estimatedUnitPrice: price,
    notes: notes,
    isChecked: isChecked,
    productId: productId,
    productNameSnapshot: productId == milk.id ? 'Milk' : null,
    productBrandSnapshot: productId == milk.id ? 'Fresh Co' : null,
    unitSnapshot: unit.value,
    sortOrder: id.hashCode.abs() % 10,
    createdAt: now,
    updatedAt: now,
  );

  Future<void> pumpApp(
    WidgetTester tester, {
    List<GroceryListItem> items = const <GroceryListItem>[],
    Size size = const Size(420, 1200),
  }) async {
    // Rebuild the controller so each test starts from an explicit item set.
    listController.dispose();
    listController = GroceryListController(
      initialLists: <GroceryList>[
        GroceryList(
          id: listId,
          title: 'Weekly shop',
          category: GroceryCategory.weekly,
          updatedAt: now,
        ),
      ],
      initialItems: items,
      now: () => now,
    );
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: GroceryListDetailScreen(
          listId: listId,
          controller: listController,
          productController: productController,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> swipeRight(
    WidgetTester tester,
    String itemId, {
    double distance = 140,
  }) async {
    final Finder row = find.byKey(Key('grocery-item-$itemId'));
    expect(row, findsOneWidget);
    final TestGesture gesture = await tester.startGesture(
      tester.getCenter(row),
    );
    const int steps = 10;
    for (int step = 1; step <= steps; step++) {
      await gesture.moveBy(Offset(distance / steps, 0));
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();
  }

  Future<void> saveForm(WidgetTester tester) async {
    final Finder save = find.byKey(const Key('grocery-item-save-button'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
  }

  testWidgets('shows unit price, subtotal, and clamped quantity controls', (
    WidgetTester tester,
  ) async {
    await pumpApp(
      tester,
      items: <GroceryListItem>[
        buildItem(
          'item-milk',
          name: 'Milk',
          unit: ProductUnit.bottle,
          quantity: 2,
          price: 90,
          productId: milk.id,
          notes: 'Keep notes',
          isChecked: true,
        ),
      ],
    );

    expect(find.text('Milk'), findsOneWidget);
    expect(find.text('₱90.00 / bottle'), findsOneWidget);
    expect(find.text('₱180.00'), findsNWidgets(2));
    expect(find.text('Subtotal'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);

    await tester.tap(find.byKey(const Key('grocery-item-plus-item-milk')));
    await tester.pumpAndSettle();
    GroceryListItem item = listController.itemsForList(listId).single;
    expect(item.quantity, 3);
    expect(item.estimatedUnitPrice, 90);
    expect(item.notes, 'Keep notes');
    expect(item.isChecked, isTrue);
    expect(item.productNameSnapshot, 'Milk');
    expect(find.text('₱270.00'), findsNWidgets(2));

    await tester.tap(find.byKey(const Key('grocery-item-minus-item-milk')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('grocery-item-minus-item-milk')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('grocery-item-minus-item-milk')));
    await tester.pumpAndSettle();

    item = listController.itemsForList(listId).single;
    expect(item.quantity, 1);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('₱90.00'), findsNWidgets(2));
  });

  testWidgets(
    'archived items stay visible, labelled, and excluded from totals',
    (WidgetTester tester) async {
      await pumpApp(
        tester,
        items: <GroceryListItem>[
          buildItem(
            'item-milk',
            name: 'Milk',
            unit: ProductUnit.bottle,
            quantity: 2,
            price: 10,
            productId: milk.id,
          ),
          buildItem(
            'item-bread',
            name: 'Bread',
            unit: ProductUnit.pack,
            quantity: 3,
            price: 5,
            productId: bread.id,
          ),
        ],
      );

      expect(find.text('2 items'), findsOneWidget);
      expect(find.text('₱35.00'), findsOneWidget);

      await productController.setArchived(milk.id, archived: true);
      await tester.pumpAndSettle();

      expect(find.text('Milk'), findsOneWidget);
      expect(
        find.byKey(const Key('grocery-item-archived-item-milk')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('grocery-item-archived-item-bread')),
        findsNothing,
      );
      expect(find.text('2 items'), findsOneWidget);
      expect(find.text('₱15.00'), findsNWidgets(2));
      final GroceryListItem archived = listController
          .itemsForList(listId)
          .firstWhere((GroceryListItem item) => item.id == 'item-milk');
      expect(archived.productNameSnapshot, 'Milk');
      expect(archived.productBrandSnapshot, 'Fresh Co');
      expect(archived.estimatedUnitPrice, 10);
      expect(archived.quantity, 2);

      await productController.setArchived(milk.id, archived: false);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('grocery-item-archived-item-milk')),
        findsNothing,
      );
      expect(find.text('₱35.00'), findsOneWidget);
      expect(listController.itemsForList(listId), hasLength(2));
    },
  );

  testWidgets('custom items remain active while catalog items archive', (
    WidgetTester tester,
  ) async {
    await pumpApp(
      tester,
      items: <GroceryListItem>[
        buildItem(
          'item-custom',
          name: 'Loose bananas',
          unit: ProductUnit.kilogram,
          quantity: 1,
          price: 30,
        ),
        buildItem(
          'item-milk',
          name: 'Milk',
          unit: ProductUnit.bottle,
          quantity: 1,
          price: 20,
          productId: milk.id,
        ),
      ],
    );

    await productController.setArchived(milk.id, archived: true);
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('grocery-item-archived-item-custom')),
      findsNothing,
    );
    expect(
      find.byKey(const Key('grocery-item-archived-item-milk')),
      findsOneWidget,
    );
    expect(find.text('2 items'), findsOneWidget);
    expect(find.text('₱30.00'), findsNWidgets(2));
  });

  testWidgets('swipe right deletes one item and Undo restores it', (
    WidgetTester tester,
  ) async {
    final GroceryListItem original = buildItem(
      'item-milk',
      name: 'Milk',
      unit: ProductUnit.bottle,
      quantity: 2,
      price: 12.25,
      productId: milk.id,
      notes: 'Complete note',
      isChecked: true,
    );
    await pumpApp(
      tester,
      items: <GroceryListItem>[
        original,
        buildItem(
          'item-bread',
          name: 'Bread',
          unit: ProductUnit.pack,
          quantity: 1,
          price: 5,
          productId: bread.id,
        ),
      ],
    );

    await swipeRight(tester, 'item-milk');

    expect(listController.itemsForList(listId), hasLength(1));
    expect(listController.itemsForList(listId).single.id, 'item-bread');
    expect(find.text('Milk'), findsNothing);
    expect(find.text('Item removed.'), findsOneWidget);

    final Finder undo = find.widgetWithText(SnackBarAction, 'Undo');
    expect(undo, findsOneWidget);
    await tester.tap(undo);
    await tester.pumpAndSettle();

    final GroceryListItem restored = listController
        .itemsForList(listId)
        .firstWhere((GroceryListItem item) => item.id == 'item-milk');
    expect(restored.quantity, original.quantity);
    expect(restored.estimatedUnitPrice, original.estimatedUnitPrice);
    expect(restored.notes, original.notes);
    expect(restored.unit, original.unit);
    expect(restored.isChecked, original.isChecked);
    expect(restored.productId, original.productId);
    expect(restored.productNameSnapshot, original.productNameSnapshot);
    expect(restored.productBrandSnapshot, original.productBrandSnapshot);
    expect(restored.unitSnapshot, original.unitSnapshot);
    expect(find.text('Milk'), findsOneWidget);
  });

  testWidgets('vertical dragging does not delete an item', (
    WidgetTester tester,
  ) async {
    await pumpApp(
      tester,
      items: <GroceryListItem>[
        buildItem(
          'item-milk',
          name: 'Milk',
          unit: ProductUnit.bottle,
          quantity: 1,
          price: 10,
          productId: milk.id,
        ),
      ],
    );

    final Finder row = find.byKey(const Key('grocery-item-item-milk'));
    final TestGesture gesture = await tester.startGesture(
      tester.getCenter(row),
    );
    for (int step = 1; step <= 10; step++) {
      await gesture.moveBy(const Offset(0, -20));
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();

    expect(listController.itemsForList(listId), hasLength(1));
    expect(find.text('Milk'), findsOneWidget);
    expect(find.text('Item removed.'), findsNothing);
  });

  testWidgets(
    'reversing a partial item swipe restores the row without deleting',
    (WidgetTester tester) async {
      await pumpApp(
        tester,
        items: <GroceryListItem>[
          buildItem(
            'item-milk',
            name: 'Milk',
            unit: ProductUnit.bottle,
            quantity: 2,
            price: 10,
            productId: milk.id,
          ),
        ],
      );

      final Finder row = find.byKey(const Key('grocery-item-item-milk'));
      final Finder card = find.byKey(const Key('grocery-item-card-item-milk'));
      final Finder strip = find.byKey(
        const Key('grocery-item-delete-background-item-milk'),
      );
      final double initialDx = tester.getCenter(card).dx;

      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(row),
      );
      for (int step = 0; step < 5; step++) {
        await gesture.moveBy(const Offset(14, 0));
        await tester.pump();
      }

      // The row follows the finger while the red strip is only a narrow left
      // action area, never a border or background around the card.
      expect(tester.getCenter(card).dx, greaterThan(initialDx + 30));
      expect(strip, findsOneWidget);
      expect(tester.getSize(strip).width, lessThanOrEqualTo(100));
      expect(
        tester.getTopLeft(strip).dx,
        lessThanOrEqualTo(tester.getTopLeft(card).dx + 1),
      );

      final ColorScheme colors = Theme.of(tester.element(card)).colorScheme;
      final Container stripWidget = tester.widget<Container>(strip);
      expect(stripWidget.color, colors.error);
      final Card cardWidget = tester.widget<Card>(card);
      expect(cardWidget.color == colors.error, isFalse);
      final ShapeBorder? shape = cardWidget.shape;
      if (shape is RoundedRectangleBorder) {
        expect(shape.side.color == colors.error, isFalse);
      }

      // Reversing before the threshold moves the card back and hides the strip.
      for (int step = 0; step < 5; step++) {
        await gesture.moveBy(const Offset(-14, 0));
        await tester.pump();
      }
      await gesture.up();
      await tester.pumpAndSettle();

      expect(tester.getCenter(card).dx, closeTo(initialDx, 1));
      expect(listController.itemsForList(listId), hasLength(1));
      expect(find.text('Item removed.'), findsNothing);
    },
  );

  testWidgets('releasing a short item swipe does not delete the item', (
    WidgetTester tester,
  ) async {
    await pumpApp(
      tester,
      items: <GroceryListItem>[
        buildItem(
          'item-milk',
          name: 'Milk',
          unit: ProductUnit.bottle,
          quantity: 1,
          price: 10,
          productId: milk.id,
        ),
      ],
    );

    final Finder card = find.byKey(const Key('grocery-item-card-item-milk'));
    final double initialDx = tester.getCenter(card).dx;

    await swipeRight(tester, 'item-milk', distance: 60);

    expect(tester.getCenter(card).dx, closeTo(initialDx, 1));
    expect(listController.itemsForList(listId), hasLength(1));
    expect(find.text('Milk'), findsOneWidget);
    expect(find.text('Item removed.'), findsNothing);
  });

  testWidgets('edit mode opens the shared form and returns to normal', (
    WidgetTester tester,
  ) async {
    await pumpApp(
      tester,
      items: <GroceryListItem>[
        buildItem(
          'item-milk',
          name: 'Milk',
          unit: ProductUnit.bottle,
          quantity: 1,
          price: 10,
          productId: milk.id,
        ),
        buildItem(
          'item-bread',
          name: 'Bread',
          unit: ProductUnit.pack,
          quantity: 1,
          price: 5,
          productId: bread.id,
        ),
      ],
    );

    expect(find.byKey(const Key('grocery-edit-items-button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('grocery-edit-items-button')));
    await tester.pumpAndSettle();

    expect(find.text('Select item to edit'), findsOneWidget);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);

    await tester.tap(find.byKey(const Key('grocery-item-name-item-milk')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('grocery-item-name-field')),
      'Oat milk',
    );
    await tester.pumpAndSettle();
    await saveForm(tester);

    expect(find.text('Select item to edit'), findsNothing);
    expect(find.text('Oat milk'), findsOneWidget);
    expect(find.text('Bread'), findsOneWidget);
    final GroceryListItem edited = listController
        .itemsForList(listId)
        .firstWhere((GroceryListItem item) => item.id == 'item-milk');
    expect(edited.name, 'Oat milk');
    expect(
      listController
          .itemsForList(listId)
          .firstWhere((GroceryListItem item) => item.id == 'item-bread')
          .name,
      'Bread',
    );

    await tester.tap(find.byKey(const Key('grocery-edit-items-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('grocery-item-name-item-bread')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Select item to edit'), findsNothing);
    expect(find.text('Bread'), findsOneWidget);
  });

  testWidgets('narrow screen keeps archived rows inside the viewport', (
    WidgetTester tester,
  ) async {
    await pumpApp(
      tester,
      size: const Size(360, 800),
      items: <GroceryListItem>[
        buildItem(
          'item-milk',
          name: 'Milk',
          unit: ProductUnit.bottle,
          quantity: 12,
          price: 1234.56,
          productId: milk.id,
          notes: 'A long note that should be elided on small screens',
        ),
      ],
    );
    await productController.setArchived(milk.id, archived: true);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const Key('grocery-item-archived-item-milk')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('grocery-item-plus-item-milk')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('grocery-item-subtotal-item-milk')),
      findsOneWidget,
    );
  });

  testWidgets(
    'disables minus at quantity 1, keeps 48dp vertical touch targets, and uses onError in dark swipe delete',
    (WidgetTester tester) async {
      listController.dispose();
      listController = GroceryListController(
        initialLists: <GroceryList>[
          GroceryList(
            id: listId,
            title: 'Weekly shop',
            category: GroceryCategory.weekly,
            updatedAt: now,
          ),
        ],
        initialItems: <GroceryListItem>[
          buildItem(
            'item-milk',
            name: 'Milk',
            unit: ProductUnit.bottle,
            quantity: 1,
            price: 90,
            productId: milk.id,
          ),
        ],
        now: () => now,
      );

      await tester.binding.setSurfaceSize(const Size(420, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: GroceryListDetailScreen(
            listId: listId,
            controller: listController,
            productController: productController,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Minus button is disabled at quantity 1 and re-enables after incrementing.
      final Finder minusFinder = find.byKey(
        const Key('grocery-item-minus-item-milk'),
      );
      final Finder plusFinder = find.byKey(
        const Key('grocery-item-plus-item-milk'),
      );
      final Finder checkFinder = find.byKey(
        const Key('grocery-item-check-item-milk'),
      );
      expect(tester.widget<IconButton>(minusFinder).onPressed, isNull);
      expect(tester.widget<IconButton>(plusFinder).onPressed, isNotNull);

      // Vertical touch targets meet 48dp minimum on Android.
      expect(tester.getSize(minusFinder).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(plusFinder).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(checkFinder).height, greaterThanOrEqualTo(48));

      await tester.tap(plusFinder);
      await tester.pumpAndSettle();
      expect(tester.widget<IconButton>(minusFinder).onPressed, isNotNull);

      // Partial swipe exposes delete background using colorScheme.onError in dark mode.
      final Finder row = find.byKey(const Key('grocery-item-item-milk'));
      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(row),
      );
      await gesture.moveBy(const Offset(80, 0));
      await tester.pump();

      final Icon deleteIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const Key('grocery-item-delete-background-item-milk')),
          matching: find.byIcon(Icons.delete_outline),
        ),
      );
      expect(deleteIcon.color, AppTheme.dark.colorScheme.onError);

      await gesture.moveBy(const Offset(-80, 0));
      await gesture.up();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'edit mode exposes InkWell tap target and non-swipe Delete button with Undo',
    (WidgetTester tester) async {
      await pumpApp(
        tester,
        items: <GroceryListItem>[
          buildItem(
            'item-milk',
            name: 'Milk',
            unit: ProductUnit.bottle,
            quantity: 2,
            price: 90,
            productId: milk.id,
          ),
        ],
      );

      await tester.tap(find.byKey(const Key('grocery-edit-items-button')));
      await tester.pumpAndSettle();

      final Finder editTarget = find.byKey(
        const Key('grocery-item-edit-target-item-milk'),
      );
      expect(editTarget, findsOneWidget);
      expect(tester.widget<InkWell>(editTarget).onTap, isNotNull);

      await tester.tap(editTarget);
      await tester.pumpAndSettle();

      final Finder deleteButton = find.byKey(
        const Key('grocery-item-delete-button'),
      );
      expect(deleteButton, findsOneWidget);
      await tester.ensureVisible(deleteButton);
      await tester.pumpAndSettle();
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();

      expect(listController.itemsForList(listId), isEmpty);
      expect(find.text('Select item to edit'), findsNothing);
      expect(find.text('Item removed.'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(listController.itemsForList(listId), hasLength(1));
      expect(find.text('Milk'), findsOneWidget);
    },
  );

  testWidgets(
    'compact detail header displays checked progress and integer-centavo budget progress bar',
    (WidgetTester tester) async {
      listController.dispose();
      listController = GroceryListController(
        initialLists: <GroceryList>[
          GroceryList(
            id: listId,
            title: 'Weekly shop',
            category: GroceryCategory.weekly,
            budget: 200.00,
            updatedAt: now,
          ),
        ],
        initialItems: <GroceryListItem>[
          buildItem(
            'item-milk',
            name: 'Milk',
            unit: ProductUnit.bottle,
            quantity: 1,
            price: 90.50,
            productId: milk.id,
            isChecked: true,
          ),
          buildItem(
            'item-bread',
            name: 'Bread',
            unit: ProductUnit.pack,
            quantity: 1,
            price: 50.00,
            isChecked: false,
          ),
        ],
        now: () => now,
      );

      await tester.binding.setSurfaceSize(const Size(420, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: GroceryListDetailScreen(
            listId: listId,
            controller: listController,
            productController: productController,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('grocery-list-checked-progress')),
            )
            .data,
        '1 / 2 checked',
      );
      expect(
        find.byKey(const Key('grocery-list-budget-progress')),
        findsOneWidget,
      );
      expect(find.text('Budget: ₱200.00'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('grocery-list-budget-status')))
            .data,
        'Remaining: ₱59.50',
      );
      final LinearProgressIndicator progressBar = tester
          .widget<LinearProgressIndicator>(
            find.byKey(const Key('grocery-list-budget-progress-bar')),
          );
      expect(progressBar.value, closeTo(14050 / 20000, 0.0001));

      // Checking the second item updates checked progress live to 2 / 2.
      await tester.tap(find.byKey(const Key('grocery-item-check-item-bread')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('grocery-list-checked-progress')),
            )
            .data,
        '2 / 2 checked',
      );

      // Increasing milk quantity pushes Estimated Spending over budget (₱231.00 > ₱200.00).
      await tester.tap(find.byKey(const Key('grocery-item-plus-item-milk')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const Key('grocery-list-budget-status')))
            .data,
        'Over by ₱31.00',
      );
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byKey(const Key('grocery-list-budget-progress-bar')),
            )
            .value,
        1.0,
      );
    },
  );

  testWidgets(
    'direct 1-tap on active item center opens Edit without triggering from checkbox or quantity controls, and stays disabled on completed lists',
    (WidgetTester tester) async {
      await pumpApp(
        tester,
        items: <GroceryListItem>[
          buildItem(
            'item-milk',
            name: 'Milk',
            unit: ProductUnit.bottle,
            quantity: 2,
            price: 90,
            productId: milk.id,
          ),
        ],
      );

      // Tapping Checkbox or + stays isolated and does not open Edit sheet.
      await tester.tap(find.byKey(const Key('grocery-item-check-item-milk')));
      await tester.pumpAndSettle();
      expect(find.text('Edit item'), findsNothing);
      expect(listController.itemsForList(listId).single.isChecked, isTrue);

      await tester.tap(find.byKey(const Key('grocery-item-plus-item-milk')));
      await tester.pumpAndSettle();
      expect(find.text('Edit item'), findsNothing);
      expect(listController.itemsForList(listId).single.quantity, 3);

      // Direct 1-tap on item center text area opens Edit item without Edit mode.
      await tester.tap(
        find.byKey(const Key('grocery-item-edit-target-item-milk')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Edit item'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('grocery-item-name-field')),
        'Fresh Milk',
      );
      await saveForm(tester);
      expect(listController.itemsForList(listId).single.name, 'Fresh Milk');

      // Completed list stays strictly read-only: 1-tap does not open Edit item.
      await listController.completeList(listId);
      await tester.pumpAndSettle();
      final InkWell completedTarget = tester.widget<InkWell>(
        find.byKey(const Key('grocery-item-edit-target-item-milk')),
      );
      expect(completedTarget.onTap, isNull);
    },
  );
}
