import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/app/app.dart';
import 'package:grocery_scan/features/settings/domain/app_theme_preference.dart';
import 'package:grocery_scan/features/settings/state/settings_controller.dart';

void main() {
  testWidgets(
    'displays offline settings sections and updates GroceryScanApp ThemeMode live',
    (WidgetTester tester) async {
      final SettingsController settingsController = SettingsController();
      addTearDown(settingsController.dispose);

      await tester.pumpWidget(
        GroceryScanApp(settingsController: settingsController),
      );
      await tester.pump();

      MaterialApp app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.themeMode, ThemeMode.system);

      // Navigate to Settings via the drawer.
      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(NavigationDrawerDestination, 'Settings'),
      );
      await tester.pumpAndSettle();

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('System Default'), findsOneWidget);
      expect(find.text('Light'), findsOneWidget);
      expect(find.text('Dark'), findsOneWidget);

      // Switch to Dark mode and verify live MaterialApp themeMode update.
      await tester.tap(find.byKey(const Key('settings-theme-dark')));
      await tester.pumpAndSettle();

      expect(settingsController.themePreference, AppThemePreference.dark);
      app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.themeMode, ThemeMode.dark);

      // Switch to Light mode and verify live MaterialApp themeMode update.
      await tester.tap(find.byKey(const Key('settings-theme-light')));
      await tester.pumpAndSettle();

      expect(settingsController.themePreference, AppThemePreference.light);
      app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.themeMode, ThemeMode.light);

      // Verify Currency & Calculation Rules and About & Local Storage sections.
      await tester.scrollUntilVisible(find.text('About & Local Storage'), 200);
      expect(find.text('Currency & Calculation Rules'), findsOneWidget);
      expect(find.text('Philippine Peso (PHP / ₱)'), findsOneWidget);
      expect(find.text('GroceryMate'), findsOneWidget);
      expect(find.text('Local SQLite Storage'), findsOneWidget);
      expect(find.textContaining('Actual Spending'), findsNothing);
    },
  );
}
