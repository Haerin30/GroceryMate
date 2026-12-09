import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/router/app_destination.dart';
import '../../../app/router/app_routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/widgets/app_floating_nav_bar.dart';
import '../../../app/widgets/app_navigation_drawer.dart';
import '../../../core/utils/php_currency_formatter.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../products/data/product_repository.dart';
import '../../products/domain/product.dart';
import '../../products/domain/product_input.dart';
import '../../products/state/product_controller.dart';
import '../../scanner/domain/barcode_scan_result.dart';
import '../../scanner/presentation/barcode_scanner_screen.dart';
import '../data/grocery_list_repository.dart';
import '../domain/grocery_category.dart';
import '../domain/grocery_list.dart';
import '../domain/grocery_list_item.dart';
import '../domain/grocery_list_item_input.dart';
import '../domain/grocery_list_query.dart';
import '../state/grocery_list_controller.dart';
import 'widgets/active_list_picker_sheet.dart';
import 'widgets/grocery_item_form_sheet.dart';
import 'widgets/grocery_list_card.dart';
import 'widgets/grocery_list_form_sheet.dart';
import 'widgets/quick_calculator_sheet.dart';
import 'widgets/speed_dial_fab.dart';

/// First screen of the app. It renders repository-backed lists and owns the
/// create/edit/delete/status flows.
class GroceryListsScreen extends StatefulWidget {
  const GroceryListsScreen({
    super.key,
    this.controller,
    this.repository,
    this.productController,
    this.productRepository,
    this.enableScannerCamera = true,
    this.now,
  });

  /// Optional so tests can inject a controller with deterministic data/time.
  final GroceryListController? controller;

  /// Production persistence boundary; ignored when [controller] is supplied.
  final GroceryListRepository? repository;

  /// Optional so tests can inject catalog products for Home barcode scanning.
  final ProductController? productController;

  /// Used to keep archived-product totals fresh across screens.
  final ProductRepository? productRepository;

  /// Camera is enabled in the app; tests can disable it for deterministic scan
  /// and manual barcode lookup coverage.
  final bool enableScannerCamera;

  /// Optional clock override so tests can verify double-back exit timing.
  final DateTime Function()? now;

  @override
  State<GroceryListsScreen> createState() => _GroceryListsScreenState();
}

class _GroceryListsScreenState extends State<GroceryListsScreen> {
  static const Duration _sectionAnimationDuration = Duration(milliseconds: 220);
  static const Duration _doubleBackExitWindow = Duration(seconds: 2);

  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  final TextEditingController _searchController = TextEditingController();

  late final GroceryListController _controller =
      widget.controller ??
      GroceryListController(
        repository: widget.repository,
        productRepository: widget.productRepository,
      );
  late final ProductController _productController =
      widget.productController ??
      ProductController(repository: widget.productRepository);

  GroceryListFilter _filter = GroceryListFilter.all;
  String _categoryId = allCategoriesFilter;
  GroceryListSort _sort = GroceryListSort.recentlyUpdated;
  String _searchQuery = '';
  bool _categoriesExpanded = true;
  bool _speedDialOpen = false;
  DateTime? _lastBackPressedAt;

  List<String> get _categoryIds => <String>[
    allCategoriesFilter,
    GroceryCategory.noneId,
    for (final GroceryCategory category in _controller.availableCategories)
      category.id,
  ];

  String _categoryLabel(String id) {
    if (id == allCategoriesFilter) return 'All categories';
    if (id == GroceryCategory.noneId) return 'No category';
    for (final GroceryCategory category in _controller.availableCategories) {
      if (category.id == id) return category.name;
    }
    return 'All categories';
  }

  List<GroceryList> get _visibleLists {
    final List<GroceryList> queried = queryGroceryLists(
      _controller.lists,
      status: _filter,
      categoryId: _categoryId,
      sort: _sort,
    );
    final String needle = _searchQuery.trim().toLowerCase();
    if (needle.isEmpty) return queried;
    return queried.where((GroceryList list) {
      final String title = list.title.toLowerCase();
      final String category = (list.category?.name ?? '').toLowerCase();
      return title.contains(needle) || category.contains(needle);
    }).toList();
  }

