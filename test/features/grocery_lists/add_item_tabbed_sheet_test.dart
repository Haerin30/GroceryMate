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
import 'package:grocery_scan/features/scanner/domain/barcode_scan_result.dart';
import 'package:grocery_scan/features/scanner/presentation/barcode_scanner_screen.dart';

void main() {
  const String listId = 'list-tabbed-add';
  final DateTime fixedTime = DateTime(2026, 12, 4, 10);

  late GroceryListController listController;
  late ProductController productController;
  late Product activeMilk;
  late Product archivedJuice;

  setUp(() {
    final ProductCategory dairy = ProductCategory.predefined.first;
    activeMilk = Product(
      id: 'prod-milk',
      name: 'Fresh Milk',
      categoryId: dairy.id,
      categoryName: dairy.name,
      unit: ProductUnit.bottle,
      brand: 'Valley Farm',
      barcode: '4800011122233',
      isArchived: false,
      createdAt: fixedTime,
      updatedAt: fixedTime,
    );
    archivedJuice = Product(
      id: 'prod-archived',
      name: 'Archived Juice',
      categoryId: dairy.id,
      categoryName: dairy.name,
      unit: ProductUnit.can,
      isArchived: true,
      createdAt: fixedTime,
      updatedAt: fixedTime,
    );

    listController = GroceryListController(
      initialLists: <GroceryList>[
        GroceryList(
          id: listId,
          title: 'Weekly Market',
          category: GroceryCategory.weekly,
          status: GroceryListStatus.active,
          updatedAt: fixedTime,
        ),
      ],
      now: () => fixedTime,
    );
    productController = ProductController(
      initialProducts: <Product>[activeMilk, archivedJuice],
      now: () => fixedTime,
    );
  });

  tearDown(() {
    listController.dispose();
    productController.dispose();
  });

  Future<void> pumpDetail(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: GroceryListDetailScreen(
          listId: listId,
          controller: listController,
          productController: productController,
          enableScannerCamera: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'opens directly on Custom Item (index 0) with top TabBar and underline indicator, and validates quantity >= 1',
    (WidgetTester tester) async {
      await pumpDetail(tester);

      await tester.tap(find.byKey(const Key('grocery-add-item-button')));
      await tester.pumpAndSettle();

      // Intermediate chooser is gone; 3-tab sheet opens immediately on index 0.
      expect(find.byKey(const Key('add-item-tabbed-sheet')), findsOneWidget);
      final TabBar tabBar = tester.widget<TabBar>(
        find.byKey(const Key('add-item-tab-bar')),
      );
      expect(tabBar.controller?.index, 0);
      expect(tabBar.indicatorSize, TabBarIndicatorSize.tab);
      expect(tabBar.indicatorWeight, greaterThan(0));

      expect(find.text('Custom Item'), findsOneWidget);
      expect(find.text('Catalog'), findsOneWidget);
      expect(find.text('Scan Barcode'), findsOneWidget);

      // Custom Item form is immediately ready on page 0.
      expect(find.byKey(const Key('grocery-item-name-field')), findsOneWidget);

      // Enforces quantity >= 1.
      await tester.enterText(
        find.byKey(const Key('grocery-item-name-field')),
        'Bananas',
      );
      await tester.enterText(
        find.byKey(const Key('grocery-item-quantity-field')),
        '0.5',
      );
      await tester.ensureVisible(
        find.byKey(const Key('grocery-item-save-button')),
      );
      await tester.tap(find.byKey(const Key('grocery-item-save-button')));
      await tester.pumpAndSettle();
      expect(find.text('Quantity must be at least 1.'), findsOneWidget);
      expect(listController.itemsForList(listId), isEmpty);
    },
  );

  testWidgets(
    'switches cleanly between Custom Item, Catalog, and Scan Barcode via horizontal swipes and tab taps',
    (WidgetTester tester) async {
      await pumpDetail(tester);

      await tester.tap(find.byKey(const Key('grocery-add-item-button')));
      await tester.pumpAndSettle();

      final Finder tabView = find.byKey(const Key('add-item-tab-view'));
      TabController controller() => tester
          .widget<TabBar>(find.byKey(const Key('add-item-tab-bar')))
          .controller!;

      expect(controller().index, 0);

      // Swipe left: Custom Item (0) -> Catalog (1).
      await tester.drag(tabView, const Offset(-320, 0));
      await tester.pumpAndSettle();
      expect(controller().index, 1);
      expect(
        find.byKey(const Key('catalog-product-prod-milk')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('catalog-product-prod-archived')),
        findsNothing,
      );

      // Swipe left again: Catalog (1) -> Scan Barcode (2).
      await tester.drag(tabView, const Offset(-320, 0));
      await tester.pumpAndSettle();
      expect(controller().index, 2);
      expect(find.byKey(const Key('start-camera-scan-button')), findsOneWidget);
      expect(find.byType(BarcodeScannerScreen), findsNothing);

      // Direct tab tap: Scan Barcode (2) -> Custom Item (0).
      await tester.tap(find.byKey(const Key('add-item-tab-custom')));
      await tester.pumpAndSettle();
      expect(controller().index, 0);
      expect(find.byKey(const Key('grocery-item-name-field')), findsOneWidget);

      // Direct tab tap: Custom Item (0) -> Catalog (1).
      await tester.tap(find.byKey(const Key('add-item-tab-catalog')));
      await tester.pumpAndSettle();
      expect(controller().index, 1);
      expect(
        find.byKey(const Key('grocery-product-search-field')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Scan Barcode tab does not auto-start camera and launches scanner only on explicit tap',
    (WidgetTester tester) async {
      await pumpDetail(tester);

      await tester.tap(find.byKey(const Key('grocery-add-item-button')));
      await tester.pumpAndSettle();

      // Switch to Scan Barcode tab.
      await tester.tap(find.byKey(const Key('add-item-tab-scan')));
      await tester.pumpAndSettle();

      // Camera scanner screen must NOT have been launched merely by viewing the tab.
      expect(find.byType(BarcodeScannerScreen), findsNothing);
      expect(find.text('Scan Product Barcode'), findsOneWidget);
      expect(find.text('Start Camera Scan'), findsOneWidget);

      // Explicitly tapping "Start Camera Scan" opens BarcodeScannerScreen.
      await tester.tap(find.byKey(const Key('start-camera-scan-button')));
      await tester.pumpAndSettle();
      expect(find.byType(BarcodeScannerScreen), findsOneWidget);

      // Complete a scan result and confirm snapshots are preserved.
      NavigatorState navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      navigator.pop(
        BarcodeScanResult(barcode: activeMilk.barcode!, product: activeMilk),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('grocery-item-price-field')),
        '89.50',
      );
      await tester.ensureVisible(
        find.byKey(const Key('grocery-item-save-button')),
      );
      await tester.tap(find.byKey(const Key('grocery-item-save-button')));
      await tester.pumpAndSettle();

      final GroceryListItem added = listController.itemsForList(listId).single;
      expect(added.productId, 'prod-milk');
      expect(added.productNameSnapshot, 'Fresh Milk');
      expect(added.productBrandSnapshot, 'Valley Farm');
      expect(added.unitSnapshot, 'bottle');
      expect(added.quantity, 1);

      // Repeating the scan from the Scan Barcode tab increments quantity instead of duplicating.
      await tester.tap(find.byKey(const Key('grocery-add-item-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-item-tab-scan')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('start-camera-scan-button')));
      await tester.pumpAndSettle();
      expect(find.byType(BarcodeScannerScreen), findsOneWidget);

      navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
      navigator.pop(
        BarcodeScanResult(barcode: activeMilk.barcode!, product: activeMilk),
      );
      await tester.pumpAndSettle();

      expect(listController.itemsForList(listId), hasLength(1));
      expect(listController.itemsForList(listId).single.quantity, 2);
    },
  );

  testWidgets(
    'pins Add Item card at bottom (not AppBar) on Active lists and hides it on Completed and Archived lists',
    (WidgetTester tester) async {
      await pumpDetail(tester);

      // Active list: Add Item is in the bottom card, NOT in the top AppBar.
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byKey(const Key('grocery-add-item-button')),
        ),
        findsNothing,
      );
      expect(find.byKey(const Key('grocery-add-item-card')), findsOneWidget);
      expect(find.byKey(const Key('grocery-add-item-button')), findsOneWidget);

      // Completed list: bottom Add Item card is hidden.
      await listController.completeList(listId);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('grocery-add-item-card')), findsNothing);
      expect(find.byKey(const Key('grocery-add-item-button')), findsNothing);

      // Archived list: bottom Add Item card stays hidden.
      await listController.setStatus(listId, GroceryListStatus.archived);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('grocery-add-item-card')), findsNothing);
      expect(find.byKey(const Key('grocery-add-item-button')), findsNothing);
    },
  );
}
