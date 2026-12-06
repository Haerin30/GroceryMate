import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grocery_scan/app/router/app_routes.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_category.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list.dart';
import 'package:grocery_scan/features/grocery_lists/domain/grocery_list_item.dart';
import 'package:grocery_scan/features/grocery_lists/presentation/grocery_lists_screen.dart';
import 'package:grocery_scan/features/grocery_lists/presentation/widgets/grocery_list_card.dart';
import 'package:grocery_scan/features/grocery_lists/presentation/widgets/quick_calculator_sheet.dart';
import 'package:grocery_scan/features/grocery_lists/state/grocery_list_controller.dart';
import 'package:grocery_scan/features/scanner/presentation/barcode_scanner_screen.dart';

/// Records status writes and can simulate a repository failure without pulling
/// Drift into every widget test.
class TrackingController extends GroceryListController {
  TrackingController({
    required List<GroceryList> initialLists,
    this.failStatusUpdate = false,
  }) : super(initialLists: initialLists, now: () => DateTime(2026, 11, 20, 9));

  final bool failStatusUpdate;
  final List<GroceryListStatus> statusCalls = <GroceryListStatus>[];

  @override
  Future<GroceryList?> setStatus(String id, GroceryListStatus status) async {
    statusCalls.add(status);
    if (failStatusUpdate) {
      throw StateError('Simulated SQLite write failure');
    }
    return super.setStatus(id, status);
  }
}

