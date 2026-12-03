import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/core/database/app_database.dart';
import 'package:grocery_scan/features/grocery_lists/data/drift_grocery_list_repository.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_category.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item_input.dart';
import 'package:grocery_scan/features/products/data/drift_product_repository.dart';
import 'package:grocery_scan/features/products/domain/product.dart';
import 'package:grocery_scan/features/products/domain/product_category.dart';
import 'package:grocery_scan/features/products/domain/product_input.dart';
import 'package:grocery_scan/features/products/domain/product_unit.dart';
import 'package:grocery_scan/features/statistics/state/statistics_controller.dart';

Future<void> _waitFor(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 3),
}) async {
  final DateTime deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out waiting for StatisticsController streams to update.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  test('updates metrics reactively from Drift repository as lists complete, archive, and products archive', () async {
    final AppDatabase database = AppDatabase(NativeDatabase.memory());
    addTearDown(() => database.close());

    final DriftGroceryListRepository listRepository =
        DriftGroceryListRepository(database);
    final DriftProductRepository productRepository = DriftProductRepository(
      database,
    );

    // Clear seeded starter lists so statistics start clean.
    for (final GroceryList seeded in await listRepository.getAllLists()) {
      await listRepository.deleteList(seeded.id);
    }

    final StatisticsController controller = StatisticsController(
      repository: listRepository,
      productRepository: productRepository,
    );
    addTearDown(controller.dispose);

    await _waitFor(() => controller.statistics.isEmpty);
    expect(controller.statistics.completedTripsCount, 0);

    final Product milk = await productRepository.createProduct(
      ProductInput(
        name: 'Fresh Milk',
        categoryId: ProductCategory.predefined.first.id,
        unit: ProductUnit.bottle,
      ),
    );

    final GroceryList activeList = await listRepository.createList(
      title: 'Sunday Groceries',
      category: GroceryCategory.weekly,
    );
    await listRepository.createItem(
      GroceryListItemInput(
        groceryListId: activeList.id,
        name: 'Fresh Milk',
        quantity: 2,
        unit: ProductUnit.bottle,
        estimatedUnitPrice: 95.50,
        productId: milk.id,
        productNameSnapshot: milk.name,
        unitSnapshot: milk.unit.value,
      ),
    );
    await listRepository.createItem(
      GroceryListItemInput(
        groceryListId: activeList.id,
        name: 'Bread',
        quantity: 1,
        unit: ProductUnit.pack,
        estimatedUnitPrice: 65.00,
      ),
    );

    // Active lists must stay excluded.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(controller.statistics.isEmpty, isTrue);

    // Completing the list brings it into Statistics: (2 * 9550) + 6500 = 25600.
    await listRepository.completeList(activeList.id);
    await _waitFor(() => controller.statistics.completedTripsCount == 1);

    expect(controller.statistics.totalEstimatedSpendingCentavos, 25600);
    expect(controller.statistics.averageEstimatedSpendingCentavos, 25600);
    expect(controller.statistics.categoryBreakdown, hasLength(1));
    expect(
      controller.statistics.categoryBreakdown.single.categoryName,
      'Weekly',
    );

    // Archiving the catalog product excludes its 19100 centavos, leaving 6500.
    await productRepository.setArchived(milk.id, archived: true);
    await _waitFor(
      () => controller.statistics.totalEstimatedSpendingCentavos == 6500,
    );
    expect(controller.statistics.averageEstimatedSpendingCentavos, 6500);

    // Archiving the completed list removes it from Statistics again.
    await listRepository.setStatus(activeList.id, GroceryListStatus.archived);
    await _waitFor(() => controller.statistics.isEmpty);
    expect(controller.statistics.completedTripsCount, 0);
    expect(controller.statistics.totalEstimatedSpendingCentavos, 0);
  });
}
