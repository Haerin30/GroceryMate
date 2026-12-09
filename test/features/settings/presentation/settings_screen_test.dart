import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/app/app.dart';
import 'package:grocery_scan/app/theme/app_theme.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/presentation/widgets/grocery_list_card.dart';
import 'package:grocery_scan/features/settings/domain/app_color_theme.dart';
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
      expect(
        app.theme?.colorScheme.primary,
        AppColorTheme.monochrome.lightSeed,
      );
      expect(
        app.theme?.scaffoldBackgroundColor,
        AppColorTheme.monochrome.lightSurface,
      );
      expect(
        app.darkTheme?.colorScheme.primary,
        AppColorTheme.monochrome.darkPrimary,
      );
      expect(
        app.darkTheme?.scaffoldBackgroundColor,
        AppColorTheme.monochrome.darkSurface,
      );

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

      // Verify Currency & Calculation Rules section.
      await tester.scrollUntilVisible(
        find.text('Currency & Calculation Rules'),
        100,
      );
      expect(find.text('Currency & Calculation Rules'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Philippine Peso (PHP / ₱)'),
        100,
      );
      expect(find.text('Philippine Peso (PHP / ₱)'), findsOneWidget);
      expect(find.textContaining('Actual Spending'), findsNothing);

      // Verify About & Local Storage section.
      await tester.scrollUntilVisible(find.text('About & Local Storage'), 100);
      expect(find.text('About & Local Storage'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Local SQLite Storage'), 100);
      expect(find.text('GroceryMate'), findsOneWidget);
      expect(find.text('Local SQLite Storage'), findsOneWidget);
      expect(find.textContaining('Actual Spending'), findsNothing);

      final SafeArea safeArea = tester.widget<SafeArea>(
        find
            .descendant(
              of: find.byType(Scaffold),
              matching: find.byType(SafeArea),
            )
            .first,
      );
      expect(safeArea.top, isFalse);
      expect(safeArea.bottom, isTrue);
    },
  );

  testWidgets(
    'displays all 5 color themes with Monochrome default and updates Light and Dark ColorSchemes live',
    (WidgetTester tester) async {
      final SettingsController settingsController = SettingsController();
      addTearDown(settingsController.dispose);

      await tester.pumpWidget(
        GroceryScanApp(settingsController: settingsController),
      );
      await tester.pump();

      // Open Settings via the drawer.
      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(NavigationDrawerDestination, 'Settings'),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Warm Sand'), 200);

      expect(find.text('Color Theme'), findsOneWidget);
      for (final AppColorTheme palette in AppColorTheme.values) {
        expect(find.text(palette.label), findsOneWidget);
        expect(
          find.byKey(Key('settings-color-theme-${palette.storageValue}')),
          findsOneWidget,
        );
      }

      // Monochrome is selected by default.
      expect(
        find.byKey(const Key('settings-color-theme-check-monochrome')),
        findsOneWidget,
      );

      // Switch through each palette and assert live theme updates.
      for (final AppColorTheme palette in <AppColorTheme>[
        AppColorTheme.sageGreen,
        AppColorTheme.slateBlue,
        AppColorTheme.eucalyptusTeal,
        AppColorTheme.warmSand,
        AppColorTheme.monochrome,
      ]) {
        final Finder tileFinder = find.byKey(
          Key('settings-color-theme-${palette.storageValue}'),
        );
        await tester.ensureVisible(tileFinder);
        await tester.pumpAndSettle();
        await tester.tap(tileFinder);
        await tester.pumpAndSettle();

        expect(settingsController.colorTheme, palette);
        expect(
          find.byKey(Key('settings-color-theme-check-${palette.storageValue}')),
          findsOneWidget,
        );

        final MaterialApp app = tester.widget<MaterialApp>(
          find.byType(MaterialApp),
        );
        expect(app.theme?.colorScheme.primary, palette.lightSeed);
        expect(app.theme?.scaffoldBackgroundColor, palette.lightSurface);
        expect(app.darkTheme?.colorScheme.primary, palette.darkPrimary);
        expect(app.darkTheme?.scaffoldBackgroundColor, palette.darkSurface);
      }
    },
  );

  testWidgets(
    'keeps GroceryListCard semantic status stripes fixed across all color themes',
    (WidgetTester tester) async {
      final DateTime now = DateTime(2026, 5, 1);
      final List<GroceryList> lists = <GroceryList>[
        GroceryList(
          id: 'active-list',
          title: 'Active List',
          status: GroceryListStatus.active,
          updatedAt: now,
        ),
        GroceryList(
          id: 'completed-list',
          title: 'Completed List',
          status: GroceryListStatus.completed,
          updatedAt: now,
          completedAt: now,
        ),
        GroceryList(
          id: 'archived-list',
          title: 'Archived List',
          status: GroceryListStatus.archived,
          updatedAt: now,
        ),
      ];

      for (final AppColorTheme palette in AppColorTheme.values) {
        for (final ThemeData themeData in <ThemeData>[
          AppTheme.lightFor(palette),
          AppTheme.darkFor(palette),
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: themeData,
              home: Scaffold(
                body: ListView(
                  children: lists
                      .map(
                        (GroceryList list) => GroceryListCard(
                          groceryList: list,
                          onTap: () {},
                          onEdit: () {},
                          onDelete: () {},
                          onStatusChanged: (_) async => true,
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
          );
          await tester.pump();

          final Container activeBar = tester.widget<Container>(
            find.byKey(const Key('grocery-list-status-bar-active-list')),
          );
          final Container completedBar = tester.widget<Container>(
            find.byKey(const Key('grocery-list-status-bar-completed-list')),
          );
          final Container archivedBar = tester.widget<Container>(
            find.byKey(const Key('grocery-list-status-bar-archived-list')),
          );

          expect(activeBar.color, GroceryListStatusAccent.active);
          expect(completedBar.color, GroceryListStatusAccent.completed);
          expect(archivedBar.color, GroceryListStatusAccent.archived);
        }
      }
    },
  );
}
