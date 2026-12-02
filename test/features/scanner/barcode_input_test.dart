import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/features/scanner/domain/barcode_scan_result.dart';

void main() {
  group('BarcodeInput.normalize', () {
    test('trims whitespace and removes hyphens', () {
      expect(BarcodeInput.normalize('  590-123 456  '), '590123456');
      expect(BarcodeInput.normalize('590-123-456'), '590123456');
      expect(BarcodeInput.normalize(' 590 123 456 '), '590123456');
    });

    test('leaves an already clean barcode unchanged', () {
      expect(BarcodeInput.normalize('590123456'), '590123456');
    });

    test('returns null for null, empty, whitespace-only, and hyphen-only', () {
      expect(BarcodeInput.normalize(null), isNull);
      expect(BarcodeInput.normalize(''), isNull);
      expect(BarcodeInput.normalize('   '), isNull);
      expect(BarcodeInput.normalize(' \t\n '), isNull);
      expect(BarcodeInput.normalize('---'), isNull);
    });
  });

  group('BarcodeInput.shouldProcess', () {
    test('rejects a scan while another barcode is being processed', () {
      expect(
        BarcodeInput.shouldProcess(
          '590123456',
          lastBarcode: null,
          isProcessing: true,
        ),
        isFalse,
      );
      expect(
        BarcodeInput.shouldProcess(
          '590123456',
          lastBarcode: '111',
          isProcessing: true,
        ),
        isFalse,
      );
    });

    test('rejects the same barcode as the last processed one', () {
      expect(
        BarcodeInput.shouldProcess('590123456', lastBarcode: '590123456'),
        isFalse,
      );
    });

    test('accepts a new barcode or a different one when idle', () {
      expect(BarcodeInput.shouldProcess('590123456'), isTrue);
      expect(
        BarcodeInput.shouldProcess('590123456', lastBarcode: '111'),
        isTrue,
      );
      expect(
        BarcodeInput.shouldProcess(
          '590123456',
          lastBarcode: '590123456',
          isProcessing: false,
        ),
        isFalse,
      );
    });
  });
}
