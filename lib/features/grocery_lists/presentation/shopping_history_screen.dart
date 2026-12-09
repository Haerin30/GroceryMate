import 'package:flutter/material.dart';

import '../../../app/router/app_destination.dart';
import '../../../app/router/app_routes.dart';
import '../../../app/widgets/app_floating_nav_bar.dart';
import '../../../app/widgets/app_navigation_drawer.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../products/data/product_repository.dart';
import '../data/grocery_list_repository.dart';
import '../domain/grocery_list.dart';
import '../state/grocery_list_controller.dart';

/// Shopping History is a read-only view over completed grocery lists.
///
/// No purchase records are duplicated here: finishing a list stamps it and the
/// checklist itself becomes the historical record. Active and archived lists
/// are deliberately excluded by [GroceryListController.completedLists].
class ShoppingHistoryScreen extends StatefulWidget {
  const ShoppingHistoryScreen({
    super.key,
    this.controller,
    this.repository,
    this.productRepository,
  });

  final GroceryListController? controller;
  final GroceryListRepository? repository;
  final ProductRepository? productRepository;

  @override
  State<ShoppingHistoryScreen> createState() => _ShoppingHistoryScreenState();
}

class _ShoppingHistoryScreenState extends State<ShoppingHistoryScreen> {
  late final GroceryListController _controller =
      widget.controller ??
      GroceryListController(
        repository: widget.repository,
        productRepository: widget.productRepository,
      );

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _completedAt(BuildContext context, GroceryList list) {
    final DateTime value = list.completedAt ?? list.updatedAt;
    final MaterialLocalizations localizations = MaterialLocalizations.of(
      context,
    );
    return '${localizations.formatCompactDate(value)} · '
        '${TimeOfDay.fromDateTime(value).format(context)}';
  }

  void _openList(GroceryList list) {
    Navigator.of(context)
        .pushNamed(AppRoutes.groceryListDetail, arguments: list.id);
  }

  Future<void> _duplicateList(GroceryList list) async {
    try {
      final GroceryList? copy = await _controller.duplicateList(list.id);
      if (!mounted) return;
      _showMessage(
        copy == null
            ? 'Could not create a new list.'
            : 'New list created: ${copy.title}',
      );
    } catch (error) {
      if (mounted) _showMessage('Could not create a new list: $error');
    }
  }

  void _handleDestinationSelected(AppDestination destination) {
    AppRoutes.navigateFromDrawer(
      context,
      destination: destination,
      currentDestination: AppDestination.shoppingHistory,
    );
  }

  void _handleDirectDestinationSelected(AppDestination destination) {
    AppRoutes.navigateToDestination(
      context,
      destination: destination,
      currentDestination: AppDestination.shoppingHistory,
    );
  }

  @override
  void dispose() {
    if (widget.controller == null) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return ListenableBuilder(
      listenable: _controller,
      builder: (BuildContext context, Widget? child) {
        final List<GroceryList> completed = _controller.completedLists;

        return Scaffold(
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
                    onPressed: () => Scaffold.of(context).openDrawer(),
                  ),
                ),
              ),
            ),
            title: const Text('Shopping History'),
          ),
          drawer: AppNavigationDrawer(
            selectedDestination: AppDestination.shoppingHistory,
            onDestinationSelected: _handleDestinationSelected,
          ),
          bottomNavigationBar: AppFloatingNavBar(
            selectedDestination: AppDestination.shoppingHistory,
            onDestinationSelected: _handleDirectDestinationSelected,
          ),
          body: SafeArea(
            top: false,
            child: completed.isEmpty
                ? const EmptyStateView(
                    icon: Icons.history,
                    title: 'No shopping history yet',
                    message: 'Finish a grocery list to see it here.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 112),
                    itemCount: completed.length,
                    separatorBuilder: (BuildContext context, int index) =>
                        const SizedBox(height: 10),
                    itemBuilder: (BuildContext context, int index) {
                      final GroceryList list = completed[index];
                      return Card(
                        key: Key('shopping-history-card-${list.id}'),
                        margin: EdgeInsets.zero,
                        child: ListTile(
                          contentPadding: const EdgeInsets.fromLTRB(
                            14,
                            10,
                            8,
                            10,
                          ),
                          leading: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerLowest,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: theme.colorScheme.outlineVariant
                                    .withValues(alpha: 0.75),
                              ),
                            ),
                            child: Icon(
                              Icons.check_circle_outline,
                              size: 20,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          title: Text(
                            list.title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            ),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'Completed ${_completedAt(context, list)}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${list.itemCount} '
                                  '${list.itemCount == 1 ? 'item' : 'items'} · '
                                  'Estimated Spending ₱'
                                  '${list.estimatedTotal.toStringAsFixed(2)}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurface,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          trailing: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerLowest,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: theme.colorScheme.outlineVariant
                                    .withValues(alpha: 0.75),
                              ),
                            ),
                            child: IconButton(
                              key: Key(
                                'duplicate-history-list-button-${list.id}',
                              ),
                              padding: EdgeInsets.zero,
                              tooltip: 'Create New List from This List',
                              icon: const Icon(Icons.copy_all, size: 18),
                              onPressed: _controller.isDuplicating
                                  ? null
                                  : () => _duplicateList(list),
                            ),
                          ),
                          onTap: () => _openList(list),
                        ),
                      );
                    },
                  ),
          ),
        );
      },
    );
  }
}
