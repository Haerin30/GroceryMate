import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/spending_statistics.dart';

/// Material 3 comparison donut/pie chart painted with [CustomPainter] and
/// paired with an interactive color-coded legend.
class EstimatedSpendingPieChart extends StatefulWidget {
  const EstimatedSpendingPieChart({
    super.key,
    required this.comparison,
    required this.slices,
    required this.totalCentavos,
  });

  final StatisticsPieComparison comparison;
  final List<SpendingPieSlice> slices;
  final int totalCentavos;

  @override
  State<EstimatedSpendingPieChart> createState() =>
      _EstimatedSpendingPieChartState();
}

class _EstimatedSpendingPieChartState extends State<EstimatedSpendingPieChart> {
  String? _selectedSliceId;

  /// Distinct, accessible palette harmonized with GroceryMate's green theme.
  static const List<Color> _lightPalette = <Color>[
    Color(0xFF2E7D32), // Forest green
    Color(0xFF00796B), // Teal
    Color(0xFF1565C0), // Cobalt blue
    Color(0xFFEF6C00), // Warm amber
    Color(0xFF6A1B9A), // Deep plum
    Color(0xFFC62828), // Brick red
    Color(0xFF455A64), // Blue grey
    Color(0xFF9E9D24), // Olive
  ];

  static const List<Color> _darkPalette = <Color>[
    Color(0xFF81C784), // Soft green
    Color(0xFF4DB6AC), // Soft teal
    Color(0xFF64B5F6), // Soft blue
    Color(0xFFFFB74D), // Soft amber
    Color(0xFFBA68C8), // Soft plum
    Color(0xFFE57373), // Soft coral
    Color(0xFF90A4AE), // Soft slate
    Color(0xFFDCE775), // Soft lime
  ];

  Color _colorForIndex(int index, Brightness brightness) {
    final List<Color> palette = brightness == Brightness.dark
        ? _darkPalette
        : _lightPalette;
    return palette[index % palette.length];
  }

