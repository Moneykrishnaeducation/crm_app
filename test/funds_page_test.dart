import 'dart:convert';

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

Future<void> _pumpUi(WidgetTester tester) async {
  // Do not wait for repeating shimmer/pulse tickers to become idle.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _flushAsync(WidgetTester tester, {int ticks = 6}) async {
  for (var i = 0; i < ticks; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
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
        final path = request.url.path;
        if (path.contains('exchange') || path.contains('rate')) {
          return http.Response(
            jsonEncode({'rate': 94.29, 'usd_inr_rate': 94.29}),
            200,
          );
        }
        if (request.method == 'POST') {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'success': true,
              'reference': 'VTX-DEP-100001',
              'transaction_id': '100001',
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'accounts': [
              {
                'account_id': '3311',
                'login': '3311',
                'name': 'Live MT5',
                'leverage': '500',
                'balance': 2500.0,
                'equity': 2500.0,
                'account_type': 'Standard',
                'type': 'live',
              },
            ],
            'rate': 94.29,
            'usd_inr_rate': 94.29,
            'account_number': '1234567890',
            'bank_name': 'HDFC Bank',
            'wallet_address': 'TX8nQ9xR4bH2mP7vW1kL3s9zY6V4m2Pq',
          }),
          200,
        );
      }),
    );
    await AuthApi.instance.getProfile().catchError((_) => <String, dynamic>{});
  });

  tearDown(() async {
    await AuthApi.instance.resetForTesting();
  });

  group('BrokerFundsPage Full-Page Tests', () {
    Widget buildTestApp({ThemeMode themeMode = ThemeMode.light}) {
      return MaterialApp(
        themeMode: themeMode,
        theme: ThemeData.light(useMaterial3: true),
        darkTheme: ThemeData.dark(useMaterial3: true),
        home: const AppShell(),
      );
    }

    testWidgets('Deposit navigates to dedicated BrokerFundsPage without Dialog popup', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestApp());
      await _flushAsync(tester);

      // Tap Deposit quick action on Dashboard
      final depositAction = find.text('Deposit').first;
      await tester.ensureVisible(depositAction);
      await tester.pump();
      await tester.tap(depositAction);
      await _flushAsync(tester);

      // Verify that NO Dialog popup is used
      expect(find.byType(Dialog), findsNothing);

      // Verify BrokerFundsPage is rendered as a full-page view
      expect(find.byType(BrokerFundsPage), findsOneWidget);

      // Verify Hero gradient banner with wallet icon and title
      expect(find.text('Deposit Funds'), findsWidgets);
      expect(find.byIcon(LucideIcons.wallet), findsWidgets);
      expect(find.textContaining('Add funds to your trading account securely'), findsOneWidget);
      expect(find.textContaining('3311', findRichText: true), findsWidgets);

      // Verify Payment method tabs
      expect(find.text('CHEESE PAY'), findsOneWidget);
      expect(find.text('MANUAL'), findsOneWidget);
      expect(find.text('USDT'), findsOneWidget);

      // Verify Currency toggle & live exchange rate
      expect(find.text('Deposit Currency'), findsOneWidget);
      expect(find.text('1 USD = 94.29 INR'), findsOneWidget);

      // Verify Deposit Summary is removed
      expect(find.text('DEPOSIT SUMMARY'), findsNothing);
      expect(find.text('Estimated deposit credit'), findsNothing);

      // Tap preset amount chip
      await tester.tap(find.text('\$100'));
      await _pumpUi(tester);
      expect(find.text('100'), findsOneWidget);

      // Switch to MANUAL method
      await tester.tap(find.text('MANUAL'));
      await _pumpUi(tester);
      expect(find.textContaining('Upload transaction proof'), findsOneWidget);

      // Switch to USDT method
      await tester.tap(find.text('USDT'));
      await _pumpUi(tester);
      expect(find.text('DEPOSIT AMOUNT (USDT)'), findsOneWidget);

      // Tap 'Back to Dashboard' inside hero banner
      await tester.tap(find.text('Back to Dashboard'));
      await _pumpUi(tester);

      // Verify we are back on Dashboard
      expect(find.byType(BrokerFundsPage), findsNothing);
      expect(find.text('TOTAL TRADING PORTFOLIO'), findsOneWidget);
    });

    testWidgets('Withdraw navigates to dedicated BrokerFundsPage with full forms and returns via header back button', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(buildTestApp());
      await _flushAsync(tester);

      // Tap Withdraw quick action
      final withdrawAction = find.text('Withdraw').first;
      await tester.ensureVisible(withdrawAction);
      await tester.pump();
      await tester.tap(withdrawAction);
      await _flushAsync(tester);

      // Verify NO Dialog is present
      expect(find.byType(Dialog), findsNothing);

      // Verify BrokerFundsPage is rendered
      expect(find.byType(BrokerFundsPage), findsOneWidget);

      // Verify Withdraw hero banner & arrowUpRight icon
      expect(find.text('Withdraw Funds'), findsWidgets);
      expect(find.byIcon(LucideIcons.arrowUpRight), findsWidgets);
      expect(find.text('WITHDRAWABLE TREASURY'), findsOneWidget);

      // Verify Steps
      expect(find.text('SELECT SOURCE ACCOUNT'), findsOneWidget);
      expect(find.text('CHOOSE PAYOUT METHOD'), findsOneWidget);
      expect(find.text('ENTER WITHDRAWAL AMOUNT'), findsOneWidget);

      // Verify Withdraw Summary is removed
      expect(find.text('Net Payout Amount'), findsNothing);
      expect(find.text('Credited to your destination'), findsNothing);

      // Verify Payout methods
      expect(find.text('Bank Transfer'), findsOneWidget);
      expect(find.text('Crypto Wallet'), findsOneWidget);

      // Switch payout method to Crypto Wallet
      await tester.tap(find.text('Crypto Wallet'));
      await _pumpUi(tester);

      // Enter withdrawal amount
      final amountInput = find.byType(TextField).first;
      await tester.enterText(amountInput, '100');
      await _pumpUi(tester);
      expect(find.text('100'), findsOneWidget);

      // Tap AppBar Back button
      final backButton = find.byTooltip('Back');
      expect(backButton, findsOneWidget);
      await tester.tap(backButton);
      await _pumpUi(tester);

      // Verify returned to Dashboard
      expect(find.byType(BrokerFundsPage), findsNothing);
      expect(find.text('TOTAL TRADING PORTFOLIO'), findsOneWidget);
    });

    testWidgets('BrokerFundsPage renders cleanly in dark mode without overflow', (tester) async {
      tester.view.physicalSize = const Size(720, 1600);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(
            body: BrokerFundsPage(
              withdrawal: false,
              onBack: () {},
              onSelectPage: (_) {},
            ),
          ),
        ),
      );
      await _pumpUi(tester);

      expect(find.text('Deposit Funds'), findsOneWidget);
      expect(find.text('CHEESE PAY'), findsOneWidget);
      final exc = tester.takeException();
      expect(exc, isNull);
    });

    testWidgets('Deposit flow handles method switching, validation, and response bottom sheet', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      String? selectedPage;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(
            body: BrokerFundsPage(
              withdrawal: false,
              onBack: () {},
              onSelectPage: (p) => selectedPage = p,
            ),
          ),
        ),
      );
      await _flushAsync(tester);

      // Test switching to Manual transfer method
      expect(find.text('MANUAL'), findsOneWidget);
      await tester.tap(find.text('MANUAL'));
      await _pumpUi(tester);
      expect(find.text('OFFICIAL BENEFICIARY ACCOUNT'), findsOneWidget);
      expect(find.text('VT Index Markets Ltd'), findsOneWidget);
      expect(find.text('Upload transaction proof (JPG, PNG or PDF)'), findsOneWidget);

      // Test switching to USDT method
      expect(find.text('USDT'), findsOneWidget);
      await tester.tap(find.text('USDT'));
      await _pumpUi(tester);
      expect(find.text('OFFICIAL TRC20 DEPOSIT ADDRESS'), findsOneWidget);
      expect(find.text('TX8nQ9xR4bH2mP7vW1kL3s9zY6V4m2Pq'), findsOneWidget);

      // Test switching back to Cheese Pay
      await tester.tap(find.text('CHEESE PAY'));
      await _pumpUi(tester);

      // Tap preset amount chip
      expect(find.text('\$100'), findsOneWidget);
      await tester.tap(find.text('\$100'));
      await _pumpUi(tester);

      // Scroll to make PAY NOW button visible if needed
      await tester.ensureVisible(find.text('PAY NOW'));
      await tester.pump();
      await tester.tap(find.text('PAY NOW'));

      // Advance clock through the simulated network call
      await _flushAsync(tester);

      // Verify response sheet is displayed
      expect(find.text('Deposit Request Initiated'), findsOneWidget);
      expect(find.textContaining('VTX-DEP-'), findsOneWidget);
      expect(find.text('Processing'), findsOneWidget);
      expect(find.text('Live MT5 · 3311'), findsWidgets);
      expect(find.text('View in Activity & Orders'), findsOneWidget);
      expect(find.text('Back to Dashboard'), findsWidgets);

      // Tap View in Activity & Orders
      await tester.tap(find.text('View in Activity & Orders'));
      await _pumpUi(tester);
      expect(selectedPage, 'activity');
    });
  });
}
