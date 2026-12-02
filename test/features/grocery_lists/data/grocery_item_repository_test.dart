import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/core/database/app_database.dart';
import 'package:grocery_scan/features/grocery_lists/data/drift_grocery_list_repository.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item_input.dart';
import 'package:grocery_scan/features/products/domain/product.dart';
import 'package:grocery_scan/features/products/domain/product_unit.dart';

Future<({AppDatabase database, DriftGroceryListRepository repository})>
openItemRepository({DateTime Function()? now}) async {
  final AppDatabase database = AppDatabase(NativeDatabase.memory());
  addTearDown(() => database.close());
  final DriftGroceryListRepository repository = DriftGroceryListRepository(
    database,
    now: now,
  );
  await repository.getAllLists(); // Run first-run seeding.
  return (database: database, repository: repository);
}

Future<Product> insertProduct(
  AppDatabase database, {
  required String id,
  required String name,
  required String brand,
  required ProductUnit unit,
}) async {
  final String categoryId =
      (await database.select(database.productCategories).get()).first.id;
  final DateTime now = DateTime.utc(2026, 11, 20);
  await database
      .into(database.products)
      .insert(
        ProductsCompanion.insert(
          id: id,
          name: name,
          categoryId: categoryId,
          unit: unit.value,
          brand: Value(brand),
          createdAt: now,
          updatedAt: now,
        ),
      );
  return Product(
    id: id,
    name: name,
    categoryId: categoryId,
    categoryName: 'Produce',
    unit: unit,
    isArchived: false,
    createdAt: now,
    updatedAt: now,
    brand: brand,
  );
}

GroceryListItemInput customInput(
  String listId, {
  String name = 'Bread',
  double quantity = 1,
  ProductUnit unit = ProductUnit.piece,
  double? estimatedUnitPrice,
  String? notes,
}) => GroceryListItemInput(
  groceryListId: listId,
  name: name,
  quantity: quantity,
  unit: unit,
  estimatedUnitPrice: estimatedUnitPrice,
  notes: notes,
);

