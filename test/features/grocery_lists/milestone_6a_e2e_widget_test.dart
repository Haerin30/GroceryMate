import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/app/app.dart';
import 'package:grocery_scan/core/database/app_database.dart';
import 'package:grocery_scan/features/grocery_lists/data/drift_grocery_list_repository.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item.dart';
import 'package:grocery_scan/features/products/data/drift_product_repository.dart';
import 'package:grocery_scan/features/products/domain/product.dart';
import 'package:grocery_scan/features/products/domain/product_category.dart';
import 'package:grocery_scan/features/products/domain/product_input.dart';
import 'package:grocery_scan/features/products/domain/product_unit.dart';

void main() {
  testWidgets(
    'Milestone 6A E2E: create list, add items, partial check-off, finish, '
    'inspect read-only Shopping History, and duplicate into new Active list',
    (WidgetTester tester) async {
      // Use a realistic tall mobile viewport so modal sheets and list sections
      // render cleanly without unnecessary clipping.
      tester.view.physicalSize = const Size(1080, 2200);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final AppDatabase database = AppDatabase(NativeDatabase.memory());
      bool databaseClosed = false;
      addTearDown(() async {
        if (!databaseClosed) {
          await database.close();
        }
      });

      DateTime clock = DateTime.utc(2026, 12, 2, 10);
      DateTime nextTick() {
        clock = clock.add(const Duration(minutes: 1));
        return clock;
      }

      final DriftGroceryListRepository listRepository =
          DriftGroceryListRepository(database, now: nextTick);
      final DriftProductRepository productRepository = DriftProductRepository(
        database,
        now: nextTick,
      );

      // Seed one catalog product so we can validate catalog references and
      // historical product snapshots alongside a quick custom item.
      late Product catalogMilk;
      await tester.runAsync(() async {
        final List<ProductCategory> categories = await productRepository
            .getCategories();
        final ProductCategory dairy = categories.firstWhere(
          (ProductCategory category) => category.name == 'Dairy & Eggs',
        );
        catalogMilk = await productRepository.createProduct(
          ProductInput(
            name: 'Whole Milk',
            categoryId: dairy.id,
            unit: ProductUnit.liter,
            brand: 'Meadow',
          ),
        );
      });

      // Boot the entire GroceryMate app backed by in-memory SQLite.
      await tester.pumpWidget(
        GroceryScanApp(
          repository: listRepository,
          productRepository: productRepository,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Grocery Lists'), findsOneWidget);

      // ---------------------------------------------------------------------
      // 1. Create a new Grocery List
      // ---------------------------------------------------------------------
      const String listTitle = 'Milestone 6A Market Run';
      await tester.tap(find.byKey(const Key('home-speed-dial-fab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('speed-dial-action-add-list')));
      await tester.pumpAndSettle();

      expect(find.text('New grocery list'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('grocery-list-name-field')),
        listTitle,
      );
      await tester.enterText(
        find.byKey(const Key('grocery-list-budget-field')),
        '1500',
      );
      await tester.tap(find.byKey(const Key('grocery-list-save-button')));
      await tester.pumpAndSettle();

      expect(find.text(listTitle), findsOneWidget);

      final List<GroceryList> allListsAfterCreate = (await tester.runAsync(
        listRepository.getAllLists,
      ))!;
      final GroceryList createdList = allListsAfterCreate.firstWhere(
        (GroceryList list) => list.title == listTitle,
      );

      // Open the newly created grocery list.
      await tester.tap(
        find.byKey(ValueKey<String>('grocery-list-${createdList.id}')),
      );
      await tester.pumpAndSettle();

      expect(find.text(listTitle), findsOneWidget);
      expect(find.text('No items yet'), findsOneWidget);

      // ---------------------------------------------------------------------
      // 2. Add two different items and set their quantities
      // ---------------------------------------------------------------------
      // Item 1: From Product Catalog (Whole Milk, qty 2 -> incremented to 3).
      await tester.tap(find.byKey(const Key('grocery-add-item-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add-item-tab-catalog')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('catalog-product-${catalogMilk.id}')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('grocery-item-quantity-field')),
        '2',
      );
      await tester.enterText(
        find.byKey(const Key('grocery-item-price-field')),
        '95.50',
      );
      await tester.enterText(
        find.byKey(const Key('grocery-item-notes-field')),
        'Cold section',
      );
      await tester.ensureVisible(
        find.byKey(const Key('grocery-item-save-button')),
      );
      await tester.tap(find.byKey(const Key('grocery-item-save-button')));
      await tester.pumpAndSettle();

      expect(find.text('Whole Milk'), findsOneWidget);

      final List<GroceryListItem> itemsAfterFirst = (await tester.runAsync(
        () => listRepository.getItems(listId: createdList.id),
      ))!;
      expect(itemsAfterFirst, hasLength(1));
      final GroceryListItem milkItem = itemsAfterFirst.single;

      // Increment quantity via inline '+' control (2 -> 3).
      await tester.tap(find.byKey(Key('grocery-item-plus-${milkItem.id}')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(Key('grocery-item-quantity-${milkItem.id}')),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );

      // Item 2: Quick Custom Item (Sourdough Bread, qty 2, ₱120.00).
      // The tabbed Add Item sheet opens directly on Custom Item (index 0).
      await tester.tap(find.byKey(const Key('grocery-add-item-button')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('grocery-item-name-field')),
        'Sourdough Bread',
      );
      await tester.enterText(
        find.byKey(const Key('grocery-item-quantity-field')),
        '2',
      );
      await tester.enterText(
        find.byKey(const Key('grocery-item-price-field')),
        '120',
      );
      await tester.ensureVisible(
        find.byKey(const Key('grocery-item-save-button')),
      );
      await tester.tap(find.byKey(const Key('grocery-item-save-button')));
      await tester.pumpAndSettle();

      expect(find.text('Sourdough Bread'), findsOneWidget);
      expect(find.text('Estimated Spending'), findsOneWidget);
      expect(find.textContaining('Actual Spending'), findsNothing);
      // 3 * 95.50 (286.50) + 2 * 120.00 (240.00) = 526.50.
      expect(find.text('₱526.50'), findsOneWidget);

      final List<GroceryListItem> itemsAfterBoth = (await tester.runAsync(
        () => listRepository.getItems(listId: createdList.id),
      ))!;
      expect(itemsAfterBoth, hasLength(2));
      final GroceryListItem breadItem = itemsAfterBoth.firstWhere(
        (GroceryListItem item) => item.name == 'Sourdough Bread',
      );

      // ---------------------------------------------------------------------
      // 3. Check one item (Purchased) and leave the other unchecked
      // ---------------------------------------------------------------------
      await tester.tap(find.byKey(Key('grocery-item-check-${milkItem.id}')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Checkbox>(
              find.byKey(Key('grocery-item-check-${milkItem.id}')),
            )
            .value,
        isTrue,
      );
      expect(
        tester
            .widget<Checkbox>(
              find.byKey(Key('grocery-item-check-${breadItem.id}')),
            )
            .value,
        isFalse,
      );

      // ---------------------------------------------------------------------
      // 4. Finish the list with an unchecked item remaining
      // ---------------------------------------------------------------------
      await tester.tap(find.byKey(const Key('finish-grocery-list-button')));
      await tester.pumpAndSettle();

      expect(find.text('Finish grocery list?'), findsOneWidget);
      await tester.tap(find.text('Finish List'));
      await tester.pumpAndSettle();

      // UI allows completion even though Sourdough Bread is still unchecked.
      expect(find.byKey(const Key('finish-grocery-list-button')), findsNothing);
      expect(
        find.byKey(const Key('duplicate-list-button-detail')),
        findsOneWidget,
      );
      expect(find.text('Purchased (1)'), findsOneWidget);
      expect(find.text('Unpurchased (1)'), findsOneWidget);

      // ---------------------------------------------------------------------
      // 5. Navigate via View History SnackBar action to Shopping History
      // ---------------------------------------------------------------------
      expect(find.byType(BackButton), findsOneWidget);
      expect(find.byTooltip('Open navigation menu'), findsNothing);
      expect(find.text('List finished.'), findsOneWidget);
      expect(
        find.widgetWithText(SnackBarAction, 'View History'),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(SnackBarAction, 'View History'));
      await tester.pumpAndSettle();

      expect(find.text('Shopping History'), findsOneWidget);
      final Finder historyCard = find.byKey(
        Key('shopping-history-card-${createdList.id}'),
      );
      expect(historyCard, findsOneWidget);

      await tester.tap(historyCard);
      await tester.pumpAndSettle();

      // ---------------------------------------------------------------------
      // 6. Verify completed list is strictly read-only & properly grouped
      // ---------------------------------------------------------------------
      final Finder purchasedHeader = find.byKey(
        const Key('history-purchased-section'),
      );
      final Finder unpurchasedHeader = find.byKey(
        const Key('history-unpurchased-section'),
      );
      final Finder milkNameFinder = find.byKey(
        Key('grocery-item-name-${milkItem.id}'),
      );
      final Finder breadNameFinder = find.byKey(
        Key('grocery-item-name-${breadItem.id}'),
      );

      expect(purchasedHeader, findsOneWidget);
      expect(unpurchasedHeader, findsOneWidget);
      expect(find.text('Purchased (1)'), findsOneWidget);
      expect(find.text('Unpurchased (1)'), findsOneWidget);
      expect(milkNameFinder, findsOneWidget);
      expect(breadNameFinder, findsOneWidget);

      // Purchased item appears under Purchased header, unpurchased under Unpurchased.
      expect(
        tester.getTopLeft(purchasedHeader).dy,
        lessThan(tester.getTopLeft(milkNameFinder).dy),
      );
      expect(
        tester.getTopLeft(milkNameFinder).dy,
        lessThan(tester.getTopLeft(unpurchasedHeader).dy),
      );
      expect(
        tester.getTopLeft(unpurchasedHeader).dy,
        lessThan(tester.getTopLeft(breadNameFinder).dy),
      );

      // Strictly read-only controls.
      expect(find.byKey(const Key('grocery-add-item-button')), findsNothing);
      expect(find.byKey(const Key('grocery-scan-button')), findsNothing);
      expect(find.byKey(const Key('grocery-edit-items-button')), findsNothing);
      expect(find.byKey(const Key('finish-grocery-list-button')), findsNothing);

      for (final String itemId in <String>[milkItem.id, breadItem.id]) {
        expect(
          tester
              .widget<Checkbox>(find.byKey(Key('grocery-item-check-$itemId')))
              .onChanged,
          isNull,
        );
        expect(
          tester
              .widget<IconButton>(find.byKey(Key('grocery-item-minus-$itemId')))
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<IconButton>(find.byKey(Key('grocery-item-plus-$itemId')))
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<Dismissible>(
                find.byKey(ValueKey<String>('grocery-item-$itemId')),
              )
              .direction,
          DismissDirection.none,
        );
      }

      // Mutate the source catalog product before duplicating to prove item
      // snapshots remain immutable and are copied intact.
      await tester.runAsync(() async {
        await productRepository.updateProduct(
          catalogMilk.id,
          ProductInput(
            name: 'Skim Milk',
            categoryId: catalogMilk.categoryId,
            unit: ProductUnit.box,
            brand: 'Other Brand',
          ),
        );
      });

      // ---------------------------------------------------------------------
      // 7. Duplicate the completed list and verify navigation to new Active list
      // ---------------------------------------------------------------------
      await tester.tap(find.byKey(const Key('duplicate-list-button-detail')));
      await tester.pumpAndSettle();

      const String copiedTitle = '$listTitle (Copy)';
      expect(find.text(copiedTitle), findsOneWidget);
      expect(find.text('Ready to shop'), findsOneWidget);
      expect(
        find.byKey(const Key('finish-grocery-list-button')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('grocery-add-item-button')), findsOneWidget);
      expect(
        find.byKey(const Key('grocery-edit-items-button')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('history-purchased-section')), findsNothing);
      expect(
        find.byKey(const Key('history-unpurchased-section')),
        findsNothing,
      );

      // Verify both copied items in UI and database are unchecked with intact
      // quantities, prices, notes, and historical product snapshots.
      final List<GroceryList> listsAfterDuplicate = (await tester.runAsync(
        listRepository.getAllLists,
      ))!;
      final GroceryList copiedList = listsAfterDuplicate.firstWhere(
        (GroceryList list) => list.title == copiedTitle,
      );
      expect(copiedList.id, isNot(createdList.id));
      expect(copiedList.status, GroceryListStatus.active);
      expect(copiedList.budget, 1500);

      final List<GroceryListItem> copiedItems = (await tester.runAsync(
        () => listRepository.getItems(listId: copiedList.id),
      ))!;
      expect(copiedItems, hasLength(2));

      final GroceryListItem copiedMilk = copiedItems.firstWhere(
        (GroceryListItem item) => item.name == 'Whole Milk',
      );
      final GroceryListItem copiedBread = copiedItems.firstWhere(
        (GroceryListItem item) => item.name == 'Sourdough Bread',
      );

      // Fresh independent UUIDs.
      expect(copiedMilk.id, isNot(milkItem.id));
      expect(copiedBread.id, isNot(breadItem.id));

      // Both items are completely unchecked in UI and editable.
      for (final GroceryListItem copiedItem in copiedItems) {
        final Checkbox checkbox = tester.widget<Checkbox>(
          find.byKey(Key('grocery-item-check-${copiedItem.id}')),
        );
        expect(checkbox.value, isFalse);
        expect(checkbox.onChanged, isNotNull);
        expect(copiedItem.isChecked, isFalse);
      }

      // Quantities, totals, notes, and catalog snapshots preserved.
      expect(copiedMilk.quantity, 3);
      expect(copiedMilk.estimatedUnitPrice, 95.50);
      expect(copiedMilk.notes, 'Cold section');
      expect(copiedMilk.productId, catalogMilk.id);
      expect(copiedMilk.productNameSnapshot, 'Whole Milk');
      expect(copiedMilk.productBrandSnapshot, 'Meadow');
      expect(copiedMilk.unitSnapshot, 'l');

      expect(copiedBread.quantity, 2);
      expect(copiedBread.estimatedUnitPrice, 120);
      expect(copiedBread.productId, isNull);

      expect(
        find.descendant(
          of: find.byKey(Key('grocery-item-quantity-${copiedMilk.id}')),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(Key('grocery-item-quantity-${copiedBread.id}')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(find.text('₱526.50'), findsOneWidget);

      // Original completed list remains untouched.
      final GroceryList? originalStillCompleted = await tester
          .runAsync<GroceryList?>(() => listRepository.getList(createdList.id));
      expect(originalStillCompleted?.status, GroceryListStatus.completed);
      final List<GroceryListItem> originalItems = (await tester.runAsync(
        () => listRepository.getItems(listId: createdList.id),
      ))!;
      expect(
        originalItems
            .firstWhere((GroceryListItem i) => i.id == milkItem.id)
            .isChecked,
        isTrue,
      );
      expect(
        originalItems
            .firstWhere((GroceryListItem i) => i.id == breadItem.id)
            .isChecked,
        isFalse,
      );

      // Unmount the app and advance FakeAsync past zero-duration timers so
      // Drift's StreamQueryStore cleanup timers fire cleanly before closing.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
      await tester.runAsync(database.close);
      databaseClosed = true;
    },
  );
}
