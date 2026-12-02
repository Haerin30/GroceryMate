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
  final DateTime now = DateTime.utc(2026, 11, 21, 10);
  late AppDatabase database;
  late DriftGroceryListRepository repository;
  late DriftProductRepository products;
  late GroceryListController controller;
  late GroceryList list;
  late Product milk;
  late Product bread;

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    repository = DriftGroceryListRepository(database, now: () => now);
    products = DriftProductRepository(database, now: () => now);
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
    list = await repository.createList(title: 'Refinement');
    controller = GroceryListController(
      repository: repository,
      productRepository: products,
      now: () => now,
    );
  });

  tearDown(() async {
    controller.dispose();
    await database.close();
  });

  GroceryListItemInput inputFor(Product product, {double price = 10}) =>
      GroceryListItemInput.fromProduct(
        product,
        groceryListId: list.id,
        estimatedUnitPrice: price,
        notes: 'Keep notes',
      );

  test(
    'adjustItemQuantity changes quantity with integer thousandths',
    () async {
      final GroceryListItem created = await repository.createItem(
        inputFor(milk, price: 12.5),
      );

      final GroceryListItem? incremented = await repository.adjustItemQuantity(
        created.id,
        by: 1,
      );
      expect(incremented!.id, created.id);
      expect(incremented.quantity, 2);
      expect(incremented.estimatedUnitPrice, 12.5);
      expect(incremented.notes, 'Keep notes');
      expect(incremented.productNameSnapshot, 'Milk');
      expect(incremented.productBrandSnapshot, 'Fresh Co');
      expect(incremented.unitSnapshot, 'bottle');

      final GroceryListItem? decremented = await repository.adjustItemQuantity(
        created.id,
        by: -1,
      );
      expect(decremented!.quantity, 1);

      final GroceryListItem? clamped = await repository.adjustItemQuantity(
        created.id,
        by: -5,
      );
      expect(clamped!.id, created.id);
      expect(clamped.quantity, 1);
      expect((await repository.getItem(created.id))!.quantity, 1);
    },
  );

  test('restoreItem puts back the complete original item', () async {
    final GroceryListItem original = await repository.createItem(
      GroceryListItemInput(
        groceryListId: list.id,
        name: 'Milk',
        quantity: 3,
        unit: ProductUnit.bottle,
        estimatedUnitPrice: 8.75,
        notes: 'Original note',
        isChecked: true,
        productId: milk.id,
        productNameSnapshot: 'Milk',
        productBrandSnapshot: 'Fresh Co',
        unitSnapshot: ProductUnit.bottle.value,
      ),
    );
    expect(await repository.deleteItem(original.id), isTrue);

    final GroceryListItem? restored = await repository.restoreItem(original);
    expect(restored, isNotNull);
    expect(restored!.id, original.id);
    expect(restored.quantity, 3);
    expect(restored.estimatedUnitPrice, 8.75);
    expect(restored.notes, 'Original note');
    expect(restored.isChecked, isTrue);
    expect(restored.unit, original.unit);
    expect(restored.productId, milk.id);
    expect(restored.productNameSnapshot, 'Milk');
    expect(restored.productBrandSnapshot, 'Fresh Co');
    expect(restored.unitSnapshot, 'bottle');
    expect(restored.createdAt.toUtc(), original.createdAt.toUtc());
    expect(restored.updatedAt.toUtc(), original.updatedAt.toUtc());

    final List<GroceryListItem> items = await repository.getItems(
      listId: list.id,
    );
    expect(items, hasLength(1));
    expect(items.single.id, original.id);
  });

  test('archiving excludes only the matching item from totals', () async {
    GroceryList targetList() =>
        controller.lists.firstWhere((GroceryList item) => item.id == list.id);

    await repository.createItem(inputFor(milk, price: 10));
    await repository.createItem(inputFor(bread, price: 20));
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(controller.archivedProductIds, isEmpty);
    expect(targetList().estimatedTotal, 30);
    expect(targetList().itemCount, 2);

    await products.setArchived(milk.id, archived: true);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(controller.archivedProductIds, <String>{milk.id});
    expect(targetList().itemCount, 2);
    expect(targetList().estimatedTotal, 20);

    final GroceryListItem milkItem = controller
        .itemsForList(list.id)
        .firstWhere((GroceryListItem item) => item.productId == milk.id);
    expect(milkItem.isArchivedProduct(controller.archivedProductIds), isTrue);
    expect(milkItem.productNameSnapshot, 'Milk');
    expect(milkItem.estimatedUnitPrice, 10);
    expect(milkItem.quantity, 1);

    await products.setArchived(milk.id, archived: false);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(controller.archivedProductIds, isEmpty);
    expect(targetList().estimatedTotal, 30);
    expect(controller.itemsForList(list.id), hasLength(2));
  });
}
