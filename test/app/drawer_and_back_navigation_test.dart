import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/app/app.dart';
import 'package:grocery_scan/features/grocery_lists/presentation/grocery_list_detail_screen.dart';
import 'package:grocery_scan/features/grocery_lists/presentation/grocery_lists_screen.dart';

void main() {
  Future<void> openDrawerDestination(WidgetTester tester, String label) async {
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDrawerDestination, label));
    await tester.pumpAndSettle();
  }

  Future<void> pressSystemBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  testWidgets(
    'switching Budget -> Statistics -> Settings does not stack routes and single Back returns to Grocery Lists',
    (WidgetTester tester) async {
      await tester.pumpWidget(const GroceryScanApp());
      await tester.pumpAndSettle();
      expect(find.text('Grocery Lists'), findsOneWidget);

      await openDrawerDestination(tester, 'Budget');
      expect(find.text('Budget'), findsOneWidget);

      await openDrawerDestination(tester, 'Statistics');
      expect(find.text('Statistics'), findsOneWidget);

      await openDrawerDestination(tester, 'Settings');
      expect(find.text('Settings'), findsOneWidget);

      // Tapping the currently active destination only closes the drawer.
      await openDrawerDestination(tester, 'Settings');
      expect(find.text('Settings'), findsOneWidget);

      // One Back press jumps straight back to root Grocery Lists.
      await pressSystemBack(tester);
      expect(find.text('Grocery Lists'), findsOneWidget);
      expect(find.text('Settings'), findsNothing);
      expect(find.text('Statistics'), findsNothing);
      expect(find.text('Budget'), findsNothing);
    },
  );

  testWidgets(
    'tapping Grocery Lists from another drawer screen returns to root without pushing a duplicate Home',
    (WidgetTester tester) async {
      await tester.pumpWidget(const GroceryScanApp());
      await tester.pumpAndSettle();

      await openDrawerDestination(tester, 'Shopping History');
      expect(find.text('Shopping History'), findsOneWidget);

      await openDrawerDestination(tester, 'Grocery Lists');
      expect(find.text('Grocery Lists'), findsOneWidget);

      // Root route cannot pop further via Navigator.
      final NavigatorState navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      expect(navigator.canPop(), isFalse);
    },
  );

  testWidgets(
    'Back closes open Navigation Drawer first on Home and secondary drawer screens',
    (WidgetTester tester) async {
      await tester.pumpWidget(const GroceryScanApp());
      await tester.pumpAndSettle();

      // Open drawer on Home and press Back -> closes drawer, no exit SnackBar.
      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationDrawer), findsOneWidget);

      await pressSystemBack(tester);
      expect(find.byType(NavigationDrawer), findsNothing);
      expect(find.text('Press back again to exit'), findsNothing);
      expect(find.text('Grocery Lists'), findsOneWidget);

      // Open drawer on Budget and press Back -> closes drawer, stays on Budget.
      await openDrawerDestination(tester, 'Budget');
      expect(find.text('Budget'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationDrawer), findsOneWidget);

      await pressSystemBack(tester);
      expect(find.byType(NavigationDrawer), findsNothing);
      expect(find.text('Budget'), findsOneWidget);
    },
  );

  testWidgets(
    'Back on Grocery Lists collapses an open SpeedDialFab first without showing exit prompt',
    (WidgetTester tester) async {
      await tester.pumpWidget(const GroceryScanApp());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('home-speed-dial-fab')));
      await tester.pumpAndSettle();
      expect(find.text('Add List'), findsOneWidget);

      await pressSystemBack(tester);
      expect(find.text('Add List'), findsNothing);
      expect(find.text('Press back again to exit'), findsNothing);
    },
  );

  testWidgets(
    'Back on Grocery Lists shows Press back again to exit on first press and exits on second press within 2 seconds',
    (WidgetTester tester) async {
      DateTime fakeNow = DateTime(2026, 12, 5, 1, 0, 0);
      int systemPopCalls = 0;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (
            MethodCall call,
          ) async {
            if (call.method == 'SystemNavigator.pop') {
              systemPopCalls += 1;
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await tester.pumpWidget(
        MaterialApp(home: GroceryListsScreen(now: () => fakeNow)),
      );
      await tester.pumpAndSettle();

      // 1st Back press: shows SnackBar, does not exit.
      await pressSystemBack(tester);
      expect(find.text('Press back again to exit'), findsOneWidget);
      expect(systemPopCalls, 0);

      // 2nd Back press AFTER >2 seconds: resets timer, still does not exit.
      fakeNow = fakeNow.add(const Duration(seconds: 3));
      await pressSystemBack(tester);
      expect(find.text('Press back again to exit'), findsOneWidget);
      expect(systemPopCalls, 0);

      // 3rd Back press WITHIN 2 seconds: invokes SystemNavigator.pop().
      fakeNow = fakeNow.add(const Duration(seconds: 1));
      await pressSystemBack(tester);
      expect(systemPopCalls, 1);
    },
  );

  testWidgets(
    'detail screen (GroceryListDetailScreen) still pops back one step normally',
    (WidgetTester tester) async {
      await tester.pumpWidget(const GroceryScanApp());
      await tester.pumpAndSettle();

      // Open a list from Home -> Back returns to Home without exit prompt.
      await tester.tap(find.text('Weekly groceries'));
      await tester.pumpAndSettle();
      expect(find.byType(GroceryListDetailScreen), findsOneWidget);

      await pressSystemBack(tester);
      expect(find.byType(GroceryListDetailScreen), findsNothing);
      expect(find.text('Grocery Lists'), findsOneWidget);
      expect(find.text('Press back again to exit'), findsNothing);

      // Open a completed list from Shopping History -> Back returns to History -> Back returns to Home.
      await openDrawerDestination(tester, 'Shopping History');
      expect(find.text('Shopping History'), findsOneWidget);

      await tester.tap(find.text('Weekend BBQ'));
      await tester.pumpAndSettle();
      expect(find.byType(GroceryListDetailScreen), findsOneWidget);

      await pressSystemBack(tester);
      expect(find.byType(GroceryListDetailScreen), findsNothing);
      expect(find.text('Shopping History'), findsOneWidget);

      await pressSystemBack(tester);
      expect(find.text('Grocery Lists'), findsOneWidget);
    },
  );
}
