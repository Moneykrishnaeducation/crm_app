import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crm_app/main.dart';
import 'package:crm_app/services/auth_api.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  var transferred = false;

  setUp(() async {
    transferred = false;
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
          transferred = true;
          return http.Response(
            jsonEncode(<String, dynamic>{
              'status': 'success',
              'success': true,
              'transaction_id': '1001',
              'message': 'Transfer completed',
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode(<String, dynamic>{
            'accounts': [
              {
                'account_id': '3315',
                'name': 'Standard Account',
                'leverage': '500',
                'balance': transferred ? 2300.0 : 2500.0,
                'equity': transferred ? 2300.0 : 2500.0,
                'account_type': 'Live MT5',
                'server': 'VTIndex-MT5',
              },
              {
                'account_id': '3311',
                'name': 'ECN Account',
                'leverage': '500',
                'balance': transferred ? 1200.0 : 1000.0,
                'equity': transferred ? 1200.0 : 1000.0,
                'account_type': 'Live MT5',
                'server': 'VTIndex-MT5',
              },
            ],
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

  final testAccounts = [
    const BrokerAccount(
      'Standard Account',
      '3315',
      '1:500',
      r'$2,500.00',
      r'$2,500.00',
      'Live MT5',
      server: 'VTIndex-MT5',
    ),
    const BrokerAccount(
      'ECN Account',
      '3311',
      '1:500',
      r'$1,000.00',
      r'$1,000.00',
      'Live MT5',
      server: 'VTIndex-MT5',
    ),
  ];

  Widget buildTestWidget({
    ThemeMode themeMode = ThemeMode.light,
    void Function(String, String, double)? onTransferCompleted,
    VoidCallback? onBack,
  }) {
    return MaterialApp(
      themeMode: themeMode,
      theme: ThemeData(
        brightness: Brightness.light,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1658C9)),
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1658C9),
          brightness: Brightness.dark,
        ),
      ),
      home: BrokerInternalTransferPage(
        accounts: testAccounts,
        initialSourceLogin: '3315',
        initialDestinationLogin: '3311',
        onTransferCompleted: onTransferCompleted,
        onBack: onBack,
      ),
    );
  }

  testWidgets('renders Internal Transfer page with brand elements and accounts', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(buildTestWidget());
    await _pumpUi(tester);

    expect(find.text('Internal Transfer'), findsWidgets);
    expect(find.textContaining('Move funds'), findsOneWidget);
    expect(find.textContaining('INSTANT'), findsWidgets);
    expect(find.text('TRANSFER AMOUNT'), findsOneWidget);
    expect(find.text('CONTINUE'), findsOneWidget);
    expect(find.textContaining('Available: \$2,500.00'), findsWidgets);
    expect(find.text('Recent Transfers'), findsNothing);
    expect(find.text('25%'), findsNothing);
    expect(find.text('50%'), findsNothing);
  });

  testWidgets('swapping accounts toggles source and destination', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(buildTestWidget());
    await _pumpUi(tester);

    // Verify initial available balance for source #3315 is $2,500.00
    expect(find.textContaining('Available: \$2,500.00'), findsOneWidget);

    // Tap swap icon button
    final swapButton = find.byKey(const ValueKey('swap_accounts_button'));
    await tester.tap(swapButton);
    await _pumpUi(tester);

    // Source is now #3311, so available balance is $1,000.00
    expect(find.textContaining('Available: \$1,000.00'), findsOneWidget);
  });

  testWidgets('MAX button populates available balance into amount field', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(buildTestWidget());
    await _pumpUi(tester);

    // Tap MAX
    await tester.tap(find.text('MAX'));
    await _pumpUi(tester);
    expect(tester.widget<TextField>(find.byType(TextField)).controller?.text, '2500.00');
  });

  testWidgets('validation detects insufficient balance and disables continue', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(buildTestWidget());
    await _pumpUi(tester);

    // Enter amount larger than 2500
    await tester.enterText(find.byType(TextField), '3000');
    await _pumpUi(tester);

    expect(find.textContaining('Amount exceeds available balance'), findsOneWidget);

    final continueBtn = find.widgetWithText(FilledButton, 'CONTINUE');
    expect(continueBtn, findsOneWidget);
    await tester.tap(continueBtn);
    await _pumpUi(tester);
    expect(find.text('Confirm Internal Transfer'), findsNothing);
  });

  testWidgets('executing valid transfer completes successfully and updates balance', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    bool transferCalled = false;
    double? transferAmount;

    await tester.pumpWidget(buildTestWidget(
      onTransferCompleted: (from, to, amt) {
        transferCalled = true;
        transferAmount = amt;
      },
    ));
    await _pumpUi(tester);

    // Enter valid amount
    await tester.enterText(find.byType(TextField), '200');
    await _pumpUi(tester);

    final continueBtnFinder = find.widgetWithText(FilledButton, 'CONTINUE');
    final continueBtn = tester.widget<FilledButton>(continueBtnFinder);
    expect(continueBtn.onPressed, isNotNull);

    // Ensure button is visible before tapping
    await tester.ensureVisible(continueBtnFinder);
    await _pumpUi(tester);

    // Tap CONTINUE to show confirmation sheet
    await tester.tap(continueBtnFinder);
    await _pumpUi(tester);

    expect(find.text('Confirm Internal Transfer'), findsOneWidget);
    expect(find.text('Confirm & Transfer'), findsOneWidget);

    // Tap Confirm & Transfer
    await tester.ensureVisible(find.text('Confirm & Transfer'));
    await tester.pump();
    await tester.tap(find.text('Confirm & Transfer'));
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(transferCalled, isTrue);
    expect(transferAmount, 200.0);
    expect(find.text('Transfer Completed'), findsOneWidget);

    // Tap Done
    await tester.tap(find.text('Done'));
    await _pumpUi(tester);

    // Should see new remaining balance: 2500 - 200 = 2300
    expect(find.textContaining('\$2,300.00'), findsWidgets);
  });

  testWidgets('renders cleanly in dark mode without errors', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(buildTestWidget(themeMode: ThemeMode.dark));
    await _pumpUi(tester);

    expect(find.text('Internal Transfer'), findsWidgets);
    expect(find.textContaining('Move funds'), findsOneWidget);
  });
}
