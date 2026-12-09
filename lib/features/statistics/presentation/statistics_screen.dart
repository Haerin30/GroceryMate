import 'package:flutter/material.dart';

import '../../../app/router/app_destination.dart';
import '../../../app/router/app_routes.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/widgets/app_navigation_drawer.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../grocery_lists/data/grocery_list_repository.dart';
import '../../products/data/product_repository.dart';
import '../domain/spending_statistics.dart';
import '../state/statistics_controller.dart';
import 'widgets/estimated_spending_bar_chart.dart';
import 'widgets/estimated_spending_pie_chart.dart';

/// Displays Estimated Spending statistics, a time-period filterable bar graph,
/// and a comparison pie chart derived from grocery list data.
class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({
    super.key,
    this.controller,
    this.repository,
    this.productRepository,
  });

  final StatisticsController? controller;
  final GroceryListRepository? repository;
  final ProductRepository? productRepository;

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  late final StatisticsController _controller =
      widget.controller ??
      StatisticsController(
        repository: widget.repository,
        productRepository: widget.productRepository,
      );

  void _handleDestinationSelected(AppDestination destination) {
    AppRoutes.navigateFromDrawer(
      context,
      destination: destination,
      currentDestination: AppDestination.statistics,
    );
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
        final SpendingStatistics stats = _controller.statistics;

        return Scaffold(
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
            title: const Text('Statistics'),
          ),
          drawer: AppNavigationDrawer(
            selectedDestination: AppDestination.statistics,
            onDestinationSelected: _handleDestinationSelected,
          ),
          body: SafeArea(
            top: false,
            child: stats.isEmpty
                ? const EmptyStateView(
                    icon: Icons.bar_chart_outlined,
                    title: 'No statistics yet',
                    message:
                        'Finish a grocery list to see your Estimated Spending '
                        'statistics here.',
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    children: <Widget>[
                      _TotalSpendingCard(stats: stats),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: _MetricCard(
                              icon: Icons.check_circle_outline,
                              label: 'Completed Trips',
                              value: '${stats.completedTripsCount}',
                              valueKey: const Key(
                                'statistics-completed-trips-count',
                              ),
                              caption: stats.completedTripsCount == 1
                                  ? 'completed list'
                                  : 'completed lists',
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _MetricCard(
                              icon: Icons.analytics_outlined,
                              label: 'Average Estimated Spending',
                              value: SpendingStatistics.formatCentavos(
                                stats.averageEstimatedSpendingCentavos,
                              ),
                              valueKey: const Key(
                                'statistics-average-estimated-spending',
                              ),
                              caption: 'per completed trip',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'Estimated Spending Trend',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Card(
                        key: const Key('statistics-bar-graph-card'),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              SegmentedButton<StatisticsTimePeriod>(
                                key: const Key('statistics-period-selector'),
                                showSelectedIcon: false,
                                segments: <ButtonSegment<StatisticsTimePeriod>>[
                                  for (final StatisticsTimePeriod period
                                      in StatisticsTimePeriod.values)
                                    ButtonSegment<StatisticsTimePeriod>(
                                      value: period,
                                      label: Text(period.label),
                                    ),
                                ],
                                selected: <StatisticsTimePeriod>{
                                  _controller.selectedPeriod,
                                },
                                onSelectionChanged:
                                    (Set<StatisticsTimePeriod> selection) {
                                      if (selection.isNotEmpty) {
                                        _controller.setSelectedPeriod(
                                          selection.first,
                                        );
                                      }
                                    },
                              ),
                              const SizedBox(height: 14),
                              EstimatedSpendingBarChart(
                                period: _controller.selectedPeriod,
                                buckets: _controller.barBuckets,
                                periodTotalCentavos:
                                    _controller.barPeriodTotalCentavos,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'Estimated Spending Comparison',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Card(
                        key: const Key('statistics-pie-chart-card'),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              SegmentedButton<StatisticsPieComparison>(
                                key: const Key('statistics-pie-selector'),
                                showSelectedIcon: false,
                                segments:
                                    <ButtonSegment<StatisticsPieComparison>>[
                                      for (final StatisticsPieComparison mode
                                          in StatisticsPieComparison.values)
                                        ButtonSegment<StatisticsPieComparison>(
                                          value: mode,
                                          label: Text(
                                            mode.shortLabel,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                    ],
                                selected: <StatisticsPieComparison>{
                                  _controller.selectedPieComparison,
                                },
                                onSelectionChanged:
                                    (Set<StatisticsPieComparison> selection) {
                                      if (selection.isNotEmpty) {
                                        _controller.setSelectedPieComparison(
                                          selection.first,
                                        );
                                      }
                                    },
                              ),
                              const SizedBox(height: 14),
                              EstimatedSpendingPieChart(
                                comparison: _controller.selectedPieComparison,
                                slices: _controller.pieSlices,
                                totalCentavos: _controller.pieTotalCentavos,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'Estimated Spending by Category',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Based on completed grocery lists only.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(
                            children: <Widget>[
                              for (
                                int index = 0;
                                index < stats.categoryBreakdown.length;
                                index++
                              ) ...<Widget>[
                                if (index > 0)
                                  const Divider(
                                    height: 1,
                                    indent: 16,
                                    endIndent: 16,
                                  ),
                                _CategoryBreakdownRow(
                                  entry: stats.categoryBreakdown[index],
                                  totalEstimatedSpendingCentavos:
                                      stats.totalEstimatedSpendingCentavos,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}

class _TotalSpendingCard extends StatelessWidget {
  const _TotalSpendingCard({required this.stats});

  final SpendingStatistics stats;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color heroBg = AppTheme.heroSurface(theme);

    return Container(
      decoration: BoxDecoration(
        color: heroBg,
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
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Icon(
                  Icons.payments_outlined,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Total Estimated Spending',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              SpendingStatistics.formatCentavos(
                stats.totalEstimatedSpendingCentavos,
              ),
              key: const Key('statistics-total-estimated-spending'),
              style: theme.textTheme.headlineMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Across ${stats.completedTripsCount} completed '
              '${stats.completedTripsCount == 1 ? 'shopping trip' : 'shopping trips'}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: Colors.white.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.valueKey,
    required this.caption,
  });

  final IconData icon;
  final String label;
  final String value;
  final Key valueKey;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(icon, color: colors.primary, size: 22),
            const SizedBox(height: 10),
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              value,
              key: valueKey,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              caption,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryBreakdownRow extends StatelessWidget {
  const _CategoryBreakdownRow({
    required this.entry,
    required this.totalEstimatedSpendingCentavos,
  });

  final CategorySpendingBreakdown entry;
  final int totalEstimatedSpendingCentavos;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final int sharePercent = entry.sharePercent(totalEstimatedSpendingCentavos);
    final double barProgress = totalEstimatedSpendingCentavos > 0
        ? (entry.estimatedSpendingCentavos / totalEstimatedSpendingCentavos)
              .clamp(0.0, 1.0)
        : 0.0;

    return Padding(
      key: Key('statistics-category-${entry.categoryId}'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  entry.categoryName,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                SpendingStatistics.formatCentavos(
                  entry.estimatedSpendingCentavos,
                ),
                key: Key('statistics-category-amount-${entry.categoryId}'),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: <Widget>[
              Text(
                '${entry.completedTripsCount} '
                '${entry.completedTripsCount == 1 ? 'trip' : 'trips'}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              Text(
                '$sharePercent%',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: barProgress,
              minHeight: 6,
              backgroundColor: colors.surfaceContainerHighest,
            ),
          ),
        ],
      ),
    );
  }
}
