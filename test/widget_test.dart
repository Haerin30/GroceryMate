import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:grocery_scan/app/app.dart';
import 'package:grocery_scan/app/theme/app_theme.dart';
import 'package:grocery_scan/features/settings/domain/app_theme_preference.dart';
import 'package:grocery_scan/features/settings/state/settings_controller.dart';

void main() {
  testWidgets('starts on Grocery Lists with the core controls', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GroceryScanApp());
    await tester.pump();

    expect(find.text('Grocery Lists'), findsOneWidget);
    expect(find.text('Your lists'), findsOneWidget);
    expect(find.byIcon(Icons.menu), findsOneWidget);

    // Top-right AppBar actions were moved into the expandable bottom-right FAB.
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(Icons.add),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(Icons.barcode_reader),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byIcon(Icons.calculate),
      ),
      findsNothing,
    );

    expect(find.byKey(const Key('home-speed-dial-fab')), findsOneWidget);
    await tester.tap(find.byKey(const Key('home-speed-dial-fab')));
    await tester.pumpAndSettle();
    expect(find.text('Add List'), findsOneWidget);
    expect(find.text('Barcode Scan'), findsOneWidget);
    expect(find.text('Quick Calculate'), findsOneWidget);
    await tester.tap(find.byKey(const Key('home-speed-dial-scrim')));
    await tester.pumpAndSettle();

    for (final String filter in <String>[
      'All',
      'Active',
      'Completed',
      'Archived',
    ]) {
      expect(find.widgetWithText(ChoiceChip, filter), findsOneWidget);
    }

    expect(find.text('Weekly groceries'), findsOneWidget);
  });

  testWidgets('navigation drawer lists every GroceryMate section', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GroceryScanApp());

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();

    for (final String label in <String>[
      'Grocery Lists',
      'Product Catalog',
      'Budget',
      'Statistics',
      'Shopping History',
      'Settings',
    ]) {
      expect(
        find.widgetWithText(NavigationDrawerDestination, label),
        findsOneWidget,
      );
    }
    expect(
      find.widgetWithText(NavigationDrawerDestination, 'Product Prices'),
      findsNothing,
    );
  });

  testWidgets('opens the Product Catalog from the navigation drawer', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GroceryScanApp());

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(NavigationDrawerDestination, 'Product Catalog'),
    );
    await tester.pumpAndSettle();

    expect(find.text('Product Catalog'), findsOneWidget);
    expect(find.byKey(const Key('product-search-field')), findsOneWidget);
    expect(find.byTooltip('Add Product'), findsOneWidget);
  });

  testWidgets('opens Shopping History from the navigation drawer', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GroceryScanApp());

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(NavigationDrawerDestination, 'Shopping History'),
    );
    await tester.pumpAndSettle();

    expect(find.text('Shopping History'), findsOneWidget);
    expect(find.text('Weekend BBQ'), findsOneWidget);
    expect(find.text('Weekly groceries'), findsNothing);
    expect(find.text("Last month's essentials"), findsNothing);
  });

  testWidgets('opens Statistics from the navigation drawer', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GroceryScanApp());

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(NavigationDrawerDestination, 'Statistics'),
    );
    await tester.pumpAndSettle();

    expect(find.text('Statistics'), findsOneWidget);
    expect(find.text('Total Estimated Spending'), findsOneWidget);
    expect(find.text('Statistics is coming soon'), findsNothing);
    expect(
      find.byKey(const Key('statistics-completed-trips-count')),
      findsOneWidget,
    );
  });

  testWidgets('opens Budget from the navigation drawer', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GroceryScanApp());

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(NavigationDrawerDestination, 'Budget'),
    );
    await tester.pumpAndSettle();

    expect(find.text('Budget'), findsOneWidget);
    expect(find.text('Active Lists Budget Overview'), findsOneWidget);
    expect(find.text('Budget is coming soon'), findsNothing);
  });

  testWidgets('opens Settings from the navigation drawer', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const GroceryScanApp());

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(NavigationDrawerDestination, 'Settings'),
    );
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Settings is coming soon'), findsNothing);
  });

  testWidgets(
    'navigation drawer uses dark-mode onPrimary icon contrast and filled selected icons',
    (WidgetTester tester) async {
      final SettingsController settings = SettingsController(
        initialThemePreference: AppThemePreference.dark,
      );
      addTearDown(settings.dispose);

      await tester.pumpWidget(GroceryScanApp(settingsController: settings));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();

      final Icon cartIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byType(NavigationDrawer),
          matching: find.byIcon(Icons.shopping_cart),
        ),
      );
      expect(cartIcon.color, AppTheme.dark.colorScheme.onPrimary);

      final NavigationDrawerDestination homeDestination = tester
          .widget<NavigationDrawerDestination>(
            find.widgetWithText(NavigationDrawerDestination, 'Grocery Lists'),
          );
      expect((homeDestination.icon as Icon).icon, Icons.list_alt_outlined);
      expect((homeDestination.selectedIcon as Icon).icon, Icons.list_alt);
    },
  );
}
