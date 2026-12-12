import 'package:crm_app/main.dart';
import 'package:crm_app/services/auth_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
        if (request.url.path.endsWith('/mobile/accounts/')) {
          return http.Response('{"accounts":[]}', 200);
        }
        return http.Response('{}', 200);
      }),
    );
    AppNotificationCenter.instance.resetToDefault();
    AppNotificationCenter.instance.unreadCountNotifier.value = 100;
  });

  tearDown(() async {
    await AuthApi.instance.resetForTesting();
  });

  Widget createTestWidget() {
    return const MaterialApp(home: AppShell());
  }

  Future<void> pumpAppShell(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets(
    'Common brand header is applied on primary tabs and detail pages work correctly',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(createTestWidget());
      await pumpAppShell(tester);

      // 1. Primary tab (Dashboard): Verify VT Index logo image is present and no text title
      expect(find.byType(Image), findsWidgets);
      expect(find.byTooltip('Search'), findsOneWidget);
      expect(find.byTooltip('Notifications'), findsWidgets);
      expect(find.text('99+'), findsOneWidget);
      expect(find.byTooltip('Customer Support'), findsOneWidget);

      // Dashboard without linked accounts should offer the account setup path.
      expect(find.text('No trading accounts available'), findsOneWidget);
      expect(find.text('Open accounts'), findsOneWidget);

      // 4 Quick Actions
      expect(find.text('Deposit'), findsWidgets);
      expect(find.text('Withdraw'), findsWidgets);
      expect(find.text('Transfer'), findsWidgets);
      expect(find.text('Report Center'), findsWidgets);

      // Dual Feature Cards
      expect(find.text('Demo Trade'), findsWidgets);
      expect(find.text('EURUSD'), findsWidgets);
      expect(find.text('Refer & Earn'), findsWidgets);
      expect(find.text('Invite one friend'), findsWidgets);

      // Market Insights Banner
      expect(find.text('Market Insights'), findsWidgets);
      expect(
        find.textContaining('Stay informed with the latest market news'),
        findsOneWidget,
      );

      // Markets section with filter pills
      expect(find.text('Markets'), findsOneWidget);
      expect(find.text('All'), findsOneWidget);
      expect(find.text('Favorites'), findsOneWidget);
      expect(find.text('Metals'), findsOneWidget);
      expect(find.text('Energy'), findsOneWidget);
      expect(find.text('Product / Change'), findsOneWidget);
      expect(find.text('Sell'), findsWidgets);
      expect(find.text('Buy'), findsWidgets);

      // Tap on Metals filter pill
      await tester.ensureVisible(find.text('Metals'));
      await tester.tap(find.text('Metals'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.descendant(
          of: find.byType(BrokerDashboardPage),
          matching: find.text('XAUUSD'),
        ),
        findsWidgets,
      );
      expect(find.text('XAGUSD'), findsOneWidget);

      // 3. Customer support modal bottom sheet
      await tester.tap(find.byTooltip('Customer Support'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Customer Support'), findsOneWidget);
      expect(find.text('Support Tickets'), findsOneWidget);
      expect(find.text('Email Support'), findsOneWidget);
      // Dismiss support bottom sheet
      await tester.tap(find.byIcon(LucideIcons.x));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // 4. Detail page verification with onBack != null
      // Navigate to 'More' tab
      await tester.tap(find.text('More'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // In More tab, tap 'View profile'
      await tester.ensureVisible(find.text('View profile').first);
      await tester.tap(find.text('View profile').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Detail page: should show Back button and 'Profile' title
      expect(find.byTooltip('Back'), findsOneWidget);
      expect(find.text('Profile'), findsWidgets);

      // Tap back button
      await tester.tap(find.byTooltip('Back'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Now back on 'More' tab, brand header is restored (VT Index logo, Search, Support, 99+)
      expect(find.byTooltip('Customer Support'), findsOneWidget);
    },
  );

  testWidgets(
    'Search and Notifications open animated bottom sheets instead of popups',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(createTestWidget());
      await pumpAppShell(tester);

      // 1. Verify tapping Search opens MarketSearchBottomSheet
      await tester.tap(find.byTooltip('Search'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Verify it is a bottom sheet and NOT an AlertDialog popup
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Search App & Markets'), findsOneWidget);
      expect(
        find.textContaining('Search features, pages, actions or symbols'),
        findsOneWidget,
      );
      expect(find.text('Forex'), findsWidgets);
      expect(find.text('Crypto'), findsWidgets);
      final logicalHeight =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      expect(
        tester.getSize(find.byType(BottomSheet).last).height,
        lessThan(logicalHeight * 0.88),
      );

      // Dismiss search bottom sheet via close button
      await tester.tap(find.byTooltip('Close'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Search App & Markets'), findsNothing);

      // 2. Verify tapping Notifications opens NotificationCenterBottomSheet
      await tester.tap(find.byTooltip('Notifications').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Verify it is a bottom sheet and NOT an AlertDialog popup
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Notifications'), findsWidgets);
      expect(find.text('Mark read'), findsOneWidget);
      expect(find.text('Trading'), findsWidgets);
      expect(find.text('Funds'), findsWidgets);
      expect(find.text('Security'), findsWidgets);
      expect(
        tester.getSize(find.byType(BottomSheet).last).height,
        lessThan(logicalHeight * 0.88),
      );

      // Tap 'Mark read'
      await tester.tap(find.text('Mark read'));
      await tester.pump(const Duration(milliseconds: 100));

      // Dismiss notification bottom sheet
      await tester.tap(find.byTooltip('Close'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Mark read'), findsNothing);
    },
  );

  testWidgets('Header sheets close when tapping outside', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(createTestWidget());
    await pumpAppShell(tester);

    Future<void> tapOutsidePopup() async {
      await tester.tapAt(const Offset(10, 10));
      await tester.pump(const Duration(milliseconds: 100));
    }

    await tester.tap(find.byTooltip('Search'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Search App & Markets'), findsOneWidget);
    await tapOutsidePopup();
    expect(find.text('Search App & Markets'), findsNothing);

    await tester.tap(find.byTooltip('Notifications').first);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Mark read'), findsOneWidget);
    await tapOutsidePopup();
    expect(find.text('Mark read'), findsNothing);

    await tester.tap(find.byTooltip('Customer Support'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Support Tickets'), findsOneWidget);
    await tapOutsidePopup();
    expect(find.text('Support Tickets'), findsNothing);

    await tester.tap(find.byTooltip('Log out'));
    await tester.pump(const Duration(milliseconds: 100));
    const logoutMessage =
        'Are you sure you want to log out of your account? You will need to enter your credentials to sign back in.';
    expect(find.text(logoutMessage), findsOneWidget);
    await tapOutsidePopup();
    expect(find.text(logoutMessage), findsNothing);
  });
}
