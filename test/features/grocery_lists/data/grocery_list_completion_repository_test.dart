import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/core/database/app_database.dart';
import 'package:grocery_scan/features/grocery_lists/data/drift_grocery_list_repository.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_category.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item_input.dart';
import 'package:grocery_scan/features/products/domain/product_unit.dart';

Future<({AppDatabase database, DriftGroceryListRepository repository})>
openHarness({DateTime Function()? now}) async {
  final AppDatabase database = AppDatabase(NativeDatabase.memory());
  addTearDown(() => database.close());
  final DriftGroceryListRepository repository = DriftGroceryListRepository(
    database,
    now: now,
  );
  await repository.getAllLists();
  return (database: database, repository: repository);
}

Future<String> insertProduct(AppDatabase database) async {
  final String categoryId =
      (await database.select(database.productCategories).get()).first.id;
  const String productId = 'completion-product';
  await database
      .into(database.products)
      .insert(
        ProductsCompanion.insert(
          id: productId,
          name: 'Shelf milk',
          categoryId: categoryId,
          unit: 'bottle',
          brand: const Value('Fresh Co'),
          createdAt: DateTime.utc(2026, 11, 20),
          updatedAt: DateTime.utc(2026, 11, 20),
        ),
      );
  return productId;
}

void main() {
  final DateTime fixedNow = DateTime.utc(2026, 11, 21, 9);
  final DateTime finishedAt = fixedNow.add(const Duration(hours: 2));

  group('completing a grocery list', () {
    test(
      'keeps every item and timestamp while changing only the list',
      () async {
        final ({AppDatabase database, DriftGroceryListRepository repository})
        harness = await openHarness(now: () => fixedNow);
        final String productId = await insertProduct(harness.database);
        final GroceryList list = await harness.repository.createList(
          title: 'Weekly groceries',
          category: GroceryCategory.weekly,
          budget: 1500,
        );

        final purchased = await harness.repository.createItem(
          GroceryListItemInput(
            groceryListId: list.id,
            name: 'Milk',
            quantity: 2,
            unit: ProductUnit.bottle,
            estimatedUnitPrice: 75.5,
            notes: 'cold',
            isChecked: true,
            productId: productId,
            productNameSnapshot: 'Shelf milk',
            productBrandSnapshot: 'Fresh Co',
            unitSnapshot: 'bottle',
          ),
        );
        final unpurchased = await harness.repository.createItem(
          GroceryListItemInput(
            groceryListId: list.id,
            name: 'Bread',
            quantity: 1,
            unit: ProductUnit.pack,
            estimatedUnitPrice: 45,
            notes: 'whole wheat',
          ),
        );

        final GroceryList? finished = await harness.repository.completeList(
          list.id,
          completedAt: finishedAt,
        );

        expect(finished?.status, GroceryListStatus.completed);
        expect(finished?.completedAt, finishedAt.toLocal());
        expect(finished?.updatedAt, finishedAt.toLocal());

        final List<GroceryListItem> items = await harness.repository.getItems(
          listId: list.id,
        );
        expect(items, hasLength(2));
        final GroceryListItem purchasedAfter = items.firstWhere(
          (GroceryListItem item) => item.id == purchased.id,
        );
        final GroceryListItem unpurchasedAfter = items.firstWhere(
          (GroceryListItem item) => item.id == unpurchased.id,
        );
        expect(purchasedAfter.isChecked, isTrue);
        expect(purchasedAfter.productId, productId);
        expect(purchasedAfter.productNameSnapshot, 'Shelf milk');
        expect(unpurchasedAfter.isChecked, isFalse);
        expect(unpurchasedAfter.name, 'Bread');
        expect(unpurchasedAfter.quantity, 1);
        expect(unpurchasedAfter.notes, 'whole wheat');

        final GroceryList? secondFinish = await harness.repository.completeList(
          list.id,
          completedAt: fixedNow,
        );
        expect(secondFinish?.completedAt, finishedAt.toLocal());
      },
    );

    test('rejects item writes after the list is completed', () async {
      final ({AppDatabase database, DriftGroceryListRepository repository})
      harness = await openHarness(now: () => fixedNow);
      final GroceryList list = await harness.repository.createList(
        title: 'Read-only history',
      );
      final item = await harness.repository.createItem(
        GroceryListItemInput(
          groceryListId: list.id,
          name: 'Rice',
          quantity: 1,
          unit: ProductUnit.kilogram,
        ),
      );
      await harness.repository.completeList(list.id, completedAt: finishedAt);

      await expectLater(
        harness.repository.setItemChecked(item.id, checked: false),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        harness.repository.deleteItem(item.id),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        harness.repository.createItem(
          GroceryListItemInput(
            groceryListId: list.id,
            name: 'Should not appear',
            quantity: 1,
            unit: ProductUnit.piece,
          ),
        ),
        throwsA(isA<StateError>()),
      );

      final List<GroceryListItem> items = await harness.repository.getItems(
        listId: list.id,
      );
      expect(items, hasLength(1));
      expect(items.single.id, item.id);
      expect(items.single.name, 'Rice');
      expect(items.single.isChecked, isFalse);
    });
  });

  group('duplicating a grocery list', () {
    test(
      'creates an independent active copy with all item fields preserved',
      () async {
        final ({AppDatabase database, DriftGroceryListRepository repository})
        harness = await openHarness(now: () => fixedNow);
        final String productId = await insertProduct(harness.database);
        final GroceryList source = await harness.repository.createList(
          title: 'Weekly groceries',
          category: GroceryCategory.weekly,
          budget: 1500,
        );
        final sourceItem = await harness.repository.createItem(
          GroceryListItemInput(
            groceryListId: source.id,
            name: 'Milk',
            quantity: 2,
            unit: ProductUnit.bottle,
            estimatedUnitPrice: 75.5,
            notes: 'cold',
            isChecked: true,
            productId: productId,
            productNameSnapshot: 'Shelf milk',
            productBrandSnapshot: 'Fresh Co',
            unitSnapshot: 'bottle',
          ),
        );
        await harness.repository.completeList(
          source.id,
          completedAt: finishedAt,
        );

        final GroceryList copy = await harness.repository.duplicateList(
          source.id,
        );

        expect(copy.id, isNot(source.id));
        expect(copy.title, 'Weekly groceries (Copy)');
        expect(copy.status, GroceryListStatus.active);
        expect(copy.completedAt, isNull);
        expect(copy.budget, 1500);
        expect(copy.category?.id, GroceryCategory.weekly.id);

        final List<GroceryListItem> copiedItems = await harness.repository
            .getItems(listId: copy.id);
        expect(copiedItems, hasLength(1));
        final GroceryListItem copied = copiedItems.single;
        expect(copied.id, isNot(sourceItem.id));
        expect(copied.groceryListId, copy.id);
        expect(copied.name, 'Milk');
        expect(copied.quantity, 2);
        expect(copied.unit, 'bottle');
        expect(copied.estimatedUnitPrice, 75.5);
        expect(copied.notes, 'cold');
        expect(copied.sortOrder, sourceItem.sortOrder);
        expect(copied.productId, productId);
        expect(copied.productNameSnapshot, 'Shelf milk');
        expect(copied.productBrandSnapshot, 'Fresh Co');
        expect(copied.unitSnapshot, 'bottle');
        expect(copied.isChecked, isFalse);

        final List<GroceryListItem> originalItems = await harness.repository
            .getItems(listId: source.id);
        expect(originalItems.single.id, sourceItem.id);
        expect(originalItems.single.isChecked, isTrue);

        await harness.repository.setItemChecked(copied.id, checked: true);
        final List<GroceryListItem> originalAfterEdit = await harness.repository
            .getItems(listId: source.id);
        expect(originalAfterEdit.single.id, sourceItem.id);
        expect(originalAfterEdit.single.isChecked, isTrue);
      },
    );

    test(
      'keeps snapshots stable when the catalog product is deleted',
      () async {
        final ({AppDatabase database, DriftGroceryListRepository repository})
        harness = await openHarness(now: () => fixedNow);
        final String productId = await insertProduct(harness.database);
        final GroceryList source = await harness.repository.createList(
          title: 'Snapshot source',
        );
        await harness.repository.createItem(
          GroceryListItemInput(
            groceryListId: source.id,
            name: 'Milk',
            quantity: 1,
            unit: ProductUnit.bottle,
            productId: productId,
            productNameSnapshot: 'Shelf milk',
            productBrandSnapshot: 'Fresh Co',
            unitSnapshot: 'bottle',
          ),
        );
        final GroceryList copy = await harness.repository.duplicateList(
          source.id,
        );

        await (harness.database.delete(
          harness.database.products,
        )..where((table) => table.id.equals(productId))).go();

        final GroceryListItem copied = (await harness.repository.getItems(
          listId: copy.id,
        )).single;
        expect(copied.productId, isNull);
        expect(copied.name, 'Milk');
        expect(copied.productNameSnapshot, 'Shelf milk');
        expect(copied.productBrandSnapshot, 'Fresh Co');
        expect(copied.unitSnapshot, 'bottle');
      },
    );

    test('duplicates Active and Archived lists into independent unchecked Active lists', () async {
      final ({AppDatabase database, DriftGroceryListRepository repository})
      harness = await openHarness(now: () => fixedNow);

      for (final GroceryListStatus status in <GroceryListStatus>[
        GroceryListStatus.active,
        GroceryListStatus.archived,
      ]) {
        final GroceryList source = await harness.repository.createList(
          title: 'Source ${status.label}',
          category: GroceryCategory.personal,
          budget: 450,
        );
        await harness.repository.createItem(
          GroceryListItemInput(
            groceryListId: source.id,
            name: 'Coffee',
            quantity: 1,
            unit: ProductUnit.pack,
            estimatedUnitPrice: 180,
            isChecked: true,
          ),
        );
        if (status != GroceryListStatus.active) {
          await harness.repository.setStatus(source.id, status);
        }

        final GroceryList copy = await harness.repository.duplicateList(
          source.id,
        );
        expect(copy.id, isNot(source.id));
        expect(copy.status, GroceryListStatus.active);
        expect(copy.title, 'Source ${status.label} (Copy)');
        expect(copy.budget, 450);

        final List<GroceryListItem> copiedItems = await harness.repository
            .getItems(listId: copy.id);
        expect(copiedItems, hasLength(1));
        expect(copiedItems.single.isChecked, isFalse);
        expect(copiedItems.single.name, 'Coffee');
      }
    });

    test('duplicates Active and Archived lists into independent unchecked Active lists', () async {
      final ({AppDatabase database, DriftGroceryListRepository repository})
      harness = await openHarness(now: () => fixedNow);

      for (final GroceryListStatus status in <GroceryListStatus>[
        GroceryListStatus.active,
        GroceryListStatus.archived,
      ]) {
        final GroceryList source = await harness.repository.createList(
          title: 'Source ${status.label}',
          category: GroceryCategory.personal,
          budget: 450,
        );
        await harness.repository.createItem(
          GroceryListItemInput(
            groceryListId: source.id,
            name: 'Coffee',
            quantity: 1,
            unit: ProductUnit.pack,
            estimatedUnitPrice: 180,
            isChecked: true,
          ),
        );
        if (status != GroceryListStatus.active) {
          await harness.repository.setStatus(source.id, status);
        }

        final GroceryList copy = await harness.repository.duplicateList(
          source.id,
        );
        expect(copy.id, isNot(source.id));
        expect(copy.status, GroceryListStatus.active);
        expect(copy.title, 'Source ${status.label} (Copy)');
        expect(copy.budget, 450);

        final List<GroceryListItem> copiedItems = await harness.repository
            .getItems(listId: copy.id);
        expect(copiedItems, hasLength(1));
        expect(copiedItems.single.isChecked, isFalse);
        expect(copiedItems.single.name, 'Coffee');
      }
    });
  });
}
