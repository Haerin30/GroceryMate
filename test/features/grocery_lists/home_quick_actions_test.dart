import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item.dart';
import 'package:grocery_scan/features/grocery_lists/presentation/grocery_lists_screen.dart';
import 'package:grocery_scan/features/grocery_lists/state/grocery_list_controller.dart';
import 'package:grocery_scan/features/products/domain/product.dart';
import 'package:grocery_scan/features/products/domain/product_category.dart';
import 'package:grocery_scan/features/products/domain/product_unit.dart';
import 'package:grocery_scan/features/products/state/product_controller.dart';

void main() {
  final DateTime fixedNow = DateTime(2026, 12, 7, 9);

  Product buildMilkProduct() {
    final ProductCategory dairy = ProductCategory.predefined.firstWhere(
      (ProductCategory c) => c.name == 'Dairy & Eggs',
    );
    return Product(
      id: 'prod-milk',
      name: 'Fresh Milk',
      categoryId: dairy.id,
      categoryName: dairy.name,
      unit: ProductUnit.liter,
      brand: 'Meadow',
      barcode: '4800016644801',
      isArchived: false,
      createdAt: fixedNow,
      updatedAt: fixedNow,
    );
  }

  Future<void> pumpHome(
    WidgetTester tester, {
    required GroceryListController listController,
    required ProductController productController,
  }) async {
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: GroceryListsScreen(
          controller: listController,
          productController: productController,
          enableScannerCamera: false,
          now: () => fixedNow,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openHomeSpeedDialAction(
    WidgetTester tester,
    String actionKey,
  ) async {
    await tester.tap(find.byKey(const Key('home-speed-dial-fab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key(actionKey)));
    await tester.pumpAndSettle();
  }

  Future<void> scanManualBarcode(WidgetTester tester, String barcode) async {
    await tester.tap(find.byKey(const Key('barcode-manual-entry-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('barcode-manual-field')),
      barcode,
    );
    await tester.tap(find.byKey(const Key('barcode-manual-submit')));
    await tester.pumpAndSettle();
  }

  group('Home FAB -> Barcode Scan', () {
    testWidgets(
      'auto-targets single Active list, adds product with snapshots, and increments quantity on duplicate scan',
      (WidgetTester tester) async {
        final Product milk = buildMilkProduct();
        final GroceryListController listController = GroceryListController(
          initialLists: <GroceryList>[
            GroceryList(
              id: 'active-1',
              title: 'Weekly Market',
              status: GroceryListStatus.active,
              updatedAt: fixedNow,
            ),
            GroceryList(
              id: 'done-1',
              title: 'Completed Trip',
              status: GroceryListStatus.completed,
              completedAt: fixedNow,
              updatedAt: fixedNow,
            ),
          ],
          now: () => fixedNow,
        );
        final ProductController productController = ProductController(
          initialProducts: <Product>[milk],
          initialCategories: ProductCategory.predefined,
          now: () => fixedNow,
        );
        addTearDown(listController.dispose);
        addTearDown(productController.dispose);

        await pumpHome(
          tester,
          listController: listController,
          productController: productController,
        );

        // First scan: shows single active list label + Catalog only option.
        await openHomeSpeedDialAction(tester, 'speed-dial-action-barcode-scan');
        await scanManualBarcode(tester, milk.barcode!);
        expect(find.text('Add to Weekly Market'), findsOneWidget);
        expect(find.text('Catalog only'), findsOneWidget);

        await tester.tap(find.byKey(const Key('barcode-add-button')));
        await tester.pumpAndSettle();

        // Prefills item form for Weekly Market and saves.
        final Finder saveButton = find.byKey(
          const Key('grocery-item-save-button'),
        );
        await tester.ensureVisible(saveButton);
        await tester.pumpAndSettle();
        await tester.tap(saveButton);
        await tester.pumpAndSettle();

        final List<GroceryListItem> itemsAfterFirst = listController
            .itemsForList('active-1');
        expect(itemsAfterFirst, hasLength(1));
        expect(itemsAfterFirst.single.productId, milk.id);
        expect(itemsAfterFirst.single.productNameSnapshot, 'Fresh Milk');
        expect(itemsAfterFirst.single.quantity, 1);
        expect(find.text('Added to "Weekly Market".'), findsOneWidget);

        // Second scan of same product increments quantity instead of duplicating.
        await openHomeSpeedDialAction(tester, 'speed-dial-action-barcode-scan');
        await scanManualBarcode(tester, milk.barcode!);
        await tester.tap(find.byKey(const Key('barcode-add-button')));
        await tester.pumpAndSettle();

        final List<GroceryListItem> itemsAfterSecond = listController
            .itemsForList('active-1');
        expect(itemsAfterSecond, hasLength(1));
        expect(itemsAfterSecond.single.quantity, 2);
        expect(
          find.text('Quantity updated: Fresh Milk ×2 in "Weekly Market".'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Catalog only option dismisses scanner without mutating any list',
      (WidgetTester tester) async {
        final Product milk = buildMilkProduct();
        final GroceryListController listController = GroceryListController(
          initialLists: <GroceryList>[
            GroceryList(
              id: 'active-1',
              title: 'Weekly Market',
              status: GroceryListStatus.active,
              updatedAt: fixedNow,
            ),
          ],
          now: () => fixedNow,
        );
        final ProductController productController = ProductController(
          initialProducts: <Product>[milk],
          initialCategories: ProductCategory.predefined,
          now: () => fixedNow,
        );
        addTearDown(listController.dispose);
        addTearDown(productController.dispose);

        await pumpHome(
          tester,
          listController: listController,
          productController: productController,
        );

        await openHomeSpeedDialAction(tester, 'speed-dial-action-barcode-scan');
        await scanManualBarcode(tester, milk.barcode!);
        await tester.tap(find.byKey(const Key('barcode-catalog-only-button')));
        await tester.pumpAndSettle();

        expect(find.text('Grocery Lists'), findsOneWidget);
        expect(listController.itemsForList('active-1'), isEmpty);
      },
    );

    testWidgets(
      'shows Active list picker when 2+ Active lists exist and excludes Completed and Archived lists',
      (WidgetTester tester) async {
        final Product milk = buildMilkProduct();
        final GroceryListController listController = GroceryListController(
          initialLists: <GroceryList>[
            GroceryList(
              id: 'active-1',
              title: 'Weekly Market',
              status: GroceryListStatus.active,
              updatedAt: fixedNow,
            ),
            GroceryList(
              id: 'active-2',
              title: 'Party Prep',
              status: GroceryListStatus.active,
              updatedAt: fixedNow.subtract(const Duration(hours: 1)),
            ),
            GroceryList(
              id: 'done-1',
              title: 'Completed Trip',
              status: GroceryListStatus.completed,
              completedAt: fixedNow,
              updatedAt: fixedNow,
            ),
            GroceryList(
              id: 'arch-1',
              title: 'Archived Old',
              status: GroceryListStatus.archived,
              updatedAt: fixedNow,
            ),
          ],
          now: () => fixedNow,
        );
        final ProductController productController = ProductController(
          initialProducts: <Product>[milk],
          initialCategories: ProductCategory.predefined,
          now: () => fixedNow,
        );
        addTearDown(listController.dispose);
        addTearDown(productController.dispose);

        await pumpHome(
          tester,
          listController: listController,
          productController: productController,
        );

        await openHomeSpeedDialAction(tester, 'speed-dial-action-barcode-scan');
        await scanManualBarcode(tester, milk.barcode!);
        await tester.tap(find.byKey(const Key('barcode-add-button')));
        await tester.pumpAndSettle();

        // Only Active lists appear in the target picker.
        expect(
          find.byKey(const Key('active-list-option-active-1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('active-list-option-active-2')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('active-list-option-done-1')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('active-list-option-arch-1')),
          findsNothing,
        );

        await tester.tap(find.byKey(const Key('active-list-option-active-2')));
        await tester.pumpAndSettle();

        final Finder saveButton = find.byKey(
          const Key('grocery-item-save-button'),
        );
        await tester.ensureVisible(saveButton);
        await tester.pumpAndSettle();
        await tester.tap(saveButton);
        await tester.pumpAndSettle();

        expect(listController.itemsForList('active-1'), isEmpty);
        expect(listController.itemsForList('active-2'), hasLength(1));
        expect(
          listController.itemsForList('active-2').single.name,
          'Fresh Milk',
        );
      },
    );

    testWidgets(
      'offers Create new list when 0 Active lists exist and adds scanned product to it',
      (WidgetTester tester) async {
        final Product milk = buildMilkProduct();
        final GroceryListController listController = GroceryListController(
          initialLists: <GroceryList>[
            GroceryList(
              id: 'done-1',
              title: 'Completed Trip',
              status: GroceryListStatus.completed,
              completedAt: fixedNow,
              updatedAt: fixedNow,
            ),
          ],
          now: () => fixedNow,
        );
        final ProductController productController = ProductController(
          initialProducts: <Product>[milk],
          initialCategories: ProductCategory.predefined,
          now: () => fixedNow,
        );
        addTearDown(listController.dispose);
        addTearDown(productController.dispose);

        await pumpHome(
          tester,
          listController: listController,
          productController: productController,
        );

        await openHomeSpeedDialAction(tester, 'speed-dial-action-barcode-scan');
        await scanManualBarcode(tester, milk.barcode!);
        await tester.tap(find.byKey(const Key('barcode-add-button')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('active-list-picker-empty')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const Key('active-list-create-new-button')),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('grocery-list-name-field')),
          'Quick Run',
        );
        await tester.tap(find.byKey(const Key('grocery-list-save-button')));
        await tester.pumpAndSettle();

        // Item form opens automatically for the newly created Active list.
        final Finder saveItemButton = find.byKey(
          const Key('grocery-item-save-button'),
        );
        await tester.ensureVisible(saveItemButton);
        await tester.pumpAndSettle();
        await tester.tap(saveItemButton);
        await tester.pumpAndSettle();

        final GroceryList createdList = listController.lists.firstWhere(
          (GroceryList l) => l.title == 'Quick Run',
        );
        expect(createdList.status, GroceryListStatus.active);
        expect(listController.itemsForList(createdList.id), hasLength(1));
        expect(
          listController.itemsForList(createdList.id).single.name,
          'Fresh Milk',
        );
      },
    );
  });

  group('Home FAB -> Quick Calculate', () {
    testWidgets(
      'computes PHP centavos, guards zero/negative/div-by-zero, and hands off prefilled unit price to Active list',
      (WidgetTester tester) async {
        final GroceryListController listController = GroceryListController(
          initialLists: <GroceryList>[
            GroceryList(
              id: 'active-1',
              title: 'Weekly Market',
              status: GroceryListStatus.active,
              updatedAt: fixedNow,
            ),
          ],
          now: () => fixedNow,
        );
        final ProductController productController = ProductController(
          initialCategories: ProductCategory.predefined,
          now: () => fixedNow,
        );
        addTearDown(listController.dispose);
        addTearDown(productController.dispose);

        await pumpHome(
          tester,
          listController: listController,
          productController: productController,
        );

        await openHomeSpeedDialAction(
          tester,
          'speed-dial-action-quick-calculate',
        );

        // Disabled at ₱0.
        expect(
          tester
              .widget<FilledButton>(
                find.byKey(const Key('quick-calc-add-to-list-button')),
              )
              .onPressed,
          isNull,
        );

        // Division by zero shows error and keeps Add to list disabled.
        await tester.tap(find.byKey(const Key('quick-calc-digit-5')));
        await tester.tap(find.byKey(const Key('quick-calc-op-divide')));
        await tester.tap(find.byKey(const Key('quick-calc-digit-0')));
        await tester.tap(find.byKey(const Key('quick-calc-equals')));
        await tester.pump();
        expect(find.text('Cannot divide by zero'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.byKey(const Key('quick-calc-add-to-list-button')),
              )
              .onPressed,
          isNull,
        );

        // Clear and calculate 3 × 45.50 = ₱136.50.
        await tester.tap(find.byKey(const Key('quick-calc-clear')));
        await tester.tap(find.byKey(const Key('quick-calc-digit-3')));
        await tester.tap(find.byKey(const Key('quick-calc-op-multiply')));
        await tester.tap(find.byKey(const Key('quick-calc-digit-4')));
        await tester.tap(find.byKey(const Key('quick-calc-digit-5')));
        await tester.tap(find.byKey(const Key('quick-calc-decimal')));
        await tester.tap(find.byKey(const Key('quick-calc-digit-5')));
        await tester.tap(find.byKey(const Key('quick-calc-equals')));
        await tester.pump();

        expect(
          tester.widget<Text>(find.byKey(const Key('quick-calc-display'))).data,
          '₱136.50',
        );
        expect(find.text('Add ₱136.50 to list'), findsOneWidget);

        await tester.tap(
          find.byKey(const Key('quick-calc-add-to-list-button')),
        );
        await tester.pumpAndSettle();

        // Prefills Estimated unit price (136.50) and qty = 1 in GroceryItemFormSheet.
        final TextFormField priceField = tester.widget<TextFormField>(
          find.byKey(const Key('grocery-item-price-field')),
        );
        expect(priceField.controller?.text, '136.50');
        final TextFormField qtyField = tester.widget<TextFormField>(
          find.byKey(const Key('grocery-item-quantity-field')),
        );
        expect(qtyField.controller?.text, '1');

        await tester.enterText(
          find.byKey(const Key('grocery-item-name-field')),
          'Cooking Oil Bundle',
        );
        final Finder saveItemButton = find.byKey(
          const Key('grocery-item-save-button'),
        );
        await tester.ensureVisible(saveItemButton);
        await tester.pumpAndSettle();
        await tester.tap(saveItemButton);
        await tester.pumpAndSettle();

        final GroceryListItem saved = listController
            .itemsForList('active-1')
            .single;
        expect(saved.name, 'Cooking Oil Bundle');
        expect(saved.quantity, 1);
        expect(saved.estimatedUnitPrice, 136.50);
        expect(find.text('Added to "Weekly Market".'), findsOneWidget);
      },
    );
  });
}
