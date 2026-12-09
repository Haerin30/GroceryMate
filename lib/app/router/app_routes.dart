import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../features/budget/presentation/budget_screen.dart';
import '../../features/grocery_lists/data/grocery_list_repository.dart';
import '../../features/grocery_lists/presentation/grocery_list_detail_screen.dart';
import '../../features/grocery_lists/presentation/grocery_lists_screen.dart';
import '../../features/grocery_lists/presentation/shopping_history_screen.dart';
import '../../features/products/data/product_repository.dart';
import '../../features/products/presentation/products_screen.dart';
import '../../features/scanner/presentation/barcode_scanner_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/settings/state/settings_controller.dart';
import '../../features/statistics/presentation/statistics_screen.dart';
import '../../shared/widgets/coming_soon_view.dart';
import 'app_destination.dart';

/// Central place for route names.
abstract final class AppRoutes {
  static const String groceryLists = '/';
  static const String groceryListDetail = '/grocery-list-detail';
  static const String barcodeScanner = '/barcode-scanner';
  static const String productCatalog = '/product-catalog';
  static const String budget = '/budget';
  static const String statistics = '/statistics';
  static const String shoppingHistory = '/shopping-history';
  static const String settings = '/settings';

  static Route<dynamic> onGenerateRoute(
    RouteSettings settings, {
    GroceryListRepository? repository,
    ProductRepository? productRepository,
    SettingsController? settingsController,
  }) {
    final String name = settings.name ?? groceryLists;

    if (name == groceryLists) {
      return MaterialPageRoute<dynamic>(
        settings: settings,
        builder: (_) => GroceryListsScreen(
          repository: repository,
          productRepository: productRepository,
        ),
      );
    }
    if (name == groceryListDetail) {
      return MaterialPageRoute<dynamic>(
        settings: settings,
        builder: (_) => GroceryListDetailScreen(
          listId: settings.arguments is String
              ? settings.arguments! as String
              : '',
          repository: repository,
          productRepository: productRepository,
        ),
      );
    }
    if (name == shoppingHistory) {
      return MaterialPageRoute<dynamic>(
        settings: settings,
        builder: (_) => ShoppingHistoryScreen(
          repository: repository,
          productRepository: productRepository,
        ),
      );
    }
    if (name == statistics) {
      return MaterialPageRoute<dynamic>(
        settings: settings,
        builder: (_) => StatisticsScreen(
          repository: repository,
          productRepository: productRepository,
        ),
      );
    }
    if (name == budget) {
      return MaterialPageRoute<dynamic>(
        settings: settings,
        builder: (_) => BudgetScreen(
          repository: repository,
          productRepository: productRepository,
        ),
      );
    }
    if (name == AppRoutes.settings) {
      return MaterialPageRoute<dynamic>(
        settings: settings,
        builder: (_) => SettingsScreen(controller: settingsController),
      );
    }
    if (name == barcodeScanner) {
      return MaterialPageRoute<dynamic>(
        settings: settings,
        builder: (_) =>
            BarcodeScannerScreen(productRepository: productRepository),
      );
    }
    if (name == productCatalog) {
      return MaterialPageRoute<dynamic>(
        settings: settings,
        builder: (_) => ProductsScreen(repository: productRepository),
      );
    }

    return MaterialPageRoute<dynamic>(
      settings: settings,
      builder: (_) =>
          ComingSoonView(title: _featureTitles[name] ?? AppConstants.appName),
    );
  }

  static const Map<String, String> _featureTitles = <String, String>{};

  /// Navigates from the shared navigation drawer without stacking top-level
  /// destinations into a browser-like history.
  static void navigateFromDrawer(
    BuildContext context, {
    required AppDestination destination,
    required AppDestination currentDestination,
    bool isSubRoute = false,
  }) {
    Navigator.of(context).pop(); // Close the drawer first.
    navigateToDestination(
      context,
      destination: destination,
      currentDestination: currentDestination,
      isSubRoute: isSubRoute,
    );
  }

  /// Navigates to a top-level destination (e.g., from the floating pill bottom
  /// navigation bar or header shortcut) without stacking duplicate routes.
  static void navigateToDestination(
    BuildContext context, {
    required AppDestination destination,
    required AppDestination currentDestination,
    bool isSubRoute = false,
  }) {
    final NavigatorState navigator = Navigator.of(context);
    if (!isSubRoute && destination == currentDestination) {
      return;
    }
    if (destination == AppDestination.groceryLists) {
      navigator.popUntil((Route<dynamic> route) => route.isFirst);
      return;
    }
    navigator.pushNamedAndRemoveUntil(
      destination.route,
      (Route<dynamic> route) => route.isFirst,
    );
  }
}
