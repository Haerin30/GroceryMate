import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/utils/php_currency_formatter.dart';
import '../../domain/grocery_list.dart';
import '../../domain/grocery_list_input.dart';

enum _CardAction { edit, duplicate, active, completed, archived, delete }

/// Semantic inner accent stripe colors for grocery list statuses.
abstract final class GroceryListStatusAccent {
  static const Color active = Color(0xFF2E7D32); // Green
  static const Color completed = Color(0xFF1565C0); // Blue
  static const Color archived = Color(0xFFC62828); // Red

  static Color forStatus(GroceryListStatus status) => switch (status) {
    GroceryListStatus.active => active,
    GroceryListStatus.completed => completed,
    GroceryListStatus.archived => archived,
  };
}

/// One grocery list in the overview. Starts collapsed showing only the list
/// name, its primary financial figure, 3-dot actions, and a bottom-left
/// dropdown toggle that reveals secondary details smoothly.
///
/// Horizontal swipes reveal the status action for the current status. When at
/// rest (`position == 0`), no outer background layer is rendered so the card's
/// rounded edges stay completely crisp with zero color bleed.
class GroceryListCard extends StatefulWidget {
  const GroceryListCard({
    super.key,
    required this.groceryList,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
    required this.onStatusChanged,
    this.onDuplicate,
    this.isDuplicating = false,
  });

  final GroceryList groceryList;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onDuplicate;
  final bool isDuplicating;

  /// Returns `true` only after the new status has been persisted.
  final Future<bool> Function(GroceryListStatus status) onStatusChanged;

  @override
  State<GroceryListCard> createState() => _GroceryListCardState();
}

