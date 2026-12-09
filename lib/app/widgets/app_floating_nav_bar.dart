import 'package:flutter/material.dart';

import '../router/app_destination.dart';

class _NavItem {
  const _NavItem({
    required this.destination,
    required this.pillLabel,
    required this.tooltip,
    required this.icon,
    required this.selectedIcon,
    required this.keyName,
  });

  final AppDestination destination;
  final String pillLabel;
  final String tooltip;
  final IconData icon;
  final IconData selectedIcon;
  final String keyName;
}

/// Floating pill bottom navigation bar for the four primary top-level views
/// (Home, Product Catalog, Budget, Shopping History).
///
/// The active tab expands into a high-contrast solid pill displaying its icon
/// and concise label, while inactive tabs remain clean circular icon targets.
class AppFloatingNavBar extends StatelessWidget {
  const AppFloatingNavBar({
    super.key,
    required this.selectedDestination,
    required this.onDestinationSelected,
  });

  final AppDestination selectedDestination;
  final ValueChanged<AppDestination> onDestinationSelected;

  static const List<_NavItem> _items = <_NavItem>[
    _NavItem(
      destination: AppDestination.groceryLists,
      pillLabel: 'Home',
      tooltip: 'Grocery Lists',
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
      keyName: 'floating-nav-grocery-lists',
    ),
    _NavItem(
      destination: AppDestination.productCatalog,
      pillLabel: 'Catalog',
      tooltip: 'Product Catalog',
      icon: Icons.inventory_2_outlined,
      selectedIcon: Icons.inventory_2_rounded,
      keyName: 'floating-nav-product-catalog',
    ),
    _NavItem(
      destination: AppDestination.budget,
      pillLabel: 'Budgets',
      tooltip: 'Budget',
      icon: Icons.account_balance_wallet_outlined,
      selectedIcon: Icons.account_balance_wallet_rounded,
      keyName: 'floating-nav-budget',
    ),
    _NavItem(
      destination: AppDestination.shoppingHistory,
      pillLabel: 'History',
      tooltip: 'Shopping History',
      icon: Icons.history_rounded,
      selectedIcon: Icons.history_rounded,
      keyName: 'floating-nav-shopping-history',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final bool isLight = theme.brightness == Brightness.light;
    final bool disableAnimations = MediaQuery.disableAnimationsOf(context);
    final Duration duration = disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 220);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 2, 20, 8),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1,
          child: Container(
            key: const Key('app-floating-nav-bar'),
            constraints: const BoxConstraints(maxWidth: 360),
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: isLight
                  ? colors.surfaceContainerLowest
                  : colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: colors.outlineVariant.withValues(
                  alpha: isLight ? 0.9 : 0.7,
                ),
              ),
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: Colors.black.withValues(alpha: isLight ? 0.08 : 0.36),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                for (final _NavItem item in _items)
                  _FloatingNavPill(
                    item: item,
                    selected: selectedDestination == item.destination,
                    duration: duration,
                    onTap: () => onDestinationSelected(item.destination),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FloatingNavPill extends StatelessWidget {
  const _FloatingNavPill({
    required this.item,
    required this.selected,
    required this.duration,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final Duration duration;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;

    return Semantics(
      button: true,
      selected: selected,
      label: item.tooltip,
      child: Tooltip(
        message: item.tooltip,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: Key(item.keyName),
            borderRadius: BorderRadius.circular(999),
            onTap: onTap,
            child: AnimatedContainer(
              duration: duration,
              curve: Curves.easeOutCubic,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              padding: EdgeInsets.symmetric(
                horizontal: selected ? 18 : 12,
                vertical: 10,
              ),
              decoration: BoxDecoration(
                color: selected ? colors.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    selected ? item.selectedIcon : item.icon,
                    size: 22,
                    color: selected
                        ? colors.onPrimary
                        : colors.onSurfaceVariant,
                  ),
                  if (selected) ...<Widget>[
                    const SizedBox(width: 8),
                    Text(
                      item.pillLabel,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.onPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
