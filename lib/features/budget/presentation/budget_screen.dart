import 'package:flutter/material.dart';

import '../../../app/router/app_destination.dart';
import '../../../app/router/app_routes.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/widgets/app_floating_nav_bar.dart';
import '../../../app/widgets/app_navigation_drawer.dart';
import '../../../core/utils/php_currency_formatter.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../grocery_lists/data/grocery_list_repository.dart';
import '../../products/data/product_repository.dart';
import '../domain/budget_overview.dart';
import '../state/budget_controller.dart';

/// Displays Active and Completed grocery list budgets vs. Estimated Spending
/// and provides quick budget editing for Active lists.
class BudgetScreen extends StatefulWidget {
  const BudgetScreen({
    super.key,
    this.controller,
    this.repository,
    this.productRepository,
  });

  final BudgetController? controller;
  final GroceryListRepository? repository;
  final ProductRepository? productRepository;

  @override
  State<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends State<BudgetScreen> {
  late final BudgetController _controller =
      widget.controller ??
      BudgetController(
        repository: widget.repository,
        productRepository: widget.productRepository,
      );

  void _handleDestinationSelected(AppDestination destination) {
    AppRoutes.navigateFromDrawer(
      context,
      destination: destination,
      currentDestination: AppDestination.budget,
    );
  }

  void _handleDirectDestinationSelected(AppDestination destination) {
    AppRoutes.navigateToDestination(
      context,
      destination: destination,
      currentDestination: AppDestination.budget,
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _openList(String listId) {
    Navigator.of(context)
        .pushNamed(AppRoutes.groceryListDetail, arguments: listId);
  }

  Future<void> _openEditBudgetDialog(ListBudgetSummary summary) async {
    final _BudgetDialogResult? result = await showDialog<_BudgetDialogResult>(
      context: context,
      builder: (BuildContext context) => _EditBudgetDialog(summary: summary),
    );
    if (result == null || !mounted) return;

    try {
      await _controller.updateActiveListBudget(
        summary.list.id,
        budgetCentavos: result.budgetCentavos,
      );
      if (!mounted) return;
      _showMessage(
        result.budgetCentavos == null
            ? 'Budget cleared for ${summary.list.title}.'
            : 'Budget updated for ${summary.list.title}.',
      );
    } catch (_) {
      if (mounted) _showMessage('Could not update budget.');
    }
  }

  @override
  void dispose() {
    if (widget.controller == null) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    return ListenableBuilder(
      listenable: _controller,
      builder: (BuildContext context, Widget? child) {
        final BudgetOverview overview = _controller.overview;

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
                    color: colors.surfaceContainerLow,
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
            title: const Text('Budget'),
          ),
          drawer: AppNavigationDrawer(
            selectedDestination: AppDestination.budget,
            onDestinationSelected: _handleDestinationSelected,
          ),
          bottomNavigationBar: AppFloatingNavBar(
            selectedDestination: AppDestination.budget,
            onDestinationSelected: _handleDirectDestinationSelected,
          ),
          body: SafeArea(
            top: false,
            child: overview.isEmpty
                ? const EmptyStateView(
                    icon: Icons.account_balance_wallet_outlined,
                    title: 'No grocery lists to budget yet',
                    message:
                        'Create a grocery list and add a budget to track your '
                        'Estimated Spending here.',
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 108),
                    children: <Widget>[
                      _ActiveBudgetOverviewCard(overview: overview),
                      const SizedBox(height: 16),
                      Text(
                        'Active Lists Budget',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Track Estimated Spending and adjust budgets for active '
                        'lists.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (overview.activeLists.isEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              'No active grocery lists right now.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        )
                      else
                        for (
                          int index = 0;
                          index < overview.activeLists.length;
                          index++
                        ) ...<Widget>[
                          if (index > 0) const SizedBox(height: 10),
                          _ActiveListBudgetCard(
                            summary: overview.activeLists[index],
                            onTap: () =>
                                _openList(overview.activeLists[index].list.id),
                            onEditBudget: () => _openEditBudgetDialog(
                              overview.activeLists[index],
                            ),
                          ),
                        ],
                      const SizedBox(height: 24),
                      Text(
                        'Completed Lists Summary',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Read-only budget vs. Estimated Spending history.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (overview.completedLists.isEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              'No completed grocery lists yet. Finish a list to '
                              'compare its budget against Estimated Spending.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        )
                      else
                        _CompletedBudgetSummaryCard(
                          overview: overview,
                          onOpenList: _openList,
                        ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

class _ActiveBudgetOverviewCard extends StatelessWidget {
  const _ActiveBudgetOverviewCard({required this.overview});

  final BudgetOverview overview;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isOver = overview.isActiveOverBudget;
    final Color cardColor = isOver
        ? const Color(0xFF991B1B)
        : AppTheme.heroSurface(theme);
    const Color onCardColor = Colors.white;

    final double progress =
        overview.hasActiveBudget && overview.totalActiveBudgetCentavos > 0
        ? (overview.totalActiveEstimatedSpendingCentavos /
                  overview.totalActiveBudgetCentavos)
              .clamp(0.0, 1.0)
        : (overview.isActiveOverBudget ? 1.0 : 0.0);

    final String statusText;
    if (!overview.hasActiveBudget) {
      statusText = 'No budget set on active lists yet';
    } else if (overview.isActiveOverBudget) {
      statusText =
          'Over budget by '
          '${BudgetOverview.formatCentavos(overview.activeOverBudgetCentavos)}';
    } else {
      statusText =
          'Remaining: '
          '${BudgetOverview.formatCentavos(overview.activeRemainingCentavos)}';
    }

    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(26),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(
              alpha: theme.brightness == Brightness.light ? 0.14 : 0.35,
            ),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(
                  Icons.account_balance_wallet_outlined,
                  color: onCardColor,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Text(
                  'Active Lists Budget Overview',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: onCardColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Total Budget',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: onCardColor.withValues(alpha: 0.85),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        BudgetOverview.formatCentavos(
                          overview.totalActiveBudgetCentavos,
                        ),
                        key: const Key('budget-active-total-budget'),
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: onCardColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Estimated Spending',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: onCardColor.withValues(alpha: 0.85),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        BudgetOverview.formatCentavos(
                          overview.totalActiveEstimatedSpendingCentavos,
                        ),
                        key: const Key('budget-active-estimated-spending'),
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: onCardColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              statusText,
              key: const Key('budget-active-status'),
              style: theme.textTheme.titleSmall?.copyWith(
                color: onCardColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (overview.hasActiveBudget) ...<Widget>[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  backgroundColor: onCardColor.withValues(alpha: 0.2),
                  valueColor: AlwaysStoppedAnimation<Color>(onCardColor),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${overview.budgetedActiveListsCount} of '
                '${overview.activeLists.length} active '
                '${overview.activeLists.length == 1 ? 'list' : 'lists'} '
                'budgeted · ${overview.activeUsedPercent}% used',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: onCardColor.withValues(alpha: 0.85),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActiveListBudgetCard extends StatelessWidget {
  const _ActiveListBudgetCard({
    required this.summary,
    required this.onTap,
    required this.onEditBudget,
  });

  final ListBudgetSummary summary;
  final VoidCallback onTap;
  final VoidCallback onEditBudget;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final int? budgetCentavos = summary.budgetCentavos;
    final double progress = budgetCentavos != null && budgetCentavos > 0
        ? (summary.estimatedSpendingCentavos / budgetCentavos).clamp(0.0, 1.0)
        : (summary.isOverBudget ? 1.0 : 0.0);

    final Color progressColor = switch (summary.health) {
      BudgetHealth.overBudget => colors.error,
      BudgetHealth.nearLimit => colors.tertiary,
      BudgetHealth.onTrack => colors.primary,
      BudgetHealth.noBudget => colors.outline,
    };

    final String statusText;
    if (!summary.hasBudget) {
      statusText = 'No budget set';
    } else if (summary.isOverBudget) {
      statusText =
          'Over budget by '
          '${BudgetOverview.formatCentavos(summary.overBudgetCentavos)}';
    } else {
      statusText =
          'Remaining: '
          '${BudgetOverview.formatCentavos(summary.remainingCentavos!)}';
    }

    return Card(
      key: Key('budget-active-card-${summary.list.id}'),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          summary.list.title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${summary.list.category?.name ?? 'Uncategorized'} · '
                          '${summary.itemCount} '
                          '${summary.itemCount == 1 ? 'item' : 'items'}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    key: Key('budget-edit-button-${summary.list.id}'),
                    onPressed: onEditBudget,
                    icon: Icon(
                      summary.hasBudget
                          ? Icons.edit_outlined
                          : Icons.add_circle_outline,
                      size: 18,
                    ),
                    label: Text(
                      summary.hasBudget ? 'Edit Budget' : 'Set Budget',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Estimated Spending: '
                      '${BudgetOverview.formatCentavos(summary.estimatedSpendingCentavos)}',
                      key: Key('budget-active-spending-${summary.list.id}'),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  Text(
                    summary.hasBudget
                        ? 'Budget: ${BudgetOverview.formatCentavos(budgetCentavos!)}'
                        : 'No budget',
                    key: Key('budget-active-amount-${summary.list.id}'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (summary.hasBudget) ...<Widget>[
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                    backgroundColor: colors.surfaceContainerHighest,
                    valueColor: AlwaysStoppedAnimation<Color>(progressColor),
                  ),
                ),
                const SizedBox(height: 6),
              ],
              Row(
                children: <Widget>[
                  Text(
                    statusText,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: summary.isOverBudget
                          ? colors.error
                          : colors.onSurfaceVariant,
                      fontWeight: summary.isOverBudget
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                  if (summary.hasBudget) ...<Widget>[
                    const Spacer(),
                    Text(
                      '${summary.usedPercent}%',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompletedBudgetSummaryCard extends StatelessWidget {
  const _CompletedBudgetSummaryCard({
    required this.overview,
    required this.onOpenList,
  });

  final BudgetOverview overview;
  final ValueChanged<String> onOpenList;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    return Card(
      key: const Key('budget-completed-summary-card'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Completed Budget',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          BudgetOverview.formatCentavos(
                            overview.totalCompletedBudgetCentavos,
                          ),
                          key: const Key('budget-completed-total-budget'),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Estimated Spending',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          BudgetOverview.formatCentavos(
                            overview.totalCompletedEstimatedSpendingCentavos,
                          ),
                          key: const Key('budget-completed-estimated-spending'),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (overview.hasCompletedBudget) ...<Widget>[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  '${overview.completedWithinBudgetCount} within budget · '
                  '${overview.completedOverBudgetCount} over budget',
                  key: const Key('budget-completed-outcome-counts'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            const Divider(height: 1),
            for (
              int index = 0;
              index < overview.completedLists.length;
              index++
            ) ...<Widget>[
              if (index > 0)
                const Divider(height: 1, indent: 16, endIndent: 16),
              _CompletedListBudgetTile(
                summary: overview.completedLists[index],
                onTap: () => onOpenList(overview.completedLists[index].list.id),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CompletedListBudgetTile extends StatelessWidget {
  const _CompletedListBudgetTile({required this.summary, required this.onTap});

  final ListBudgetSummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    final String statusLabel;
    if (!summary.hasBudget) {
      statusLabel = 'No budget';
    } else if (summary.isOverBudget) {
      statusLabel =
          'Over by '
          '${BudgetOverview.formatCentavos(summary.overBudgetCentavos)}';
    } else {
      statusLabel =
          'Under by '
          '${BudgetOverview.formatCentavos(summary.remainingCentavos!)}';
    }

    return ListTile(
      key: Key('budget-completed-row-${summary.list.id}'),
      onTap: onTap,
      title: Text(
        summary.list.title,
        style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        'Estimated Spending: '
        '${BudgetOverview.formatCentavos(summary.estimatedSpendingCentavos)}'
        '${summary.hasBudget ? ' · Budget: ${BudgetOverview.formatCentavos(summary.budgetCentavos!)}' : ''}',
      ),
      trailing: Text(
        statusLabel,
        style: theme.textTheme.labelMedium?.copyWith(
          color: summary.isOverBudget ? colors.error : colors.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _BudgetDialogResult {
  const _BudgetDialogResult({required this.budgetCentavos});

  final int? budgetCentavos;
}

class _EditBudgetDialog extends StatefulWidget {
  const _EditBudgetDialog({required this.summary});

  final ListBudgetSummary summary;

  @override
  State<_EditBudgetDialog> createState() => _EditBudgetDialogState();
}

class _EditBudgetDialogState extends State<_EditBudgetDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _budgetController = TextEditingController(
    text: widget.summary.budgetCentavos == null
        ? ''
        : PhpCurrencyFormatter.formatEditableCentavos(
            widget.summary.budgetCentavos!,
          ),
  );

  @override
  void dispose() {
    _budgetController.dispose();
    super.dispose();
  }

  String? _validate(String? value) {
    try {
      PhpCurrencyFormatter.parseNonNegativeCentavos(value ?? '');
      return null;
    } on FormatException catch (error) {
      return error.message;
    }
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final int? parsed = PhpCurrencyFormatter.parseNonNegativeCentavos(
      _budgetController.text,
    );
    Navigator.of(context).pop(_BudgetDialogResult(budgetCentavos: parsed));
  }

  void _clear() {
    Navigator.of(context).pop(const _BudgetDialogResult(budgetCentavos: null));
  }

  @override
  Widget build(BuildContext context) {
    final bool hasExisting = widget.summary.hasBudget;
    return AlertDialog(
      title: Text(hasExisting ? 'Edit Budget' : 'Set Budget'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(widget.summary.list.title),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('budget-dialog-input'),
              controller: _budgetController,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Budget (PHP)',
                prefixText: '₱',
                hintText: '0.00',
                border: OutlineInputBorder(),
              ),
              validator: _validate,
              onFieldSubmitted: (_) => _save(),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        if (hasExisting)
          TextButton(
            key: const Key('budget-dialog-clear'),
            onPressed: _clear,
            child: const Text('Clear'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('budget-dialog-save'),
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