class _GroceryListCardState extends State<GroceryListCard>
    with SingleTickerProviderStateMixin {
  /// Enough travel to expose the action label without covering the whole card.
  static const double _maxSlide = 120;

  /// 44px on a phone is a deliberate, thumb-sized commit threshold.
  static const double _commitThreshold = 88;

  /// A fast flick commits even when the finger travelled a shorter distance.
  static const double _flingVelocityThreshold = 600;

  static const Duration _animationDuration = Duration(milliseconds: 180);

  late final AnimationController _slide = AnimationController(
    vsync: this,
    lowerBound: -1,
    upperBound: 1,
    value: 0,
  );

  bool _isCommitting = false;
  bool _isExpanded = false;

  @override
  void didUpdateWidget(covariant GroceryListCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.groceryList.id != widget.groceryList.id ||
        oldWidget.groceryList.status != widget.groceryList.status) {
      _isCommitting = false;
      // When the active status filter keeps the card, it returns to its
      // resting position with its new accent instead of staying off-screen.
      unawaited(_animateTo(0));
    }
  }

  Future<void> _animateTo(double value) {
    if (!mounted) return Future<void>.value();
    return _slide
        .animateTo(value, duration: _animationDuration, curve: Curves.easeOut)
        .orCancel;
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (_isCommitting) return;
    final double dragged = _slide.value * _maxSlide + details.delta.dx;
    final double clamped = dragged.clamp(-_maxSlide, _maxSlide);
    _slide.value = clamped / _maxSlide;
  }

  void _handleDragEnd(DragEndDetails details) {
    if (_isCommitting) return;

    final double position = _slide.value;
    final double velocity = details.primaryVelocity ?? 0;
    final bool flungFarEnough =
        velocity.abs() >= _flingVelocityThreshold &&
        velocity.sign == position.sign;
    final bool shouldCommit =
        position.abs() * _maxSlide >= _commitThreshold || flungFarEnough;

    if (!shouldCommit) {
      unawaited(_animateTo(0));
      return;
    }

    final bool toEnd = position == 0 ? velocity > 0 : position > 0;
    final GroceryListSwipeAction action = widget.groceryList.status.swipeAction(
      toEnd: toEnd,
    );
    unawaited(_commitSwipe(action, toEnd ? 1 : -1));
  }

  Future<void> _commitSwipe(
    GroceryListSwipeAction action,
    double target,
  ) async {
    if (!mounted) return;
    setState(() => _isCommitting = true);

    // The card leaves first, so a status filter that excludes it removes an
    // already off-screen row instead of making it vanish abruptly.
    await _animateTo(target);
    if (!mounted) return;

    final bool saved = await widget.onStatusChanged(action.targetStatus);
    if (!mounted) return;

    if (!saved) {
      await _animateTo(0);
    }
    if (mounted) {
      setState(() => _isCommitting = false);
    }
  }

  void _handleAction(_CardAction action) {
    switch (action) {
      case _CardAction.edit:
        widget.onEdit();
      case _CardAction.duplicate:
        widget.onDuplicate?.call();
      case _CardAction.active:
        unawaited(widget.onStatusChanged(GroceryListStatus.active));
      case _CardAction.completed:
        unawaited(widget.onStatusChanged(GroceryListStatus.completed));
      case _CardAction.archived:
        unawaited(widget.onStatusChanged(GroceryListStatus.archived));
      case _CardAction.delete:
        widget.onDelete();
    }
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final GroceryList list = widget.groceryList;
    final String categoryLabel = list.category?.name ?? 'No category';
    final GroceryListSwipeAction rightAction = list.status.swipeAction(
      toEnd: true,
    );
    final GroceryListSwipeAction leftAction = list.status.swipeAction(
      toEnd: false,
    );

    final int? budgetCentavos = GroceryListInput.budgetToCentavos(list.budget);
    final int estimatedCentavos = list.estimatedTotalCentavos;
    final bool isActive = list.status == GroceryListStatus.active;
    final Color statusAccentColor = GroceryListStatusAccent.forStatus(
      list.status,
    );

    final String primaryFinancialText = isActive
        ? (budgetCentavos == null
              ? 'No budget set'
              : 'Budget: ${PhpCurrencyFormatter.formatCentavos(budgetCentavos)}')
        : 'Estimated Spending: '
              '${PhpCurrencyFormatter.formatCentavos(estimatedCentavos)}';

    final Color primaryFinancialColor = isActive
        ? (budgetCentavos == null ? colors.onSurfaceVariant : colors.primary)
        : colors.onSurface;

    final String secondaryFinancialText = isActive
        ? 'Estimated Spending: '
              '${PhpCurrencyFormatter.formatCentavos(estimatedCentavos)}'
        : (budgetCentavos == null
              ? 'No budget set'
              : 'Budget: ${PhpCurrencyFormatter.formatCentavos(budgetCentavos)}');

    final DateTime dateValue =
        list.status == GroceryListStatus.completed && list.completedAt != null
        ? list.completedAt!
        : list.updatedAt;
    final String datePrefix = list.status == GroceryListStatus.completed
        ? 'Completed'
        : 'Updated';
    final String formattedDate = MaterialLocalizations.of(context)
        .formatCompactDate(dateValue);

    return Semantics(
      label:
          '${list.title}, ${list.status.label}. '
          'Swipe right to ${rightAction.label}, left to ${leftAction.label}.',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: _handleDragUpdate,
        onHorizontalDragEnd: _handleDragEnd,
        onHorizontalDragCancel: () => unawaited(_animateTo(0)),
        child: AnimatedBuilder(
          animation: _slide,
          builder: (BuildContext context, Widget? child) {
            final double position = _slide.value;
            final bool isSwiping = position != 0;
            final bool toEnd = position >= 0;
            final GroceryListSwipeAction action = toEnd
                ? rightAction
                : leftAction;

            return Stack(
              children: <Widget>[
                if (isSwiping)
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: _SwipeBackground(
                          listId: list.id,
                          action: action,
                          progress: position.abs().clamp(0.0, 1.0),
                        ),
                      ),
                    ),
                  ),
                Transform.translate(
                  offset: Offset(position * _maxSlide, 0),
                  child: child,
                ),
              ],
            );
          },
          child: Card(
            key: ValueKey<String>('grocery-list-card-${list.id}'),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onTap,
              child: Stack(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 4, 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    list.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    primaryFinancialText,
                                    key: Key(
                                      'grocery-list-primary-figure-${list.id}',
                                    ),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: primaryFinancialColor,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            PopupMenuButton<_CardAction>(
                              tooltip: 'List options',
                              onSelected: _handleAction,
                              itemBuilder: (BuildContext context) =>
                                  <PopupMenuEntry<_CardAction>>[
                                    const PopupMenuItem<_CardAction>(
                                      value: _CardAction.edit,
                                      child: Row(
                                        children: <Widget>[
                                          Icon(Icons.edit_outlined),
                                          SizedBox(width: 12),
                                          Text('Edit'),
                                        ],
                                      ),
                                    ),
                                    PopupMenuItem<_CardAction>(
                                      value: _CardAction.duplicate,
                                      enabled:
                                          widget.onDuplicate != null &&
                                          !widget.isDuplicating,
                                      child: const Row(
                                        children: <Widget>[
                                          Icon(Icons.copy_all),
                                          SizedBox(width: 12),
                                          Text('Duplicate'),
                                        ],
                                      ),
                                    ),
                                    const PopupMenuDivider(),
                                    PopupMenuItem<_CardAction>(
                                      value: _CardAction.active,
                                      enabled:
                                          list.status !=
                                          GroceryListStatus.active,
                                      child: const Text('Mark as active'),
                                    ),
                                    PopupMenuItem<_CardAction>(
                                      value: _CardAction.completed,
                                      enabled:
                                          list.status !=
                                          GroceryListStatus.completed,
                                      child: const Text('Mark as completed'),
                                    ),
                                    PopupMenuItem<_CardAction>(
                                      value: _CardAction.archived,
                                      enabled:
                                          list.status !=
                                          GroceryListStatus.archived,
                                      child: const Text('Mark as archived'),
                                    ),
                                    const PopupMenuDivider(),
                                    const PopupMenuItem<_CardAction>(
                                      value: _CardAction.delete,
                                      child: Row(
                                        children: <Widget>[
                                          Icon(Icons.delete_outline),
                                          SizedBox(width: 12),
                                          Text('Delete'),
                                        ],
                                      ),
                                    ),
                                  ],
                            ),
                          ],
                        ),
                        ClipRect(
                          child: AnimatedSize(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeInOut,
                            alignment: Alignment.topLeft,
                            child: _isExpanded
                                ? Padding(
                                    key: Key('grocery-list-details-${list.id}'),
                                    padding: const EdgeInsets.only(
                                      top: 10,
                                      right: 10,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        const Divider(height: 1),
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 6,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: <Widget>[
                                            _StatusBadge(status: list.status),
                                            Text(
                                              '$categoryLabel · '
                                              '${list.itemCount} '
                                              '${list.itemCount == 1 ? 'item' : 'items'}',
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color:
                                                        colors.onSurfaceVariant,
                                                  ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          secondaryFinancialText,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: colors.onSurfaceVariant,
                                              ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '$datePrefix $formattedDate',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: colors.onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: IconButton(
                            key: Key('grocery-list-expand-${list.id}'),
                            tooltip: _isExpanded
                                ? 'Hide details'
                                : 'Show details',
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                            visualDensity: VisualDensity.compact,
                            onPressed: () =>
                                setState(() => _isExpanded = !_isExpanded),
                            icon: AnimatedRotation(
                              duration: const Duration(milliseconds: 200),
                              turns: _isExpanded ? 0.5 : 0,
                              child: Icon(
                                Icons.expand_more,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: 6,
                    child: Container(
                      key: Key('grocery-list-status-bar-${list.id}'),
                      color: statusAccentColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Narrow side action strip revealed ONLY while a card is actively being swiped.
class _SwipeBackground extends StatelessWidget {
  const _SwipeBackground({
    required this.listId,
    required this.action,
    required this.progress,
  });

  static const double stripWidth = 100;

  final String listId;
  final GroceryListSwipeAction action;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final _SwipeVisual visual = _SwipeVisual.forAction(action);
    final bool toEnd =
        action == GroceryListSwipeAction.complete ||
        action == GroceryListSwipeAction.reactivate;
    final String side = toEnd ? 'left' : 'right';

    return Opacity(
      opacity: 0.45 + 0.55 * progress,
      child: Align(
        alignment: toEnd ? Alignment.centerLeft : Alignment.centerRight,
        child: Container(
          key: Key('grocery-list-swipe-action-$listId-$side'),
          width: stripWidth,
          decoration: BoxDecoration(
            color: visual.background,
            borderRadius: BorderRadius.horizontal(
              left: toEnd ? const Radius.circular(16) : Radius.zero,
              right: toEnd ? Radius.zero : const Radius.circular(16),
            ),
          ),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Semantics(
              label: action.label,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(visual.icon, color: Colors.white, size: 24),
                  const SizedBox(height: 4),
                  Text(
                    action.label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Semantic colors keep each swipe action visually distinct in light/dark
/// themes while preserving readable white foreground text.
class _SwipeVisual {
  const _SwipeVisual._(this.background, this.icon);

  static const _SwipeVisual complete = _SwipeVisual._(
    Color(0xFF2E7D32),
    Icons.check_circle_outline,
  );
  static const _SwipeVisual archive = _SwipeVisual._(
    Color(0xFFE65100),
    Icons.archive_outlined,
  );
  static const _SwipeVisual reactivate = _SwipeVisual._(
    Color(0xFF1565C0),
    Icons.restore,
  );
  static const _SwipeVisual markCompleted = _SwipeVisual._(
    Color(0xFF00695C),
    Icons.task_alt,
  );

  final Color background;
  final IconData icon;

  static _SwipeVisual forAction(GroceryListSwipeAction action) =>
      switch (action) {
        GroceryListSwipeAction.complete => complete,
        GroceryListSwipeAction.archive => archive,
        GroceryListSwipeAction.reactivate => reactivate,
        GroceryListSwipeAction.markCompleted => markCompleted,
      };
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final GroceryListStatus status;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final (Color background, Color foreground) = switch (status) {
      GroceryListStatus.active => (
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
      GroceryListStatus.completed => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      GroceryListStatus.archived => (
        colors.errorContainer,
        colors.onErrorContainer,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status.label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}
