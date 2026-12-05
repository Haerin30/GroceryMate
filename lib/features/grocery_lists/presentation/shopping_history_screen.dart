import 'package:flutter/material.dart';

import '../../../app/router/app_destination.dart';
import '../../../app/router/app_routes.dart';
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
          appBar: AppBar(title: const Text('Shopping History')),
          drawer: AppNavigationDrawer(
            selectedDestination: AppDestination.shoppingHistory,
            onDestinationSelected: _handleDestinationSelected,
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
                    padding: const EdgeInsets.fromLTRB(12, 16, 12, 24),
                    itemCount: completed.length,
                    separatorBuilder: (BuildContext context, int index) =>
                        const SizedBox(height: 8),
                    itemBuilder: (BuildContext context, int index) {
                      final GroceryList list = completed[index];
                      return Card(
                        key: Key('shopping-history-card-${list.id}'),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: theme.colorScheme.primaryContainer,
                            child: Icon(
                              Icons.check_circle_outline,
                              color: theme.colorScheme.onPrimaryContainer,
                            ),
                          ),
                          title: Text(
                            list.title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'Completed ${_completedAt(context, list)}',
                                ),
                                Text(
                                  '${list.itemCount} '
                                  '${list.itemCount == 1 ? 'item' : 'items'} · '
                                  'Estimated Spending ₱'
                                  '${list.estimatedTotal.toStringAsFixed(2)}',
                                ),
                              ],
                            ),
                          ),
                          trailing: IconButton(
                            key: Key(
                              'duplicate-history-list-button-${list.id}',
                            ),
                            tooltip: 'Create New List from This List',
                            icon: const Icon(Icons.copy_all),
                            onPressed: _controller.isDuplicating
                                ? null
                                : () => _duplicateList(list),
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
