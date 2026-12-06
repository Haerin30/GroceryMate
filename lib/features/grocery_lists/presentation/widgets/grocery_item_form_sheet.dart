import 'package:flutter/material.dart';

import '../../../../core/utils/php_currency_formatter.dart';
import '../../../products/domain/product.dart';
import '../../../products/domain/product_category.dart';
import '../../../products/domain/product_input.dart';
import '../../../products/domain/product_unit.dart';
import '../../../products/state/product_controller.dart';
import '../../domain/grocery_list_item.dart';
import '../../domain/grocery_list_item_input.dart';
import '../../domain/grocery_list_item_money.dart';

typedef GroceryItemFormSubmit = Future<void> Function(
  GroceryListItemInput input,
  ProductInput? catalogProduct,
);

/// Form for quick custom items, catalog-derived items, and item edits.
///
/// A catalog product is only created from this form when the user explicitly
/// turns on "Also save to Product Catalog".
class GroceryItemFormSheet extends StatefulWidget {
  const GroceryItemFormSheet({
    super.key,
    required this.listId,
    required this.onSubmit,
    this.onDelete,
    this.item,
    this.product,
    this.initialName,
    this.initialEstimatedPriceCentavos,
    this.productController,
    this.embedded = false,
  });

  final String listId;
  final GroceryItemFormSubmit onSubmit;

  /// Optional non-swipe delete action when editing an existing active item.
  final Future<bool> Function()? onDelete;
  final GroceryListItem? item;
  final Product? product;
  final String? initialName;

  /// Optional prefilled unit price in integer PHP centavos (e.g. from Quick
  /// Calculate) when creating a new item.
  final int? initialEstimatedPriceCentavos;
  final ProductController? productController;

  /// True when rendered inside [AddItemTabbedSheet], which already owns the
  /// outer sheet header, [SafeArea], and keyboard inset padding.
  final bool embedded;

  @override
  State<GroceryItemFormSheet> createState() => _GroceryItemFormSheetState();
}