void main() {
  late GroceryListController controller;

  setUp(() {
    controller = GroceryListController(
      initialLists: const <GroceryList>[],
      now: () => DateTime(2026, 11, 20, 9),
    );
  });

  Widget buildApp() => MaterialApp(
    home: GroceryListsScreen(
      controller: controller,
      enableScannerCamera: false,
    ),
  );

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(800, 1600),
  }) async {
    // A tall surface keeps every ListTile built so card-order assertions are
    // not dependent on offscreen ListView laziness. Swipe tests opt into a
    // phone-sized surface so the drag distance stays within the card.
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
  }

  Future<void> openAddForm(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('home-speed-dial-fab')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('speed-dial-action-add-list')));
    await tester.pumpAndSettle();
  }

  Future<void> openCardMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('List options'));
    await tester.pumpAndSettle();
  }

  List<String> cardTitles(WidgetTester tester) => tester
      .widgetList<GroceryListCard>(find.byType(GroceryListCard))
      .map((GroceryListCard card) => card.groceryList.title)
      .toList();

  Finder cardWithId(String id) => find.byKey(Key('grocery-list-$id'));

  /// Explicit pointer moves give the horizontal recognizer a full drag, which
  /// is closer to a real finger than the instantaneous [WidgetTester.drag].
  Future<void> swipeCard(
    WidgetTester tester,
    String id,
    Offset distance,
  ) async {
    expect(cardWithId(id), findsOneWidget);
    final TestGesture gesture = await tester.startGesture(
      tester.getCenter(cardWithId(id)),
    );
    const int steps = 10;
    for (int step = 1; step <= steps; step++) {
      await gesture.moveBy(distance / steps.toDouble());
      await tester.pump();
    }
    await gesture.up();
    await tester.pumpAndSettle();
  }

  Future<void> selectNewCategoryOption(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('grocery-list-category-field')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create new category…').last);
    await tester.pumpAndSettle();
  }

  group('create', () {
    testWidgets('creates a list with a name, category, and budget', (
      WidgetTester tester,
    ) async {
      await pumpApp(tester);
      expect(find.text('No lists yet'), findsOneWidget);

      await openAddForm(tester);
      await tester.enterText(
        find.byKey(const Key('grocery-list-name-field')),
        'Monthly shop',
      );
      await tester.enterText(
        find.byKey(const Key('grocery-list-budget-field')),
        '1200',
      );
      await tester.tap(find.byKey(const Key('grocery-list-save-button')));
      await tester.pumpAndSettle();

      expect(controller.lists, hasLength(1));
      expect(controller.lists.single.title, 'Monthly shop');
      expect(find.text('Monthly shop'), findsOneWidget);
      expect(find.text('Budget: ₱1200.00'), findsOneWidget);
      expect(find.text('No lists yet'), findsNothing);
    });

    testWidgets('requires a non-empty name', (WidgetTester tester) async {
      await pumpApp(tester);
      await openAddForm(tester);

      await tester.tap(find.byKey(const Key('grocery-list-save-button')));
      await tester.pump();

      expect(find.text('Enter a list name.'), findsOneWidget);
      expect(controller.lists, isEmpty);
    });

    testWidgets('validates an optional budget', (WidgetTester tester) async {
      await pumpApp(tester);
      await openAddForm(tester);
      await tester.enterText(
        find.byKey(const Key('grocery-list-name-field')),
        'Budget checks',
      );

      await tester.enterText(
        find.byKey(const Key('grocery-list-budget-field')),
        '-5',
      );
      await tester.tap(find.byKey(const Key('grocery-list-save-button')));
      await tester.pump();
      expect(find.text('Budget must be zero or more.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('grocery-list-budget-field')),
        'abc',
      );
      await tester.tap(find.byKey(const Key('grocery-list-save-button')));
      await tester.pump();
      expect(find.text('Enter a valid amount.'), findsOneWidget);
      expect(controller.lists, isEmpty);

      await tester.enterText(
        find.byKey(const Key('grocery-list-budget-field')),
        '',
      );
      await tester.tap(find.byKey(const Key('grocery-list-save-button')));
      await tester.pumpAndSettle();

      expect(controller.lists.single.budget, isNull);
      expect(find.text('No budget set'), findsOneWidget);
    });
  });

  group('update and delete', () {
    setUp(() {
      controller = GroceryListController(
        initialLists: <GroceryList>[
          GroceryList(
            id: 'seed',
            title: 'Weekly groceries',
            category: GroceryCategory.weekly,
            status: GroceryListStatus.active,
            budget: 100,
            updatedAt: DateTime(2026, 11, 18),
          ),
        ],
        now: () => DateTime(2026, 11, 20, 9),
      );
    });

    testWidgets('edits name, category, and budget immediately', (
      WidgetTester tester,
    ) async {
      await pumpApp(tester);
      await openCardMenu(tester);
      await tester.tap(find.text('Edit').last);
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('grocery-list-name-field')),
            )
            .controller!
            .text,
        'Weekly groceries',
      );

      await tester.enterText(
        find.byKey(const Key('grocery-list-name-field')),
        'Renamed list',
      );
      await tester.enterText(
        find.byKey(const Key('grocery-list-budget-field')),
        '999',
      );
      await tester.tap(find.byKey(const Key('grocery-list-save-button')));
      await tester.pumpAndSettle();

      expect(controller.lists.single.id, 'seed');
      expect(controller.lists.single.title, 'Renamed list');
      expect(controller.lists.single.budget, 999);
      expect(find.text('Renamed list'), findsOneWidget);
      expect(find.text('Budget: ₱999.00'), findsOneWidget);
      expect(find.text('Weekly groceries'), findsNothing);
    });

    testWidgets('deletes only after confirmation', (WidgetTester tester) async {
      await pumpApp(tester);

      await openCardMenu(tester);
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();
      expect(find.text('Delete list?'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(controller.lists, hasLength(1));
      expect(find.text('Weekly groceries'), findsOneWidget);

      await openCardMenu(tester);
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(controller.lists, isEmpty);
      expect(find.byType(GroceryListCard), findsNothing);
      expect(find.text('No lists yet'), findsOneWidget);
    });

    testWidgets('changes status from the card menu', (
      WidgetTester tester,
    ) async {
      await pumpApp(tester);
      await openCardMenu(tester);
      await tester.tap(find.text('Mark as completed'));
      await tester.pumpAndSettle();

      expect(controller.lists.single.status, GroceryListStatus.completed);
      expect(
        tester
            .widget<Container>(
              find.byKey(const Key('grocery-list-status-bar-seed')),
            )
            .color,
        GroceryListStatusAccent.completed,
      );
      await tester.tap(find.byKey(const Key('grocery-list-expand-seed')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(GroceryListCard),
          matching: find.text('Completed'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(ChoiceChip, 'Completed'));
      await tester.pumpAndSettle();
      expect(cardTitles(tester), <String>['Weekly groceries']);
    });
  });

  group('categories', () {
    testWidgets('creates a custom category and blocks duplicates', (
      WidgetTester tester,
    ) async {
      await pumpApp(tester);
      await openAddForm(tester);
      await selectNewCategoryOption(tester);

      await tester.enterText(
        find.byKey(const Key('grocery-list-new-category-field')),
        'Holiday',
      );
      await tester.enterText(
        find.byKey(const Key('grocery-list-name-field')),
        'Party food',
      );
      await tester.tap(find.byKey(const Key('grocery-list-save-button')));
      await tester.pumpAndSettle();

      expect(controller.customCategories.single.name, 'Holiday');
      expect(controller.lists.single.category?.name, 'Holiday');
      expect(find.widgetWithText(ChoiceChip, 'Holiday'), findsOneWidget);

      await openAddForm(tester);
      await selectNewCategoryOption(tester);
      await tester.enterText(
        find.byKey(const Key('grocery-list-new-category-field')),
        '  holiday  ',
      );
      await tester.enterText(
        find.byKey(const Key('grocery-list-name-field')),
        'Another list',
      );
      await tester.tap(find.byKey(const Key('grocery-list-save-button')));
      await tester.pump();
      expect(
        find.text('A category with this name already exists.'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('grocery-list-new-category-field')),
        'Weekly',
      );
      await tester.tap(find.byKey(const Key('grocery-list-save-button')));
      await tester.pump();
      expect(
        find.text('A category with this name already exists.'),
        findsOneWidget,
      );
      expect(controller.customCategories, hasLength(1));
      expect(controller.lists, hasLength(1));

      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
    });
  });

  group('filtering and sorting', () {
    setUp(() {
      controller = GroceryListController(
        initialLists: <GroceryList>[
          GroceryList(
            id: '1',
            title: 'Weekly groceries',
            category: GroceryCategory.weekly,
            status: GroceryListStatus.active,
            updatedAt: DateTime(2026, 11, 20),
          ),
          GroceryList(
            id: '2',
            title: 'Weekend BBQ',
            category: GroceryCategory.party,
            status: GroceryListStatus.completed,
            budget: 3000,
            updatedAt: DateTime(2026, 11, 10),
          ),
          GroceryList(
            id: '3',
            title: 'Party leftovers',
            category: GroceryCategory.party,
            status: GroceryListStatus.active,
            updatedAt: DateTime(2026, 11, 8),
          ),
        ],
        now: () => DateTime(2026, 11, 20, 9),
      );
    });

    testWidgets('status and category filters work together', (
      WidgetTester tester,
    ) async {
      await pumpApp(tester);
      expect(cardTitles(tester).length, 3);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Completed'));
      await tester.pumpAndSettle();
      expect(cardTitles(tester), <String>['Weekend BBQ']);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Party'));
      await tester.pumpAndSettle();
      expect(cardTitles(tester), <String>['Weekend BBQ']);

      await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
      await tester.pumpAndSettle();
      expect(cardTitles(tester), <String>['Weekend BBQ', 'Party leftovers']);

      await tester.tap(find.widgetWithText(ChoiceChip, 'All categories'));
      await tester.pumpAndSettle();
      expect(cardTitles(tester).length, 3);
    });

    testWidgets('sorts by budget and name with no-budget lists last', (
      WidgetTester tester,
    ) async {
      controller = GroceryListController(
        initialLists: <GroceryList>[
          GroceryList(
            id: '1',
            title: 'Zed high',
            budget: 500,
            estimatedTotal: 5,
            updatedAt: DateTime(2026, 11, 20),
          ),
          GroceryList(
            id: '2',
            title: 'Alpha low',
            budget: 100,
            estimatedTotal: 20,
            updatedAt: DateTime(2026, 11, 18),
          ),
          GroceryList(
            id: '3',
            title: 'No budget',
            estimatedTotal: 10,
            updatedAt: DateTime(2026, 11, 16),
          ),
        ],
        now: () => DateTime(2026, 11, 20, 9),
      );
      await pumpApp(tester);

      await tester.tap(find.byTooltip('Sort lists'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Budget (highest first)'));
      await tester.pumpAndSettle();
      expect(cardTitles(tester), <String>[
        'Zed high',
        'Alpha low',
        'No budget',
      ]);

      await tester.tap(find.byTooltip('Sort lists'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Name (A–Z)'));
      await tester.pumpAndSettle();
      expect(cardTitles(tester), <String>[
        'Alpha low',
        'No budget',
        'Zed high',
      ]);

      await tester.tap(find.byTooltip('Sort lists'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Estimated total (highest first)'));
      await tester.pumpAndSettle();
      expect(cardTitles(tester), <String>[
        'Alpha low',
        'No budget',
        'Zed high',
      ]);
    });
  });

  group('collapsible categories', () {
    setUp(() {
      controller = GroceryListController(
        initialLists: <GroceryList>[
          GroceryList(
            id: '1',
            title: 'Weekly groceries',
            category: GroceryCategory.weekly,
            status: GroceryListStatus.active,
            updatedAt: DateTime(2026, 11, 20),
          ),
          GroceryList(
            id: '2',
            title: 'Weekend BBQ',
            category: GroceryCategory.party,
            status: GroceryListStatus.completed,
            updatedAt: DateTime(2026, 11, 10),
          ),
        ],
        now: () => DateTime(2026, 11, 20, 9),
      );
    });

    testWidgets('collapses to the selected label and expands without losing '
        'the combined filters', (WidgetTester tester) async {
      await pumpApp(tester);

      // Expanded is the first-launch default.
      expect(find.widgetWithText(ChoiceChip, 'All categories'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'No category'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Completed'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Party'));
      await tester.pumpAndSettle();
      expect(cardTitles(tester), <String>['Weekend BBQ']);

      await tester.tap(find.byKey(const Key('category-section-toggle')));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(ChoiceChip, 'All categories'), findsNothing);
      expect(find.text('Party'), findsOneWidget);
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Completed'))
            .selected,
        isTrue,
      );
      expect(cardTitles(tester), <String>['Weekend BBQ']);

      await tester.tap(find.byKey(const Key('category-section-toggle')));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(ChoiceChip, 'All categories'), findsOneWidget);
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Party'))
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Completed'))
            .selected,
        isTrue,
      );
      expect(cardTitles(tester), <String>['Weekend BBQ']);
    });

    testWidgets('repeated collapse and expand cycles keep working with a '
        'selected category', (WidgetTester tester) async {
      await pumpApp(tester);
      expect(find.widgetWithText(ChoiceChip, 'All categories'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Party'));
      await tester.pumpAndSettle();

      final Finder toggle = find.byKey(const Key('category-section-toggle'));
      for (int cycle = 0; cycle < 3; cycle++) {
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(
          find.widgetWithText(ChoiceChip, 'All categories'),
          findsNothing,
          reason: 'chips still visible after collapsing in cycle $cycle',
        );
        expect(find.text('Party'), findsOneWidget);

        await tester.tap(toggle);
        await tester.pumpAndSettle();

        expect(
          find.widgetWithText(ChoiceChip, 'All categories'),
          findsOneWidget,
          reason: 'expanded chips missing after cycle $cycle',
        );
        expect(
          tester
              .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Party'))
              .selected,
          isTrue,
        );
      }

      // A second tap during the collapse animation must still reach the same
      // compact header and leave the chips expanded.
      await tester.tap(toggle);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ChoiceChip, 'All categories'), findsOneWidget);
    });

    testWidgets('stays inside the vertical scroll view on a small phone', (
      WidgetTester tester,
    ) async {
      controller = GroceryListController(
        initialLists: <GroceryList>[
          for (int index = 1; index <= 6; index++)
            GroceryList(
              id: '$index',
              title: 'List $index',
              category: GroceryCategory.weekly,
              status: GroceryListStatus.active,
              updatedAt: DateTime(2026, 11, 20),
            ),
        ],
        now: () => DateTime(2026, 11, 20, 9),
      );
      await pumpApp(tester, size: const Size(360, 640));
      final Finder toggle = find.byKey(const Key('category-section-toggle'));

      expect(
        find.descendant(of: find.byType(CustomScrollView), matching: toggle),
        findsOneWidget,
      );
      final double initialTop = tester.getTopLeft(toggle).dy;
      expect(initialTop, greaterThanOrEqualTo(0));

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -180));
      await tester.pumpAndSettle();

      // The header scrolls with the cards instead of staying pinned.
      expect(initialTop, greaterThanOrEqualTo(0));
      expect(tester.getTopLeft(toggle).dy, lessThan(initialTop));
      expect(find.byType(GroceryListCard), findsWidgets);
    });
  });

  group('swipe status transitions', () {
    const List<
      ({
        String from,
        GroceryListStatus status,
        double dx,
        GroceryListStatus expected,
      })
    >
    transitions =
        <
          ({
            String from,
            GroceryListStatus status,
            double dx,
            GroceryListStatus expected,
          })
        >[
          (
            from: 'active right',
            status: GroceryListStatus.active,
            dx: 140,
            expected: GroceryListStatus.completed,
          ),
          (
            from: 'active left',
            status: GroceryListStatus.active,
            dx: -140,
            expected: GroceryListStatus.archived,
          ),
          (
            from: 'completed right',
            status: GroceryListStatus.completed,
            dx: 140,
            expected: GroceryListStatus.active,
          ),
          (
            from: 'completed left',
            status: GroceryListStatus.completed,
            dx: -140,
            expected: GroceryListStatus.archived,
          ),
          (
            from: 'archived right',
            status: GroceryListStatus.archived,
            dx: 140,
            expected: GroceryListStatus.active,
          ),
          (
            from: 'archived left',
            status: GroceryListStatus.archived,
            dx: -140,
            expected: GroceryListStatus.completed,
          ),
        ];

    for (final transition in transitions) {
      testWidgets('${transition.from} → ${transition.expected.label}', (
        WidgetTester tester,
      ) async {
        controller = GroceryListController(
          initialLists: <GroceryList>[
            GroceryList(
              id: 'swipe',
              title: 'Swipe target',
              category: GroceryCategory.weekly,
              status: transition.status,
              updatedAt: DateTime(2026, 11, 20),
            ),
          ],
          now: () => DateTime(2026, 11, 20, 9),
        );
        await pumpApp(tester, size: const Size(400, 900));

        await swipeCard(tester, 'swipe', Offset(transition.dx, 0));

        expect(controller.lists, hasLength(1));
        expect(controller.lists.single.id, 'swipe');
        expect(controller.lists.single.status, transition.expected);
        expect(
          tester
              .widget<Container>(
                find.byKey(const Key('grocery-list-status-bar-swipe')),
              )
              .color,
          GroceryListStatusAccent.forStatus(transition.expected),
        );
        expect(
          find.text('Marked as ${transition.expected.label.toLowerCase()}.'),
          findsOneWidget,
        );
      });
    }

    testWidgets('shows a distinct icon and label while swiping left', (
      WidgetTester tester,
    ) async {
      controller = GroceryListController(
        initialLists: <GroceryList>[
          GroceryList(
            id: 'swipe',
            title: 'Swipe target',
            status: GroceryListStatus.active,
            updatedAt: DateTime(2026, 11, 20),
          ),
        ],
        now: () => DateTime(2026, 11, 20, 9),
      );
      await pumpApp(tester, size: const Size(400, 900));

      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(cardWithId('swipe')),
      );
      for (int step = 0; step < 7; step++) {
        await gesture.moveBy(const Offset(-10, 0));
        await tester.pump();
      }

      expect(find.text('Archive'), findsOneWidget);
      expect(find.byIcon(Icons.archive_outlined), findsOneWidget);
      expect(controller.lists.single.status, GroceryListStatus.active);

      await gesture.moveBy(const Offset(-70, 0));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(controller.lists.single.status, GroceryListStatus.archived);
    });

    testWidgets('requires the commit threshold and ignores vertical drags', (
      WidgetTester tester,
    ) async {
      controller = GroceryListController(
        initialLists: <GroceryList>[
          GroceryList(
            id: 'swipe',
            title: 'Swipe target',
            status: GroceryListStatus.active,
            updatedAt: DateTime(2026, 11, 20),
          ),
        ],
        now: () => DateTime(2026, 11, 20, 9),
      );
      await pumpApp(tester, size: const Size(400, 900));

      await swipeCard(tester, 'swipe', const Offset(40, 0));
      expect(controller.lists.single.status, GroceryListStatus.active);
      expect(find.text('Marked as completed.'), findsNothing);

      await swipeCard(tester, 'swipe', const Offset(0, -220));
      expect(controller.lists.single.status, GroceryListStatus.active);
      expect(find.text('Marked as completed.'), findsNothing);

      await swipeCard(tester, 'swipe', const Offset(140, 0));
      expect(controller.lists.single.status, GroceryListStatus.completed);
    });

    testWidgets('reversing an unfinished swipe restores the card position', (
      WidgetTester tester,
    ) async {
      controller = GroceryListController(
        initialLists: <GroceryList>[
          GroceryList(
            id: 'swipe',
            title: 'Swipe target',
            status: GroceryListStatus.active,
            updatedAt: DateTime(2026, 11, 20),
          ),
        ],
        now: () => DateTime(2026, 11, 20, 9),
      );
      await pumpApp(tester, size: const Size(400, 900));

      final Finder card = find.byKey(const Key('grocery-list-card-swipe'));
      final double initialDx = tester.getCenter(card).dx;
      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(cardWithId('swipe')),
      );
      for (int step = 0; step < 4; step++) {
        await gesture.moveBy(const Offset(12, 0));
        await tester.pump();
      }
      expect(tester.getCenter(card).dx, greaterThan(initialDx + 20));

      for (int step = 0; step < 4; step++) {
        await gesture.moveBy(const Offset(-12, 0));
        await tester.pump();
      }
      await gesture.up();
      await tester.pumpAndSettle();

      expect(tester.getCenter(card).dx, closeTo(initialDx, 1));
      expect(controller.lists.single.status, GroceryListStatus.active);
      expect(find.text('Marked as completed.'), findsNothing);
      expect(find.text('Status updated.'), findsNothing);
    });

    testWidgets('keeps action strips narrow and the card styling intact', (
      WidgetTester tester,
    ) async {
      controller = GroceryListController(
        initialLists: <GroceryList>[
          GroceryList(
            id: 'swipe',
            title: 'Swipe target',
            status: GroceryListStatus.active,
            updatedAt: DateTime(2026, 11, 20),
          ),
        ],
        now: () => DateTime(2026, 11, 20, 9),
      );
      await pumpApp(tester, size: const Size(400, 900));

      final Finder card = find.byKey(const Key('grocery-list-card-swipe'));
      final Finder leftStrip = find.byKey(
        const Key('grocery-list-swipe-action-swipe-left'),
      );
      // At rest, zero swipe background layer exists behind the card.
      expect(leftStrip, findsNothing);

      final ColorScheme colors = Theme.of(tester.element(card)).colorScheme;
      final Card cardWidget = tester.widget<Card>(card);
      expect(cardWidget.color == colors.error, isFalse);
      final ShapeBorder? shape = cardWidget.shape;
      if (shape is RoundedRectangleBorder) {
        expect(shape.side.color == colors.error, isFalse);
      }

      // Swiping right reveals the narrow left-side status strip.
      final TestGesture rightGesture = await tester.startGesture(
        tester.getCenter(cardWithId('swipe')),
      );
      for (int step = 0; step < 4; step++) {
        await rightGesture.moveBy(const Offset(12, 0));
        await tester.pump();
      }
      expect(leftStrip, findsOneWidget);
      expect(tester.getSize(leftStrip).width, lessThanOrEqualTo(100));
      expect(
        tester.getRect(leftStrip).right,
        lessThan(tester.getRect(card).center.dx),
      );
      for (int step = 0; step < 4; step++) {
        await rightGesture.moveBy(const Offset(-12, 0));
        await tester.pump();
      }
      await rightGesture.up();
      await tester.pumpAndSettle();

      bool isRed(Container container) {
        final Decoration? decoration = container.decoration;
        return container.color == colors.error ||
            (decoration is BoxDecoration && decoration.color == colors.error);
      }

      expect(
        tester
            .widgetList<Container>(
              find.descendant(
                of: cardWithId('swipe'),
                matching: find.byType(Container),
              ),
            )
            .where(isRed),
        isEmpty,
      );

      // Swiping left swaps to the right-side status strip without altering the
      // card surface or introducing a destructive red action.
      final TestGesture gesture = await tester.startGesture(
        tester.getCenter(cardWithId('swipe')),
      );
      for (int step = 0; step < 4; step++) {
        await gesture.moveBy(const Offset(-12, 0));
        await tester.pump();
      }
      final Finder rightStrip = find.byKey(
        const Key('grocery-list-swipe-action-swipe-right'),
      );
      expect(rightStrip, findsOneWidget);
      expect(tester.getSize(rightStrip).width, lessThanOrEqualTo(100));
      expect(
        tester.getRect(rightStrip).left,
        greaterThan(tester.getRect(card).center.dx),
      );

      for (int step = 0; step < 4; step++) {
        await gesture.moveBy(const Offset(12, 0));
        await tester.pump();
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(controller.lists.single.status, GroceryListStatus.active);
    });

    testWidgets('keeps the card and reports failure when persistence throws', (
      WidgetTester tester,
    ) async {
      controller = TrackingController(
        initialLists: <GroceryList>[
          GroceryList(
            id: 'swipe',
            title: 'Swipe target',
            status: GroceryListStatus.active,
            updatedAt: DateTime(2026, 11, 20),
          ),
        ],
        failStatusUpdate: true,
      );
      await pumpApp(tester, size: const Size(400, 900));

      await swipeCard(tester, 'swipe', const Offset(140, 0));

      expect(controller.lists.single.status, GroceryListStatus.active);
      expect(
        (controller as TrackingController).statusCalls,
        <GroceryListStatus>[GroceryListStatus.completed],
      );
      expect(cardWithId('swipe'), findsOneWidget);
      expect(find.text('Could not update status.'), findsOneWidget);
      expect(find.text('Marked as completed.'), findsNothing);
      expect(find.widgetWithText(SnackBarAction, 'Undo'), findsNothing);
    });

    testWidgets('undo restores the previous status through the controller', (
      WidgetTester tester,
    ) async {
      controller = TrackingController(
        initialLists: <GroceryList>[
          GroceryList(
            id: 'swipe',
            title: 'Swipe target',
            status: GroceryListStatus.active,
            updatedAt: DateTime(2026, 11, 20),
          ),
        ],
      );
      await pumpApp(tester, size: const Size(400, 900));

      await swipeCard(tester, 'swipe', const Offset(140, 0));
      expect(controller.lists.single.status, GroceryListStatus.completed);

      await tester.tap(find.widgetWithText(SnackBarAction, 'Undo'));
      await tester.pumpAndSettle();

      expect(controller.lists.single.status, GroceryListStatus.active);
      expect(
        (controller as TrackingController).statusCalls,
        <GroceryListStatus>[
          GroceryListStatus.completed,
          GroceryListStatus.active,
        ],
      );
      expect(
        tester
            .widget<Container>(
              find.byKey(const Key('grocery-list-status-bar-swipe')),
            )
            .color,
        GroceryListStatusAccent.active,
      );
      expect(find.text('Status restored.'), findsOneWidget);
    });
  });

  group('expandable FAB', () {
    testWidgets(
      'hides top-right AppBar actions, expands on tap, and collapses via scrim or FAB',
      (WidgetTester tester) async {
        await pumpApp(tester, size: const Size(400, 900));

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

        // Collapsed by default.
        expect(find.text('Add List'), findsNothing);
        expect(find.text('Barcode Scan'), findsNothing);
        expect(find.text('Quick Calculate'), findsNothing);

        // Tapping the main FAB expands all 3 actions.
        await tester.tap(find.byKey(const Key('home-speed-dial-fab')));
        await tester.pumpAndSettle();
        expect(find.text('Add List'), findsOneWidget);
        expect(find.text('Barcode Scan'), findsOneWidget);
        expect(find.text('Quick Calculate'), findsOneWidget);

        // Tapping the backdrop scrim collapses the menu.
        await tester.tapAt(const Offset(40, 200));
        await tester.pumpAndSettle();
        expect(find.text('Add List'), findsNothing);

        // Expanding again and tapping the main FAB closes the menu.
        await tester.tap(find.byKey(const Key('home-speed-dial-fab')));
        await tester.pumpAndSettle();
        expect(find.text('Barcode Scan'), findsOneWidget);

        await tester.tap(find.byKey(const Key('home-speed-dial-fab')));
        await tester.pumpAndSettle();
        expect(find.text('Barcode Scan'), findsNothing);
      },
    );

    testWidgets(
      'triggers Add List, Barcode Scan, and Quick Calculate and collapses menu',
      (WidgetTester tester) async {
        await pumpApp(tester, size: const Size(400, 900));

        // 1. Barcode Scan opens BarcodeScannerScreen cleanly.
        await tester.tap(find.byKey(const Key('home-speed-dial-fab')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('speed-dial-action-barcode-scan')),
        );
        await tester.pumpAndSettle();

        expect(find.byType(BarcodeScannerScreen), findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.text('Barcode Scan'), findsNothing);

        // 2. Quick Calculate opens QuickCalculatorSheet cleanly.
        await tester.tap(find.byKey(const Key('home-speed-dial-fab')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('speed-dial-action-quick-calculate')),
        );
        await tester.pumpAndSettle();

        expect(find.byType(QuickCalculatorSheet), findsOneWidget);
        expect(find.text('Quick Calculate (PHP)'), findsOneWidget);
        await tester.tap(find.byTooltip('Close calculator'));
        await tester.pumpAndSettle();
        expect(find.text('Quick Calculate'), findsNothing);

        // 3. Add List opens New grocery list sheet.
        await tester.tap(find.byKey(const Key('home-speed-dial-fab')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('speed-dial-action-add-list')));
        await tester.pumpAndSettle();

        expect(find.text('Add List'), findsNothing);
        expect(find.text('New grocery list'), findsOneWidget);
      },
    );
  });

  group('collapsible list cards and inner status accents', () {
    testWidgets(
      'starts collapsed with status-specific financial figures, inner Green/Blue/Red accent bars, and toggles details via bottom-left arrow',
      (WidgetTester tester) async {
        final DateTime fixedNow = DateTime(2026, 12, 4, 10);
        controller = GroceryListController(
          initialLists: <GroceryList>[
            GroceryList(
              id: 'active-budget',
              title: 'Weekly Market',
              category: GroceryCategory.weekly,
              status: GroceryListStatus.active,
              budget: 1500,
              updatedAt: fixedNow.add(const Duration(minutes: 3)),
            ),
            GroceryList(
              id: 'active-none',
              title: 'Quick Errands',
              status: GroceryListStatus.active,
              budget: null,
              updatedAt: fixedNow.add(const Duration(minutes: 2)),
            ),
            GroceryList(
              id: 'done-list',
              title: 'Weekend BBQ',
              category: GroceryCategory.party,
              status: GroceryListStatus.completed,
              budget: 3000,
              completedAt: fixedNow.add(const Duration(minutes: 1)),
              updatedAt: fixedNow.add(const Duration(minutes: 1)),
            ),
            GroceryList(
              id: 'arch-list',
              title: 'Old Pantry',
              category: GroceryCategory.other,
              status: GroceryListStatus.archived,
              budget: 900,
              updatedAt: fixedNow,
            ),
          ],
          initialItems: <GroceryListItem>[
            GroceryListItem(
              id: 'i-done-active',
              groceryListId: 'done-list',
              name: 'Pork',
              quantity: 2,
              estimatedUnitPrice: 250.50,
              sortOrder: 1,
              productId: 'prod-ok',
              createdAt: fixedNow,
              updatedAt: fixedNow,
            ),
            // Archived catalog product must be excluded from Estimated Spending.
            GroceryListItem(
              id: 'i-done-archived',
              groceryListId: 'done-list',
              name: 'Old Spice',
              quantity: 3,
              estimatedUnitPrice: 100,
              sortOrder: 2,
              productId: 'prod-archived',
              createdAt: fixedNow,
              updatedAt: fixedNow,
            ),
            GroceryListItem(
              id: 'i-arch',
              groceryListId: 'arch-list',
              name: 'Soap',
              quantity: 1,
              estimatedUnitPrice: 85.25,
              sortOrder: 1,
              createdAt: fixedNow,
              updatedAt: fixedNow,
            ),
          ],
          initialArchivedProductIds: const <String>{'prod-archived'},
          now: () => fixedNow,
        );
        await pumpApp(tester);

        // Inner left status bars: Green (Active), Blue (Completed), Red (Archived).
        expect(
          tester
              .widget<Container>(
                find.byKey(const Key('grocery-list-status-bar-active-budget')),
              )
              .color,
          GroceryListStatusAccent.active,
        );
        expect(
          tester
              .widget<Container>(
                find.byKey(const Key('grocery-list-status-bar-done-list')),
              )
              .color,
          GroceryListStatusAccent.completed,
        );
        expect(
          tester
              .widget<Container>(
                find.byKey(const Key('grocery-list-status-bar-arch-list')),
              )
              .color,
          GroceryListStatusAccent.archived,
        );

        // Zero outer swipe background layer rendered at rest.
        expect(
          find.byKey(const Key('grocery-list-swipe-action-active-budget-left')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('grocery-list-swipe-action-done-list-left')),
          findsNothing,
        );

        // Collapsed by default: secondary details hidden.
        expect(
          find.byKey(const Key('grocery-list-details-active-budget')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('grocery-list-details-done-list')),
          findsNothing,
        );

        // Primary collapsed financial figures.
        expect(
          tester
              .widget<Text>(
                find.byKey(
                  const Key('grocery-list-primary-figure-active-budget'),
                ),
              )
              .data,
          'Budget: ₱1500.00',
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(
                  const Key('grocery-list-primary-figure-active-none'),
                ),
              )
              .data,
          'No budget set',
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('grocery-list-primary-figure-done-list')),
              )
              .data,
          'Estimated Spending: ₱501.00',
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const Key('grocery-list-primary-figure-arch-list')),
              )
              .data,
          'Estimated Spending: ₱85.25',
        );

        // Expand bottom-left dropdown on Completed card -> reveals secondary details.
        await tester.tap(
          find.byKey(const Key('grocery-list-expand-done-list')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('grocery-list-details-done-list')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('grocery-list-details-done-list')),
            matching: find.textContaining('Party · 2 items'),
          ),
          findsOneWidget,
        );

        // Tap again to collapse.
        await tester.tap(
          find.byKey(const Key('grocery-list-expand-done-list')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('grocery-list-details-done-list')),
          findsNothing,
        );
        expect(find.textContaining('Actual Spending'), findsNothing);
      },
    );
  });

  group('universal 3-dot Duplicate action', () {
    for (final GroceryListStatus sourceStatus in GroceryListStatus.values) {
      testWidgets(
        'duplicates a ${sourceStatus.label} list into an unchecked Active copy, stays on screen, and offers Open action',
        (WidgetTester tester) async {
          final DateTime fixedNow = DateTime(2026, 12, 4, 11);
          String? openedRoute;
          Object? openedArgs;

          controller = GroceryListController(
            initialLists: <GroceryList>[
              GroceryList(
                id: 'src',
                title: 'Source ${sourceStatus.label}',
                category: GroceryCategory.weekly,
                status: sourceStatus,
                budget: 800,
                completedAt: sourceStatus == GroceryListStatus.completed
                    ? fixedNow
                    : null,
                updatedAt: fixedNow,
              ),
            ],
            initialItems: <GroceryListItem>[
              GroceryListItem(
                id: 'src-item',
                groceryListId: 'src',
                name: 'Milk',
                quantity: 2,
                unit: 'bottle',
                estimatedUnitPrice: 95.50,
                notes: 'cold',
                isChecked: true,
                sortOrder: 1,
                productId: 'prod-1',
                productNameSnapshot: 'Milk',
                productBrandSnapshot: 'Farm',
                unitSnapshot: 'bottle',
                createdAt: fixedNow,
                updatedAt: fixedNow,
              ),
            ],
            now: () => fixedNow,
          );

          await tester.binding.setSurfaceSize(const Size(800, 1200));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          await tester.pumpWidget(
            MaterialApp(
              onGenerateRoute: (RouteSettings settings) {
                if (settings.name == AppRoutes.groceryListDetail) {
                  openedRoute = settings.name;
                  openedArgs = settings.arguments;
                  return MaterialPageRoute<void>(
                    builder: (_) => const Scaffold(body: Text('Detail Opened')),
                  );
                }
                return MaterialPageRoute<void>(
                  builder: (_) => GroceryListsScreen(controller: controller),
                );
              },
            ),
          );
          await tester.pumpAndSettle();

          await openCardMenu(tester);
          await tester.tap(find.text('Duplicate').last);
          await tester.pumpAndSettle();

          // Created a new independent Active copy with unchecked item and snapshots.
          expect(controller.lists, hasLength(2));
          final GroceryList copy = controller.lists.firstWhere(
            (GroceryList list) => list.id != 'src',
          );
          expect(copy.title, 'Source ${sourceStatus.label} (Copy)');
          expect(copy.status, GroceryListStatus.active);
          expect(copy.budget, 800);
          expect(copy.category, GroceryCategory.weekly);

          final GroceryListItem copiedItem = controller
              .itemsForList(copy.id)
              .single;
          expect(copiedItem.id, isNot('src-item'));
          expect(copiedItem.isChecked, isFalse);
          expect(copiedItem.quantity, 2);
          expect(copiedItem.estimatedUnitPrice, 95.5);
          expect(copiedItem.productNameSnapshot, 'Milk');
          expect(copiedItem.productBrandSnapshot, 'Farm');
          expect(copiedItem.unitSnapshot, 'bottle');

          // Stayed on GroceryListsScreen and showed SnackBar with Open button.
          expect(find.text('Grocery Lists'), findsOneWidget);
          expect(openedRoute, isNull);
          expect(find.widgetWithText(SnackBarAction, 'Open'), findsOneWidget);

          // Tapping Open navigates to the newly duplicated list.
          await tester.tap(find.widgetWithText(SnackBarAction, 'Open'));
          await tester.pumpAndSettle();
          expect(openedRoute, AppRoutes.groceryListDetail);
          expect(openedArgs, copy.id);
          expect(find.text('Detail Opened'), findsOneWidget);
        },
      );
    }
  });

  testWidgets('list card expand button meets 48x48dp touch target minimum', (
    WidgetTester tester,
  ) async {
    controller.dispose();
    controller = GroceryListController(
      initialLists: <GroceryList>[
        GroceryList(
          id: 'touch-target-list',
          title: 'Weekly run',
          updatedAt: DateTime(2026, 11, 20, 9),
        ),
      ],
      now: () => DateTime(2026, 11, 20, 9),
    );
    await pumpApp(tester);

    final Finder expandButton = find.byKey(
      const Key('grocery-list-expand-touch-target-list'),
    );
    expect(expandButton, findsOneWidget);
    final Size size = tester.getSize(expandButton);
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
  });

  testWidgets(
    'respects MediaQuery disableAnimations for SpeedDialFab, categories, and card expand',
    (WidgetTester tester) async {
      controller.dispose();
      controller = GroceryListController(
        initialLists: <GroceryList>[
          GroceryList(
            id: 'reduced-motion-list',
            title: 'Weekly run',
            updatedAt: DateTime(2026, 11, 20, 9),
          ),
        ],
        now: () => DateTime(2026, 11, 20, 9),
      );

      await tester.binding.setSurfaceSize(const Size(800, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(800, 1200),
              disableAnimations: true,
            ),
            child: GroceryListsScreen(controller: controller),
          ),
        ),
      );
      await tester.pump();

      // SpeedDialFab snaps open immediately on a single pump without animation lag.
      await tester.tap(find.byKey(const Key('home-speed-dial-fab')));
      await tester.pump();
      expect(find.text('Add List'), findsOneWidget);

      await tester.tap(find.byKey(const Key('home-speed-dial-fab')));
      await tester.pump();
      expect(find.text('Add List'), findsNothing);

      // Category section collapses and expands cleanly with disableAnimations=true.
      await tester.tap(find.byKey(const Key('category-section-toggle')));
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('categories-collapsed')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('category-section-toggle')));
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('categories-expanded')),
        findsOneWidget,
      );

      // Card expand snaps open immediately with disableAnimations=true.
      await tester.tap(
        find.byKey(const Key('grocery-list-expand-reduced-motion-list')),
      );
      await tester.pump();
      expect(
        find.byKey(const Key('grocery-list-details-reduced-motion-list')),
        findsOneWidget,
      );
    },
  );
}
