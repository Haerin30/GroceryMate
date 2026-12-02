import '../../products/domain/product.dart';
import '../../products/domain/product_unit.dart';
import 'grocery_list_item.dart';
import 'grocery_list_item_money.dart';

/// Validated values accepted by the item form, controller, and repository.
class GroceryListItemInput {
  const GroceryListItemInput({
    required this.groceryListId,
    required this.name,
    required this.quantity,
    required this.unit,
    this.estimatedUnitPrice,
    this.notes,
    this.isChecked = false,
    this.productId,
    this.productNameSnapshot,
    this.productBrandSnapshot,
    this.unitSnapshot,
  });

  final String groceryListId;
  final String name;
  final double quantity;
  final ProductUnit unit;
  final double? estimatedUnitPrice;
  final String? notes;
  final bool isChecked;
  final String? productId;
  final String? productNameSnapshot;
  final String? productBrandSnapshot;
  final String? unitSnapshot;

  /// Creates the first version of an item from a catalog product. The product
  /// fields are copied into snapshots at this boundary only.
  factory GroceryListItemInput.fromProduct(
    Product product, {
    required String groceryListId,
    double quantity = 1,
    ProductUnit? unit,
    double? estimatedUnitPrice,
    String? notes,
  }) {
    return GroceryListItemInput(
      groceryListId: groceryListId,
      name: product.name,
      quantity: quantity,
      unit: unit ?? product.unit,
      estimatedUnitPrice: estimatedUnitPrice,
      notes: notes,
      productId: product.id,
      productNameSnapshot: product.name,
      productBrandSnapshot: product.brand,
      unitSnapshot: (unit ?? product.unit).value,
    );
  }

  /// Copies the immutable catalog identity of an existing item while allowing
  /// the editable fields to change.
  factory GroceryListItemInput.fromItem(
    GroceryListItem item, {
    String? name,
    double? quantity,
    ProductUnit? unit,
    double? estimatedUnitPrice,
    String? notes,
    bool? isChecked,
  }) {
    final String? unitValue = unit?.value ?? item.unit ?? item.unitSnapshot;
    return GroceryListItemInput(
      groceryListId: item.groceryListId,
      name: name ?? item.name,
      quantity: quantity ?? item.quantity,
      unit: ProductUnitX.fromValue(unitValue ?? '') ?? ProductUnit.piece,
      estimatedUnitPrice: estimatedUnitPrice ?? item.estimatedUnitPrice,
      notes: notes ?? item.notes,
      isChecked: isChecked ?? item.isChecked,
      productId: item.productId,
      productNameSnapshot: item.productNameSnapshot,
      productBrandSnapshot: item.productBrandSnapshot,
      unitSnapshot: item.unitSnapshot ?? unitValue,
    );
  }

  static String cleanListId(String value) {
    final String trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(value, 'groceryListId', 'List id is required');
    }
    return trimmed;
  }

  static String cleanName(String value) {
    final String cleaned = value.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.isEmpty) {
      throw ArgumentError.value(value, 'name', 'Item name is required');
    }
    return cleaned;
  }

  static double cleanQuantity(double value) =>
      GroceryListItemMoney.cleanQuantity(value);

  static int quantityToMilli(double value) =>
      GroceryListItemMoney.quantityToMilli(value);

  static double quantityFromMilli(int milli) =>
      GroceryListItemMoney.quantityFromMilli(milli);

  static double? cleanEstimatedUnitPrice(double? value) =>
      GroceryListItemMoney.cleanEstimatedUnitPrice(value);

  /// Converts a peso amount to the integer centavos used by SQLite.
  static int? priceToCentavos(double? value) =>
      GroceryListItemMoney.priceToCentavos(value);

  static double? priceFromCentavos(int? centavos) =>
      GroceryListItemMoney.priceFromCentavos(centavos);

  static String? cleanNotes(String? value) {
    final String? cleaned = value?.trim();
    if (cleaned == null || cleaned.isEmpty) return null;
    return cleaned;
  }

  /// Returns a copy with all cleaners applied. Repository writes always use
  /// this so validation cannot be bypassed by a direct call.
  GroceryListItemInput cleaned() {
    final double cleanQuantityValue = cleanQuantity(quantity);
    final ProductUnit storedUnit = ProductUnitX.fromValue(unit.value) ?? unit;
    return GroceryListItemInput(
      groceryListId: cleanListId(groceryListId),
      name: cleanName(name),
      quantity: cleanQuantityValue,
      unit: storedUnit,
      estimatedUnitPrice: cleanEstimatedUnitPrice(estimatedUnitPrice),
      notes: cleanNotes(notes),
      isChecked: isChecked,
      productId: productId?.trim().isEmpty ?? true ? null : productId!.trim(),
      productNameSnapshot: productNameSnapshot == null
          ? null
          : cleanName(productNameSnapshot!),
      productBrandSnapshot: cleanNotes(productBrandSnapshot),
      unitSnapshot: unitSnapshot ?? storedUnit.value,
    );
  }
}
