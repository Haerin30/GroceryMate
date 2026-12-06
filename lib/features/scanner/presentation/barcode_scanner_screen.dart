import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../products/data/product_repository.dart';
import '../../products/domain/product.dart';
import '../../products/domain/product_unit.dart';
import '../../products/presentation/widgets/product_form_sheet.dart';
import '../../products/state/product_controller.dart';
import '../domain/barcode_scan_result.dart';

enum _LookupAction { add, register, done, cancel }

class _LookupOutcome {
  const _LookupOutcome(this.action, {this.product});

  final _LookupAction action;
  final Product? product;
}

/// Offline camera scanner with a manual-entry fallback.
///
/// Camera permission is requested by `mobile_scanner`; denial or unsupported
/// hardware is surfaced in [MobileScanner.errorBuilder] together with a manual
/// entry button. The `enableCamera` flag exists for deterministic widget tests.
class BarcodeScannerScreen extends StatefulWidget {
  const BarcodeScannerScreen({
    super.key,
    this.productRepository,
    this.productController,
    this.enableCamera = true,
    this.addActionLabel,
    this.secondaryDismissLabel,
  });

  final ProductRepository? productRepository;
  final ProductController? productController;

  /// Allows tests to exercise lookup and manual fallback without a camera.
  final bool enableCamera;

  /// Optional custom label for the primary add action (e.g. `"Add to Weekly"`
  /// when launched from Home with a single active list).
  final String? addActionLabel;

  /// Optional secondary action that closes the scanner without adding to a
  /// list (e.g. `"Catalog only"` when launched from Home).
  final String? secondaryDismissLabel;

  @override
  State<BarcodeScannerScreen> createState() => _BarcodeScannerScreenState();
}

class _BarcodeScannerScreenState extends State<BarcodeScannerScreen> {
  late final ProductController _products;
  late final bool _ownsProductController;
  final MobileScannerController _scannerController = MobileScannerController(
    formats: const <BarcodeFormat>[
      BarcodeFormat.ean13,
      BarcodeFormat.ean8,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
    ],
    detectionSpeed: DetectionSpeed.normal,
  );
  final TextEditingController _manualController = TextEditingController();

