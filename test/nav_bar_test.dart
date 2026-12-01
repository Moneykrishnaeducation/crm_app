import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:crm_app/main.dart';
import 'package:crm_app/services/auth_api.dart';

Widget _buildNavBarHarness({
  String selectedPage = 'Dashboard',
  required ValueChanged<String> onSelect,
}) {
  return MaterialApp(
    theme: ThemeData.dark(useMaterial3: true),
    home: Scaffold(
      bottomNavigationBar: BrokerBottomNavigation(
        selectedPage: selectedPage,
        onSelect: onSelect,
      ),
    ),
  );
}

Future<void> _pumpUi(WidgetTester tester) async {
  // Do not wait for repeating shimmer/pulse tickers to become idle.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await AuthApi.instance.resetForTesting();
    AuthApi.instance.setSessionForTesting(
      accessToken: 'test-token',
      cookies: <String, String>{'client_access_token': 'test-token'},
    );
    AuthApi.instance.setHttpClientForTesting(
      MockClient((request) async {
        if (request.method == 'POST') {
          return http.Response(
            '{"status": "success", "success": true, "account_id": "990011"}',
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );
    await AuthApi.instance.getProfile().catchError((_) => <String, dynamic>{});
  });

  tearDown(() async {
    await AuthApi.instance.resetForTesting();
  });

  group('BrokerBottomNavigation Widget Tests', () {
    testWidgets('renders all 4 tabs and center quick actions button', (tester) async {
      await tester.pumpWidget(
        _buildNavBarHarness(
          selectedPage: 'Dashboard',
          onSelect: (_) {},
        ),
      );

      // Verify all 4 tab labels
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Activity'), findsOneWidget);
      expect(find.text('Accounts'), findsOneWidget);
      expect(find.text('More'), findsOneWidget);

      // Verify center quick action '+' button
      expect(find.byIcon(LucideIcons.plus), findsOneWidget);

      // Verify tab icons
      expect(find.byIcon(LucideIcons.house), findsOneWidget);
      expect(find.byIcon(LucideIcons.receiptText), findsOneWidget);
      expect(find.byIcon(LucideIcons.layers), findsOneWidget);
      expect(find.byIcon(LucideIcons.grid2x2), findsOneWidget);
    });

    testWidgets('tapping each navigation tab triggers onSelect with expected identifier', (tester) async {
      final List<String> selections = [];

      await tester.pumpWidget(
        _buildNavBarHarness(
          selectedPage: 'Dashboard',
          onSelect: selections.add,
        ),
      );

      // Tap Activity (should pass 'Transactions')
      await tester.tap(find.text('Activity'));
      await tester.pump();
      expect(selections, equals(['Transactions']));

      // Tap Accounts (should pass 'Trading Accounts')
      await tester.tap(find.text('Accounts'));
      await tester.pump();
      expect(selections, equals(['Transactions', 'Trading Accounts']));

      // Tap More
      await tester.tap(find.text('More'));
      await tester.pump();
      expect(selections, equals(['Transactions', 'Trading Accounts', 'More']));

      // Tap Home (should pass 'Dashboard')
      await tester.tap(find.text('Home'));
      await tester.pump();
      expect(selections, equals(['Transactions', 'Trading Accounts', 'More', 'Dashboard']));
    });

    testWidgets('tapping + opens quick actions modal sheet and shows all actions', (tester) async {
      String? selectedAction;

      await tester.pumpWidget(
        _buildNavBarHarness(
          selectedPage: 'Dashboard',
          onSelect: (action) => selectedAction = action,
        ),
      );

      // Tap center '+' button
      await tester.tap(find.byIcon(LucideIcons.plus));
      await _pumpUi(tester);

      // Verify modal sheet is open with title
      expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Quick actions')), findsOneWidget);

      // Verify all quick action rows are displayed
      expect(find.text('Deposit funds'), findsOneWidget);
      expect(find.text('Withdraw funds'), findsOneWidget);
      expect(find.text('Open live account'), findsOneWidget);
      expect(find.text('Internal transfer'), findsOneWidget);
      expect(find.text('Create demo account'), findsOneWidget);

      // Tap 'Deposit funds' action
      await tester.tap(find.text('Deposit funds'));
      await _pumpUi(tester);

      // Verify callback was called with 'Deposit' and sheet dismissed
      expect(selectedAction, equals('Deposit'));
      expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Quick actions')), findsNothing);
    });

    testWidgets('all quick action items trigger their corresponding callbacks', (tester) async {
      final actions = <String, String>{
        'Deposit funds': 'Deposit',
        'Withdraw funds': 'Withdraw',
        'Open live account': 'Open Account',
        'Internal transfer': 'Internal Transfer',
        'Create demo account': 'Create Demo Account',
      };

      for (final entry in actions.entries) {
        String? triggered;

        await tester.pumpWidget(
          _buildNavBarHarness(
            selectedPage: 'Dashboard',
            onSelect: (val) => triggered = val,
          ),
        );

        // Open sheet
        await tester.tap(find.byIcon(LucideIcons.plus));
        await _pumpUi(tester);

        // Tap the action
        await tester.tap(find.text(entry.key));
        await _pumpUi(tester);

        expect(triggered, equals(entry.value), reason: 'Expected ${entry.value} for action "${entry.key}"');
        expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Quick actions')), findsNothing);
      }
    });

    testWidgets('active tab reflects selectedPage semantics', (tester) async {
      await tester.pumpWidget(
        _buildNavBarHarness(
          selectedPage: 'Trading Accounts',
          onSelect: (_) {},
        ),
      );

      final dashboardSemantics = tester.widget<Semantics>(
        find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Home'),
      );
      expect(dashboardSemantics.properties.selected, isFalse);

      final accountsSemantics = tester.widget<Semantics>(
        find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Accounts'),
      );
      expect(accountsSemantics.properties.selected, isTrue);
    });

    testWidgets('center quick action (+) button scales down on tap down and returns on release', (tester) async {
      await tester.pumpWidget(
        _buildNavBarHarness(
          selectedPage: 'Dashboard',
          onSelect: (_) {},
        ),
      );

      final plusFinder = find.byIcon(LucideIcons.plus);
      expect(plusFinder, findsOneWidget);

      // Initially scale is 1.0
      final scaleFinder = find.ancestor(
        of: plusFinder,
        matching: find.byType(AnimatedScale),
      );
      expect(scaleFinder, findsWidgets);

      final gesture = await tester.startGesture(tester.getCenter(plusFinder));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      final pressedScaleWidget = tester.widget<AnimatedScale>(scaleFinder.first);
      expect(pressedScaleWidget.scale, equals(0.93));

      await gesture.up();
      await _pumpUi(tester);

      // Quick action sheet opened, but button scale in bar returned to 1.0
      final releasedScaleWidget = tester.widget<AnimatedScale>(scaleFinder.first);
      expect(releasedScaleWidget.scale, equals(1.0));
    });

    testWidgets('active nav tab displays illuminated indicator pill', (tester) async {
      await tester.pumpWidget(
        _buildNavBarHarness(
          selectedPage: 'Dashboard',
          onSelect: (_) {},
        ),
      );

      // Verify that active tab has the indicator bar (width 15, borderRadius 3)
      final animatedContainers = tester.widgetList<AnimatedContainer>(
        find.byType(AnimatedContainer),
      );

      final indicatorBars = animatedContainers.where(
        (c) => (c.decoration as BoxDecoration?)?.borderRadius == BorderRadius.circular(3),
      );
      expect(indicatorBars, isNotEmpty);

      // At least one indicator bar has width 15 (for selected tab)
      final selectedIndicator = indicatorBars.firstWhere((c) => (c.constraints?.maxWidth ?? 0) >= 15 || c.constraints == BoxConstraints.tightFor(width: 15, height: 2.5));
      expect(selectedIndicator, isNotNull);
    });

    testWidgets('floating capsule dock renders with polished border radius, max-width 560 and elevated center button', (tester) async {
      await tester.pumpWidget(
        _buildNavBarHarness(
          selectedPage: 'Dashboard',
          onSelect: (_) {},
        ),
      );

      // Verify max width constraint is 560
      final constrainedBoxes = tester.widgetList<ConstrainedBox>(find.byType(ConstrainedBox));
      final dockConstraint = constrainedBoxes.firstWhere(
        (cb) => cb.constraints.maxWidth == 560,
      );
      expect(dockConstraint, isNotNull);

      // Verify outer capsule container has rounded border radius
      final containers = tester.widgetList<Container>(find.byType(Container));
      final capsule = containers.firstWhere(
        (c) => (c.decoration as BoxDecoration?)?.borderRadius == BorderRadius.circular(28) ||
               (c.decoration as BoxDecoration?)?.borderRadius == BorderRadius.circular(27) ||
               (c.decoration as BoxDecoration?)?.borderRadius == BorderRadius.circular(25),
      );
      expect(capsule, isNotNull);
      expect(
        capsule.margin == const EdgeInsets.fromLTRB(18, 2, 18, 10) ||
        capsule.margin == const EdgeInsets.fromLTRB(14, 3, 14, 7),
        isTrue,
      );

      // Verify center (+) button is 52x52 and elevated with Offset(0, -9)
      final plusFinder = find.byIcon(LucideIcons.plus);
      final centerButtonContainer = tester.widget<Container>(
        find.ancestor(of: plusFinder, matching: find.byType(Container)).first,
      );
      expect(centerButtonContainer.constraints?.maxWidth, equals(52));
      expect(centerButtonContainer.constraints?.maxHeight, equals(52));

      final translationFinder = find.ancestor(of: plusFinder, matching: find.byType(Transform));
      final elevatedTransform = tester.widgetList<Transform>(translationFinder).firstWhere(
        (t) => t.transform.getTranslation().y == -9.0,
      );
      expect(elevatedTransform, isNotNull);

      // Verify active nav tab pill has BorderRadius.circular(15)
      final activeItemPill = tester.widgetList<AnimatedContainer>(find.byType(AnimatedContainer)).firstWhere(
        (c) => (c.decoration as BoxDecoration?)?.borderRadius == BorderRadius.circular(15),
      );
      expect(activeItemPill, isNotNull);
    });

    testWidgets('floating dock renders with frosted glass ClipRRect and BackdropFilter', (tester) async {
      await tester.pumpWidget(
        _buildNavBarHarness(
          selectedPage: 'Dashboard',
          onSelect: (_) {},
        ),
      );

      expect(find.byType(ClipRRect), findsWidgets);
      final clipRRect = tester.widget<ClipRRect>(
        find.ancestor(of: find.byType(BackdropFilter), matching: find.byType(ClipRRect)).first,
      );
      expect(clipRRect.borderRadius, equals(BorderRadius.circular(28)));

      final backdropFilter = tester.widget<BackdropFilter>(find.byType(BackdropFilter));
      expect(backdropFilter.filter, isNotNull);
    });

    testWidgets('quick actions bottom popup renders animated header, badge, and close button', (tester) async {
      await tester.pumpWidget(
        _buildNavBarHarness(
          selectedPage: 'Dashboard',
          onSelect: (_) {},
        ),
      );

      // Tap + button to open quick actions
      await tester.tap(find.byIcon(LucideIcons.plus));
      await _pumpUi(tester);

      expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Quick actions')), findsOneWidget);
      expect(find.text('5 ACTIONS'), findsOneWidget);
      expect(find.byIcon(LucideIcons.sparkles), findsOneWidget);
      expect(find.byTooltip('Close'), findsOneWidget);

      // Verify category badges
      expect(find.text('FUNDS'), findsNWidgets(2));
      expect(find.text('LIVE TRADING'), findsOneWidget);
      expect(find.text('TRANSFER'), findsOneWidget);
      expect(find.text('DEMO TRADING'), findsOneWidget);

      // Tap close button dismisses popup
      await tester.tap(find.byTooltip('Close'));
      await _pumpUi(tester);
      expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Quick actions')), findsNothing);
    });

    testWidgets('quick actions "Create demo account" opens demo account creation popup in AppShell', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: AppShell(),
        ),
      );
      await _pumpUi(tester);

      // Open quick actions popup via center +
      await tester.tap(find.byIcon(LucideIcons.plus).first);
      await _pumpUi(tester);

      expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Quick actions')), findsOneWidget);
      expect(find.text('Create demo account'), findsOneWidget);

      // Tap 'Create demo account'
      await tester.tap(find.text('Create demo account'));
      await _pumpUi(tester);

      // Verify the demo account creation popup is displayed
      expect(find.text('Create Demo Account'), findsOneWidget);
      expect(find.text('Configure your virtual MT5 practice account'), findsOneWidget);
      expect(find.text('ACCOUNT PROFILE'), findsOneWidget);
      expect(find.text('TRADING CONFIGURATION'), findsOneWidget);
      expect(find.text('CREATE DEMO ACCOUNT'), findsOneWidget);

      // Fill in demo account name
      final nameField = find.byWidgetPredicate(
        (w) => w is TextField && (w.decoration?.hintText?.contains('Enter account name') ?? false),
      );
      expect(nameField, findsOneWidget);
      await tester.enterText(nameField, 'Scalper Alpha');
      await _pumpUi(tester);

      // Enter virtual balance
      final balanceField = find.byWidgetPredicate(
        (w) => w is TextField && (w.decoration?.hintText?.contains('Enter starting balance') ?? false),
      );
      expect(balanceField, findsOneWidget);
      await tester.enterText(balanceField, '50000');
      await _pumpUi(tester);

      // Tap 'CREATE DEMO ACCOUNT' button
      await tester.ensureVisible(find.text('CREATE DEMO ACCOUNT'));
      await tester.pump();
      await tester.tap(find.text('CREATE DEMO ACCOUNT'));
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }

      // Sheet stays open showing credentials until DONE is tapped
      expect(find.text('DONE'), findsOneWidget);
      await tester.ensureVisible(find.text('DONE'));
      await tester.pump();
      await tester.tap(find.text('DONE'));
      await _pumpUi(tester);

      // Verify popup is dismissed and we remain on the current page
      expect(find.text('Create Demo Account'), findsNothing);
      expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Quick actions')), findsNothing);
    });

    testWidgets('quick actions and account sheets dismiss when tapping outside', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: AppShell(),
        ),
      );
      await _pumpUi(tester);

      Future<void> openQuickActions() async {
        await tester.tap(find.byIcon(LucideIcons.plus).first);
        await _pumpUi(tester);
      }

      Future<void> tapOutsidePopup() async {
        await tester.tapAt(const Offset(10, 10));
        await _pumpUi(tester);
      }

      await openQuickActions();
      expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Quick actions')), findsOneWidget);
      await tapOutsidePopup();
      expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Quick actions')), findsNothing);

      await openQuickActions();
      await tester.tap(find.text('Open live account'));
      await _pumpUi(tester);
      expect(find.text('Open Live Account'), findsOneWidget);
      await tapOutsidePopup();
      expect(find.text('Open Live Account'), findsNothing);

      await openQuickActions();
      await tester.tap(find.text('Create demo account'));
      await _pumpUi(tester);
      expect(find.text('Create Demo Account'), findsOneWidget);
      await tapOutsidePopup();
      expect(find.text('Create Demo Account'), findsNothing);
    });
  });
}
