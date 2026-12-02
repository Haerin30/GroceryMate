import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/features/products/domain/product.dart';
import 'package:grocery_scan/features/products/domain/product_category.dart';
import 'package:grocery_scan/features/products/domain/product_unit.dart';
import 'package:grocery_scan/features/products/presentation/widgets/product_form_sheet.dart';
import 'package:grocery_scan/features/products/state/product_controller.dart';
import 'package:grocery_scan/features/scanner/domain/barcode_scan_result.dart';
import 'package:grocery_scan/features/scanner/presentation/barcode_scanner_screen.dart';

Product buildProduct({
  required String id,
  required String name,
  required ProductCategory category,
  required String barcode,
  String? brand,
  bool isArchived = false,
}) {
  return Product(
    id: id,
    name: name,
    categoryId: category.id,
    categoryName: category.name,
    unit: ProductUnit.piece,
    barcode: barcode,
    brand: brand,
    isArchived: isArchived,
    createdAt: DateTime(2026, 11, 1),
    updatedAt: DateTime(2026, 11, 10),
  );
}

/// Host route that records the [BarcodeScanResult] popped by the scanner.
class _ScannerHost extends StatefulWidget {
  const _ScannerHost({required this.controller});

  final ProductController controller;

  @override
  State<_ScannerHost> createState() => _ScannerHostState();
}

class _ScannerHostState extends State<_ScannerHost> {
  BarcodeScanResult? _result;

  String get _resultLabel {
    final BarcodeScanResult? result = _result;
    if (result == null) return 'no-result';
    final Product? product = result.product;
    return 'result:${result.barcode}:${product?.id ?? 'none'}'
        ':${product?.isArchived ?? 'none'}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Host')),
      body: Column(
        children: <Widget>[
          Text(_resultLabel, key: const Key('scan-result-label')),
          FilledButton(
            key: const Key('open-scanner'),
            onPressed: () async {
              final BarcodeScanResult? result = await Navigator.of(context)
                  .push<BarcodeScanResult>(
                    MaterialPageRoute<BarcodeScanResult>(
                      builder: (BuildContext context) => BarcodeScannerScreen(
                        enableCamera: false,
                        productController: widget.controller,
                      ),
                    ),
                  );
              if (!mounted) return;
              setState(() => _result = result);
            },
            child: const Text('Open scanner'),
          ),
        ],
      ),
    );
  }
}

void main() {
  late ProductController controller;
  late ProductCategory produce;

  setUp(() {
    produce = ProductCategory.predefined.firstWhere(
      (ProductCategory category) => category.name == 'Produce',
    );
    controller = ProductController(
      initialProducts: <Product>[
        buildProduct(
          id: 'p1',
          name: 'Whole Milk',
          category: produce,
          barcode: '590123456',
          brand: 'Fresh Co',
        ),
        buildProduct(
          id: 'p2',
          name: 'Cornflakes',
          category: produce,
          barcode: '111222333',
          isArchived: true,
        ),
      ],
      initialCategories: ProductCategory.predefined,
      now: () => DateTime(2026, 11, 20, 9),
    );
  });

  tearDown(() => controller.dispose());

  Future<void> pumpHost(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(home: _ScannerHost(controller: controller)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openScanner(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('open-scanner')));
    await tester.pumpAndSettle();
  }

  Future<void> submitManualBarcode(WidgetTester tester, String barcode) async {
    await tester.tap(find.byKey(const Key('barcode-manual-entry-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('barcode-manual-field')),
      barcode,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('barcode-manual-submit')));
    await tester.pumpAndSettle();
  }

  testWidgets('known barcode shows product details and add returns it', (
    WidgetTester tester,
  ) async {
    await pumpHost(tester);
    await openScanner(tester);

    // Spaces and hyphens normalize to the stored barcode.
    await submitManualBarcode(tester, ' 590-123 456 ');

    expect(find.byKey(const Key('barcode-result-title')), findsOneWidget);
    expect(find.text('Product found'), findsOneWidget);
    expect(find.text('Whole Milk · Fresh Co'), findsOneWidget);
    expect(find.byKey(const Key('barcode-add-button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('barcode-add-button')));
    await tester.pumpAndSettle();

    expect(find.text('result:590123456:p1:false'), findsOneWidget);
  });

  testWidgets('unknown barcode opens registration with normalized barcode', (
    WidgetTester tester,
  ) async {
    await pumpHost(tester);
    await openScanner(tester);

    await submitManualBarcode(tester, ' 999-888 777 ');

    expect(find.text('Barcode not registered'), findsOneWidget);
    expect(find.byKey(const Key('barcode-register-button')), findsOneWidget);
    expect(find.byKey(const Key('barcode-add-button')), findsNothing);

    await tester.tap(find.byKey(const Key('barcode-register-button')));
    await tester.pumpAndSettle();

    expect(find.byType(ProductFormSheet), findsOneWidget);
    final TextFormField barcodeField = tester.widget<TextFormField>(
      find.byKey(const Key('product-barcode-field')),
    );
    expect(barcodeField.controller?.text, '999888777');
  });

  testWidgets('archived barcode restores the product before returning it', (
    WidgetTester tester,
  ) async {
    await pumpHost(tester);
    await openScanner(tester);

    await submitManualBarcode(tester, '111-222333');

    expect(find.text('Archived product found'), findsOneWidget);
    expect(find.byKey(const Key('barcode-restore-button')), findsOneWidget);
    expect(find.byKey(const Key('barcode-add-button')), findsNothing);

    await tester.tap(find.byKey(const Key('barcode-restore-button')));
    await tester.pumpAndSettle();

    expect(find.text('result:111222333:p2:false'), findsOneWidget);
    expect(controller.findProduct('p2')?.isArchived, isFalse);
    expect(controller.archivedProducts, isEmpty);
    expect(controller.activeProducts.map((Product p) => p.id), contains('p2'));
  });
}