  @override
  void didUpdateWidget(covariant EstimatedSpendingPieChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.comparison != widget.comparison) {
      _selectedSliceId = null;
    } else if (_selectedSliceId != null &&
        !widget.slices.any((SpendingPieSlice s) => s.id == _selectedSliceId)) {
      _selectedSliceId = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final Brightness brightness = theme.brightness;

    if (widget.slices.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
        child: Center(
          child: Text(
            widget.comparison == StatisticsPieComparison.historyByCategory
                ? 'Complete a grocery list to compare Estimated Spending by '
                      'category.'
                : 'Add items with estimated prices to compare Estimated '
                      'Spending across your grocery lists.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    SpendingPieSlice? selectedSlice;
    if (_selectedSliceId != null) {
      for (final SpendingPieSlice slice in widget.slices) {
        if (slice.id == _selectedSliceId) {
          selectedSlice = slice;
          break;
        }
      }
    }

    final int centerAmountCentavos =
        selectedSlice?.estimatedSpendingCentavos ?? widget.totalCentavos;
    final String centerCaption = selectedSlice == null
        ? 'Estimated Spending'
        : '${selectedSlice.label} '
              '(${selectedSlice.sharePercent(widget.totalCentavos)}%)';

    final List<Color> sliceColors = List<Color>.generate(
      widget.slices.length,
      (int index) => _colorForIndex(index, brightness),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          widget.comparison.subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: Semantics(
            key: const Key('statistics-pie-chart-semantics'),
            label: _buildSemanticsSummary(selectedSlice),
            child: SizedBox(
              key: const Key('statistics-pie-chart-canvas'),
              width: 200,
              height: 200,
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  CustomPaint(
                    size: const Size.square(200),
                    painter: _PieChartPainter(
                      slices: widget.slices,
                      colors: sliceColors,
                      totalCentavos: widget.totalCentavos,
                      selectedSliceId: _selectedSliceId,
                      emptyRingColor: colors.surfaceContainerHighest,
                      dividerColor: colors.surface,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 38),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          SpendingStatistics.formatCentavos(
                            centerAmountCentavos,
                          ),
                          key: const Key('statistics-pie-total'),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          centerCaption,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Column(
          children: <Widget>[
            for (int index = 0; index < widget.slices.length; index++)
              _PieLegendRow(
                slice: widget.slices[index],
                color: sliceColors[index],
                totalCentavos: widget.totalCentavos,
                selected: widget.slices[index].id == _selectedSliceId,
                onTap: () {
                  setState(() {
                    final String id = widget.slices[index].id;
                    _selectedSliceId = _selectedSliceId == id ? null : id;
                  });
                },
              ),
          ],
        ),
      ],
    );
  }

  String _buildSemanticsSummary(SpendingPieSlice? selectedSlice) {
    final String total = SpendingStatistics.formatCentavos(
      widget.totalCentavos,
    );
    final String breakdown = widget.slices
        .map(
          (SpendingPieSlice slice) =>
              '${slice.label}: '
              '${SpendingStatistics.formatCentavos(slice.estimatedSpendingCentavos)} '
              '(${slice.sharePercent(widget.totalCentavos)}%)',
        )
        .join(', ');
    final String selectionNote = selectedSlice == null
        ? ''
        : ' Selected: ${selectedSlice.label}.';
    return 'Estimated Spending comparison chart (${widget.comparison.shortLabel}). '
        'Total $total.$selectionNote $breakdown.';
  }
}

class _PieLegendRow extends StatelessWidget {
  const _PieLegendRow({
    required this.slice,
    required this.color,
    required this.totalCentavos,
    required this.selected,
    required this.onTap,
  });

  final SpendingPieSlice slice;
  final Color color;
  final int totalCentavos;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final int percent = slice.sharePercent(totalCentavos);

    return Semantics(
      button: true,
      selected: selected,
      label:
          '${slice.label}, '
          '${SpendingStatistics.formatCentavos(slice.estimatedSpendingCentavos)}, '
          '$percent%',
      child: InkWell(
        key: Key('statistics-pie-legend-${slice.id}'),
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? colors.secondaryContainer.withValues(alpha: 0.45)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: <Widget>[
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      slice.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w600,
                      ),
                    ),
                    if (slice.badge != null)
                      Text(
                        slice.badge!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Text(
                    SpendingStatistics.formatCentavos(
                      slice.estimatedSpendingCentavos,
                    ),
                    key: Key('statistics-pie-legend-amount-${slice.id}'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '$percent%',
                    key: Key('statistics-pie-legend-percent-${slice.id}'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PieChartPainter extends CustomPainter {
  const _PieChartPainter({
    required this.slices,
    required this.colors,
    required this.totalCentavos,
    required this.selectedSliceId,
    required this.emptyRingColor,
    required this.dividerColor,
  });

  final List<SpendingPieSlice> slices;
  final List<Color> colors;
  final int totalCentavos;
  final String? selectedSliceId;
  final Color emptyRingColor;
  final Color dividerColor;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(size.width / 2, size.height / 2);
    final double baseRadius = math.min(size.width, size.height) / 2 - 10;
    const double strokeWidth = 28;
    final double ringRadius = baseRadius - strokeWidth / 2;

    if (totalCentavos <= 0) {
      final Paint ringPaint = Paint()
        ..color = emptyRingColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;
      canvas.drawCircle(center, ringRadius, ringPaint);
      return;
    }

    double startAngle = -math.pi / 2;
    const double fullCircle = math.pi * 2;
    final int nonZeroCount = slices
        .where((SpendingPieSlice s) => s.estimatedSpendingCentavos > 0)
        .length;

    for (int index = 0; index < slices.length; index++) {
      final SpendingPieSlice slice = slices[index];
      if (slice.estimatedSpendingCentavos <= 0) continue;

      final double sweepAngle =
          fullCircle * (slice.estimatedSpendingCentavos / totalCentavos);
      final bool isSelected = slice.id == selectedSliceId;
      final double currentStroke = isSelected ? strokeWidth + 6 : strokeWidth;
      final double currentRadius = isSelected ? ringRadius + 2 : ringRadius;

      final Paint slicePaint = Paint()
        ..color = colors[index]
        ..style = PaintingStyle.stroke
        ..strokeWidth = currentStroke
        ..strokeCap = StrokeCap.butt;

      final Rect rect = Rect.fromCircle(center: center, radius: currentRadius);
      canvas.drawArc(rect, startAngle, sweepAngle, false, slicePaint);

      if (nonZeroCount > 1) {
        final Paint separatorPaint = Paint()
          ..color = dividerColor
          ..strokeWidth = 2;
        final Offset inner = Offset(
          center.dx +
              (currentRadius - currentStroke / 2) * math.cos(startAngle),
          center.dy +
              (currentRadius - currentStroke / 2) * math.sin(startAngle),
        );
        final Offset outer = Offset(
          center.dx +
              (currentRadius + currentStroke / 2) * math.cos(startAngle),
          center.dy +
              (currentRadius + currentStroke / 2) * math.sin(startAngle),
        );
        canvas.drawLine(inner, outer, separatorPaint);
      }

      startAngle += sweepAngle;
    }
  }

  @override
  bool shouldRepaint(covariant _PieChartPainter oldDelegate) {
    return oldDelegate.slices != slices ||
        oldDelegate.totalCentavos != totalCentavos ||
        oldDelegate.selectedSliceId != selectedSliceId ||
        oldDelegate.emptyRingColor != emptyRingColor ||
        oldDelegate.dividerColor != dividerColor;
  }
}
