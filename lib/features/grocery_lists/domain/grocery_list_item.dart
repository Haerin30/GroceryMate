import '../../products/domain/product_unit.dart';
import 'grocery_list_item_money.dart';

/// A validated grocery list item.
///
/// Monetary amounts are pesos in the domain; SQLite keeps them as integer
/// centavos. Catalog references are optional snapshots: once an item is
/// created it keeps its own name and unit even if the catalog product changes.
class GroceryListItem {
  const GroceryListItem({
    required this.id,
    required this.groceryListId,
    required this.name,
    required this.quantity,
    required this.sortOrder,
    required this.createdAt,
    required this.updatedAt,
    this.unit,
    this.estimatedUnitPrice,
    this.notes,
    this.isChecked = false,
    this.productId,
    this.productNameSnapshot,
    this.productBrandSnapshot,
    this.unitSnapshot,
  });

  final String id;
  final String groceryListId;
  final String name;
  final double quantity;
  final String? unit;
  final double? estimatedUnitPrice;
  final String? notes;
  final bool isChecked;
  final int sortOrder;
  final String? productId;
  final String? productNameSnapshot;
  final String? productBrandSnapshot;
  final String? unitSnapshot;
  final DateTime createdAt;
  final DateTime updatedAt;

  ProductUnit? get unitEnum =>
      unit == null ? null : ProductUnitX.fromValue(unit!);

  /// Estimated line total in integer centavos. A null price contributes zero.
  int get estimatedTotalCentavos => GroceryListItemMoney.subtotalCentavos(
    quantity: quantity,
    estimatedUnitPrice: estimatedUnitPrice,
  );

  /// Estimated line total in pesos, derived from integer centavos.
  double get estimatedTotal => estimatedTotalCentavos / 100;

  bool get isCustomItem => productId == null;

  /// True only for catalog-backed items whose current product is archived.
  /// Snapshots on the item are never mutated by catalog archival.
  bool isArchivedProduct(Set<String> archivedProductIds) =>
      productId != null && archivedProductIds.contains(productId);

  /// Arch items keep their displayed subtotal but do not fund the list total.
  double totalExcludingArchived(Set<String> archivedProductIds) =>
      isArchivedProduct(archivedProductIds) ? 0 : estimatedTotal;
}
