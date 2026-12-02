/// Integer helpers shared by grocery-list item validation and derived totals.
///
/// Quantities are stored as thousandths and money as integer centavos so
/// subtotals never depend on repeated floating-point multiplication.
abstract final class GroceryListItemMoney {
  static double cleanQuantity(double value) {
    if (!value.isFinite || value <= 0 || value > 1000000) {
      throw ArgumentError.value(value, 'quantity', 'Quantity must be positive');
    }
    return value;
  }

  static int quantityToMilli(double value) =>
      (cleanQuantity(value) * 1000).round();

  static double quantityFromMilli(int milli) => milli / 1000;

  /// Nullable counterpart used by optional purchase/session quantity columns.
  static double? quantityFromMilliOrNull(int? milli) =>
      milli == null ? null : milli / 1000;

  static int quantityDeltaToMilli(double value) {
    if (!value.isFinite || value == 0) {
      throw ArgumentError.value(
        value,
        'quantityDelta',
        'Quantity delta must be a finite non-zero number',
      );
    }
    return (value * 1000).round();
  }

  static double? cleanEstimatedUnitPrice(double? value) {
    if (value == null) return null;
    if (!value.isFinite || value < 0 || value > 100000000) {
      throw ArgumentError.value(
        value,
        'estimatedUnitPrice',
        'Estimated unit price must be non-negative',
      );
    }
    return value;
  }

  static int? priceToCentavos(double? value) {
    final double? clean = cleanEstimatedUnitPrice(value);
    return clean == null ? null : (clean * 100).round();
  }

  static double? priceFromCentavos(int? centavos) =>
      centavos == null ? null : centavos / 100;

  /// Subtotal in centavos, rounded only once after integer multiplication.
  static int subtotalCentavos({
    required double quantity,
    required double? estimatedUnitPrice,
  }) {
    final int quantityMilli = quantityToMilli(quantity);
    final int priceCentavos = priceToCentavos(estimatedUnitPrice) ?? 0;
    return (priceCentavos * quantityMilli / 1000).round();
  }
}