  String? _lastBarcode;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _ownsProductController = widget.productController == null;
    _products =
        widget.productController ??
        ProductController(repository: widget.productRepository);
  }

  @override
  void dispose() {
    _manualController.dispose();
    unawaited(_scannerController.dispose());
    if (_ownsProductController) _products.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  void _onDetect(BarcodeCapture capture) {
    if (_isProcessing) return;
    for (final Barcode barcode in capture.barcodes) {
      final String? normalized = BarcodeInput.normalize(
        barcode.rawValue ?? barcode.displayValue,
      );
      if (normalized == null) continue;
      if (!BarcodeInput.shouldProcess(
        normalized,
        lastBarcode: _lastBarcode,
        isProcessing: _isProcessing,
      )) {
        return;
      }

      _lastBarcode = normalized;
      _isProcessing = true;
      unawaited(_scannerController.stop());
      unawaited(_lookup(normalized));
      return;
    }
  }

  Future<void> _lookup(String barcode) async {
    Product? product;
    try {
      product = await _products.findByBarcode(barcode);
    } catch (error) {
      _showMessage('Could not look up barcode: $error');
      await _resumeScanner();
      return;
    }
    if (!mounted) return;

    final _LookupOutcome? outcome = await showModalBottomSheet<_LookupOutcome>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext context) => _BarcodeResultSheet(
        barcode: barcode,
        product: product,
        addActionLabel: widget.addActionLabel,
        secondaryDismissLabel: widget.secondaryDismissLabel,
      ),
    );
    if (!mounted) return;

    switch (outcome?.action) {
      case _LookupAction.add:
        Product? selected = outcome?.product;
        if (selected != null) {
          if (selected.isArchived) {
            try {
              selected = await _products.setArchived(
                selected.id,
                archived: false,
              );
            } catch (error) {
              _showMessage('Could not restore product: $error');
              await _resumeScanner();
              return;
            }
            if (!mounted) return;
            if (selected == null) {
              _showMessage('That product no longer exists.');
              await _resumeScanner();
              return;
            }
          }
          Navigator.of(context)
              .pop(BarcodeScanResult(barcode: barcode, product: selected));
          return;
        }
      case _LookupAction.register:
        await _openRegistration(barcode);
        return;
      case _LookupAction.done:
        Navigator.of(context).pop();
        return;
      case _LookupAction.cancel:
      case null:
        break;
    }
    await _resumeScanner();
  }

  Future<void> _openRegistration(String barcode) async {
    Product? created;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext context) => ProductFormSheet(
        controller: _products,
        initialBarcode: barcode,
        onSubmit: (input) async {
          created = await _products.createProduct(input);
        },
      ),
    );
    if (!mounted) return;
    if (created != null) {
      Navigator.of(context)
          .pop(BarcodeScanResult(barcode: barcode, product: created));
      return;
    }
    await _resumeScanner();
  }

  Future<void> _resumeScanner() async {
    _lastBarcode = null;
    if (!mounted) return;
    setState(() => _isProcessing = false);
    if (widget.enableCamera) {
      try {
        await _scannerController.start();
      } catch (_) {
        _showMessage('Camera is unavailable. Use manual barcode entry.');
      }
    }
  }

  Future<void> _openManualEntry() async {
    final String? entered = await showDialog<String>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Enter barcode manually'),
        content: TextField(
          key: const Key('barcode-manual-field'),
          controller: _manualController,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Barcode',
            border: OutlineInputBorder(),
          ),
          keyboardType: TextInputType.number,
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('barcode-manual-submit'),
            onPressed: () => Navigator.of(context).pop(_manualController.text),
            child: const Text('Look up'),
          ),
        ],
      ),
    );
    if (entered == null) return;
    final String? barcode = BarcodeInput.normalize(entered);
    if (barcode == null) {
      _showMessage('Enter a valid barcode.');
      return;
    }
    _lastBarcode = barcode;
    _isProcessing = true;
    await _lookup(barcode);
  }

  Widget _cameraUnavailable(MobileScannerException? exception) {
    final String message = switch (exception?.errorCode) {
      MobileScannerErrorCode.permissionDenied =>
        'Camera permission was denied. Enter the barcode manually.',
      MobileScannerErrorCode.unsupported =>
        'Camera scanning is unavailable on this device.',
      null => 'Camera is not ready.',
      _ => 'Camera could not start: ${exception!.errorCode.name}.',
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.no_photography, size: 48),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const Key('barcode-manual-entry-button'),
              onPressed: _openManualEntry,
              icon: const Icon(Icons.keyboard),
              label: const Text('Enter barcode manually'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScanner(BoxConstraints constraints) {
    final double width = constraints.maxWidth.isFinite
        ? constraints.maxWidth * 0.82
        : 320;
    final double height = constraints.maxHeight.isFinite
        ? (constraints.maxHeight * 0.32).clamp(140.0, 240.0)
        : 180;
    final Rect scanWindow = Rect.fromCenter(
      center: constraints.biggest.center(Offset.zero),
      width: width,
      height: height,
    );

    return MobileScanner(
      controller: _scannerController,
      scanWindow: scanWindow,
      onDetect: _onDetect,
      errorBuilder: (BuildContext context, MobileScannerException error) =>
          _cameraUnavailable(error),
      placeholderBuilder: (BuildContext context) =>
          const Center(child: CircularProgressIndicator()),
      overlayBuilder:
          (BuildContext context, BoxConstraints overlayConstraints) =>
              ScanWindowOverlay(
                controller: _scannerController,
                scanWindow: scanWindow,
                color: const Color(0x99000000),
                borderColor: Colors.greenAccent,
                borderRadius: BorderRadius.circular(12),
                borderWidth: 3,
              ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan barcode')),
      body: Column(
        children: <Widget>[
          Expanded(
            child: widget.enableCamera
                ? LayoutBuilder(
                    builder: (context, constraints) {
                      return Stack(
                        children: <Widget>[
                          _buildScanner(constraints),
                          const Positioned(
                            left: 0,
                            right: 0,
                            bottom: 16,
                            child: Center(
                              child: Text(
                                'Align an EAN-13, EAN-8, UPC-A, or UPC-E code',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  )
                : _cameraUnavailable(null),
          ),
          if (widget.enableCamera)
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: OutlinedButton.icon(
                  key: const Key('barcode-manual-entry-button'),
                  onPressed: _openManualEntry,
                  icon: const Icon(Icons.keyboard),
                  label: const Text('Enter barcode manually'),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BarcodeResultSheet extends StatelessWidget {
  const _BarcodeResultSheet({
    required this.barcode,
    required this.product,
    this.addActionLabel,
    this.secondaryDismissLabel,
  });

  final String barcode;
  final Product? product;
  final String? addActionLabel;
  final String? secondaryDismissLabel;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool known = product != null;
    final bool archived = product?.isArchived ?? false;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              known
                  ? archived
                        ? 'Archived product found'
                        : 'Product found'
                  : 'Barcode not registered',
              key: const Key('barcode-result-title'),
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            Text('Barcode: $barcode'),
            if (known) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                '${product!.name}${product!.brand == null ? '' : ' · ${product!.brand}'}',
                style: theme.textTheme.titleMedium,
              ),
              Text(
                '${product!.categoryName} · ${product!.unit.label}'
                '${archived ? ' · Archived' : ''}',
              ),
              if (archived)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Restore this product before adding it to a list.',
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
            ] else
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Register it in the Product Catalog to reuse it later. '
                  'This barcode will be filled in for you.',
                ),
              ),
            const SizedBox(height: 20),
            if (known && !archived)
              FilledButton.icon(
                key: const Key('barcode-add-button'),
                onPressed: () => Navigator.of(context)
                    .pop(_LookupOutcome(_LookupAction.add, product: product)),
                icon: const Icon(Icons.add_shopping_cart),
                label: Text(addActionLabel ?? 'Add to list'),
              ),
            if (known && archived)
              FilledButton.icon(
                key: const Key('barcode-restore-button'),
                onPressed: () => Navigator.of(context)
                    .pop(_LookupOutcome(_LookupAction.add, product: product)),
                icon: const Icon(Icons.unarchive),
                label: const Text('Restore and add'),
              ),
            if (!known)
              FilledButton.icon(
                key: const Key('barcode-register-button'),
                onPressed: () =>
                    Navigator.of(context)
                        .pop(const _LookupOutcome(_LookupAction.register)),
                icon: const Icon(Icons.inventory_2_outlined),
                label: const Text('Register product'),
              ),
            if (known && secondaryDismissLabel != null) ...<Widget>[
              const SizedBox(height: 8),
              OutlinedButton(
                key: const Key('barcode-catalog-only-button'),
                onPressed: () =>
                    Navigator.of(context)
                        .pop(const _LookupOutcome(_LookupAction.done)),
                child: Text(secondaryDismissLabel!),
              ),
            ],
            TextButton(
              onPressed: () =>
                  Navigator.of(context)
                      .pop(const _LookupOutcome(_LookupAction.cancel)),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}
