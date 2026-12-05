import 'package:flutter/material.dart';

import 'app_routes.dart';

/// Sections shown in the navigation drawer, in display order.
enum AppDestination {
  groceryLists,
  productCatalog,
  budget,
  statistics,
  shoppingHistory,
  settings,
}

extension AppDestinationX on AppDestination {
  String get label => switch (this) {
    AppDestination.groceryLists => 'Grocery Lists',
    AppDestination.productCatalog => 'Product Catalog',
    AppDestination.budget => 'Budget',
    AppDestination.statistics => 'Statistics',
    AppDestination.shoppingHistory => 'Shopping History',
    AppDestination.settings => 'Settings',
  };

  IconData get icon => switch (this) {
    AppDestination.groceryLists => Icons.list_alt_outlined,
    AppDestination.productCatalog => Icons.inventory_2_outlined,
    AppDestination.budget => Icons.account_balance_wallet_outlined,
    AppDestination.statistics => Icons.bar_chart_outlined,
    AppDestination.shoppingHistory => Icons.history,
    AppDestination.settings => Icons.settings_outlined,
  };

  IconData get selectedIcon => switch (this) {
    AppDestination.groceryLists => Icons.list_alt,
    AppDestination.productCatalog => Icons.inventory_2,
    AppDestination.budget => Icons.account_balance_wallet,
    AppDestination.statistics => Icons.bar_chart,
    AppDestination.shoppingHistory => Icons.history,
    AppDestination.settings => Icons.settings,
  };

  String get route => switch (this) {
    AppDestination.groceryLists => AppRoutes.groceryLists,
    AppDestination.productCatalog => AppRoutes.productCatalog,
    AppDestination.budget => AppRoutes.budget,
    AppDestination.statistics => AppRoutes.statistics,
    AppDestination.shoppingHistory => AppRoutes.shoppingHistory,
    AppDestination.settings => AppRoutes.settings,
  };
}
