import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/core/database/app_database.dart';
import 'package:grocery_scan/features/budget/state/budget_controller.dart';
import 'package:grocery_scan/features/grocery_lists/data/drift_grocery_list_repository.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_category.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item_input.dart';
import 'package:grocery_scan/features/products/data/drift_product_repository.dart';
import 'package:grocery_scan/features/products/domain/product.dart';
import 'package:grocery_scan/features/products/domain/product_category.dart';
import 'package:grocery_scan/features/products/domain/product_input.dart';
import 'package:grocery_scan/features/products/domain/product_unit.dart';

Future<void> _waitFor(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 3),
}) async {
  final DateTime deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out waiting for BudgetController streams to update.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  test('tracks budgets reactively from Drift and edits only Active list budgets', () async {
    final AppDatabase database = AppDatabase(NativeDatabase.memory());
    addTearDown(() => database.close());

    final DriftGroceryListRepository listRepository =
        DriftGroceryListRepository(database);
    final DriftProductRepository productRepository = DriftProductRepository(
      database,
    );

    for (final GroceryList seeded in await listRepository.getAllLists()) {
      await listRepository.deleteList(seeded.id);
    }

    final BudgetController controller = BudgetController(
      repository: listRepository,
      productRepository: productRepository,
    );
    addTearDown(controller.dispose);

    await _waitFor(() => controller.overview.isEmpty);

    final Product eggs = await productRepository.createProduct(
      ProductInput(
        name: 'Eggs',
        categoryId: ProductCategory.predefined.first.id,
        unit: ProductUnit.dozen,
      ),
    );

    final GroceryList list = await listRepository.createList(
      title: 'Market Run',
      category: GroceryCategory.weekly,
      budget: 200,
    );
    await listRepository.createItem(
      GroceryListItemInput(
        groceryListId: list.id,
        name: 'Eggs',
        quantity: 2,
        unit: ProductUnit.dozen,
        estimatedUnitPrice: 120.50,
        productId: eggs.id,
        productNameSnapshot: eggs.name,
        unitSnapshot: eggs.unit.value,
      ),
    );

    await _waitFor(
      () => controller.overview.totalActiveEstimatedSpendingCentavos == 24100,
    );
    expect(controller.overview.totalActiveBudgetCentavos, 20000);
    expect(controller.overview.isActiveOverBudget, isTrue);
    expect(controller.overview.activeOverBudgetCentavos, 4100);

    // Update active list budget to ₱300.00 -> now within budget by ₱59.00.
    await controller.updateActiveListBudget(list.id, budgetCentavos: 30000);
    await _waitFor(
      () => controller.overview.totalActiveBudgetCentavos == 30000,
    );
    expect(controller.overview.isActiveOverBudget, isFalse);
    expect(controller.overview.activeRemainingCentavos, 5900);

    // Archiving catalog product drops its 24100 centavos from spending.
    await productRepository.setArchived(eggs.id, archived: true);
    await _waitFor(
      () => controller.overview.totalActiveEstimatedSpendingCentavos == 0,
    );

    // Completing the list moves it to Completed summary and makes it read-only.
    await listRepository.completeList(list.id);
    await _waitFor(() => controller.overview.completedLists.length == 1);
    expect(controller.overview.activeLists, isEmpty);
    expect(controller.overview.totalCompletedBudgetCentavos, 30000);

    await expectLater(
      controller.updateActiveListBudget(list.id, budgetCentavos: 50000),
      throwsStateError,
    );
  });
}