  void _showMessage(String message, {VoidCallback? onUndo}) {
    if (!mounted) return;
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 4),
          action: onUndo == null
              ? null
              : SnackBarAction(label: 'Undo', onPressed: onUndo),
        ),
      );
  }

  Future<GroceryList?> _openForm({GroceryList? list}) async {
    GroceryList? created;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext context) => GroceryListFormSheet(
        controller: _controller,
        list: list,
        onSubmit:
            ({
              required String title,
              GroceryCategory? category,
              required double? budget,
              String? newCategoryName,
            }) async {
              if (list == null) {
                created = await _controller.addList(
                  title: title,
                  category: category,
                  budget: budget,
                  newCategoryName: newCategoryName,
                );
                _showMessage('List created.');
              } else {
                await _controller.updateList(
                  list.id,
                  title: title,
                  category: category,
                  budget: budget,
                  newCategoryName: newCategoryName,
                );
                _showMessage('List updated.');
              }
            },
      ),
    );
    return created;
  }

  List<GroceryList> get _activeLists => queryGroceryLists(
    _controller.lists,
    status: GroceryListFilter.active,
    categoryId: allCategoriesFilter,
    sort: GroceryListSort.recentlyUpdated,
  );

  static String _formatQuantity(double value) {
    final String text = value.toStringAsFixed(3);
    return text
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  void _showOpenListSnackBar(String message, String listId) {
    if (!mounted) return;
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'Open',
            onPressed: () {
              if (!mounted) return;
              Navigator.of(context)
                  .pushNamed(AppRoutes.groceryListDetail, arguments: listId);
            },
          ),
        ),
      );
  }

  /// Resolves an Active target list using the shared 0 / 1 / 2+ Active list
  /// flow. Completed and Archived lists are strictly excluded.
  Future<GroceryList?> _resolveTargetActiveList({
    required String title,
    String? subtitle,
    String? secondaryActionLabel,
    void Function()? onSecondaryAction,
  }) async {
    final List<GroceryList> activeLists = _activeLists;
    if (activeLists.length == 1) {
      return activeLists.single;
    }

    final ActiveListPickResult? pick =
        await showModalBottomSheet<ActiveListPickResult>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (BuildContext context) => ActiveListPickerSheet(
            activeLists: activeLists,
            title: title,
            subtitle: subtitle,
            secondaryActionLabel: secondaryActionLabel,
          ),
        );
    if (!mounted || pick == null) return null;

    return switch (pick) {
      ActiveListSelected(:final GroceryList list) => list,
      CreateNewActiveListRequested() => await _openForm(),
      KeepInCatalogOnly() => () {
        onSecondaryAction?.call();
        return null;
      }(),
    };
  }

  Future<void> _openItemFormForList(
    GroceryList targetList, {
    Product? product,
    int? initialEstimatedPriceCentavos,
  }) async {
    bool added = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext context) => GroceryItemFormSheet(
        listId: targetList.id,
        product: product,
        initialEstimatedPriceCentavos: initialEstimatedPriceCentavos,
        productController: _productController,
        onSubmit:
            (GroceryListItemInput input, ProductInput? catalogProduct) async {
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
              await _controller.addItem(finalInput);
              added = true;
            },
      ),
    );
    if (added && mounted) {
      _showOpenListSnackBar('Added to "${targetList.title}".', targetList.id);
    }
  }

  Future<void> _openHomeBarcodeScan() async {
    final List<GroceryList> initialActive = _activeLists;
    final String addLabel = initialActive.length == 1
        ? 'Add to ${initialActive.single.title}'
        : 'Add to list';

    final BarcodeScanResult? result = await Navigator.of(context)
        .push<BarcodeScanResult>(
          MaterialPageRoute<BarcodeScanResult>(
            builder: (_) => BarcodeScannerScreen(
              productController: _productController,
              enableCamera: widget.enableScannerCamera,
              addActionLabel: addLabel,
              secondaryDismissLabel: 'Catalog only',
            ),
          ),
        );
    final Product? product = result?.product;
    if (!mounted || product == null) return;
    if (product.isArchived) {
      _showMessage('Restore this product before adding it.');
      return;
    }

    final GroceryList? targetList = await _resolveTargetActiveList(
      title: 'Add to grocery list',
      subtitle: product.name,
      secondaryActionLabel: 'Keep in Catalog only',
      onSecondaryAction: () =>
          _showMessage('${product.name} kept in Product Catalog.'),
    );
    if (!mounted || targetList == null) return;

    try {
      final GroceryListItem? existing = await _controller
          .incrementProductItemQuantity(targetList.id, product.id);
      if (existing != null) {
        _showOpenListSnackBar(
          'Quantity updated: ${existing.name} '
          '×${_formatQuantity(existing.quantity)} in "${targetList.title}".',
          targetList.id,
        );
        return;
      }
    } catch (error) {
      _showMessage('Could not update item quantity: $error');
      return;
    }

    await _openItemFormForList(targetList, product: product);
  }

  Future<void> _openQuickCalculator() async {
    final int? centavos = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext context) => const QuickCalculatorSheet(),
    );
    if (!mounted || centavos == null || centavos <= 0) return;

    final GroceryList? targetList = await _resolveTargetActiveList(
      title: 'Add item to grocery list',
      subtitle:
          'Estimated unit price: ${PhpCurrencyFormatter.formatCentavos(centavos)}',
    );
    if (!mounted || targetList == null) return;

    await _openItemFormForList(
      targetList,
      initialEstimatedPriceCentavos: centavos,
    );
  }

  Future<void> _confirmDelete(GroceryList list) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Delete list?'),
        content: Text(
          '“${list.title}” will be removed from your lists. '
          'This cannot be undone.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await _controller.deleteList(list.id);
    _showMessage('List deleted.');
  }

  Future<void> _duplicateList(GroceryList list) async {
    try {
      final GroceryList? copy = await _controller.duplicateList(list.id);
      if (!mounted) return;
      if (copy == null) {
        _showMessage('Could not duplicate list.');
        return;
      }
      final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
        context,
      );
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Duplicated "${list.title}" as "${copy.title}".'),
            duration: const Duration(seconds: 4),
            action: SnackBarAction(
              label: 'Open',
              onPressed: () {
                if (!mounted) return;
                Navigator.of(context)
                    .pushNamed(AppRoutes.groceryListDetail, arguments: copy.id);
              },
            ),
          ),
        );
    } catch (error) {
      if (mounted) _showMessage('Could not duplicate list: $error');
    }
  }

  /// Returns `true` only when the repository accepted the new status, so a
  /// failed swipe can animate back instead of leaving a false success message.
  Future<bool> _changeStatus(GroceryList list, GroceryListStatus status) async {
    final GroceryListStatus previousStatus = list.status;
    try {
      final GroceryList? updated = await _controller.setStatus(list.id, status);
      if (updated == null) {
        _showMessage('Could not update status.');
        return false;
      }
      _showMessage(
        'Marked as ${status.label.toLowerCase()}.',
        onUndo: () => _undoStatus(updated.id, previousStatus),
      );
      return true;
    } catch (_) {
      _showMessage('Could not update status.');
      return false;
    }
  }

  Future<void> _undoStatus(String id, GroceryListStatus previousStatus) async {
    try {
      final GroceryList? restored = await _controller.setStatus(
        id,
        previousStatus,
      );
      if (restored == null) {
        _showMessage('Could not restore status.');
        return;
      }
      _showMessage('Status restored.');
    } catch (_) {
      _showMessage('Could not restore status.');
    }
  }

  Widget _categorySection(ThemeData theme) {
    final String compactLabel = _categoryLabel(_categoryId);
    final bool disableAnimations = MediaQuery.disableAnimationsOf(context);
    final Duration sectionDuration = disableAnimations
        ? Duration.zero
        : _sectionAnimationDuration;
    final Widget categoryContent = _categoriesExpanded
        ? KeyedSubtree(
            key: const ValueKey<String>('categories-expanded'),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: <Widget>[
                  for (final String id in _categoryIds)
                    ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      label: Text(_categoryLabel(id)),
                      selected: _categoryId == id,
                      onSelected: (_) => setState(() => _categoryId = id),
                    ),
                ],
              ),
            ),
          )
        : const SizedBox(
            key: ValueKey<String>('categories-collapsed'),
            width: double.infinity,
            height: 0,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          button: true,
          label: _categoriesExpanded
              ? 'Collapse categories'
              : 'Expand categories',
          child: InkWell(
            key: const Key('category-section-toggle'),
            onTap: () =>
                setState(() => _categoriesExpanded = !_categoriesExpanded),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
                child: Row(
                  children: <Widget>[
                    Text(
                      'Categories',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _categoriesExpanded ? '' : compactLabel,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    AnimatedRotation(
                      duration: sectionDuration,
                      curve: Curves.easeInOut,
                      turns: _categoriesExpanded ? 0.5 : 0,
                      child: const Icon(Icons.expand_more, size: 20),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        ClipRect(
          child: disableAnimations
              ? categoryContent
              : AnimatedSize(
                  duration: _sectionAnimationDuration,
                  curve: Curves.easeInOut,
                  alignment: Alignment.topCenter,
                  child: AnimatedSwitcher(
                    duration: _sectionAnimationDuration,
                    switchInCurve: Curves.easeOut,
                    switchOutCurve: Curves.easeIn,
                    // AnimatedSize owns height. Animating Align.heightFactor here
                    // too makes the two animations fight over the same dimension and
                    // can leave the chips clipped at zero height after a toggle.
                    transitionBuilder: (
                      Widget child,
                      Animation<double> animation,
                    ) => FadeTransition(opacity: animation, child: child),
                    child: categoryContent,
                  ),
                ),
        ),
      ],
    );
  }

  void _handleDestinationSelected(AppDestination destination) {
    if (_speedDialOpen) {
      setState(() => _speedDialOpen = false);
    }
    AppRoutes.navigateFromDrawer(
      context,
      destination: destination,
      currentDestination: AppDestination.groceryLists,
    );
  }

  void _handleDirectDestinationSelected(AppDestination destination) {
    if (_speedDialOpen) {
      setState(() => _speedDialOpen = false);
    }
    AppRoutes.navigateToDestination(
      context,
      destination: destination,
      currentDestination: AppDestination.groceryLists,
    );
  }

  Widget _heroSummaryCard(ThemeData theme) {
    final List<GroceryList> activeLists = _activeLists;
    final int activeEstimatedCentavos = activeLists.fold<int>(
      0,
      (int sum, GroceryList list) => sum + list.estimatedTotalCentavos,
    );
    final int activeBudgetCentavos = activeLists.fold<int>(0, (
      int sum,
      GroceryList list,
    ) {
      final double? budget = list.budget;
      if (budget == null) return sum;
      return sum + (budget * 100).round();
    });
    final bool hasBudget = activeLists.any(
      (GroceryList list) => list.budget != null,
    );
    final Color heroBg = AppTheme.heroSurface(theme);

    return Container(
      key: const Key('home-hero-summary-card'),
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: BoxDecoration(
        color: heroBg,
        borderRadius: BorderRadius.circular(24),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(
              alpha: theme.brightness == Brightness.light ? 0.12 : 0.32,
            ),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Active Estimated Spending',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.72),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        PhpCurrencyFormatter.formatCentavos(
                          activeEstimatedCentavos,
                        ),
                        key: const Key('home-hero-estimated-total'),
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${activeLists.length} active '
                      '${activeLists.length == 1 ? 'list' : 'lists'}'
                      '${hasBudget ? ' · Budget ${PhpCurrencyFormatter.formatCentavos(activeBudgetCentavos)}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.white.withValues(alpha: 0.68),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                key: const Key('home-hero-new-list-button'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.ink,
                  minimumSize: const Size(0, 36),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                ),
                onPressed: () => _openForm(),
                child: const Text('New List'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
                  key: const Key('home-hero-scan-button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.ink,
                    minimumSize: const Size(0, 40),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  onPressed: _openHomeBarcodeScan,
                  icon: const Icon(Icons.barcode_reader, size: 17),
                  label: const Text(
                    'Scan Barcode',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  key: const Key('home-hero-calc-button'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: AppColors.ink,
                    minimumSize: const Size(0, 40),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                  onPressed: _openQuickCalculator,
                  icon: const Icon(Icons.calculate_outlined, size: 17),
                  label: const Text(
                    'Calculator',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _searchPillBar(ThemeData theme) {
    final ColorScheme colors = theme.colorScheme;
    final bool hasSearch = _searchQuery.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: <Widget>[
          Expanded(
            child: TextField(
              key: const Key('grocery-list-search-field'),
              controller: _searchController,
              onChanged: (String value) => setState(() => _searchQuery = value),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search lists',
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: colors.onSurfaceVariant,
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 40,
                  minHeight: 40,
                ),
                suffixIcon: hasSearch
                    ? IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(color: colors.outlineVariant),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(color: colors.outlineVariant),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(color: colors.primary, width: 1.5),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: _categoriesExpanded
                ? 'Hide category filters'
                : 'Show category filters',
            child: Material(
              color: colors.primary,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () =>
                    setState(() => _categoriesExpanded = !_categoriesExpanded),
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: Icon(
                    Icons.tune_rounded,
                    color: colors.onPrimary,
                    size: 18,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _handleBackPop(bool didPop, Object? result) {
    if (didPop) return;

    // Priority 1: Close the navigation drawer if it is open.
    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      _scaffoldKey.currentState!.closeDrawer();
      return;
    }

    // Priority 2: Collapse the expandable SpeedDialFab if it is open.
    if (_speedDialOpen) {
      setState(() => _speedDialOpen = false);
      return;
    }

    // Fallback for any non-root instance: pop normally.
    if (!(ModalRoute.of(context)?.isFirst ?? true)) {
      Navigator.of(context).pop();
      return;
    }

    // Priority 3: Double-back within 2 seconds exits the app.
    final DateTime now = (widget.now ?? DateTime.now)();
    final DateTime? lastPress = _lastBackPressedAt;
    if (lastPress != null &&
        now.difference(lastPress) <= _doubleBackExitWindow) {
      _lastBackPressedAt = null;
      ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
      SystemNavigator.pop();
      return;
    }

    _lastBackPressedAt = now;
    final ScaffoldMessengerState? messenger = ScaffoldMessenger.maybeOf(
      context,
    );
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Press back again to exit'),
          duration: _doubleBackExitWindow,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (BuildContext context, Widget? child) {
        final ThemeData theme = Theme.of(context);
        final List<GroceryList> visibleLists = _visibleLists;

        return PopScope(
          canPop: false,
          onPopInvokedWithResult: _handleBackPop,
          child: Scaffold(
            key: _scaffoldKey,
            extendBody: true,
            appBar: AppBar(
              leadingWidth: 64,
              leading: Builder(
                builder: (BuildContext context) => Center(
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerLow,
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.menu, size: 20),
                      tooltip: 'Open navigation menu',
                      onPressed: () {
                        if (_speedDialOpen) {
                          setState(() => _speedDialOpen = false);
                        }
                        Scaffold.of(context).openDrawer();
                      },
                    ),
                  ),
                ),
              ),
              title: const Text('Grocery Lists'),
              actions: <Widget>[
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
                      key: const Key('home-statistics-shortcut'),
                      padding: EdgeInsets.zero,
                      icon: const Icon(Icons.bar_chart_rounded, size: 20),
                      tooltip: 'Open Statistics',
                      onPressed: () => _handleDirectDestinationSelected(
                        AppDestination.statistics,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            drawer: AppNavigationDrawer(
              selectedDestination: AppDestination.groceryLists,
              onDestinationSelected: _handleDestinationSelected,
            ),
            body: Stack(
              children: <Widget>[
                SafeArea(
                  top: false,
                  child: CustomScrollView(
                    slivers: <Widget>[
                      SliverToBoxAdapter(child: _heroSummaryCard(theme)),
                      SliverToBoxAdapter(child: _searchPillBar(theme)),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 8, 2),
                          child: Row(
                            children: <Widget>[
                              Text(
                                'Your lists',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${visibleLists.length} lists',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: PopupMenuButton<GroceryListSort>(
                                    tooltip: 'Sort lists',
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 8,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: <Widget>[
                                          Icon(
                                            Icons.sort_rounded,
                                            size: 18,
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              _sort.label,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.labelMedium
                                                  ?.copyWith(
                                                    color: theme
                                                        .colorScheme
                                                        .onSurfaceVariant,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    onSelected: (GroceryListSort value) =>
                                        setState(() => _sort = value),
                                    itemBuilder: (BuildContext context) =>
                                        <PopupMenuEntry<GroceryListSort>>[
                                          for (final GroceryListSort option
                                              in GroceryListSort.values)
                                            PopupMenuItem<GroceryListSort>(
                                              value: option,
                                              child: Text(option.label),
                                            ),
                                        ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Row(
                            children: <Widget>[
                              for (final GroceryListFilter filter
                                  in GroceryListFilter.values)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  child: ChoiceChip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(filter.label),
                                    selected: _filter == filter,
                                    onSelected: (_) =>
                                        setState(() => _filter = filter),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(child: _categorySection(theme)),
                      if (visibleLists.isEmpty)
                        SliverFillRemaining(
                          hasScrollBody: false,
                          child: EmptyStateView(
                            icon: Icons.shopping_cart_outlined,
                            title: _controller.lists.isEmpty
                                ? 'No lists yet'
                                : 'No lists here yet',
                            message: _controller.lists.isEmpty
                                ? 'Tap + to add your first grocery list.'
                                : 'Try another search, filter, or category.',
                          ),
                        )
                      else
                        SliverList(
                          delegate: SliverChildBuilderDelegate((
                            BuildContext context,
                            int index,
                          ) {
                            final GroceryList list = visibleLists[index];
                            // The id alone is the key. The card keeps its own
                            // gesture state keyed by this stable identity.
                            return GroceryListCard(
                              key: ValueKey<String>('grocery-list-${list.id}'),
                              groceryList: list,
                              isDuplicating: _controller.isDuplicating,
                              onTap: () => Navigator.of(context).pushNamed(
                                AppRoutes.groceryListDetail,
                                arguments: list.id,
                              ),
                              onEdit: () => _openForm(list: list),
                              onDuplicate: () => _duplicateList(list),
                              onDelete: () => _confirmDelete(list),
                              onStatusChanged: (GroceryListStatus status) =>
                                  _changeStatus(list, status),
                            );
                          }, childCount: visibleLists.length),
                        ),
                      const SliverPadding(
                        padding: EdgeInsets.only(bottom: 112),
                      ),
                    ],
                  ),
                ),
                if (_speedDialOpen)
                  Positioned.fill(
                    child: GestureDetector(
                      key: const Key('home-speed-dial-scrim'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _speedDialOpen = false),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: 1),
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : _sectionAnimationDuration,
                        builder:
                            (BuildContext context, double value, Widget? _) {
                              return ColoredBox(
                                color: theme.colorScheme.scrim.withValues(
                                  alpha: 0.32 * value,
                                ),
                              );
                            },
                      ),
                    ),
                  ),
              ],
            ),
            bottomNavigationBar: AppFloatingNavBar(
              selectedDestination: AppDestination.groceryLists,
              onDestinationSelected: _handleDirectDestinationSelected,
            ),
            floatingActionButton: SpeedDialFab(
              isOpen: _speedDialOpen,
              onToggle: () => setState(() => _speedDialOpen = !_speedDialOpen),
              onClose: () => setState(() => _speedDialOpen = false),
              actions: <SpeedDialAction>[
                SpeedDialAction(
                  key: const Key('speed-dial-action-add-list'),
                  heroTag: 'home-fab-add-list',
                  label: 'Add List',
                  icon: Icons.add,
                  onPressed: () => _openForm(),
                ),
                SpeedDialAction(
                  key: const Key('speed-dial-action-barcode-scan'),
                  heroTag: 'home-fab-barcode-scan',
                  label: 'Barcode Scan',
                  icon: Icons.barcode_reader,
                  onPressed: _openHomeBarcodeScan,
                ),
                SpeedDialAction(
                  key: const Key('speed-dial-action-quick-calculate'),
                  heroTag: 'home-fab-quick-calculate',
                  label: 'Quick Calculate',
                  icon: Icons.calculate,
                  onPressed: _openQuickCalculator,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    if (widget.controller == null) {
      _controller.dispose();
    }
    if (widget.productController == null) {
      _productController.dispose();
    }
    super.dispose();
  }
}
