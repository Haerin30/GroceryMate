import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../products/domain/product_unit.dart';
import '../../domain/grocery_list_item.dart';

/// One grocery-list item with inline quantity controls and swipe-to-delete.
///
/// [Dismissible] owns the horizontal gesture so reversing an unfinished swipe
/// naturally returns the row to rest. Its background is a narrow left strip;
/// the item card itself keeps the normal Material 3 surface and border.
class GroceryListItemRow extends StatelessWidget {
  const GroceryListItemRow({
    super.key,
    required this.item,
    required this.isArchived,
    required this.isEditMode,
    this.readOnly = false,
    required this.onQuantityChanged,
    required this.onToggleChecked,
    required this.onEdit,
    required this.onDelete,
  });

  final GroceryListItem item;
  final bool isArchived;
  final bool isEditMode;

  /// Completed/archived history rows are display-only: no checkbox, quantity,
  /// edit, or swipe actions are exposed.
  final bool readOnly;
  final ValueChanged<double> onQuantityChanged;
  final ValueChanged<bool> onToggleChecked;
  final VoidCallback onEdit;

  /// Returns `true` only when the item was actually removed.
  final Future<bool> Function(GroceryListItem item) onDelete;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final bool actionsEnabled = !isEditMode && !readOnly;
    final bool canEdit = !readOnly;

    return Semantics(
      label:
          '${item.name}, ${_formatQuantity(item.quantity)}. '
          '${isArchived ? 'Archived. ' : ''}'
          '${readOnly ? 'Read-only history item.' : 'Swipe right to delete.'}',
      child: Dismissible(
        // The id is the stable item identity. Dismissible clamps the reveal to
        // the distance dragged, so reversing before the threshold snaps back.
        key: ValueKey<String>('grocery-item-${item.id}'),
        direction: actionsEnabled
            ? DismissDirection.startToEnd
            : DismissDirection.none,
        dismissThresholds: const <DismissDirection, double>{
          DismissDirection.startToEnd: 0.3,
        },
        movementDuration: const Duration(milliseconds: 160),
        resizeDuration: const Duration(milliseconds: 160),
        // Count travel from pointer-down so the commit threshold matches the
        // distance the user actually dragged, including the first touch slop.
        dragStartBehavior: DragStartBehavior.down,
        background: readOnly
            ? const SizedBox.shrink()
            : _DeleteActionBackground(itemId: item.id),
        secondaryBackground: const SizedBox.shrink(),
        // Deletion is only attempted after the threshold is committed, so
        // cancelling or reversing the drag never touches the repository.
        confirmDismiss: (DismissDirection direction) async => onDelete(item),
        onDismissed: (DismissDirection direction) {},
        child: Card(
          key: ValueKey<String>('grocery-item-card-${item.id}'),
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          color: isEditMode
              ? colors.primaryContainer.withValues(alpha: 0.45)
              : colors.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: colors.outlineVariant.withValues(alpha: 0.85),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 44,
                  height: 48,
                  child: Checkbox(
                    key: Key('grocery-item-check-${item.id}'),
                    value: item.isChecked,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                    onChanged: actionsEnabled
                        ? (bool? checked) => onToggleChecked(checked ?? false)
                        : null,
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                  ),
                ),
                const SizedBox(width: 2),
                Expanded(
                  child: Semantics(
                    button: canEdit,
                    label: canEdit ? 'Edit ${item.name}' : null,
                    child: InkWell(
                      key: Key('grocery-item-edit-target-${item.id}'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: canEdit ? onEdit : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: 4,
                          horizontal: 2,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              item.name,
                              key: Key('grocery-item-name-${item.id}'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                decoration: item.isChecked
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _unitPriceLabel(item),
                              key: Key('grocery-item-unit-price-${item.id}'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            if (isArchived) ...<Widget>[
                              const SizedBox(height: 2),
                              Text(
                                'Archived',
                                key: Key('grocery-item-archived-${item.id}'),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.error,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                            if (item.notes != null && item.notes!.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  item.notes!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    _quantityButton(
                      key: Key('grocery-item-minus-${item.id}'),
                      icon: Icons.remove,
                      tooltip: 'Decrease quantity',
                      enabled: actionsEnabled && item.quantity > 1,
                      onPressed: () => onQuantityChanged(-1),
                    ),
                    Container(
                      key: Key('grocery-item-quantity-${item.id}'),
                      constraints: const BoxConstraints(
                        minWidth: 34,
                        minHeight: 30,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: colors.outlineVariant.withValues(alpha: 0.8),
                        ),
                      ),
                      child: Text(
                        _formatQuantity(item.quantity),
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    _quantityButton(
                      key: Key('grocery-item-plus-${item.id}'),
                      icon: Icons.add,
                      tooltip: 'Increase quantity',
                      enabled: actionsEnabled,
                      onPressed: () => onQuantityChanged(1),
                    ),
                  ],
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 80,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          '₱${item.estimatedTotal.toStringAsFixed(2)}',
                          key: Key('grocery-item-subtotal-${item.id}'),
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: isArchived
                                ? colors.onSurfaceVariant
                                : colors.primary,
                          ),
                        ),
                        Text(
                          'Subtotal',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _quantityButton({
    required Key key,
    required IconData icon,
    required String tooltip,
    required bool enabled,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      key: key,
      icon: Icon(icon, size: 18),
      tooltip: tooltip,
      onPressed: enabled ? onPressed : null,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 40, height: 48),
    );
  }

  static String _unitPriceLabel(GroceryListItem item) {
    final String price = item.estimatedUnitPrice == null
        ? 'No price set'
        : '₱${item.estimatedUnitPrice!.toStringAsFixed(2)}';
    final String unit = item.unit == null
        ? ''
        : ProductUnitX.fromValue(item.unit!)?.value ?? item.unit!;
    return unit.isEmpty ? price : '$price / $unit';
  }

  static String _formatQuantity(double value) {
    final String text = value.toStringAsFixed(3);
    return text
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }
}

/// Narrow destructive strip exposed by [Dismissible] as the row slides right.
///
/// Dismissible clips this stationary background to the travelled distance, so
/// the red area is revealed progressively and disappears when the swipe is
/// reversed or released short of the threshold.
class _DeleteActionBackground extends StatelessWidget {
  const _DeleteActionBackground({required this.itemId});

  final String itemId;

  static const double width = 92;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        key: Key('grocery-item-delete-background-$itemId'),
        width: width,
        color: colors.error,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Icon(Icons.delete_outline, color: colors.onError, size: 28),
      ),
    );
  }
}