class _GroceryItemFormSheetState extends State<GroceryItemFormSheet> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _quantityController;
  late final TextEditingController _priceController;
  late final TextEditingController _notesController;

  late ProductUnit _unit;
  late String? _catalogCategoryId;
  bool _saveToCatalog = false;
  bool _saving = false;
  String? _formError;

  bool get _isEdit => widget.item != null;
  bool get _fromCatalog =>
      widget.product != null || widget.item?.productId != null;

  @override
  void initState() {
    super.initState();
    final GroceryListItem? item = widget.item;
    final Product? product = widget.product;
    _nameController = TextEditingController(
      text: item?.name ?? product?.name ?? widget.initialName ?? '',
    );
    _quantityController = TextEditingController(
      text: item == null ? '1' : _formatNumber(item.quantity),
    );
    final int? priceCentavos =
        GroceryListItemMoney.priceToCentavos(item?.estimatedUnitPrice) ??
        widget.initialEstimatedPriceCentavos;
    _priceController = TextEditingController(
      text: priceCentavos == null
          ? ''
          : PhpCurrencyFormatter.formatEditableCentavos(priceCentavos),
    );
    _notesController = TextEditingController(text: item?.notes ?? '');

    final String? unitValue = item?.unit ?? product?.unit.value;
    _unit = ProductUnitX.fromValue(unitValue ?? '') ?? ProductUnit.piece;
    final List<ProductCategory> categories =
        widget.productController?.categories ?? const <ProductCategory>[];
    _catalogCategoryId = categories.isEmpty ? null : categories.first.id;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _quantityController.dispose();
    _priceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  static String _formatNumber(double value) {
    final String text = value.toStringAsFixed(3);
    return text
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  InputDecoration _decoration(String label, {IconData? prefixIcon}) {
    return InputDecoration(
      labelText: label,
      prefixIcon: prefixIcon == null ? null : Icon(prefixIcon),
      filled: true,
      fillColor: Theme.of(context).colorScheme.surfaceContainerLowest,
      border: const OutlineInputBorder(),
    );
  }

  String? _validateName(String? value) {
    try {
      GroceryListItemInput.cleanName(value ?? '');
      return null;
    } catch (_) {
      return 'Enter an item name.';
    }
  }

  String? _validateQuantity(String? value) {
    final double? parsed = double.tryParse((value ?? '').trim());
    if (parsed == null) return 'Enter a quantity.';
    if (parsed < 1) return 'Quantity must be at least 1.';
    try {
      GroceryListItemInput.cleanQuantity(parsed);
      return null;
    } catch (_) {
      return 'Quantity must be at least 1.';
    }
  }

  String? _validatePrice(String? value) {
    try {
      PhpCurrencyFormatter.parseNonNegativeCentavos(value ?? '');
      return null;
    } on FormatException catch (error) {
      return error.message;
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() {
      _formError = null;
      _saving = true;
    });

    try {
      final double quantity = double.parse(_quantityController.text.trim());
      final int? priceCentavos = PhpCurrencyFormatter.parseNonNegativeCentavos(
        _priceController.text,
      );
      final double? price = GroceryListItemMoney.priceFromCentavos(
        priceCentavos,
      );
      final GroceryListItem? item = widget.item;
      final Product? product = widget.product;

      final GroceryListItemInput input = GroceryListItemInput(
        groceryListId: widget.listId,
        name: _nameController.text,
        quantity: quantity,
        unit: _unit,
        estimatedUnitPrice: price,
        notes: _notesController.text,
        isChecked: item?.isChecked ?? false,
        productId: item?.productId ?? product?.id,
        productNameSnapshot: item?.productNameSnapshot ?? product?.name,
        productBrandSnapshot: item?.productBrandSnapshot ?? product?.brand,
        unitSnapshot:
            item?.unitSnapshot ?? (product == null ? null : _unit.value),
      ).cleaned();

      ProductInput? catalogProduct;
      if (_saveToCatalog) {
        final String? categoryId = _catalogCategoryId;
        if (categoryId == null) {
          throw StateError('Choose a product category before saving.');
        }
        catalogProduct = ProductInput(
          name: input.name,
          categoryId: categoryId,
          unit: input.unit,
          notes: input.notes,
        );
      }

      await widget.onSubmit(input, catalogProduct);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) setState(() => _formError = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final Future<bool> Function()? onDelete = widget.onDelete;
    if (onDelete == null || _saving) return;
    setState(() {
      _formError = null;
      _saving = true;
    });

    try {
      final bool removed = await onDelete();
      if (removed && mounted) {
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (mounted) setState(() => _formError = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final List<ProductCategory> categories =
        widget.productController?.categories ?? const <ProductCategory>[];
    final bool showCatalogOption =
        !_isEdit && !_fromCatalog && widget.productController != null;

    final Widget scrollForm = SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        widget.embedded ? 16 : 12,
        20,
        widget.embedded ? 20 : MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (!widget.embedded) ...<Widget>[
              Text(
                _isEdit ? 'Edit item' : 'Add item',
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              if (_fromCatalog)
                Text(
                  'Catalog product · name and unit are snapshots',
                  style: theme.textTheme.bodySmall,
                ),
            ],
            if (_formError != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                _formError!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            if (!widget.embedded) const SizedBox(height: 16),
            TextFormField(
              key: const Key('grocery-item-name-field'),
              controller: _nameController,
              decoration: _decoration(
                'Item name',
                prefixIcon: Icons.shopping_basket_outlined,
              ),
              validator: _validateName,
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    key: const Key('grocery-item-quantity-field'),
                    controller: _quantityController,
                    decoration: _decoration('Quantity'),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: _validateQuantity,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: DropdownButtonFormField<ProductUnit>(
                    key: const Key('grocery-item-unit-field'),
                    initialValue: _unit,
                    decoration: _decoration('Unit'),
                    isExpanded: true,
                    items: <DropdownMenuItem<ProductUnit>>[
                      for (final ProductUnit unit in ProductUnit.values)
                        DropdownMenuItem<ProductUnit>(
                          value: unit,
                          child: Text(unit.label),
                        ),
                    ],
                    onChanged: (ProductUnit? value) =>
                        setState(() => _unit = value ?? ProductUnit.piece),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('grocery-item-price-field'),
              controller: _priceController,
              decoration: _decoration(
                'Estimated unit price (₱)',
                prefixIcon: Icons.currency_exchange,
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              validator: _validatePrice,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('grocery-item-notes-field'),
              controller: _notesController,
              decoration: _decoration(
                'Notes (optional)',
                prefixIcon: Icons.notes_outlined,
              ),
              maxLines: 3,
            ),
            if (showCatalogOption) ...<Widget>[
              const SizedBox(height: 12),
              SwitchListTile.adaptive(
                key: const Key('grocery-item-save-catalog-switch'),
                value: _saveToCatalog,
                title: const Text('Also save to Product Catalog'),
                subtitle: const Text('Optional — off by default'),
                onChanged: (bool value) =>
                    setState(() => _saveToCatalog = value),
              ),
              if (_saveToCatalog) ...<Widget>[
                DropdownButtonFormField<String>(
                  key: const Key('grocery-item-catalog-category-field'),
                  initialValue: _catalogCategoryId,
                  decoration: _decoration('Product category'),
                  items: <DropdownMenuItem<String>>[
                    for (final ProductCategory category in categories)
                      DropdownMenuItem<String>(
                        value: category.id,
                        child: Text(category.name),
                      ),
                  ],
                  onChanged: (String? value) =>
                      setState(() => _catalogCategoryId = value),
                ),
              ],
            ],
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                if (_isEdit && widget.onDelete != null) ...<Widget>[
                  TextButton.icon(
                    key: const Key('grocery-item-delete-button'),
                    style: TextButton.styleFrom(
                      foregroundColor: theme.colorScheme.error,
                    ),
                    onPressed: _saving ? null : _delete,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Delete'),
                  ),
                  const Spacer(),
                ],
                TextButton(
                  onPressed: _saving ? null : () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('grocery-item-save-button'),
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving…' : 'Save'),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (widget.embedded) {
      return scrollForm;
    }
    return SafeArea(child: scrollForm);
  }
}
