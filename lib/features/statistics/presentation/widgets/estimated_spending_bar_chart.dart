import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/spending_statistics.dart';

/// Material 3 bar graph painted with [CustomPainter] showing Estimated Spending
/// across time-period buckets (`Weekly`, `Monthly`, or `Yearly`).
class EstimatedSpendingBarChart extends StatelessWidget {
  const EstimatedSpendingBarChart({
    super.key,
    required this.period,
    required this.buckets,
    required this.periodTotalCentavos,
  });

  final StatisticsTimePeriod period;
  final List<SpendingBarBucket> buckets;
  final int periodTotalCentavos;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    if (buckets.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
        child: Center(
          child: Text(
            'Complete a grocery list to see your ${period.label.toLowerCase()} '
            'Estimated Spending trend.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final int maxCentavos = buckets.fold<int>(
      0,
      (int maxSoFar, SpendingBarBucket bucket) =>
          math.max(maxSoFar, bucket.estimatedSpendingCentavos),
    );
    final int halfCentavos = maxCentavos ~/ 2;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: <Widget>[
            Expanded(
              child: Text(
                period.periodSubtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              SpendingStatistics.formatCentavos(periodTotalCentavos),
              key: const Key('statistics-bar-period-total'),
              style: theme.textTheme.titleSmall?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: 58,
              height: 160,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Text(
                    _formatAxisCentavos(maxCentavos),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    _formatAxisCentavos(halfCentavos),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    '₱0',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                children: <Widget>[
                  Semantics(
                    key: const Key('statistics-bar-chart-semantics'),
                    label: _buildSemanticsSummary(),
                    child: SizedBox(
                      key: const Key('statistics-bar-chart-canvas'),
                      height: 160,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _BarChartPainter(
                          buckets: buckets,
                          maxCentavos: maxCentavos,
                          barColor: colors.primary,
                          emptyBarColor: colors.surfaceContainerHighest,
                          gridColor: colors.outlineVariant.withValues(
                            alpha: 0.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      for (final SpendingBarBucket bucket in buckets)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 1),
                            child: Column(
                              children: <Widget>[
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    bucket.label,
                                    key: Key(
                                      'statistics-bar-label-${bucket.key}',
                                    ),
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontSize: 12,
                                      fontWeight:
                                          bucket.estimatedSpendingCentavos > 0
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color:
                                          bucket.estimatedSpendingCentavos > 0
                                          ? colors.onSurface
                                          : colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                if (bucket.estimatedSpendingCentavos > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        _formatCompactBarCentavos(
                                          bucket.estimatedSpendingCentavos,
                                        ),
                                        key: Key(
                                          'statistics-bar-value-${bucket.key}',
                                        ),
                                        textAlign: TextAlign.center,
                                        maxLines: 1,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontSize: 12,
                                              color: colors.primary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        if (maxCentavos == 0)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Completed lists in this period have ₱0.00 Estimated Spending.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }

  String _buildSemanticsSummary() {
    final String total = SpendingStatistics.formatCentavos(periodTotalCentavos);
    final List<String> activeBuckets = <String>[
      for (final SpendingBarBucket bucket in buckets)
        if (bucket.estimatedSpendingCentavos > 0)
          '${bucket.label}: '
              '${SpendingStatistics.formatCentavos(bucket.estimatedSpendingCentavos)}',
    ];
    if (activeBuckets.isEmpty) {
      return '${period.label} Estimated Spending bar chart. Total $total.';
    }
    return '${period.label} Estimated Spending bar chart. Total $total. '
        '${activeBuckets.join(', ')}.';
  }

  /// Formats integer centavos into concise whole-peso Y-axis labels without
  /// floating-point money math.
  static String _formatAxisCentavos(int centavos) {
    if (centavos <= 0) return '₱0';
    final int pesos = (centavos + 50) ~/ 100;
    if (pesos >= 1000000) {
      final int tenths = (pesos + 50000) ~/ 100000;
      return '₱${tenths ~/ 10}.${tenths % 10}M';
    }
    if (pesos >= 10000) {
      final int tenths = (pesos + 50) ~/ 100;
      return '₱${tenths ~/ 10}.${tenths % 10}k';
    }
    return '₱$pesos';
  }

  static String _formatCompactBarCentavos(int centavos) {
    final int pesos = centavos ~/ 100;
    final int remainder = centavos % 100;
    if (pesos >= 1000) {
      return _formatAxisCentavos(centavos);
    }
    if (remainder == 0) {
      return '₱$pesos';
    }
    return SpendingStatistics.formatCentavos(centavos);
  }
}

class _BarChartPainter extends CustomPainter {
  const _BarChartPainter({
    required this.buckets,
    required this.maxCentavos,
    required this.barColor,
    required this.emptyBarColor,
    required this.gridColor,
  });

  final List<SpendingBarBucket> buckets;
  final int maxCentavos;
  final Color barColor;
  final Color emptyBarColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (buckets.isEmpty || size.width <= 0 || size.height <= 0) return;

    final Paint gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    // Draw top, mid, and baseline grid lines.
    const double topPad = 6;
    final double bottomY = size.height - 1;
    final double usableHeight = math.max(1.0, bottomY - topPad);
    final double midY = topPad + usableHeight / 2;

    canvas.drawLine(Offset(0, topPad), Offset(size.width, topPad), gridPaint);
    canvas.drawLine(Offset(0, midY), Offset(size.width, midY), gridPaint);
    canvas.drawLine(Offset(0, bottomY), Offset(size.width, bottomY), gridPaint);

    final double slotWidth = size.width / buckets.length;
    final double barWidth = math.min(28.0, slotWidth * 0.56);

    final Paint activePaint = Paint()..color = barColor;
    final Paint emptyPaint = Paint()..color = emptyBarColor;

    for (int index = 0; index < buckets.length; index++) {
      final SpendingBarBucket bucket = buckets[index];
      final double centerX = slotWidth * (index + 0.5);
      final double left = centerX - barWidth / 2;

      if (maxCentavos > 0 && bucket.estimatedSpendingCentavos > 0) {
        final double ratio = bucket.estimatedSpendingCentavos / maxCentavos;
        final double barHeight = math.max(6.0, usableHeight * ratio);
        final RRect barRect = RRect.fromRectAndCorners(
          Rect.fromLTWH(left, bottomY - barHeight, barWidth, barHeight),
          topLeft: const Radius.circular(6),
          topRight: const Radius.circular(6),
        );
        canvas.drawRRect(barRect, activePaint);
      } else {
        final RRect baselineRect = RRect.fromRectAndCorners(
          Rect.fromLTWH(left, bottomY - 4, barWidth, 4),
          topLeft: const Radius.circular(3),
          topRight: const Radius.circular(3),
        );
        canvas.drawRRect(baselineRect, emptyPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BarChartPainter oldDelegate) {
    return oldDelegate.buckets != buckets ||
        oldDelegate.maxCentavos != maxCentavos ||
        oldDelegate.barColor != barColor ||
        oldDelegate.emptyBarColor != emptyBarColor ||
        oldDelegate.gridColor != gridColor;
  }
}
