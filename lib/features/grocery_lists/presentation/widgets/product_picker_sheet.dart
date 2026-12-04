import 'package:flutter/material.dart';

import '../../../../shared/widgets/empty_state_view.dart';
import '../../../products/domain/product.dart';
import '../../../products/domain/product_query.dart';
import '../../../products/domain/product_unit.dart';
import '../../../products/state/product_controller.dart';

/// Read-only catalog picker used when adding an item.
///
/// It deliberately reads [ProductController.activeProducts], so archived
/// products can never be selected.
class ProductPickerSheet extends StatefulWidget {
  const ProductPickerSheet({
    super.key,
    required this.controller,
    this.embedded = false,
    this.onProductSelected,
  });

  final ProductController controller;

  /// True when embedded inside [AddItemTabbedSheet].
  final bool embedded;

  /// Optional selection callback; defaults to popping the current modal route
  /// with the chosen [Product].
  final ValueChanged<Product>? onProductSelected;

  @override
  State<ProductPickerSheet> createState() => _ProductPickerSheetState();
}

class _ProductPickerSheetState extends State<ProductPickerSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _search = '';
  String _categoryId = allProductCategoriesFilter;

  List<Product> get _results => queryProducts(
    widget.controller.activeProducts.where(
      (Product product) => !product.isArchived,
    ),
    search: _search,
    categoryId: _categoryId,
  );

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _selectProduct(Product product) {
    if (product.isArchived) return;
    final ValueChanged<Product>? callback = widget.onProductSelected;
    if (callback != null) {
      callback(product);
    } else {
      Navigator.of(context).pop(product);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (BuildContext context, Widget? child) {
        final List<Product> results = _results;
        final Widget listArea = results.isEmpty
            ? const EmptyStateView(
                icon: Icons.inventory_2_outlined,
                title: 'No matching products',
                message: 'Try another search or category.',
              )
            : ListView.builder(
                shrinkWrap: !widget.embedded,
                padding: const EdgeInsets.only(bottom: 16),
                itemCount: results.length,
                itemBuilder: (BuildContext context, int index) {
                  final Product product = results[index];
                  return ListTile(
                    key: Key('catalog-product-${product.id}'),
                    leading: const Icon(Icons.shopping_bag_outlined),
                    title: Text(product.name),
                    subtitle: Text(
                      <String>[
                        if (product.brand != null) product.brand!,
                        product.categoryName,
                        product.unit.label,
                      ].join(' · '),
                    ),
                    onTap: () => _selectProduct(product),
                  );
                },
              );

        final Widget content = Column(
          mainAxisSize: widget.embedded ? MainAxisSize.max : MainAxisSize.min,
          children: <Widget>[
            if (!widget.embedded)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: Text(
                  'Choose from Product Catalog',
                  style: theme.textTheme.titleLarge,
                ),
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, widget.embedded ? 16 : 0, 20, 0),
              child: TextField(
                key: const Key('grocery-product-search-field'),
                controller: _searchController,
                decoration: InputDecoration(
                  labelText: 'Search name or brand',
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: theme.colorScheme.surfaceContainerLowest,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (String value) => setState(() => _search = value),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      key: const Key('grocery-product-category-all'),
                      label: const Text('All'),
                      selected: _categoryId == allProductCategoriesFilter,
                      onSelected: (_) => setState(
                        () => _categoryId = allProductCategoriesFilter,
                      ),
                    ),
                  ),
                  for (final category in widget.controller.categories)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        key: Key('grocery-product-category-${category.id}'),
                        label: Text(category.name),
                        selected: _categoryId == category.id,
                        onSelected: (_) =>
                            setState(() => _categoryId = category.id),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            if (widget.embedded)
              Expanded(child: listArea)
            else
              Flexible(child: listArea),
          ],
        );

        return widget.embedded ? content : SafeArea(child: content);
      },
    );
  }
}
