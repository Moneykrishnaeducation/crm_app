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
          return http.Response('{"status": "success", "success": true}', 200);
        }
        return http.Response('{}', 200);
      }),
    );
    await AuthApi.instance.getProfile().catchError((_) => <String, dynamic>{});
  });

  tearDown(() async {
    await AuthApi.instance.resetForTesting();
  });
  testWidgets(
    'account list uses compact cards and detail retains the performance chart',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const listAccount = BrokerAccount(
        'List Trader',
        '1001',
        '1:100',
        '\$1,000.00',
        '\$1,000.00',
        'Live MT5',
        equityHistory: [1000],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BrokerAccountsPage(
              onSelectPage: (_) {},
              accounts: const [listAccount],
              onAccountCreated: (_) {},
              onAccountSelected: (_) {},
            ),
          ),
        ),
      );
      await _pumpUi(tester);
      expect(find.text('Live'), findsOneWidget);
      expect(find.text('Balance'), findsOneWidget);
      expect(find.text('Equity'), findsOneWidget);
      expect(find.text('Floating P/L'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('account_list_performance_chart')),
        findsNothing,
      );

      const detailAccount = BrokerAccount(
        'Detail Trader',
        '1002',
        '1:100',
        '\$1,000.00',
        '\$1,020.00',
        'Live MT5',
        equityHistory: [1000, 1012, 1008, 1020],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BrokerAccountDetailsPage(
              account: detailAccount,
              onBack: () {},
              onSelectPage: (_) {},
            ),
          ),
        ),
      );
      await _pumpUi(tester);
      expect(find.text('Account performance'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('account_detail_performance_chart')),
        findsOneWidget,
      );
      expect(find.text('1D'), findsOneWidget);
    },
  );

  testWidgets('primary account card uses the active theme surface color', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const surface = Color(0xFF17243A);
    const account = BrokerAccount(
      'Primary Trader',
      '1001',
      '1:100',
      '\$1,000.00',
      '\$1,000.00',
      'Live MT5',
      isPrimary: true,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: Colors.blue,
            brightness: Brightness.dark,
          ).copyWith(surface: surface),
        ),
        home: Scaffold(
          body: BrokerAccountsPage(
            onSelectPage: (_) {},
            accounts: const [account],
            onAccountCreated: (_) {},
            onAccountSelected: (_) {},
          ),
        ),
      ),
    );
    await _pumpUi(tester);

    final cardMaterial = tester.widget<Material>(
      find
          .ancestor(of: find.text('1001'), matching: find.byType(Material))
          .first,
    );
    expect(cardMaterial.color, surface);
  });

  testWidgets('account details star indicates and sets the primary account', (
    tester,
  ) async {
    const account = BrokerAccount(
      'Detail Trader',
      '1002',
      '1:100',
      '\$1,000.00',
      '\$1,000.00',
      'Live MT5',
    );
    var setPrimaryCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BrokerAccountDetailsPage(
            account: account,
            onBack: () {},
            onSelectPage: (_) {},
            onSetPrimary: () => setPrimaryCalls++,
          ),
        ),
      ),
    );
    await _pumpUi(tester);

    final setPrimaryButton = find.byTooltip('Set as primary trading account');
    expect(setPrimaryButton, findsOneWidget);
    expect(find.byTooltip('Add to favorites'), findsNothing);
    await tester.tap(setPrimaryButton);
    expect(setPrimaryCalls, 1);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BrokerAccountDetailsPage(
            account: account.copyWith(isPrimary: true),
            onBack: () {},
            onSelectPage: (_) {},
          ),
        ),
      ),
    );
    await _pumpUi(tester);

    final primaryButton = find.byTooltip('Primary trading account');
    expect(primaryButton, findsOneWidget);
    final primaryIconButton = find.ancestor(
      of: primaryButton,
      matching: find.byType(IconButton),
    );
    expect(tester.widget<IconButton>(primaryIconButton).onPressed, isNull);
  });

  testWidgets(
    'account details page does not call the account-details endpoint',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var accountDetailsRequests = 0;
      AuthApi.instance.setHttpClientForTesting(
        MockClient((request) async {
          if (request.url.path.contains('/account-details/')) {
            accountDetailsRequests++;
          }
          return http.Response('{}', 200);
        }),
      );

      const account = BrokerAccount(
        'Detail Trader',
        '1002',
        '1:100',
        '\$1,000.00',
        '\$1,020.00',
        'Live MT5',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BrokerAccountDetailsPage(
              account: account,
              onBack: () {},
              onSelectPage: (_) {},
            ),
          ),
        ),
      );
      await _pumpUi(tester);

      expect(accountDetailsRequests, 0);
      expect(find.text('The request failed. Please try again.'), findsNothing);
    },
  );

  testWidgets('Demo tab includes demo accounts and selects them', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const liveAccount = BrokerAccount(
      'Live Trader',
      '1001',
      '1:500',
      '\$1,000.00',
      '\$1,000.00',
      'Live MT5',
    );
    const demoAccount = BrokerAccount(
      'Demo Trader',
      '2001',
      '1:500',
      '\$10,000.00',
      '\$10,000.00',
      'Demo MT5',
      accountType: 'Demo',
    );
    BrokerAccount? selectedAccount;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BrokerAccountsPage(
            onSelectPage: (_) {},
            accounts: const [liveAccount, demoAccount],
            onAccountCreated: (_) {},
            onDemoAccountCreated: (_) {},
            onAccountSelected: (account) => selectedAccount = account,
          ),
        ),
      ),
    );
    await _pumpUi(tester);

    expect(find.text('Create Live account'), findsOneWidget);
    expect(find.text('Go Demo'), findsOneWidget);
    expect(find.text('LIVE'), findsOneWidget);
    expect(find.text('2001'), findsNothing);

    await tester.tap(find.text('Go Demo'));
    await _pumpUi(tester);

    expect(find.text('Demo Accounts'), findsWidgets);
    expect(find.text('Virtual Balance'), findsOneWidget);
    expect(find.text('Create Demo account'), findsOneWidget);
    expect(find.text('Go Live'), findsOneWidget);
    expect(find.text('DEMO'), findsOneWidget);
    expect(find.text('2001'), findsOneWidget);
    expect(find.text('Demo'), findsOneWidget);
    await tester.tap(find.text('Create Demo account'));
    await _pumpUi(tester);
    expect(find.text('Create Demo Account'), findsOneWidget);
    Navigator.of(tester.element(find.text('Create Demo Account'))).pop();
    await _pumpUi(tester);
    await tester.tap(find.text('2001'));
    expect(selectedAccount, demoAccount);
  });

  testWidgets('Demo page Live tab includes live accounts and selects them', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const liveAccount = BrokerAccount(
      'Live Trader',
      '1001',
      '1:500',
      '\$1,000.00',
      '\$1,020.00',
      'Live MT5',
    );
    const demoAccount = BrokerAccount(
      'Demo Trader',
      '2001',
      '1:500',
      '\$10,000.00',
      '\$10,000.00',
      'Demo MT5',
      accountType: 'Demo',
    );
    BrokerAccount? selectedAccount;
    BrokerAccount? createdAccount;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BrokerDemoAccountsPage(
            accounts: const [liveAccount, demoAccount],
            onAccountSelected: (account) => selectedAccount = account,
            onLiveAccountCreated: (account) => createdAccount = account,
          ),
        ),
      ),
    );
    await _pumpUi(tester);

    expect(find.text('Create Demo account'), findsOneWidget);
    expect(find.text('Go Live'), findsOneWidget);
    expect(find.text('DEMO'), findsOneWidget);
    expect(find.text('1001'), findsNothing);
    expect(find.text('\$10,000.00'), findsNWidgets(2));

    await tester.tap(find.text('Go Live'));
    await _pumpUi(tester);

    expect(find.text('Live Accounts'), findsWidgets);
    expect(find.text('Total Equity'), findsOneWidget);
    expect(find.text('Create Live account'), findsOneWidget);
    expect(find.text('Go Demo'), findsOneWidget);
    expect(find.text('LIVE'), findsOneWidget);
    expect(find.text('1001'), findsOneWidget);
    expect(find.text('Live'), findsOneWidget);
    await tester.tap(find.text('Create Live account'));
    await _pumpUi(tester);
    expect(find.text('Open Live Account'), findsOneWidget);
    expect(createdAccount, isNull);
    Navigator.of(tester.element(find.text('Open Live Account'))).pop();
    await _pumpUi(tester);
    await tester.tap(find.text('1001'));
    expect(selectedAccount, liveAccount);
  });

  testWidgets(
    'live account creation requires a server-confirmed account number',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      BrokerAccount? createdAccount;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BrokerAccountsPage(
              onSelectPage: (_) {},
              accounts: const [],
              onAccountCreated: (account) => createdAccount = account,
              onAccountSelected: (_) {},
            ),
          ),
        ),
      );
      await _pumpUi(tester);
      expect(find.byTooltip('Open live account'), findsNothing);
      await tester.tap(find.text('Create Live account'));
      await _pumpUi(tester);
      await tester.enterText(find.byType(TextField).last, 'Test Trader');
      await tester.tap(find.text('CREATE LIVE ACCOUNT'));
      await _pumpUi(tester);
      expect(createdAccount, isNull);
      expect(find.text('Account Created'), findsNothing);
      expect(find.text('Account number'), findsNothing);
      expect(find.text('Master password'), findsNothing);
      expect(find.text('Investor password'), findsNothing);
      expect(find.text('Open Live Account'), findsOneWidget);
    },
  );

  testWidgets(
    'demo account creation requires a server-confirmed account number',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      BrokerAccount? createdAccount;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BrokerDemoAccountsPage(
              onAccountCreated: (account) => createdAccount = account,
            ),
          ),
        ),
      );
      await _pumpUi(tester);
      await tester.tap(find.text('Create Demo account'));
      await _pumpUi(tester);
      await tester.enterText(find.byType(TextField).at(1), 'Practice Trader');
      await tester.tap(find.text('CREATE DEMO ACCOUNT'));
      await _pumpUi(tester);
      expect(createdAccount, isNull);
      expect(find.text('Demo Account Created'), findsNothing);
      expect(find.text('Account number'), findsNothing);
      expect(find.text('Master password'), findsNothing);
      expect(find.text('Investor password'), findsNothing);
      expect(find.text('Create Demo Account'), findsNWidgets(2));
    },
  );

  testWidgets(
    'settings button opens change investor password bottom popup and flows through continue, confirm, and done in same sheet',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const testAccount = BrokerAccount(
        'Standard Trader',
        '3419921',
        '1:500',
        '\$2,500.00',
        '\$2,500.00',
        'Live MT5',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BrokerAccountDetailsPage(
              account: testAccount,
              onBack: () {},
              onSelectPage: (_) {},
            ),
          ),
        ),
      );
      await _pumpUi(tester);

      final settingsBtn = find.text('Settings');
      expect(settingsBtn, findsOneWidget);

      await tester.tap(settingsBtn);
      await _pumpUi(tester);

      // Step 0: Settings Menu view with functions listed one by one
      expect(find.text('Account Settings'), findsOneWidget);
      expect(find.text('Change Investor Password'), findsOneWidget);
      expect(find.text('Update Leverage'), findsOneWidget);

      // Tap Change Investor Password to open the selected function
      await tester.tap(find.text('Change Investor Password'));
      await _pumpUi(tester);

      // Step 1: Input view
      expect(find.text('Change Investor Password'), findsOneWidget);
      expect(find.text('Account #3419921 (Standard Trader)'), findsOneWidget);
      expect(find.text('CONTINUE'), findsOneWidget);

      await tester.tap(find.text('Generate Strong Password'));
      await _pumpUi(tester);

      // Tap CONTINUE -> Step 2: Confirm view
      await tester.tap(find.text('CONTINUE'));
      await _pumpUi(tester);

      expect(find.text('Confirm Password Change'), findsOneWidget);
      expect(find.text('SUMMARY OF CHANGES'), findsOneWidget);
      expect(find.text('CANCEL'), findsOneWidget);
      expect(find.text('CONFIRM'), findsOneWidget);

      // Test CANCEL button returns to input step
      await tester.tap(find.text('CANCEL'));
      await _pumpUi(tester);

      expect(find.text('Change Investor Password'), findsOneWidget);
      expect(find.text('CONTINUE'), findsOneWidget);

      // Move to confirm again
      await tester.tap(find.text('CONTINUE'));
      await _pumpUi(tester);

      expect(find.text('Confirm Password Change'), findsOneWidget);

      // Tap CONFIRM -> Step 3: Success view
      await tester.tap(find.text('CONFIRM'));
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.text('Password Updated'), findsOneWidget);
      expect(find.text('New investor password'), findsOneWidget);
      expect(find.text('Access permission'), findsNothing);
      expect(find.text('Read-only (No trading execution)'), findsNothing);
      expect(find.text('DONE'), findsOneWidget);

      // Tap DONE -> closes sheet
      await tester.tap(find.text('DONE'));
      await _pumpUi(tester);

      expect(find.text('Password Updated'), findsNothing);
      expect(find.text('Trading snapshot'), findsOneWidget);
    },
  );

  testWidgets(
    'settings button opens update leverage function, selects new leverage, and updates account leverage',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const testAccount = BrokerAccount(
        'Standard Trader',
        '3419921',
        '1:500',
        '\$2,500.00',
        '\$2,500.00',
        'Live MT5',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BrokerAccountDetailsPage(
              account: testAccount,
              onBack: () {},
              onSelectPage: (_) {},
            ),
          ),
        ),
      );
      await _pumpUi(tester);

      // Verify initial leverage
      expect(find.text('1:500'), findsWidgets);

      // Open Settings bottom sheet
      await tester.tap(find.text('Settings'));
      await _pumpUi(tester);

      // Menu shows functions
      expect(find.text('Account Settings'), findsOneWidget);
      expect(find.text('Update Leverage'), findsOneWidget);

      // Select Update Leverage
      await tester.tap(find.text('Update Leverage'));
      await _pumpUi(tester);

      // In Update Leverage view
      expect(find.text('CHOOSE NEW LEVERAGE RATIO'), findsOneWidget);
      expect(find.text('CONFIRM LEVERAGE'), findsOneWidget);

      // Select 1:200
      await tester.tap(find.text('1:200'));
      await _pumpUi(tester);

      // Confirm leverage change
      await tester.tap(find.text('CONFIRM LEVERAGE'));
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }

      // Success view
      expect(find.text('Leverage Updated'), findsOneWidget);
      expect(find.text('Active New Leverage'), findsOneWidget);
      expect(find.text('DONE'), findsOneWidget);

      // Close sheet
      await tester.tap(find.text('DONE'));
      await _pumpUi(tester);

      // Leverage on account details page updated to 1:200
      expect(find.text('1:200'), findsWidgets);
    },
  );
}