void main() {
  final DateTime fixedNow = DateTime.utc(2026, 11, 21, 9);
  final DateTime nextNow = fixedNow.add(const Duration(hours: 2));

  test('creates and rereads an item with centavos price', () async {
    final harness = await openItemRepository(now: () => fixedNow);
    final GroceryList list = await harness.repository.createList(
      title: 'Item list',
    );
    final String listId = list.id;

    final GroceryListItem created = await harness.repository.createItem(
      GroceryListItemInput(
        groceryListId: listId,
        name: '  Olive   oil  ',
        quantity: 1.25,
        unit: ProductUnit.bottle,
        estimatedUnitPrice: 8.75,
        notes: '  extra virgin  ',
      ),
    );
    final GroceryListItem? stored = await harness.repository.getItem(
      created.id,
    );

    expect(created.id, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4')));
    expect(created.groceryListId, listId);
    expect(created.name, 'Olive oil');
    expect(created.quantity, 1.25);
    expect(created.unit, 'bottle');
    expect(created.estimatedUnitPrice, 8.75);
    expect(created.estimatedTotalCentavos, 1094);
    expect(created.estimatedTotal, 10.94);
    expect(created.notes, 'extra virgin');
    expect(created.createdAt.toUtc(), fixedNow);
    expect(created.updatedAt.toUtc(), fixedNow);
    expect(created.sortOrder, 1);
    expect(stored?.name, 'Olive oil');
    expect(stored?.quantity, 1.25);
    expect(stored?.estimatedUnitPrice, 8.75);
    expect(stored?.notes, 'extra virgin');
    expect(stored?.createdAt.toUtc(), fixedNow);
  });

  test(
    'updates, toggles, and deletes an item with persisted changes',
    () async {
      DateTime now = fixedNow;
      final harness = await openItemRepository(now: () => now);
      final list = await harness.repository.createList(title: 'Lifecycle');

      final GroceryListItem created = await harness.repository.createItem(
        customInput(list.id, estimatedUnitPrice: 2.5),
      );
      now = nextNow;

      final GroceryListItem? updated = await harness.repository.updateItem(
        created.id,
        GroceryListItemInput.fromItem(
          created,
          name: ' Renamed ',
          quantity: 3,
          unit: ProductUnit.kilogram,
          estimatedUnitPrice: 4.2,
          notes: ' new note ',
        ),
      );
      expect(updated?.id, created.id);
      expect(updated?.name, 'Renamed');
      expect(updated?.quantity, 3);
      expect(updated?.unit, 'kg');
      expect(updated?.estimatedUnitPrice, 4.2);
      expect(updated?.notes, 'new note');
      expect(updated?.updatedAt.toUtc(), nextNow);
      expect((await harness.repository.getItem(created.id))?.name, 'Renamed');
      expect(
        (await harness.repository.getItem(created.id))?.estimatedUnitPrice,
        4.2,
      );

      final GroceryListItem? checked = await harness.repository.setItemChecked(
        created.id,
        checked: true,
      );
      expect(checked?.isChecked, isTrue);
      expect(checked?.updatedAt.toUtc(), nextNow);
      expect((await harness.repository.getItem(created.id))?.isChecked, isTrue);

      final GroceryListItem? unchecked = await harness.repository
          .setItemChecked(created.id, checked: false);
      expect(unchecked?.isChecked, isFalse);
      expect(
        (await harness.repository.getItem(created.id))?.isChecked,
        isFalse,
      );

      expect(await harness.repository.deleteItem(created.id), isTrue);
      expect(await harness.repository.getItem(created.id), isNull);
      expect(await harness.repository.deleteItem(created.id), isFalse);
      expect(
        await harness.repository.setItemChecked(created.id, checked: true),
        isNull,
      );
      expect(
        await harness.repository.updateItem(created.id, customInput(list.id)),
        isNull,
      );
    },
  );

  test(
    'stores catalog identity and snapshots, or null for custom items',
    () async {
      final harness = await openItemRepository(now: () => fixedNow);
      final list = await harness.repository.createList(title: 'Products');
      final Product product = await insertProduct(
        harness.database,
        id: 'milk',
        name: 'Milk',
        brand: 'Dairy Co',
        unit: ProductUnit.liter,
      );

      final GroceryListItem fromProduct = await harness.repository.createItem(
        GroceryListItemInput.fromProduct(
          product,
          groceryListId: list.id,
          quantity: 2,
          estimatedUnitPrice: 15.5,
        ),
      );
      expect(fromProduct.productId, product.id);
      expect(fromProduct.productNameSnapshot, 'Milk');
      expect(fromProduct.productBrandSnapshot, 'Dairy Co');
      expect(fromProduct.unitSnapshot, 'l');
      expect(fromProduct.unit, 'l');
      expect(fromProduct.isCustomItem, isFalse);

      final GroceryListItem reread = (await harness.repository.getItem(
        fromProduct.id,
      ))!;
      expect(reread.productId, product.id);
      expect(reread.productNameSnapshot, 'Milk');
      expect(reread.productBrandSnapshot, 'Dairy Co');
      expect(reread.unitSnapshot, 'l');

      final GroceryListItem custom = await harness.repository.createItem(
        customInput(list.id, name: 'Hot sauce'),
      );
      expect(custom.productId, isNull);
      expect(custom.productNameSnapshot, isNull);
      expect(custom.productBrandSnapshot, isNull);
      expect(custom.unitSnapshot, 'piece');
      expect(custom.isCustomItem, isTrue);
      expect((await harness.repository.getItem(custom.id))?.productId, isNull);
    },
  );

  test(
    'a catalog product update does not rewrite stored item snapshots',
    () async {
      final harness = await openItemRepository(now: () => fixedNow);
      final list = await harness.repository.createList(title: 'Snapshots');
      final Product product = await insertProduct(
        harness.database,
        id: 'coffee',
        name: 'Coffee',
        brand: 'Old Roast',
        unit: ProductUnit.pack,
      );
      final GroceryListItem item = await harness.repository.createItem(
        GroceryListItemInput.fromProduct(product, groceryListId: list.id),
      );

      await (harness.database.update(
        harness.database.products,
      )..where((table) => table.id.equals(product.id))).write(
        ProductsCompanion(
          name: const Value('New Coffee'),
          brand: const Value('New Roast'),
          unit: const Value('kg'),
          updatedAt: Value(DateTime.utc(2026, 11, 22)),
        ),
      );

      final GroceryListItem reread = (await harness.repository.getItem(
        item.id,
      ))!;
      expect(reread.productId, product.id);
      expect(reread.name, 'Coffee');
      expect(reread.unit, 'pack');
      expect(reread.productNameSnapshot, 'Coffee');
      expect(reread.productBrandSnapshot, 'Old Roast');
      expect(reread.unitSnapshot, 'pack');
    },
  );

  test('rejects invalid quantities and prices', () async {
    final harness = await openItemRepository(now: () => fixedNow);
    final list = await harness.repository.createList(title: 'Validation');

    await expectLater(
      () => harness.repository.createItem(customInput(list.id, quantity: 0)),
      throwsArgumentError,
    );
    await expectLater(
      () => harness.repository.createItem(customInput(list.id, quantity: -1.5)),
      throwsArgumentError,
    );
    await expectLater(
      () => harness.repository.createItem(
        customInput(list.id, estimatedUnitPrice: -0.01),
      ),
      throwsArgumentError,
    );

    final GroceryListItem item = await harness.repository.createItem(
      customInput(list.id),
    );
    await expectLater(
      () => harness.repository.updateItem(
        item.id,
        GroceryListItemInput.fromItem(item, quantity: 0),
      ),
      throwsArgumentError,
    );
    await expectLater(
      () => harness.repository.updateItem(
        item.id,
        GroceryListItemInput.fromItem(item, estimatedUnitPrice: -1),
      ),
      throwsArgumentError,
    );
    expect(await harness.repository.getItem(item.id), isNotNull);
  });

  test('throws for blank or unknown list ids', () async {
    final harness = await openItemRepository(now: () => fixedNow);

    await expectLater(
      () =>
          harness.repository.createItem(customInput('   ', name: 'Blank list')),
      throwsArgumentError,
    );
    await expectLater(
      () => harness.repository.createItem(
        customInput('missing-list', name: 'Unknown list'),
      ),
      throwsArgumentError,
    );
  });

  test(
    'getItems is ordered by sortOrder and can be filtered by list',
    () async {
      final harness = await openItemRepository(now: () => fixedNow);
      final list = await harness.repository.createList(title: 'Ordering');
      final otherList = await harness.repository.createList(title: 'Other');

      await harness.database.batch((Batch batch) {
        batch.insertAll(harness.database.groceryListItems, [
          GroceryListItemsCompanion.insert(
            id: 'third',
            groceryListId: list.id,
            itemName: 'Third',
            quantityMilli: 1000,
            sortOrder: const Value(3),
            createdAt: fixedNow,
            updatedAt: fixedNow,
          ),
          GroceryListItemsCompanion.insert(
            id: 'first',
            groceryListId: list.id,
            itemName: 'First',
            quantityMilli: 1000,
            sortOrder: const Value(1),
            createdAt: fixedNow,
            updatedAt: fixedNow,
          ),
          GroceryListItemsCompanion.insert(
            id: 'second',
            groceryListId: list.id,
            itemName: 'Second',
            quantityMilli: 1000,
            sortOrder: const Value(2),
            createdAt: fixedNow,
            updatedAt: fixedNow,
          ),
        ]);
      });

      final GroceryListItem autoFirst = await harness.repository.createItem(
        customInput(otherList.id, name: 'Auto first'),
      );
      final GroceryListItem autoSecond = await harness.repository.createItem(
        customInput(otherList.id, name: 'Auto second'),
      );

      expect(
        (await harness.repository.getItems(listId: list.id))
            .map((GroceryListItem item) => item.id),
        <String>['first', 'second', 'third'],
      );
      expect(
        (await harness.repository.getItems(listId: otherList.id))
            .map((GroceryListItem item) => item.id),
        <String>[autoFirst.id, autoSecond.id],
      );
      expect(
        (await harness.repository.getItems(listId: otherList.id))
            .map((GroceryListItem item) => item.sortOrder),
        <int>[1, 2],
      );
      final List<GroceryListItem> all = await harness.repository.getItems();
      expect(all, hasLength(5));
      expect(
        all.map((GroceryListItem item) => item.id),
        containsAll(<String>[
          'first',
          'second',
          'third',
          autoFirst.id,
          autoSecond.id,
        ]),
      );
    },
  );
}
