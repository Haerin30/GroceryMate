import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_category.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item_input.dart';
import 'package:grocery_scan/features/grocery_lists/state/grocery_list_controller.dart';
import 'package:grocery_scan/features/products/domain/product_unit.dart';

GroceryList _list({
  String id = 'list-1',
  String title = 'Weekly groceries',
  GroceryListStatus status = GroceryListStatus.active,
  DateTime? completedAt,
}) => GroceryList(
  id: id,
  title: title,
  category: GroceryCategory.weekly,
  status: status,
  budget: 1500,
  completedAt: completedAt,
  updatedAt: DateTime.utc(2026, 11, 20),
);

GroceryListItem _item({
  String id = 'item-1',
  String listId = 'list-1',
  String name = 'Milk',
  bool isChecked = true,
}) => GroceryListItem(
  id: id,
  groceryListId: listId,
  name: name,
  quantity: 2,
  unit: 'bottle',
  estimatedUnitPrice: 75.5,
  notes: 'cold',
  isChecked: isChecked,
  productId: 'product-1',
  productNameSnapshot: 'Shelf milk',
  productBrandSnapshot: 'Fresh Co',
  unitSnapshot: 'bottle',
  sortOrder: 1,
  createdAt: DateTime.utc(2026, 11, 20),
  updatedAt: DateTime.utc(2026, 11, 20),
);

void main() {
  final DateTime fixedNow = DateTime.utc(2026, 11, 21, 9);
  final DateTime finishedAt = fixedNow.add(const Duration(hours: 2));

  group('completion state', () {
    test('finishing a list preserves every item and its fields', () async {
      final GroceryListController controller = GroceryListController(
        initialLists: <GroceryList>[_list()],
        initialItems: <GroceryListItem>[
          _item(id: 'checked', isChecked: true),
          _item(id: 'unchecked', name: 'Bread', isChecked: false),
        ],
        now: () => fixedNow,
      );
      addTearDown(controller.dispose);

      final GroceryList? finished = await controller.completeList(
        'list-1',
        completedAt: finishedAt,
      );

      expect(finished?.status, GroceryListStatus.completed);
      expect(finished?.completedAt, finishedAt.toLocal());
      expect(finished?.itemCount, 2);
      final List<GroceryListItem> items = controller.itemsForList('list-1');
      expect(items.map((GroceryListItem item) => item.id), <String>[
        'checked',
        'unchecked',
      ]);
      expect(items.first.isChecked, isTrue);
      expect(items.last.isChecked, isFalse);
      expect(items.last.productNameSnapshot, 'Shelf milk');
      expect(controller.completedLists, hasLength(1));
    });

    test('history excludes active and archived lists', () {
      final GroceryListController controller = GroceryListController(
        initialLists: <GroceryList>[
          _list(id: 'active', completedAt: fixedNow),
          _list(
            id: 'completed',
            status: GroceryListStatus.completed,
            completedAt: fixedNow,
          ),
          _list(
            id: 'archived',
            status: GroceryListStatus.archived,
            completedAt: fixedNow,
          ),
        ],
        now: () => fixedNow,
      );
      addTearDown(controller.dispose);

      expect(
        controller.completedLists.map((GroceryList list) => list.id),
        <String>['completed'],
      );
    });

    test('completed lists are read-only', () async {
      final GroceryListController controller = GroceryListController(
        initialLists: <GroceryList>[
          _list(status: GroceryListStatus.completed, completedAt: fixedNow),
        ],
        initialItems: <GroceryListItem>[_item()],
        now: () => fixedNow,
      );
      addTearDown(controller.dispose);

      await expectLater(
        controller.addItem(
          GroceryListItemInput(
            groceryListId: 'list-1',
            name: 'New item',
            quantity: 1,
            unit: ProductUnit.piece,
          ),
        ),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        controller.setItemChecked('item-1', checked: false),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        controller.deleteItem('item-1'),
        throwsA(isA<StateError>()),
      );

      expect(controller.itemsForList('list-1'), hasLength(1));
      expect(controller.itemsForList('list-1').single.isChecked, isTrue);
    });
  });

  group('reuse by duplication', () {
    test('copies every item unchecked and ignores repeated taps', () async {
      final GroceryListController controller = GroceryListController(
        initialLists: <GroceryList>[
          _list(status: GroceryListStatus.completed, completedAt: fixedNow),
        ],
        initialItems: <GroceryListItem>[
          _item(id: 'checked', isChecked: true),
          _item(id: 'unchecked', name: 'Bread', isChecked: false),
        ],
        now: () => fixedNow,
      );
      addTearDown(controller.dispose);

      final Future<GroceryList?> firstFuture = controller.duplicateList(
        'list-1',
      );
      final Future<GroceryList?> secondFuture = controller.duplicateList(
        'list-1',
      );
      final GroceryList? first = await firstFuture;
      final GroceryList? second = await secondFuture;

      expect(identical(first, second), isTrue);
      expect(controller.lists, hasLength(2));
      final GroceryList copy = controller.lists.firstWhere(
        (GroceryList list) => list.id != 'list-1',
      );
      expect(copy.id, isNot('list-1'));
      expect(copy.title, 'Weekly groceries (Copy)');
      expect(copy.status, GroceryListStatus.active);
      expect(copy.completedAt, isNull);
      expect(copy.budget, 1500);
      expect(copy.category?.id, GroceryCategory.weekly.id);
      expect(copy.itemCount, 2);

      final List<GroceryListItem> copiedItems = controller.itemsForList(
        copy.id,
      );
      expect(copiedItems, hasLength(2));
      expect(
        copiedItems.every((GroceryListItem item) => !item.isChecked),
        isTrue,
      );
      expect(copiedItems.first.name, 'Milk');
      expect(copiedItems.first.productNameSnapshot, 'Shelf milk');
      expect(copiedItems.first.productBrandSnapshot, 'Fresh Co');
      expect(copiedItems.first.unitSnapshot, 'bottle');
      expect(copiedItems.first.estimatedUnitPrice, 75.5);
      expect(copiedItems.first.notes, 'cold');
      expect(copiedItems.first.sortOrder, 1);

      final List<GroceryListItem> original = controller.itemsForList('list-1');
      expect(original.first.id, 'checked');
      expect(original.first.isChecked, isTrue);
      expect(original.last.id, 'unchecked');
      expect(original.last.isChecked, isFalse);
    });

    test('duplicates empty lists without inventing items', () async {
      final GroceryListController controller = GroceryListController(
        initialLists: <GroceryList>[
          _list(status: GroceryListStatus.completed, completedAt: fixedNow),
        ],
        now: () => fixedNow,
      );
      addTearDown(controller.dispose);

      final GroceryList? copy = await controller.duplicateList('list-1');

      expect(copy, isNotNull);
      expect(controller.itemsForList(copy!.id), isEmpty);
      expect(copy.status, GroceryListStatus.active);
    });
  });
}
