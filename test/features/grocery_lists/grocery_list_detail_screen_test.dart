import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_category.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item.dart';
import 'package:grocery_scan/features/grocery_lists/presentation/grocery_list_detail_screen.dart';
import 'package:grocery_scan/features/grocery_lists/state/grocery_list_controller.dart';
import 'package:grocery_scan/features/products/domain/product.dart';
import 'package:grocery_scan/features/products/domain/product_category.dart';
import 'package:grocery_scan/features/products/domain/product_input.dart';
import 'package:grocery_scan/features/products/domain/product_unit.dart';
import 'package:grocery_scan/features/products/state/product_controller.dart';

void main() {
  const String listId = 'list-1';
  late GroceryListController listController;
  late ProductController productController;
  late ProductCategory produce;
  late Product milk;

  DateTime fixedNow() => DateTime(2026, 11, 20, 9);

  GroceryList buildList() => GroceryList(
    id: listId,
    title: 'Weekly shop',
    category: GroceryCategory.weekly,
    updatedAt: DateTime(2026, 11, 20),
  );

  GroceryListItem buildItem({
    String id = 'item-1',
    String name = 'Rice',
    double quantity = 2,
    double? unitPrice = 10,
    bool isChecked = false,
    String? productId,
    String? productNameSnapshot,
    String? productBrandSnapshot,
  }) => GroceryListItem(
    id: id,
    groceryListId: listId,
    name: name,
    quantity: quantity,
    unit: 'kg',
    estimatedUnitPrice: unitPrice,
    isChecked: isChecked,
    productId: productId,
    productNameSnapshot: productNameSnapshot,
    productBrandSnapshot: productBrandSnapshot,
    unitSnapshot: 'kg',
    sortOrder: 1,
    createdAt: DateTime(2026, 11, 19),
    updatedAt: DateTime(2026, 11, 20),
  );

  setUp(() {
    produce = ProductCategory.predefined.firstWhere(
      (ProductCategory category) => category.name == 'Produce',
    );
    milk = Product(
      id: 'prod-milk',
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
    listController = GroceryListController(
      initialLists: <GroceryList>[buildList()],
      now: fixedNow,
    );
    productController = ProductController(
      initialProducts: <Product>[
        milk,
        Product(
          id: 'prod-old',
          name: 'Old cereal',
          categoryId: produce.id,
          categoryName: produce.name,
          unit: ProductUnit.pack,
          isArchived: true,
          createdAt: DateTime(2026, 10, 1),
          updatedAt: DateTime(2026, 10, 10),
        ),
      ],
      initialCategories: ProductCategory.predefined,
      now: fixedNow,
    );
  });

  tearDown(() {
    listController.dispose();
    productController.dispose();
  });

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(420, 1200),
  }) async {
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

  Future<void> enter(WidgetTester tester, String key, String text) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(Key(key)), text);
    await tester.pumpAndSettle();
  }

  Future<void> openAddSheet(WidgetTester tester, {String? tabKey}) async {
    await tester.tap(find.byKey(const Key('grocery-add-item-button')));
    await tester.pumpAndSettle();
    if (tabKey != null) {
      await tester.tap(find.byKey(Key(tabKey)));
      await tester.pumpAndSettle();
    }
  }

  Future<void> saveItem(WidgetTester tester) async {
    await tester.ensureVisible(
      find.byKey(const Key('grocery-item-save-button')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('grocery-item-save-button')));
    await tester.pumpAndSettle();
  }

  Future<void> swipeItemRight(WidgetTester tester, String itemId) async {
    final Finder row = find.byKey(Key('grocery-item-$itemId'));
    expect(row, findsOneWidget);
    final TestGesture gesture = await tester.startGesture(
      tester.getCenter(row),
    );
    for (int step = 1; step <= 10; step++) {
      await gesture.moveBy(const Offset(14, 0));
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();
  }

  testWidgets('shows an empty state and adds a quick custom item', (
    WidgetTester tester,
  ) async {
    await pumpApp(tester);

    expect(find.text('No items yet'), findsOneWidget);
    expect(find.text('0 items'), findsOneWidget);
    expect(find.text('₱0.00'), findsOneWidget);
    final int catalogCount = productController.activeProducts.length;

    await openAddSheet(tester);
    await enter(tester, 'grocery-item-name-field', 'Rice');
    await enter(tester, 'grocery-item-quantity-field', '2');
    await enter(tester, 'grocery-item-price-field', '25.50');
    await saveItem(tester);

    expect(listController.itemsForList(listId), hasLength(1));
    final GroceryListItem item = listController.itemsForList(listId).single;
    expect(item.name, 'Rice');
    expect(item.quantity, 2);
    expect(item.estimatedUnitPrice, 25.5);
    expect(item.productId, isNull);
    expect(productController.activeProducts, hasLength(catalogCount));
    expect(find.text('No items yet'), findsNothing);
    expect(find.text('1 item'), findsOneWidget);
    expect(find.text('₱51.00'), findsNWidgets(2));
  });

  testWidgets(
    'adds a catalog item with snapshots and hides archived products',
    (WidgetTester tester) async {
      await pumpApp(tester);

      await openAddSheet(tester, tabKey: 'add-item-tab-catalog');
      expect(
        find.byKey(const Key('catalog-product-prod-milk')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('catalog-product-prod-old')), findsNothing);

      await tester.tap(find.byKey(const Key('catalog-product-prod-milk')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('grocery-item-name-field')),
            )
            .controller!
            .text,
        'Milk',
      );
      await enter(tester, 'grocery-item-quantity-field', '3');
      await enter(tester, 'grocery-item-price-field', '12.25');
      await saveItem(tester);

      final GroceryListItem item = listController.itemsForList(listId).single;
      expect(item.productId, 'prod-milk');
      expect(item.productNameSnapshot, 'Milk');
      expect(item.productBrandSnapshot, 'Fresh Co');
      expect(item.unitSnapshot, 'bottle');
      expect(item.estimatedTotal, 36.75);

      await tester.tap(find.byKey(const Key('grocery-edit-items-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('grocery-item-name-${item.id}')));
      await tester.pumpAndSettle();
      await enter(tester, 'grocery-item-name-field', 'Oat milk');
      await saveItem(tester);

      final GroceryListItem edited = listController.itemsForList(listId).single;
      expect(edited.name, 'Oat milk');
      expect(edited.productId, 'prod-milk');
      expect(edited.productNameSnapshot, 'Milk');
      expect(edited.productBrandSnapshot, 'Fresh Co');
    },
  );

  testWidgets(
    'saves a custom item to the catalog only when explicitly chosen',
    (WidgetTester tester) async {
      await pumpApp(tester);
      final int catalogCount = productController.activeProducts.length;

      await openAddSheet(tester);
      await enter(tester, 'grocery-item-name-field', 'Leafy greens');
      await tester.tap(
        find.byKey(const Key('grocery-item-save-catalog-switch')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('grocery-item-catalog-category-field')),
        findsOneWidget,
      );
      await saveItem(tester);

      expect(
        productController.activeProducts.map((Product product) => product.name),
        contains('Leafy greens'),
      );
      expect(productController.activeProducts, hasLength(catalogCount + 1));
      final GroceryListItem item = listController.itemsForList(listId).single;
      expect(item.productId, isNotNull);
      expect(item.productNameSnapshot, 'Leafy greens');
    },
  );

  testWidgets('checks, edits, and removes an item with derived totals', (
    WidgetTester tester,
  ) async {
    listController = GroceryListController(
      initialLists: <GroceryList>[buildList()],
      initialItems: <GroceryListItem>[buildItem()],
      now: fixedNow,
    );
    await pumpApp(tester);

    expect(find.text('1 item'), findsOneWidget);
    expect(find.text('₱20.00'), findsNWidgets(2));

    await tester.tap(find.byKey(const Key('grocery-item-check-item-1')));
    await tester.pumpAndSettle();
    expect(listController.itemsForList(listId).single.isChecked, isTrue);

    await tester.tap(find.byKey(const Key('grocery-edit-items-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('grocery-item-name-item-1')));
    await tester.pumpAndSettle();
    await enter(tester, 'grocery-item-quantity-field', '3');
    await enter(tester, 'grocery-item-price-field', '12');
    await saveItem(tester);
    expect(listController.itemsForList(listId).single.estimatedTotal, 36);
    expect(find.text('₱36.00'), findsNWidgets(2));

    await swipeItemRight(tester, 'item-1');

    expect(listController.itemsForList(listId), isEmpty);
    expect(find.text('No items yet'), findsOneWidget);
    expect(find.text('0 items'), findsOneWidget);
    expect(find.text('₱0.00'), findsOneWidget);
  });

  testWidgets('keeps item snapshots when the catalog product changes', (
    WidgetTester tester,
  ) async {
    listController = GroceryListController(
      initialLists: <GroceryList>[buildList()],
      initialItems: <GroceryListItem>[
        buildItem(
          id: 'item-milk',
          name: 'Milk',
          quantity: 1,
          unitPrice: 50,
          productId: milk.id,
          productNameSnapshot: milk.name,
          productBrandSnapshot: milk.brand,
        ),
      ],
      now: fixedNow,
    );
    await pumpApp(tester);

    await productController.updateProduct(
      milk.id,
      ProductInput(
        name: 'Chocolate milk',
        categoryId: produce.id,
        unit: ProductUnit.can,
        brand: 'New Co',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Milk'), findsOneWidget);
    expect(find.text('Chocolate milk'), findsNothing);
    final GroceryListItem item = listController.itemsForList(listId).single;
    expect(item.productId, milk.id);
    expect(item.productNameSnapshot, 'Milk');
    expect(item.productBrandSnapshot, 'Fresh Co');
  });
}
