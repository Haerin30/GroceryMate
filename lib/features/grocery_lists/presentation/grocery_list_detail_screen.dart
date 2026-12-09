import 'package:flutter/material.dart';

import '../../../app/router/app_routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/utils/php_currency_formatter.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../products/data/product_repository.dart';
import '../../products/domain/product.dart';
import '../../products/domain/product_input.dart';
import '../../products/state/product_controller.dart';
import '../../scanner/domain/barcode_scan_result.dart';
import '../../scanner/presentation/barcode_scanner_screen.dart';
import '../data/grocery_list_repository.dart';
import '../domain/grocery_list.dart';
import '../domain/grocery_list_input.dart';
import '../domain/grocery_list_item.dart';
import '../domain/grocery_list_item_input.dart';
import '../state/grocery_list_controller.dart';
import 'shopping_history_screen.dart';
import 'widgets/add_item_tabbed_sheet.dart';
import 'widgets/grocery_item_form_sheet.dart';
import 'widgets/grocery_list_item_row.dart';

/// Item checklist for one grocery list.
///
/// List-level status, filters, and swipe actions stay on [GroceryListsScreen];
/// this screen owns item editing, quantity changes, and item deletion.
class GroceryListDetailScreen extends StatefulWidget {
  const GroceryListDetailScreen({
    super.key,
    required this.listId,
    this.controller,
    this.repository,
    this.productController,
    this.productRepository,
    this.enableScannerCamera = true,
  });

  final String listId;
  final GroceryListController? controller;
  final GroceryListRepository? repository;
  final ProductController? productController;
  final ProductRepository? productRepository;

  /// Camera is enabled in the app; tests can disable it while still exercising
  /// the scanner result and duplicate-item flow.
  final bool enableScannerCamera;

  @override
  State<GroceryListDetailScreen> createState() =>
      _GroceryListDetailScreenState();
}

class _GroceryListDetailScreenState extends State<GroceryListDetailScreen> {
  late final GroceryListController _controller =
      widget.controller ??
      GroceryListController(
        repository: widget.repository,
        productRepository: widget.productRepository,
      );
  late final ProductController _productController =
      widget.productController ??
      ProductController(repository: widget.productRepository);
  late final Listenable _screenListenable = Listenable.merge(<Listenable>[
    _controller,
    _productController,
  ]);

  bool _isEditMode = false;

