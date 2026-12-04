import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../products/domain/product.dart';
import '../../../products/state/product_controller.dart';
import 'grocery_item_form_sheet.dart';
import 'product_picker_sheet.dart';

/// Result returned when [AddItemTabbedSheet] hands off to a follow-up flow
/// (confirming a catalog product or launching the barcode scanner).
sealed class AddItemSheetResult {
  const AddItemSheetResult();
}

final class AddItemCatalogSelected extends AddItemSheetResult {
  const AddItemCatalogSelected(this.product);

  final Product product;
}

final class AddItemStartScan extends AddItemSheetResult {
  const AddItemStartScan();
}

/// Swipeable 3-tab Material 3 modal bottom sheet for adding an item to an
/// active grocery list.
///
/// Tabs are ordered strictly as:
/// 0. **Custom Item** (initial default page)
/// 1. **Catalog** (searchable non-archived product picker)
/// 2. **Scan Barcode** (explicit "Start Camera Scan" trigger — never auto-starts
///    the camera on swipe)
class AddItemTabbedSheet extends StatefulWidget {
  const AddItemTabbedSheet({
    super.key,
    required this.listId,
    required this.productController,
    required this.onSubmitCustomItem,
  });

  final String listId;
  final ProductController productController;
  final GroceryItemFormSubmit onSubmitCustomItem;

  @override
  State<AddItemTabbedSheet> createState() => _AddItemTabbedSheetState();
}

class _AddItemTabbedSheetState extends State<AddItemTabbedSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(
    length: 3,
    initialIndex: 0,
    vsync: this,
  );

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final double screenHeight = MediaQuery.sizeOf(context).height;
    final double keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final double maxAvailable = math.max(
      260.0,
      screenHeight - keyboardInset - 48,
    );
    final double sheetHeight = math.min(screenHeight * 0.80, maxAvailable);

    return Padding(
      padding: EdgeInsets.only(bottom: keyboardInset),
      child: SafeArea(
        top: false,
        child: SizedBox(
          key: const Key('add-item-tabbed-sheet'),
          height: sheetHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TabBar(
                key: const Key('add-item-tab-bar'),
                controller: _tabController,
                indicatorSize: TabBarIndicatorSize.tab,
                indicatorWeight: 3,
                indicatorColor: colors.primary,
                labelColor: colors.primary,
                unselectedLabelColor: colors.onSurfaceVariant,
                labelStyle: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                unselectedLabelStyle: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
                tabs: const <Tab>[
                  Tab(key: Key('add-item-tab-custom'), text: 'Custom Item'),
                  Tab(key: Key('add-item-tab-catalog'), text: 'Catalog'),
                  Tab(key: Key('add-item-tab-scan'), text: 'Scan Barcode'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  key: const Key('add-item-tab-view'),
                  controller: _tabController,
                  children: <Widget>[
                    GroceryItemFormSheet(
                      listId: widget.listId,
                      productController: widget.productController,
                      onSubmit: widget.onSubmitCustomItem,
                      embedded: true,
                    ),
                    ProductPickerSheet(
                      controller: widget.productController,
                      embedded: true,
                      onProductSelected: (Product product) {
                        if (product.isArchived) return;
                        Navigator.of(context)
                            .pop(AddItemCatalogSelected(product));
                      },
                    ),
                    _ScanBarcodeTabPage(
                      onStartScan: () =>
                          Navigator.of(context).pop(const AddItemStartScan()),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScanBarcodeTabPage extends StatelessWidget {
  const _ScanBarcodeTabPage({required this.onStartScan});

  final VoidCallback onStartScan;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    return SingleChildScrollView(
      key: const Key('add-item-scan-page'),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.barcode_reader,
              size: 40,
              color: colors.onPrimaryContainer,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Scan Product Barcode',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Scan a barcode offline using your camera or enter it manually. '
            'Scanning a product already in this list increments its quantity '
            'automatically.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            key: const Key('start-camera-scan-button'),
            onPressed: onStartScan,
            icon: const Icon(Icons.camera_alt_outlined),
            label: const Text('Start Camera Scan'),
          ),
        ],
      ),
    );
  }
}
