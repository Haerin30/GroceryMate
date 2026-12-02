import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/core/database/app_database.dart';
import 'package:grocery_scan/features/grocery_lists/data/drift_grocery_list_repository.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item_input.dart';
import 'package:grocery_scan/features/grocery_lists/state/grocery_list_controller.dart';
import 'package:grocery_scan/features/products/data/drift_product_repository.dart';
import 'package:grocery_scan/features/products/domain/product.dart';
import 'package:grocery_scan/features/products/domain/product_category.dart';
import 'package:grocery_scan/features/products/domain/product_input.dart';
import 'package:grocery_scan/features/products/domain/product_unit.dart';

void main() {
  final DateTime now = DateTime(2026, 11, 21, 10);
  late AppDatabase database;
  late DriftGroceryListRepository repository;
  late GroceryListController controller;
  late Product milk;
  late Product bread;
  late GroceryList listA;
  late GroceryList listB;

  GroceryListItemInput inputFor(
    Product product,
    String listId, {
    double quantity = 1,
    double? estimatedUnitPrice,
    String? notes,
    ProductUnit? unit,
  }) => GroceryListItemInput.fromProduct(
    product,
    groceryListId: listId,
    quantity: quantity,
    unit: unit,
    estimatedUnitPrice: estimatedUnitPrice,
    notes: notes,
  );

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    repository = DriftGroceryListRepository(database, now: () => now);
    final DriftProductRepository products = DriftProductRepository(
      database,
      now: () => now,
    );
    final ProductCategory produce = (await products.getCategories()).firstWhere(
      (ProductCategory category) => category.name == 'Produce',
    );
    final ProductCategory bakery = (await products.getCategories()).firstWhere(
      (ProductCategory category) => category.name == 'Bakery',
    );

    milk = await products.createProduct(
      ProductInput(
        name: 'Milk',
        categoryId: produce.id,
        unit: ProductUnit.bottle,
        brand: 'Fresh Co',
        barcode: '111',
      ),
    );
    bread = await products.createProduct(
      ProductInput(
        name: 'Bread',
        categoryId: bakery.id,
        unit: ProductUnit.pack,
        barcode: '222',
      ),
    );
    listA = await repository.createList(title: 'List A');
    listB = await repository.createList(title: 'List B');
    controller = GroceryListController(repository: repository, now: () => now);
  });

  tearDown(() async {
    controller.dispose();
    await database.close();
  });

  test('scanning the same product twice increments one list item', () async {
    final GroceryListItem first = await repository.createItem(
      inputFor(
        milk,
        listA.id,
        estimatedUnitPrice: 12.5,
        notes: 'Keep this note',
      ),
    );
    expect(first.quantity, 1);

    final GroceryListItem? second = await repository
        .incrementProductItemQuantity(listA.id, milk.id);
    expect(second, isNotNull);
    expect(second!.id, first.id);
    expect(second.quantity, 2);
    expect(second.estimatedUnitPrice, 12.5);
    expect(second.notes, 'Keep this note');
    expect(second.unit, 'bottle');
    expect(second.productNameSnapshot, 'Milk');
    expect(second.productBrandSnapshot, 'Fresh Co');
    expect(second.unitSnapshot, 'bottle');

    final GroceryListItem? third = await repository
        .incrementProductItemQuantity(listA.id, milk.id);
    expect(third!.id, first.id);
    expect(third.quantity, 3);

    final List<GroceryListItem> items = await repository.getItems(
      listId: listA.id,
    );
    expect(items, hasLength(1));
    expect(items.single.quantity, 3);
  });

  test('duplicate detection is scoped to the current grocery list', () async {
    await repository.createItem(inputFor(milk, listA.id));
    final GroceryListItem? inListA = await repository
        .incrementProductItemQuantity(listA.id, milk.id);
    expect(inListA!.quantity, 2);

    final GroceryListItem? inListB = await repository
        .incrementProductItemQuantity(listB.id, milk.id);
    expect(inListB, isNull);

    await repository.createItem(inputFor(milk, listB.id));
    final List<GroceryListItem> listAItems = await repository.getItems(
      listId: listA.id,
    );
    final List<GroceryListItem> listBItems = await repository.getItems(
      listId: listB.id,
    );
    expect(listAItems, hasLength(1));
    expect(listAItems.single.quantity, 2);
    expect(listBItems, hasLength(1));
    expect(listBItems.single.quantity, 1);
    expect(listBItems.single.id, isNot(listAItems.single.id));
  });

  test('scanning a different product creates a separate item', () async {
    await repository.createItem(inputFor(milk, listA.id));

    final GroceryListItem? existingBread = await repository
        .incrementProductItemQuantity(listA.id, bread.id);
    expect(existingBread, isNull);

    await repository.createItem(inputFor(bread, listA.id));
    final List<GroceryListItem> items = await repository.getItems(
      listId: listA.id,
    );
    expect(items, hasLength(2));
    expect(
      items.map((GroceryListItem item) => item.productId).toSet(),
      <String>{milk.id, bread.id},
    );
    expect(
      items
          .where((GroceryListItem item) => item.productId == milk.id)
          .single
          .quantity,
      1,
    );
  });

  test(
    'controller preserves fields and refreshes totals on increment',
    () async {
      final GroceryListItem created = await repository.createItem(
        inputFor(
          milk,
          listA.id,
          estimatedUnitPrice: 10,
          notes: 'Do not overwrite',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      final GroceryListItem? updated = await controller
          .incrementProductItemQuantity(listA.id, milk.id);
      expect(updated!.id, created.id);
      expect(updated.quantity, 2);
      expect(updated.notes, 'Do not overwrite');
      expect(updated.estimatedUnitPrice, 10);

      await Future<void>.delayed(Duration.zero);
      final GroceryList list = controller.lists.firstWhere(
        (GroceryList item) => item.id == listA.id,
      );
      expect(list.itemCount, 1);
      expect(list.estimatedTotal, 20);
    },
  );

  test('local controller increments only the matching list item', () async {
    const String localListId = 'local-list';
    final GroceryListController local = GroceryListController(
      initialLists: <GroceryList>[
        GroceryList(id: localListId, title: 'Local', updatedAt: now),
      ],
      initialItems: <GroceryListItem>[
        GroceryListItem(
          id: 'local-item',
          groceryListId: localListId,
          name: 'Milk',
          quantity: 1,
          unit: 'bottle',
          estimatedUnitPrice: 10,
          notes: 'Keep',
          productId: 'p-milk',
          productNameSnapshot: 'Milk',
          productBrandSnapshot: 'Fresh Co',
          unitSnapshot: 'bottle',
          sortOrder: 1,
          createdAt: now,
          updatedAt: now,
        ),
      ],
      now: () => now,
    );
    addTearDown(local.dispose);

    final GroceryListItem? updated = await local.incrementProductItemQuantity(
      localListId,
      'p-milk',
    );
    expect(updated!.quantity, 2);
    expect(updated.notes, 'Keep');
    expect(updated.estimatedUnitPrice, 10);
    expect(local.itemsForList(localListId), hasLength(1));
    expect(local.lists.single.itemCount, 1);
    expect(local.lists.single.estimatedTotal, 20);

    final GroceryListItem? missing = await local.incrementProductItemQuantity(
      localListId,
      'p-bread',
    );
    expect(missing, isNull);
    expect(local.itemsForList(localListId), hasLength(1));
  });
}
