import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/router/app_destination.dart';
import '../../../app/router/app_routes.dart';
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

  List<GroceryList> get _visibleLists => queryGroceryLists(
    _controller.lists,
    status: _filter,
    categoryId: _categoryId,
    sort: _sort,
  );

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
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 2),
              child: Wrap(
                spacing: 6,
                children: <Widget>[
                  for (final String id in _categoryIds)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: ChoiceChip(
                        label: Text(_categoryLabel(id)),
                        selected: _categoryId == id,
                        onSelected: (_) => setState(() => _categoryId = id),
                      ),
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
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
                child: Row(
                  children: <Widget>[
                    Text(
                      'Categories',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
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
                      child: const Icon(Icons.expand_more),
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
            appBar: AppBar(
              leading: Builder(
                builder: (BuildContext context) => IconButton(
                  icon: const Icon(Icons.menu),
                  tooltip: 'Open navigation menu',
                  onPressed: () {
                    if (_speedDialOpen) {
                      setState(() => _speedDialOpen = false);
                    }
                    Scaffold.of(context).openDrawer();
                  },
                ),
              ),
              title: const Text('Grocery Lists'),
            ),
            drawer: AppNavigationDrawer(
              selectedDestination: AppDestination.groceryLists,
              onDestinationSelected: _handleDestinationSelected,
            ),
            body: Stack(
              children: <Widget>[
                SafeArea(
                  child: CustomScrollView(
                    slivers: <Widget>[
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                          child: Text(
                            'Your lists',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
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
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                          child: Row(
                            children: <Widget>[
                              Text(
                                '${visibleLists.length} lists',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const Spacer(),
                              Flexible(
                                child: PopupMenuButton<GroceryListSort>(
                                  tooltip: 'Sort lists',
                                  icon: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      const Icon(Icons.sort),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          _sort.label,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.labelLarge,
                                        ),
                                      ),
                                    ],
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
                            ],
                          ),
                        ),
                      ),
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
                                : 'Try another filter or category.',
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
                      const SliverPadding(padding: EdgeInsets.only(bottom: 88)),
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
    if (widget.controller == null) {
      _controller.dispose();
    }
    if (widget.productController == null) {
      _productController.dispose();
    }
    super.dispose();
  }
}
