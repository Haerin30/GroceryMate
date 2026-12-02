import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_category.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item.dart';
import 'package:grocery_scan/features/grocery_lists/presentation/grocery_list_detail_screen.dart';
import 'package:grocery_scan/features/grocery_lists/state/grocery_list_controller.dart';
import 'package:grocery_scan/features/products/domain/product.dart';
import 'package:grocery_scan/features/products/domain/product_category.dart';
import 'package:grocery_scan/features/products/domain/product_unit.dart';
import 'package:grocery_scan/features/products/state/product_controller.dart';
import 'package:grocery_scan/features/scanner/domain/barcode_scan_result.dart';

void main() {
  final DateTime now = DateTime(2026, 11, 21, 10);
  const String listAId = 'list-a';
  const String listBId = 'list-b';

  late GroceryListController controller;
  late ProductController productController;
  late Product milk;
  late Product bread;

  Product buildProduct({
    required String id,
    required String name,
    required String barcode,
    required ProductCategory category,
    required ProductUnit unit,
  }) => Product(
    id: id,
    name: name,
    barcode: barcode,
    categoryId: category.id,
    categoryName: category.name,
    unit: unit,
    isArchived: false,
    createdAt: DateTime(2026, 11, 1),
    updatedAt: DateTime(2026, 11, 10),
  );

  GroceryList buildList(String id, String title) => GroceryList(
    id: id,
    title: title,
    category: GroceryCategory.weekly,
    updatedAt: now,
  );

  GroceryListItem buildItem({
    required String id,
    required String listId,
    required Product product,
    double quantity = 1,
    double? estimatedUnitPrice,
  }) => GroceryListItem(
    id: id,
    groceryListId: listId,
    name: product.name,
    quantity: quantity,
    unit: product.unit.value,
    estimatedUnitPrice: estimatedUnitPrice,
    notes: 'Keep these notes',
    productId: product.id,
    productNameSnapshot: product.name,
    productBrandSnapshot: product.brand,
    unitSnapshot: product.unit.value,
    sortOrder: 1,
    createdAt: now,
    updatedAt: now,
  );

  setUp(() {
    controller = GroceryListController(
      initialLists: const <GroceryList>[],
      now: () => now,
    );
    final ProductCategory produce = ProductCategory.predefined.firstWhere(
      (ProductCategory category) => category.name == 'Produce',
    );
    final ProductCategory bakery = ProductCategory.predefined.firstWhere(
      (ProductCategory category) => category.name == 'Bakery',
    );
    milk = buildProduct(
      id: 'p-milk',
      name: 'Milk',
      barcode: '111',
      category: produce,
      unit: ProductUnit.bottle,
    );
    bread = buildProduct(
      id: 'p-bread',
      name: 'Bread',
      barcode: '222',
      category: bakery,
      unit: ProductUnit.pack,
    );
    productController = ProductController(
      initialProducts: <Product>[milk, bread],
      initialCategories: ProductCategory.predefined,
      now: () => now,
    );
  });

  tearDown(() {
    controller.dispose();
    productController.dispose();
  });

  Future<void> pumpDetail(
    WidgetTester tester,
    String listId, {
    List<GroceryListItem> items = const <GroceryListItem>[],
    GroceryListController? existingController,
  }) async {
    if (existingController == null) {
      controller.dispose();
      controller = GroceryListController(
        initialLists: <GroceryList>[
          buildList(listAId, 'List A'),
          buildList(listBId, 'List B'),
        ],
        initialItems: items,
        now: () => now,
      );
    } else {
      controller = existingController;
    }
    await tester.binding.setSurfaceSize(const Size(420, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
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

  Future<void> scan(WidgetTester tester, Product product) async {
    await tester.tap(find.byKey(const Key('grocery-scan-button')));
    await tester.pumpAndSettle();
    final NavigatorState navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    navigator.pop(
      BarcodeScanResult(barcode: product.barcode!, product: product),
    );
    await tester.pumpAndSettle();
  }

  Future<void> saveForm(WidgetTester tester, {String? price}) async {
    if (price != null) {
      await tester.enterText(
        find.byKey(const Key('grocery-item-price-field')),
        price,
      );
      await tester.pumpAndSettle();
    }
    final Finder save = find.byKey(const Key('grocery-item-save-button'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
  }

  testWidgets('scanning the same existing product twice increments it', (
    WidgetTester tester,
  ) async {
    await pumpDetail(
      tester,
      listAId,
      items: <GroceryListItem>[
        buildItem(
          id: 'item-milk',
          listId: listAId,
          product: milk,
          estimatedUnitPrice: 10,
        ),
      ],
    );
    await scan(tester, milk);
    await scan(tester, milk);

    final List<GroceryListItem> items = controller.itemsForList(listAId);
    expect(items, hasLength(1));
    expect(items.single.id, 'item-milk');
    expect(items.single.quantity, 3);
    expect(items.single.notes, 'Keep these notes');
    expect(items.single.estimatedUnitPrice, 10);
    expect(find.text('₱30.00'), findsNWidgets(2));
    expect(find.textContaining('Quantity updated:'), findsWidgets);
  });

  testWidgets('scanning a different product opens the normal add form', (
    WidgetTester tester,
  ) async {
    await pumpDetail(
      tester,
      listAId,
      items: <GroceryListItem>[
        buildItem(
          id: 'item-milk',
          listId: listAId,
          product: milk,
          estimatedUnitPrice: 10,
        ),
      ],
    );
    await scan(tester, bread);
    expect(find.text('Add item'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(
            find.byKey(const Key('grocery-item-name-field')),
          )
          .controller!
          .text,
      'Bread',
    );
    await saveForm(tester, price: '5');

    final List<GroceryListItem> items = controller.itemsForList(listAId);
    expect(items, hasLength(2));
    expect(
      items.map((GroceryListItem item) => item.productId).toList(),
      <String>['p-milk', 'p-bread'],
    );
    expect(items.last.quantity, 1);
    expect(find.text('2 items'), findsOneWidget);
    expect(find.text('₱15.00'), findsOneWidget);
  });

  testWidgets('scanning in another list adds a separate item there', (
    WidgetTester tester,
  ) async {
    await pumpDetail(
      tester,
      listAId,
      items: <GroceryListItem>[
        buildItem(
          id: 'item-milk',
          listId: listAId,
          product: milk,
          estimatedUnitPrice: 10,
        ),
      ],
    );
    await scan(tester, milk);
    expect(controller.itemsForList(listAId).single.quantity, 2);

    final GroceryListController sharedController = controller;
    await pumpDetail(tester, listBId, existingController: sharedController);
    await scan(tester, milk);
    expect(find.text('Add item'), findsOneWidget);
    await saveForm(tester, price: '8');

    expect(controller.itemsForList(listAId), hasLength(1));
    expect(controller.itemsForList(listAId).single.quantity, 2);
    expect(controller.itemsForList(listBId), hasLength(1));
    expect(controller.itemsForList(listBId).single.quantity, 1);
    expect(
      controller.itemsForList(listBId).single.id,
      isNot(controller.itemsForList(listAId).single.id),
    );
  });
}
