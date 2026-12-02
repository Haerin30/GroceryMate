import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item_money.dart';
import 'package:grocery_scan/features/grocery_lists/presentation/widgets/grocery_list_item_row.dart';

void main() {
  final DateTime fixedNow = DateTime.utc(2026, 11, 21, 10);

  GroceryListItem buildItem({
    required String id,
    required String name,
    required double quantity,
    required String unit,
    double? estimatedUnitPrice,
  }) => GroceryListItem(
    id: id,
    groceryListId: 'list-1',
    name: name,
    quantity: quantity,
    unit: unit,
    estimatedUnitPrice: estimatedUnitPrice,
    unitSnapshot: unit,
    sortOrder: 1,
    createdAt: fixedNow,
    updatedAt: fixedNow,
  );

  testWidgets(
    'formats integer centavo subtotals in PHP without floating-point drift',
    (WidgetTester tester) async {
      expect(GroceryListItemMoney.priceToCentavos(1.15), 115);
      expect(GroceryListItemMoney.priceFromCentavos(115), 1.15);
      expect(
        GroceryListItemMoney.subtotalCentavos(
          quantity: 3,
          estimatedUnitPrice: 1.15,
        ),
        345,
      );

      expect(GroceryListItemMoney.priceToCentavos(8.75), 875);
      expect(
        GroceryListItemMoney.subtotalCentavos(
          quantity: 1.25,
          estimatedUnitPrice: 8.75,
        ),
        1094,
      );

      expect(GroceryListItemMoney.priceToCentavos(0.05), 5);
      expect(GroceryListItemMoney.priceFromCentavos(5), 0.05);
      expect(
        GroceryListItemMoney.subtotalCentavos(
          quantity: 1,
          estimatedUnitPrice: 0.05,
        ),
        5,
      );

      expect(GroceryListItemMoney.priceToCentavos(null), isNull);
      expect(GroceryListItemMoney.priceFromCentavos(null), isNull);
      expect(
        GroceryListItemMoney.subtotalCentavos(
          quantity: 2,
          estimatedUnitPrice: null,
        ),
        0,
      );

      final GroceryListItem drift = buildItem(
        id: 'drift',
        name: 'Sardines',
        quantity: 3,
        unit: 'piece',
        estimatedUnitPrice: 1.15,
      );
      final GroceryListItem rounded = buildItem(
        id: 'rounded',
        name: 'Rice',
        quantity: 1.25,
        unit: 'kg',
        estimatedUnitPrice: 8.75,
      );
      final GroceryListItem small = buildItem(
        id: 'small',
        name: 'Candy',
        quantity: 1,
        unit: 'piece',
        estimatedUnitPrice: 0.05,
      );
      final GroceryListItem none = buildItem(
        id: 'none',
        name: 'Salt',
        quantity: 2,
        unit: 'pack',
        estimatedUnitPrice: null,
      );

      expect(drift.estimatedTotalCentavos, 345);
      expect(drift.estimatedTotal, 3.45);
      expect(rounded.estimatedTotalCentavos, 1094);
      expect(rounded.estimatedTotal, 10.94);
      expect(small.estimatedTotalCentavos, 5);
      expect(small.estimatedTotal, 0.05);
      expect(none.estimatedTotalCentavos, 0);
      expect(none.estimatedTotal, 0);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: <Widget>[
                for (final GroceryListItem item in <GroceryListItem>[
                  drift,
                  rounded,
                  small,
                  none,
                ])
                  GroceryListItemRow(
                    item: item,
                    isArchived: false,
                    isEditMode: false,
                    onQuantityChanged: (_) {},
                    onToggleChecked: (_) {},
                    onEdit: () {},
                    onDelete: (_) async => false,
                  ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('grocery-item-unit-price-drift')),
            )
            .data,
        '₱1.15 / piece',
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('grocery-item-subtotal-drift')))
            .data,
        '₱3.45',
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('grocery-item-unit-price-rounded')),
            )
            .data,
        '₱8.75 / kg',
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('grocery-item-subtotal-rounded')),
            )
            .data,
        '₱10.94',
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const Key('grocery-item-unit-price-small')),
            )
            .data,
        '₱0.05 / piece',
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('grocery-item-subtotal-small')))
            .data,
        '₱0.05',
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('grocery-item-unit-price-none')))
            .data,
        'No price set / pack',
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('grocery-item-subtotal-none')))
            .data,
        '₱0.00',
      );
    },
  );
}
