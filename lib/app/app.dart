import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';
import '../features/grocery_lists/data/grocery_list_repository.dart';
import '../features/products/data/product_repository.dart';
import '../features/settings/data/settings_repository.dart';
import '../features/settings/state/settings_controller.dart';
import 'router/app_routes.dart';
import 'theme/app_theme.dart';

/// Root widget of GroceryMate.
class GroceryScanApp extends StatefulWidget {
  const GroceryScanApp({
    super.key,
    this.repository,
    this.productRepository,
    this.settingsRepository,
    this.settingsController,
  });

  /// Supplied by `main()`; widget tests can omit repositories to use in-memory
  /// data.
  final GroceryListRepository? repository;

  /// Product Catalog persistence boundary.
  final ProductRepository? productRepository;

  /// Local Settings persistence boundary.
  final SettingsRepository? settingsRepository;

  /// Optional controller override for tests inspecting live theme updates.
  final SettingsController? settingsController;

  @override
  State<GroceryScanApp> createState() => _GroceryScanAppState();
}

class _GroceryScanAppState extends State<GroceryScanApp> {
  late final SettingsController _settingsController =
      widget.settingsController ??
      SettingsController(repository: widget.settingsRepository);

  @override
  void dispose() {
    if (widget.settingsController == null) {
      _settingsController.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settingsController,
      builder: (BuildContext context, Widget? child) {
        return MaterialApp(
          title: AppConstants.appName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightFor(_settingsController.colorTheme),
          darkTheme: AppTheme.darkFor(_settingsController.colorTheme),
          themeMode: _settingsController.themeMode,
          initialRoute: AppRoutes.groceryLists,
          onGenerateRoute: (RouteSettings settings) =>
              AppRoutes.onGenerateRoute(
                settings,
                repository: widget.repository,
                productRepository: widget.productRepository,
                settingsController: _settingsController,
              ),
        );
      },
    );
  }
}
