import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/core/database/app_database.dart';
import 'package:grocery_scan/features/grocery_lists/data/drift_grocery_list_repository.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_category.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item_input.dart';
import 'package:grocery_scan/features/grocery_lists/presentation/grocery_list_detail_screen.dart';
import 'package:grocery_scan/features/grocery_lists/state/grocery_list_controller.dart';
import 'package:grocery_scan/features/products/data/drift_product_repository.dart';
import 'package:grocery_scan/features/products/domain/product.dart';
import 'package:grocery_scan/features/products/domain/product_category.dart';
import 'package:grocery_scan/features/products/domain/product_input.dart';
import 'package:grocery_scan/features/products/domain/product_unit.dart';
import 'package:grocery_scan/features/products/state/product_controller.dart';

Future<void> _waitFor(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 3),
}) async {
  final DateTime deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out waiting for controller streams to hydrate.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  final DateTime baseNow = DateTime.utc(2026, 11, 21, 9);

  group('Milestone 6A CRUD, check-off, and integer centavo totals', () {
    test('supports list and item CRUD, check-off, exact centavo totals, and cascade delete', () async {
      DateTime now = baseNow;
      final GroceryListController controller = GroceryListController(
        initialLists: const <GroceryList>[],
        now: () => now,
      );
      addTearDown(controller.dispose);

      final GroceryList created = await controller.addList(
        title: '  Weekly market  ',
        category: GroceryCategory.weekly,
        budget: 1000,
      );
      expect(created.title, 'Weekly market');
      expect(created.status, GroceryListStatus.active);
      expect(created.itemCount, 0);
      expect(created.estimatedTotal, 0);

      final GroceryListItem first = await controller.addItem(
        GroceryListItemInput(
          groceryListId: created.id,
          name: 'Garlic',
          quantity: 1,
          unit: ProductUnit.piece,
          estimatedUnitPrice: 0.10,
        ),
      );
      final GroceryListItem second = await controller.addItem(
        GroceryListItemInput(
          groceryListId: created.id,
          name: 'Onion',
          quantity: 1,
          unit: ProductUnit.piece,
          estimatedUnitPrice: 0.20,
        ),
      );

      // Summed in integer centavos (10 + 20 = 30 -> 0.3), avoiding 0.30000000000000004.
      expect(controller.lists.single.itemCount, 2);
      expect(controller.lists.single.estimatedTotal, 0.3);

      final GroceryListItem? checked = await controller.setItemChecked(
        first.id,
        checked: true,
      );
      expect(checked?.isChecked, isTrue);
      final GroceryListItem? unchecked = await controller.setItemChecked(
        first.id,
        checked: false,
      );
      expect(unchecked?.isChecked, isFalse);

      final GroceryListItem? incremented = await controller.adjustItemQuantity(
        second.id,
        by: 2,
      );
      expect(incremented?.quantity, 3);
      expect(controller.lists.single.estimatedTotal, 0.7);

      final GroceryListItem? clamped = await controller.adjustItemQuantity(
        first.id,
        by: -5,
      );
      expect(clamped?.quantity, 1);

      final GroceryListItem? edited = await controller.updateItem(
        first.id,
        GroceryListItemInput.fromItem(
          first,
          name: 'Red garlic',
          quantity: 2,
          estimatedUnitPrice: 0.15,
          notes: 'Fresh',
        ),
      );
      expect(edited?.name, 'Red garlic');
      expect(edited?.quantity, 2);
      expect(edited?.notes, 'Fresh');
      expect(controller.lists.single.estimatedTotal, 0.9);

      expect(await controller.deleteItem(second.id), isTrue);
      expect(controller.itemsForList(created.id), hasLength(1));
      expect(controller.lists.single.estimatedTotal, 0.3);

      now = now.add(const Duration(minutes: 15));
      final GroceryList? renamed = await controller.updateList(
        created.id,
        title: 'Weekend market',
        category: GroceryCategory.family,
        budget: 1200,
      );
      expect(renamed?.title, 'Weekend market');
      expect(renamed?.budget, 1200);

      expect(await controller.deleteList(created.id), isTrue);
      expect(controller.lists, isEmpty);
      expect(controller.itemsForList(created.id), isEmpty);
      expect(controller.allItems, isEmpty);
    });
  });

  group('Milestone 6A list duplication deep-copy isolation', () {
    test('mutations and deletions on duplicate or original never leak across lists', () async {
      final AppDatabase database = AppDatabase(NativeDatabase.memory());
      addTearDown(() => database.close());
      final DriftGroceryListRepository repository = DriftGroceryListRepository(
        database,
        now: () => baseNow,
      );
      final DriftProductRepository productRepository = DriftProductRepository(
        database,
        now: () => baseNow,
      );
      await repository.getAllLists();

      final ProductCategory dairy = (await productRepository.getCategories())
          .firstWhere((ProductCategory c) => c.name == 'Dairy & Eggs');
      final Product milk = await productRepository.createProduct(
        ProductInput(
          name: 'Whole Milk',
          categoryId: dairy.id,
          unit: ProductUnit.liter,
          brand: 'Meadow',
        ),
      );

      final GroceryList source = await repository.createList(
        title: 'Monthly stock-up',
        category: GroceryCategory.monthly,
        budget: 2500.50,
      );
      final GroceryListItem purchasedItem = await repository.createItem(
        GroceryListItemInput.fromProduct(
          milk,
          groceryListId: source.id,
          quantity: 2,
          estimatedUnitPrice: 95.25,
          notes: 'Low fat if available',
        ),
      );
      await repository.setItemChecked(purchasedItem.id, checked: true);
      final GroceryListItem unpurchasedCustom = await repository.createItem(
        GroceryListItemInput(
          groceryListId: source.id,
          name: 'Brown sugar',
          quantity: 1.5,
          unit: ProductUnit.kilogram,
          estimatedUnitPrice: 64.00,
          notes: 'Washed',
        ),
      );

      final DateTime completedAt = baseNow.add(const Duration(hours: 1));
      await repository.completeList(source.id, completedAt: completedAt);

      final GroceryList copy = await repository.duplicateList(source.id);
      expect(copy.id, isNot(source.id));
      expect(copy.title, 'Monthly stock-up (Copy)');
      expect(copy.status, GroceryListStatus.active);
      expect(copy.completedAt, isNull);
      expect(copy.budget, 2500.50);
      expect(copy.category?.id, GroceryCategory.monthly.id);

      final List<GroceryListItem> copiedItems = await repository.getItems(
        listId: copy.id,
      );
      expect(copiedItems, hasLength(2));
      expect(
        copiedItems.every((GroceryListItem item) => !item.isChecked),
        isTrue,
      );
      expect(copiedItems[0].id, isNot(purchasedItem.id));
      expect(copiedItems[0].productId, milk.id);
      expect(copiedItems[0].productNameSnapshot, 'Whole Milk');
      expect(copiedItems[0].productBrandSnapshot, 'Meadow');
      expect(copiedItems[0].unitSnapshot, 'l');
      expect(copiedItems[0].quantity, 2);
      expect(copiedItems[0].estimatedUnitPrice, 95.25);
      expect(copiedItems[0].notes, 'Low fat if available');
      expect(copiedItems[1].id, isNot(unpurchasedCustom.id));
      expect(copiedItems[1].productId, isNull);
      expect(copiedItems[1].name, 'Brown sugar');
      expect(copiedItems[1].quantity, 1.5);
      expect(copiedItems[1].estimatedUnitPrice, 64.00);

      // Mutate the duplicate extensively: metadata, edit, check, add, delete.
      await repository.updateList(
        copy.id,
        title: 'Next month stock-up',
        category: GroceryCategory.personal,
        budget: 3000,
      );
      await repository.updateItem(
        copiedItems[0].id,
        GroceryListItemInput.fromItem(
          copiedItems[0],
          name: 'Oat Milk',
          quantity: 5,
          estimatedUnitPrice: 120,
          notes: 'Changed note',
        ),
      );
      await repository.setItemChecked(copiedItems[0].id, checked: true);
      await repository.deleteItem(copiedItems[1].id);
      await repository.createItem(
        GroceryListItemInput(
          groceryListId: copy.id,
          name: 'Extra coffee',
          quantity: 1,
          unit: ProductUnit.pack,
          estimatedUnitPrice: 180,
        ),
      );

      // Verify original completed list and its items are completely unaffected.
      final GroceryList? originalAfterEdits = await repository.getList(
        source.id,
      );
      expect(originalAfterEdits?.title, 'Monthly stock-up');
      expect(originalAfterEdits?.status, GroceryListStatus.completed);
      expect(originalAfterEdits?.completedAt, completedAt.toLocal());
      expect(originalAfterEdits?.budget, 2500.50);
      expect(originalAfterEdits?.category?.id, GroceryCategory.monthly.id);

      final List<GroceryListItem> originalItems = await repository.getItems(
        listId: source.id,
      );
      expect(originalItems, hasLength(2));
      expect(originalItems[0].id, purchasedItem.id);
      expect(originalItems[0].name, 'Whole Milk');
      expect(originalItems[0].quantity, 2);
      expect(originalItems[0].estimatedUnitPrice, 95.25);
      expect(originalItems[0].notes, 'Low fat if available');
      expect(originalItems[0].isChecked, isTrue);
      expect(originalItems[1].id, unpurchasedCustom.id);
      expect(originalItems[1].name, 'Brown sugar');
      expect(originalItems[1].isChecked, isFalse);

      // Deleting the duplicate leaves the original intact.
      expect(await repository.deleteList(copy.id), isTrue);
      expect(await repository.getList(source.id), isNotNull);
      expect(await repository.getItems(listId: source.id), hasLength(2));

      // Create a second duplicate, then delete the original; second duplicate survives.
      final GroceryList survivingCopy = await repository.duplicateList(
        source.id,
      );
      expect(await repository.deleteList(source.id), isTrue);
      expect(await repository.getList(survivingCopy.id), isNotNull);
      final List<GroceryListItem> survivingItems = await repository.getItems(
        listId: survivingCopy.id,
      );
      expect(survivingItems, hasLength(2));
      expect(survivingItems[0].name, 'Whole Milk');
      expect(survivingItems[1].name, 'Brown sugar');
    });
  });

  group('Milestone 6A shopping history ordering and grouping', () {
    test('orders completedLists newest-first with updatedAt fallback, title tie-break, and status filtering', () async {
      final GroceryListController controller = GroceryListController(
        initialLists: <GroceryList>[
          GroceryList(
            id: 'active',
            title: 'Active trip',
            status: GroceryListStatus.active,
            completedAt: DateTime(2026, 11, 25),
            updatedAt: DateTime(2026, 11, 25),
          ),
          GroceryList(
            id: 'archived',
            title: 'Archived trip',
            status: GroceryListStatus.archived,
            completedAt: DateTime(2026, 11, 24),
            updatedAt: DateTime(2026, 11, 24),
          ),
          GroceryList(
            id: 'tie-b',
            title: 'Beta market',
            status: GroceryListStatus.completed,
            completedAt: DateTime(2026, 11, 20, 12),
            updatedAt: DateTime(2026, 11, 20, 12),
          ),
          GroceryList(
            id: 'tie-a',
            title: 'Alpha market',
            status: GroceryListStatus.completed,
            completedAt: DateTime(2026, 11, 20, 12),
            updatedAt: DateTime(2026, 11, 20, 12),
          ),
          GroceryList(
            id: 'legacy-null-completedAt',
            title: 'Legacy migrated trip',
            status: GroceryListStatus.completed,
            completedAt: null,
            updatedAt: DateTime(2026, 11, 21, 8),
          ),
          GroceryList(
            id: 'newest',
            title: 'Newest trip',
            status: GroceryListStatus.completed,
            completedAt: DateTime(2026, 11, 22, 18),
            updatedAt: DateTime(2026, 11, 22, 18),
          ),
        ],
        now: () => baseNow,
      );
      addTearDown(controller.dispose);

      expect(
        controller.completedLists.map((GroceryList list) => list.id),
        <String>['newest', 'legacy-null-completedAt', 'tie-a', 'tie-b'],
      );

      // Moving a completed list to archived or active removes it from history.
      await controller.setStatus('newest', GroceryListStatus.archived);
      await controller.setStatus('tie-a', GroceryListStatus.active);
      expect(
        controller.completedLists.map((GroceryList list) => list.id),
        <String>['legacy-null-completedAt', 'tie-b'],
      );
    });

    testWidgets(
      'shows empty-group messages when completed items are all purchased or all unpurchased',
      (WidgetTester tester) async {
        final GroceryListItem itemOne = GroceryListItem(
          id: 'i-1',
          groceryListId: 'done-list',
          name: 'Eggs',
          quantity: 1,
          unit: 'dozen',
          estimatedUnitPrice: 110,
          isChecked: true,
          sortOrder: 1,
          createdAt: baseNow,
          updatedAt: baseNow,
        );
        final GroceryListItem itemTwo = GroceryListItem(
          id: 'i-2',
          groceryListId: 'done-list',
          name: 'Butter',
          quantity: 1,
          unit: 'pack',
          estimatedUnitPrice: 85,
          isChecked: true,
          sortOrder: 2,
          createdAt: baseNow,
          updatedAt: baseNow,
        );

        final GroceryListController allPurchasedController =
            GroceryListController(
              initialLists: <GroceryList>[
                GroceryList(
                  id: 'done-list',
                  title: 'All bought',
                  status: GroceryListStatus.completed,
                  completedAt: baseNow,
                  updatedAt: baseNow,
                ),
              ],
              initialItems: <GroceryListItem>[itemOne, itemTwo],
              now: () => baseNow,
            );
        final ProductController productController = ProductController(
          now: () => baseNow,
        );
        addTearDown(() {
          allPurchasedController.dispose();
          productController.dispose();
        });

        await tester.pumpWidget(
          MaterialApp(
            home: GroceryListDetailScreen(
              listId: 'done-list',
              controller: allPurchasedController,
              productController: productController,
              enableScannerCamera: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Purchased (2)'), findsOneWidget);
        expect(find.text('Unpurchased (0)'), findsOneWidget);
        expect(find.text('No unpurchased items.'), findsOneWidget);
        expect(find.text('No purchased items.'), findsNothing);
        expect(find.byKey(const Key('grocery-add-item-button')), findsNothing);
        expect(
          tester
              .widget<Checkbox>(find.byKey(const Key('grocery-item-check-i-1')))
              .onChanged,
          isNull,
        );

        final GroceryListController allUnpurchasedController =
            GroceryListController(
              initialLists: <GroceryList>[
                GroceryList(
                  id: 'none-bought',
                  title: 'Nothing bought',
                  status: GroceryListStatus.completed,
                  completedAt: baseNow,
                  updatedAt: baseNow,
                ),
              ],
              initialItems: <GroceryListItem>[
                GroceryListItem(
                  id: 'u-1',
                  groceryListId: 'none-bought',
                  name: 'Sugar',
                  quantity: 1,
                  unit: 'kg',
                  isChecked: false,
                  sortOrder: 1,
                  createdAt: baseNow,
                  updatedAt: baseNow,
                ),
              ],
              now: () => baseNow,
            );
        addTearDown(allUnpurchasedController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: GroceryListDetailScreen(
              key: const ValueKey<String>('none-bought'),
              listId: 'none-bought',
              controller: allUnpurchasedController,
              productController: productController,
              enableScannerCamera: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Purchased (0)'), findsOneWidget);
        expect(find.text('No purchased items.'), findsOneWidget);
        expect(find.text('Unpurchased (1)'), findsOneWidget);
        expect(find.text('No unpurchased items.'), findsNothing);
      },
    );

    testWidgets('archived list detail is read-only without history grouping', (
      WidgetTester tester,
    ) async {
      final GroceryListController controller = GroceryListController(
        initialLists: <GroceryList>[
          GroceryList(
            id: 'arch-list',
            title: 'Archived shop',
            status: GroceryListStatus.archived,
            updatedAt: baseNow,
          ),
        ],
        initialItems: <GroceryListItem>[
          GroceryListItem(
            id: 'a-1',
            groceryListId: 'arch-list',
            name: 'Coffee',
            quantity: 1,
            unit: 'pack',
            isChecked: false,
            sortOrder: 1,
            createdAt: baseNow,
            updatedAt: baseNow,
          ),
        ],
        now: () => baseNow,
      );
      final ProductController productController = ProductController(
        now: () => baseNow,
      );
      addTearDown(() {
        controller.dispose();
        productController.dispose();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: GroceryListDetailScreen(
            listId: 'arch-list',
            controller: controller,
            productController: productController,
            enableScannerCamera: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Purchased (0)'), findsNothing);
      expect(find.text('Unpurchased (1)'), findsNothing);
      expect(find.byKey(const Key('grocery-add-item-button')), findsNothing);
      expect(find.byKey(const Key('grocery-edit-items-button')), findsNothing);
      expect(
        find.byKey(const Key('duplicate-list-button-detail')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Checkbox>(find.byKey(const Key('grocery-item-check-a-1')))
            .onChanged,
        isNull,
      );
    });
  });

  group('Milestone 6A persistence across app restarts', () {
    test('reloads completed lists, history order, snapshots, and isolated duplicates after database reopen', () async {
      final Directory directory = await Directory.systemTemp.createTemp(
        'grocery_mate_m6a_restart_',
      );
      final String dbPath =
          '${directory.path}${Platform.pathSeparator}grocery_mate.sqlite';
      addTearDown(() {
        if (directory.existsSync()) {
          directory.deleteSync(recursive: true);
        }
      });

      final DateTime olderFinishedAt = DateTime.utc(2026, 11, 20, 14);
      final DateTime newerFinishedAt = DateTime.utc(2026, 11, 21, 16);

      late String olderCompletedId;
      late String newerCompletedId;
      late String archivedListId;
      late String duplicatedListId;
      late String purchasedItemId;
      late String unpurchasedItemId;
      late String catalogProductId;

      // Session 1: exercise CRUD, check-off, completion, duplication, and catalog mutation.
      {
        final AppDatabase db1 = AppDatabase(NativeDatabase(File(dbPath)));
        final DriftGroceryListRepository repo1 = DriftGroceryListRepository(
          db1,
          now: () => baseNow,
        );
        final DriftProductRepository productRepo1 = DriftProductRepository(
          db1,
          now: () => baseNow,
        );
        final GroceryListController controller1 = GroceryListController(
          repository: repo1,
          productRepository: productRepo1,
          now: () => baseNow,
        );

        await _waitFor(() => controller1.lists.length == 5);

        final ProductCategory produce = (await productRepo1.getCategories())
            .firstWhere((ProductCategory c) => c.name == 'Produce');
        final Product apples = await productRepo1.createProduct(
          ProductInput(
            name: 'Fuji Apples',
            categoryId: produce.id,
            unit: ProductUnit.kilogram,
            brand: 'Highland',
          ),
        );
        catalogProductId = apples.id;

        final GroceryList older = await controller1.addList(
          title: 'Midweek top-up',
          category: GroceryCategory.weekly,
          budget: 500,
        );
        olderCompletedId = older.id;
        await controller1.addItem(
          GroceryListItemInput(
            groceryListId: older.id,
            name: 'Bread',
            quantity: 1,
            unit: ProductUnit.pack,
            estimatedUnitPrice: 65,
            isChecked: true,
          ),
        );
        await controller1.completeList(older.id, completedAt: olderFinishedAt);

        final GroceryList newer = await controller1.addList(
          title: 'Saturday run',
          category: GroceryCategory.family,
          budget: 2000,
        );
        newerCompletedId = newer.id;
        final GroceryListItem purchased = await controller1.addItem(
          GroceryListItemInput.fromProduct(
            apples,
            groceryListId: newer.id,
            quantity: 2,
            estimatedUnitPrice: 75.50,
            notes: 'Crisp',
          ),
        );
        purchasedItemId = purchased.id;
        await controller1.setItemChecked(purchased.id, checked: true);
        final GroceryListItem unpurchased = await controller1.addItem(
          GroceryListItemInput(
            groceryListId: newer.id,
            name: 'Dish soap',
            quantity: 1,
            unit: ProductUnit.bottle,
            estimatedUnitPrice: 0.10,
          ),
        );
        unpurchasedItemId = unpurchased.id;
        await controller1.addItem(
          GroceryListItemInput(
            groceryListId: newer.id,
            name: 'Sponge',
            quantity: 1,
            unit: ProductUnit.piece,
            estimatedUnitPrice: 0.20,
          ),
        );
        await controller1.completeList(newer.id, completedAt: newerFinishedAt);

        final GroceryList archived = await controller1.addList(
          title: 'Old archived list',
        );
        archivedListId = archived.id;
        await controller1.setStatus(archived.id, GroceryListStatus.archived);

        final GroceryList? duplicated = await controller1.duplicateList(
          newer.id,
        );
        expect(duplicated, isNotNull);
        duplicatedListId = duplicated!.id;

        final List<GroceryListItem> copyItems = await repo1.getItems(
          listId: duplicatedListId,
        );
        await controller1.updateItem(
          copyItems.first.id,
          GroceryListItemInput.fromItem(
            copyItems.first,
            name: 'Green Apples',
            quantity: 4,
            estimatedUnitPrice: 80,
          ),
        );
        await controller1.setItemChecked(copyItems.first.id, checked: true);
        await controller1.addItem(
          GroceryListItemInput(
            groceryListId: duplicatedListId,
            name: 'Cooking oil',
            quantity: 1,
            unit: ProductUnit.liter,
            estimatedUnitPrice: 145,
          ),
        );

        // Edit the catalog product to confirm historical snapshots stay immutable across restart.
        await productRepo1.updateProduct(
          apples.id,
          ProductInput(
            name: 'Renamed Apples',
            categoryId: produce.id,
            unit: ProductUnit.box,
            brand: 'Other Farm',
          ),
        );

        controller1.dispose();
        await db1.close();
      }

      // Session 2: reopen the same SQLite file with fresh repositories and controller.
      final AppDatabase db2 = AppDatabase(NativeDatabase(File(dbPath)));
      addTearDown(() => db2.close());
      final DriftGroceryListRepository repo2 = DriftGroceryListRepository(
        db2,
        now: () => baseNow,
      );
      final DriftProductRepository productRepo2 = DriftProductRepository(
        db2,
        now: () => baseNow,
      );
      final GroceryListController controller2 = GroceryListController(
        repository: repo2,
        productRepository: productRepo2,
        now: () => baseNow,
      );
      addTearDown(controller2.dispose);

      // 5 seeded + 4 user lists (older, newer, archived, duplicated) = 9 total.
      await _waitFor(
        () =>
            controller2.lists.length == 9 &&
            controller2.itemsForList(newerCompletedId).length == 3 &&
            controller2.itemsForList(duplicatedListId).length == 4,
      );

      expect(controller2.availableCategories, hasLength(6));

      // Shopping History includes only Completed lists (newer, older, and 1 seeded completed list)
      // in newest-first order and excludes Active, Duplicated Active, and Archived lists.
      final List<String> historyIds = controller2.completedLists
          .map((GroceryList list) => list.id)
          .toList();
      expect(historyIds, hasLength(3));
      expect(historyIds[0], newerCompletedId);
      expect(historyIds[1], olderCompletedId);
      expect(historyIds, isNot(contains(archivedListId)));
      expect(historyIds, isNot(contains(duplicatedListId)));

      final GroceryList reloadedCompleted = controller2.lists.firstWhere(
        (GroceryList list) => list.id == newerCompletedId,
      );
      expect(reloadedCompleted.status, GroceryListStatus.completed);
      expect(reloadedCompleted.completedAt, newerFinishedAt.toLocal());
      expect(reloadedCompleted.itemCount, 3);
      // 2 * 75.50 (15100c) + 0.10 (10c) + 0.20 (20c) = 15130c -> 151.3
      expect(reloadedCompleted.estimatedTotal, 151.3);

      final List<GroceryListItem> reloadedCompletedItems = controller2
          .itemsForList(newerCompletedId);
      final GroceryListItem reloadedPurchased = reloadedCompletedItems
          .firstWhere((GroceryListItem item) => item.id == purchasedItemId);
      final GroceryListItem reloadedUnpurchased = reloadedCompletedItems
          .firstWhere((GroceryListItem item) => item.id == unpurchasedItemId);

      expect(reloadedPurchased.isChecked, isTrue);
      expect(reloadedPurchased.quantity, 2);
      expect(reloadedPurchased.productId, catalogProductId);
      expect(reloadedPurchased.name, 'Fuji Apples');
      expect(reloadedPurchased.productNameSnapshot, 'Fuji Apples');
      expect(reloadedPurchased.productBrandSnapshot, 'Highland');
      expect(reloadedPurchased.unitSnapshot, 'kg');
      expect(reloadedUnpurchased.isChecked, isFalse);

      // Catalog product itself still persisted its edit.
      final Product? reloadedProduct = await productRepo2.getProduct(
        catalogProductId,
      );
      expect(reloadedProduct?.name, 'Renamed Apples');
      expect(reloadedProduct?.brand, 'Other Farm');

      // Duplicated list reloaded as independent Active list with its own edits intact.
      final GroceryList reloadedDuplicate = controller2.lists.firstWhere(
        (GroceryList list) => list.id == duplicatedListId,
      );
      expect(reloadedDuplicate.status, GroceryListStatus.active);
      expect(reloadedDuplicate.completedAt, isNull);
      expect(reloadedDuplicate.itemCount, 4);

      final List<GroceryListItem> reloadedDuplicateItems = controller2
          .itemsForList(duplicatedListId);
      expect(reloadedDuplicateItems.first.name, 'Green Apples');
      expect(reloadedDuplicateItems.first.quantity, 4);
      expect(reloadedDuplicateItems.first.isChecked, isTrue);
      expect(
        reloadedDuplicateItems.map((GroceryListItem item) => item.name),
        contains('Cooking oil'),
      );

      // Completed list remains strictly read-only after restart.
      await expectLater(
        controller2.setItemChecked(purchasedItemId, checked: false),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        controller2.adjustItemQuantity(purchasedItemId, by: 1),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        controller2.deleteItem(unpurchasedItemId),
        throwsA(isA<StateError>()),
      );
    });
  });
}