  GroceryList? get _list {
    for (final GroceryList list in _controller.lists) {
      if (list.id == widget.listId) return list;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _syncArchivedProducts();
    _productController.addListener(_syncArchivedProducts);
  }

  /// Keeps the controller's archived ids current even when a ProductController
  /// is injected by a test or a screen without a ProductRepository stream.
  void _syncArchivedProducts() {
    if (!mounted) return;
    _controller.setArchivedProductIds(
      _productController.archivedProducts.map((Product product) => product.id),
    );
  }

  @override
  void dispose() {
    _productController.removeListener(_syncArchivedProducts);
    if (widget.controller == null) _controller.dispose();
    if (widget.productController == null) _productController.dispose();
    super.dispose();
  }

  void _showMessage(
    String message, {
    VoidCallback? onUndo,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    if (!mounted) return;
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    final SnackBarAction? action = onUndo != null
        ? SnackBarAction(label: 'Undo', onPressed: onUndo)
        : (actionLabel != null && onAction != null
              ? SnackBarAction(label: actionLabel, onPressed: onAction)
              : null);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), action: action));
  }

  static String _formatQuantity(double value) {
    final String text = value.toStringAsFixed(3);
    return text
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  Future<void> _openAddItemSheet() async {
    final AddItemSheetResult? result =
        await showModalBottomSheet<AddItemSheetResult>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          useSafeArea: true,
          builder: (BuildContext context) => AddItemTabbedSheet(
            listId: widget.listId,
            productController: _productController,
            onSubmitCustomItem: (
              GroceryListItemInput input,
              ProductInput? catalogProduct,
            ) => _submitItem(input, catalogProduct),
          ),
        );
    if (!mounted || result == null) return;
    switch (result) {
      case AddItemCatalogSelected(:final Product product):
        if (product.isArchived) return;
        await _openItemForm(product: product);
      case AddItemStartScan():
        await _openScanner();
    }
  }

  Future<void> _openScanner() async {
    final BarcodeScanResult? result = await Navigator.of(context)
        .push<BarcodeScanResult>(
          MaterialPageRoute<BarcodeScanResult>(
            builder: (_) => BarcodeScannerScreen(
              productController: _productController,
              enableCamera: widget.enableScannerCamera,
            ),
          ),
        );
    final Product? product = result?.product;
    if (product == null) return;
    if (product.isArchived) {
      _showMessage('Restore this product before adding it.');
      return;
    }

    try {
      final GroceryListItem? existing = await _controller
          .incrementProductItemQuantity(widget.listId, product.id);
      if (existing != null) {
        _showMessage(
          'Quantity updated: ${existing.name} ×${_formatQuantity(existing.quantity)}.',
        );
        return;
      }
    } catch (error) {
      _showMessage('Could not update item quantity: $error');
      return;
    }

    await _openItemForm(product: product);
  }

  Future<void> _openItemForm({GroceryListItem? item, Product? product}) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext context) => GroceryItemFormSheet(
        listId: widget.listId,
        item: item,
        product: product,
        productController: _productController,
        onSubmit: (GroceryListItemInput input, ProductInput? catalogProduct) =>
            _submitItem(input, catalogProduct, editing: item),
        onDelete: item == null ? null : () => _deleteItem(item),
      ),
    );
    if (!mounted) return;
    if (_isEditMode) {
      setState(() => _isEditMode = false);
    }
  }

  Future<void> _submitItem(
    GroceryListItemInput input,
    ProductInput? catalogProduct, {
    GroceryListItem? editing,
  }) async {
    GroceryListItemInput finalInput = input;
    if (catalogProduct != null) {
      final Product created = await _productController.createProduct(
        catalogProduct,
      );
      finalInput = GroceryListItemInput.fromProduct(
        created,
        groceryListId: input.groceryListId,
        quantity: input.quantity,
        unit: input.unit,
        estimatedUnitPrice: input.estimatedUnitPrice,
        notes: input.notes,
      );
    }

    if (editing != null) {
      final GroceryListItem? updated = await _controller.updateItem(
        editing.id,
        finalInput,
      );
      if (updated == null) throw StateError('Item no longer exists');
    } else {
      await _controller.addItem(finalInput);
    }
  }

  void _toggleEditMode() {
    setState(() => _isEditMode = !_isEditMode);
  }

  Future<void> _openSelectedItem(GroceryListItem item) =>
      _openItemForm(item: item);

  Future<void> _changeQuantity(GroceryListItem item, double delta) async {
    try {
      final GroceryListItem? updated = await _controller.adjustItemQuantity(
        item.id,
        by: delta,
      );
      if (updated == null && mounted) {
        _showMessage('Item no longer available.');
      }
    } catch (error) {
      if (mounted) _showMessage('Could not update quantity: $error');
    }
  }

  Future<void> _toggleChecked(GroceryListItem item, bool checked) async {
    await _controller.setItemChecked(item.id, checked: checked);
  }

  Future<bool> _deleteItem(GroceryListItem item) async {
    final bool removed = await _controller.deleteItem(item.id);
    if (!mounted) return removed;
    if (!removed) {
      _showMessage('Item could not be removed.');
      return false;
    }
    _showMessage('Item removed.', onUndo: () => _restoreItem(item));
    return true;
  }

  Future<void> _restoreItem(GroceryListItem item) async {
    try {
      final GroceryListItem? restored = await _controller.restoreItem(item);
      if (!mounted) return;
      _showMessage(
        restored == null ? 'Item could not be restored.' : 'Item restored.',
      );
    } catch (error) {
      if (mounted) _showMessage('Could not restore item: $error');
    }
  }

  static String _dateTime(BuildContext context, DateTime value) {
    final MaterialLocalizations localizations = MaterialLocalizations.of(
      context,
    );
    return '${localizations.formatCompactDate(value)} · '
        '${TimeOfDay.fromDateTime(value).format(context)}';
  }

  void _openShoppingHistory() {
    if (!mounted) return;
    final NavigatorState navigator = Navigator.of(context);
    if (widget.controller != null) {
      navigator.pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => ShoppingHistoryScreen(
            controller: widget.controller,
            repository: widget.repository,
            productRepository: widget.productRepository,
          ),
        ),
        (Route<dynamic> route) => route.isFirst,
      );
      return;
    }
    navigator.pushNamedAndRemoveUntil(
      AppRoutes.shoppingHistory,
      (Route<dynamic> route) => route.isFirst,
    );
  }

  Future<void> _finishList(GroceryList list) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Finish grocery list?'),
        content: const Text(
          'Your checks stay exactly as they are. Unchecked items are kept and '
          'can be reviewed as unpurchased items in Shopping History.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Finish List'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      final GroceryList? finished = await _controller.completeList(list.id);
      if (!mounted) return;
      if (finished == null) {
        _showMessage('Could not finish this list.');
      } else {
        _showMessage(
          'List finished.',
          actionLabel: 'View History',
          onAction: _openShoppingHistory,
        );
      }
    } catch (error) {
      if (mounted) _showMessage('Could not finish this list: $error');
    }
  }

  Future<void> _duplicateList(GroceryList list) async {
    try {
      final GroceryList? copy = await _controller.duplicateList(list.id);
      if (!mounted) return;
      if (copy == null) {
        _showMessage('Could not create a new list.');
        return;
      }
      _showMessage('New list created: ${copy.title}');
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => GroceryListDetailScreen(
            listId: copy.id,
            controller: widget.controller,
            repository: widget.repository,
            productController: widget.productController,
            productRepository: widget.productRepository,
            enableScannerCamera: widget.enableScannerCamera,
          ),
        ),
      );
    } catch (error) {
      if (mounted) _showMessage('Could not create a new list: $error');
    }
  }

  Widget _detailHeaderCard(
    ThemeData theme,
    GroceryList list,
    List<GroceryListItem> items,
  ) {
    final ColorScheme colors = theme.colorScheme;
    final bool isCompleted = list.status == GroceryListStatus.completed;
    final bool isActive = list.status == GroceryListStatus.active;
    final int checkedCount = items
        .where((GroceryListItem item) => item.isChecked)
        .length;
    final int totalCount = items.length;
    final int estimatedCentavos = list.estimatedTotalCentavos;
    final int? budgetCentavos = GroceryListInput.budgetToCentavos(list.budget);
    final bool isOverBudget =
        budgetCentavos != null && estimatedCentavos > budgetCentavos;
    final int budgetDeltaCentavos = budgetCentavos == null
        ? 0
        : (isOverBudget
              ? estimatedCentavos - budgetCentavos
              : budgetCentavos - estimatedCentavos);
    final double budgetProgress = budgetCentavos == null
        ? 0
        : (budgetCentavos > 0
              ? (estimatedCentavos / budgetCentavos).clamp(0.0, 1.0)
              : (isOverBudget ? 1.0 : 0.0));

    final String subtitle = isCompleted
        ? 'Completed ${_dateTime(context, list.completedAt ?? list.updatedAt)}'
        : isActive
        ? 'Check items as you shop. Uncheck them if you change your mind.'
        : 'Archived list. Duplicate it to reuse its items.';

    final bool isDark = theme.brightness == Brightness.dark;
    final (Color badgeBg, Color badgeFg) = switch (list.status) {
      GroceryListStatus.active => (
        isDark ? const Color(0xFF1A3A28) : const Color(0xFFE7F6EC),
        isDark ? const Color(0xFF86EFAC) : const Color(0xFF15803D),
      ),
      GroceryListStatus.completed => (
        isDark ? const Color(0xFF1E3252) : const Color(0xFFE3EFFD),
        isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8),
      ),
      GroceryListStatus.archived => (
        isDark ? const Color(0xFF472026) : const Color(0xFFFDE8E8),
        isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C),
      ),
    };

    final double checkedRatio = totalCount == 0
        ? (isCompleted ? 1.0 : 0.0)
        : (checkedCount / totalCount).clamp(0.0, 1.0);
    final bool step1Done = totalCount > 0 || isCompleted;
    final bool step2Done = checkedCount > 0 || isCompleted;
    final bool step3Done = isCompleted;

    return Padding(
      key: const Key('grocery-list-progress-section'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: colors.outlineVariant.withValues(alpha: 0.7),
                  ),
                ),
                child: Icon(
                  isActive
                      ? Icons.shopping_bag_outlined
                      : isCompleted
                      ? Icons.check_circle_outline
                      : Icons.archive_outlined,
                  size: 18,
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Wrap(
                      spacing: 8,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          '${list.itemCount} '
                          '${list.itemCount == 1 ? 'item' : 'items'}',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                          ),
                        ),
                        Text(
                          '$checkedCount / $totalCount checked',
                          key: const Key('grocery-list-checked-progress'),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '${list.status.label}'
                      '${list.category == null ? '' : ' · ${list.category!.name}'}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  list.status.label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: badgeFg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _ShoppingStepper(
            step1Done: step1Done,
            step2Done: step2Done,
            step3Done: step3Done,
            progress: isCompleted ? 1.0 : (0.15 + checkedRatio * 0.7),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: Key(
                isActive
                    ? 'finish-grocery-list-button'
                    : 'duplicate-list-button-detail',
              ),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: isActive
                  ? (_controller.isCompleting ? null : () => _finishList(list))
                  : (_controller.isDuplicating
                        ? null
                        : () => _duplicateList(list)),
              icon: Icon(
                isActive ? Icons.checklist_rounded : Icons.copy_all,
                size: 18,
              ),
              label: Text(
                isActive
                    ? 'Finish Grocery List'
                    : 'Create New List from This List',
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: colors.outlineVariant.withValues(alpha: 0.7),
              ),
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: colors.outlineVariant.withValues(alpha: 0.55),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Estimated Spending',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            PhpCurrencyFormatter.formatCentavos(
                              estimatedCentavos,
                            ),
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: isOverBudget
                                  ? colors.error
                                  : colors.onSurface,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (budgetCentavos != null) ...<Widget>[
                    const SizedBox(height: 8),
                    Column(
                      key: const Key('grocery-list-budget-progress'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                'Budget: '
                                '${PhpCurrencyFormatter.formatCentavos(budgetCentavos)}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                            Text(
                              isOverBudget
                                  ? 'Over by '
                                        '${PhpCurrencyFormatter.formatCentavos(budgetDeltaCentavos)}'
                                  : 'Remaining: '
                                        '${PhpCurrencyFormatter.formatCentavos(budgetDeltaCentavos)}',
                              key: const Key('grocery-list-budget-status'),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: isOverBudget
                                    ? colors.error
                                    : colors.onSurface,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            key: const Key('grocery-list-budget-progress-bar'),
                            minHeight: 5,
                            value: budgetProgress,
                            color: isOverBudget ? colors.error : colors.primary,
                            backgroundColor: colors.surfaceContainerHighest,
                          ),
                        ),
                      ],
                    ),
                  ],
                  const Divider(height: 14),
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Text(
                        isActive ? 'Ready to shop' : 'Shopping complete',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _itemRow(
    GroceryListItem item,
    Set<String> archivedProductIds, {
    required bool readOnly,
  }) {
    return GroceryListItemRow(
      item: item,
      isArchived: item.isArchivedProduct(archivedProductIds),
      isEditMode: !readOnly && _isEditMode,
      readOnly: readOnly,
      onQuantityChanged: (double delta) => _changeQuantity(item, delta),
      onToggleChecked: (bool checked) => _toggleChecked(item, checked),
      onEdit: () => _openSelectedItem(item),
      onDelete: _deleteItem,
    );
  }

  List<Widget> _itemSlivers(
    ThemeData theme,
    List<GroceryListItem> items,
    Set<String> archivedProductIds, {
    required bool readOnly,
    required bool grouped,
  }) {
    if (!grouped) {
      if (items.isEmpty) {
        return <Widget>[
          const SliverFillRemaining(
            hasScrollBody: false,
            child: EmptyStateView(
              icon: Icons.shopping_basket_outlined,
              title: 'No items yet',
              message:
                  'Add a catalog product, scan a barcode, '
                  'or enter a quick custom item.',
            ),
          ),
        ];
      }
      return <Widget>[
        SliverList.builder(
          itemCount: items.length,
          itemBuilder: (BuildContext context, int index) =>
              _itemRow(items[index], archivedProductIds, readOnly: readOnly),
        ),
      ];
    }

    final List<GroceryListItem> purchased = items
        .where((GroceryListItem item) => item.isChecked)
        .toList();
    final List<GroceryListItem> unpurchased = items
        .where((GroceryListItem item) => !item.isChecked)
        .toList();

    return <Widget>[
      _historyGroupHeader(
        theme,
        'Purchased',
        purchased.length,
        'history-purchased-section',
      ),
      if (purchased.isEmpty)
        _historyGroupEmpty(theme, 'No purchased items.')
      else
        SliverList.builder(
          itemCount: purchased.length,
          itemBuilder: (BuildContext context, int index) =>
              _itemRow(purchased[index], archivedProductIds, readOnly: true),
        ),
      _historyGroupHeader(
        theme,
        'Unpurchased',
        unpurchased.length,
        'history-unpurchased-section',
      ),
      if (unpurchased.isEmpty)
        _historyGroupEmpty(theme, 'No unpurchased items.')
      else
        SliverList.builder(
          itemCount: unpurchased.length,
          itemBuilder: (BuildContext context, int index) =>
              _itemRow(unpurchased[index], archivedProductIds, readOnly: true),
        ),
    ];
  }

  Widget _historyGroupHeader(
    ThemeData theme,
    String title,
    int count,
    String key,
  ) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Row(
        children: <Widget>[
          Text(
            '$title ($count)',
            key: Key(key),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _historyGroupEmpty(ThemeData theme, String message) =>
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Text(
            message,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontStyle: FontStyle.italic,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return ListenableBuilder(
      listenable: _screenListenable,
      builder: (BuildContext context, Widget? child) {
        final GroceryList? list = _list;
        final bool readOnly =
            list == null || list.status != GroceryListStatus.active;
        final List<GroceryListItem> items = _controller.itemsForList(
          widget.listId,
        );
        final Set<String> archivedProductIds = _controller.archivedProductIds;
        return Scaffold(
          appBar: AppBar(
            centerTitle: true,
            leading: const BackButton(),
            title: Text(
              _isEditMode
                  ? 'Select item to edit'
                  : list?.title ?? 'Grocery List',
            ),
            actions: <Widget>[
              if (!_isEditMode && !readOnly)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerLow,
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      key: const Key('grocery-scan-button'),
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.barcode_reader, size: 20),
                      tooltip: 'Scan barcode',
                      onPressed: _openScanner,
                    ),
                  ),
                ),
              if (!readOnly)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerLow,
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      key: const Key('grocery-edit-items-button'),
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        _isEditMode ? Icons.close : Icons.edit_outlined,
                        size: 20,
                      ),
                      tooltip: _isEditMode ? 'Done editing' : 'Edit items',
                      onPressed: _toggleEditMode,
                    ),
                  ),
                ),
            ],
          ),
          body: list == null
              ? const EmptyStateView(
                  icon: Icons.error_outline,
                  title: 'List not found',
                  message: 'This grocery list is no longer available.',
                )
              : CustomScrollView(
                  slivers: <Widget>[
                    SliverToBoxAdapter(
                      child: _detailHeaderCard(theme, list, items),
                    ),
                    if (_isEditMode && !readOnly)
                      SliverToBoxAdapter(
                        child: Container(
                          margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: <Widget>[
                              const Icon(Icons.edit_note, size: 18),
                              const SizedBox(width: 8),
                              const Expanded(
                                child: Text('Select an item to edit'),
                              ),
                              TextButton(
                                key: const Key('grocery-edit-done-button'),
                                onPressed: _toggleEditMode,
                                child: const Text('Done'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ..._itemSlivers(
                      theme,
                      items,
                      archivedProductIds,
                      readOnly: readOnly,
                      grouped: list.status == GroceryListStatus.completed,
                    ),
                    const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
                  ],
                ),
          bottomNavigationBar: !readOnly && !_isEditMode
              ? SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Card(
                      key: const Key('grocery-add-item-card'),
                      color: AppTheme.heroSurface(theme),
                      elevation: 3,
                      shape: const StadiumBorder(),
                      clipBehavior: Clip.antiAlias,
                      margin: EdgeInsets.zero,
                      child: InkWell(
                        key: const Key('grocery-add-item-button'),
                        onTap: _openAddItemSheet,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: <Widget>[
                              const CircleAvatar(
                                radius: 18,
                                backgroundColor: Colors.white,
                                foregroundColor: AppColors.ink,
                                child: Icon(Icons.add, size: 20),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      'Add Item',
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    Text(
                                      'Custom item, catalog, or barcode scan',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: Colors.white.withValues(
                                              alpha: 0.72,
                                            ),
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              const Padding(
                                padding: EdgeInsets.only(right: 4),
                                child: Icon(
                                  Icons.keyboard_arrow_up_rounded,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              : null,
        );
      },
    );
  }
}

class _ShoppingStepper extends StatelessWidget {
  const _ShoppingStepper({
    required this.step1Done,
    required this.step2Done,
    required this.step3Done,
    required this.progress,
  });

  final bool step1Done;
  final bool step2Done;
  final bool step3Done;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final Color activeColor = colors.primary;
    final Color inactiveColor = colors.surfaceContainerHighest;

    return Column(
      children: <Widget>[
        SizedBox(
          height: 26,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              Positioned.fill(
                child: Align(
                  alignment: Alignment.center,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: progress.clamp(0.0, 1.0),
                        minHeight: 3,
                        color: activeColor,
                        backgroundColor: inactiveColor,
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  _StepperNode(done: step1Done),
                  _StepperNode(done: step2Done),
                  _StepperNode(done: step3Done),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              'Planned',
              style: theme.textTheme.labelSmall?.copyWith(
                color: step1Done ? colors.onSurface : colors.onSurfaceVariant,
                fontWeight: step1Done ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
            Text(
              'In Cart',
              style: theme.textTheme.labelSmall?.copyWith(
                color: step2Done ? colors.onSurface : colors.onSurfaceVariant,
                fontWeight: step2Done ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
            Text(
              'Finished',
              style: theme.textTheme.labelSmall?.copyWith(
                color: step3Done ? colors.onSurface : colors.onSurfaceVariant,
                fontWeight: step3Done ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StepperNode extends StatelessWidget {
  const _StepperNode({required this.done});

  final bool done;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: done ? colors.primary : colors.surfaceContainerHighest,
        shape: BoxShape.circle,
        border: Border.all(
          color: done ? colors.surface : colors.outlineVariant,
          width: 2,
        ),
      ),
      child: done ? Icon(Icons.check, size: 12, color: colors.onPrimary) : null,
    );
  }
}
