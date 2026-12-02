import '../../products/domain/product.dart';
import '../../products/domain/product_input.dart';

/// Result returned to the grocery list screen after a successful lookup or
/// manual barcode entry.
class BarcodeScanResult {
  const BarcodeScanResult({required this.barcode, this.product});

  final String barcode;
  final Product? product;
}

/// Pure barcode normalization and duplicate-scan rules shared by camera and
/// manual entry, and directly unit-testable without a camera.
abstract final class BarcodeInput {
  static String? normalize(String? raw) => ProductInput.cleanBarcode(raw);

  static bool shouldProcess(
    String barcode, {
    String? lastBarcode,
    bool isProcessing = false,
  }) {
    if (isProcessing) return false;
    return barcode != lastBarcode;
  }
}
