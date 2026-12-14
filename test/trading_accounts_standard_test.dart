import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crm_app/main.dart';
import 'package:crm_app/services/auth_api.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _mockTradingGroups(String body) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  FlutterSecureStorage.setMockInitialValues(<String, String>{});
  await AuthApi.instance.resetForTesting();
  AuthApi.instance.setSessionForTesting(
    accessToken: 'test-token',
    cookies: <String, String>{'client_access_token': 'test-token'},
  );
  AuthApi.instance.setHttpClientForTesting(
    MockClient((request) async {
      if (request.url.path.contains('trading-groups')) {
        return http.Response(body, 200);
      }
      return http.Response('{}', 200);
    }),
  );
}

void main() {
  testWidgets('BrokerAccountsPage loads and displays only standard type accounts', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    // Account 1: accountType: 'Standard', but groupName is 'real\Tier1_Raw' (different from Standard)
    const standardAccountWithDifferentGroup = BrokerAccount(
      'Standard Trader',
      '3001',
      '1:500',
      r'$10,000.00',
      r'$10,000.00',
      'Live MT5',
      groupName: 'real\\Tier1_Raw',
      accountType: 'Standard',
    );
    // Account 2: groupName is 'Standard', but accountType is 'VIP' (must NOT be listed)
    const vipAccountWithStandardGroup = BrokerAccount(
      'VIP Trader',
      '3002',
      '1:500',
      r'$20,000.00',
      r'$20,000.00',
      'Live MT5',
      groupName: 'Standard',
      accountType: 'VIP',
    );
    // Account 3: groupName is 'Standard', but accountType is 'ECN' (must NOT be listed)
    const ecnAccountWithStandardGroup = BrokerAccount(
      'ECN Trader',
      '3003',
      '1:200',
      r'$15,000.00',
      r'$15,000.00',
      'Live MT5',
      groupName: 'Standard',
      accountType: 'ECN',
    );
    // Account 4: default standard account
    const defaultAccount = BrokerAccount(
      'Global Alpha',
      '3004',
      '1:500',
      r'$5,000.00',
      r'$5,000.00',
      'Live MT5',
      accountType: 'Standard',
    );

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: BrokerAccountsPage(
          onSelectPage: (_) {},
          accounts: const [
            standardAccountWithDifferentGroup,
            vipAccountWithStandardGroup,
            ecnAccountWithStandardGroup,
            defaultAccount,
          ],
          onAccountCreated: (_) {},
          onAccountSelected: (_) {},
        ),
      ),
    ));
    await tester.pump();

    // Accounts with account_type : Standard are displayed (regardless of groupName)
    expect(find.text('Standard Trader'), findsOneWidget);
    expect(find.text('3001'), findsOneWidget);
    expect(find.text('Global Alpha'), findsOneWidget);
    expect(find.text('3004'), findsOneWidget);

    // Accounts with account_type : VIP or ECN are NOT listed (even though groupName was 'Standard')
    expect(find.text('VIP Trader'), findsNothing);
    expect(find.text('3002'), findsNothing);
    expect(find.text('ECN Trader'), findsNothing);
    expect(find.text('3003'), findsNothing);

    // The summary shows the standard-account count and the page status badge.
    expect(find.text('2'), findsOneWidget);
    expect(find.text('LIVE'), findsOneWidget);

    // Eligible standard account cards retain their Live status labels.
    expect(find.text('Live'), findsNWidgets(2));
  });

  testWidgets('Open live account sheet allows choosing active trading groups', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await _mockTradingGroups(
      '{"data":{"trading_groups":['
      '{"group_id":1,"group_name":"Standard","group_alias":"KRISNA Standard","is_default":true,"is_active":true},'
      '{"group_id":2,"group_name":"VIP","group_alias":"VIP - Recommended (Default)","is_active":true},'
      '{"group_id":3,"group_name":"ECN","group_alias":"ECN","is_active":true}'
      ']}}',
    );
    final response = await tester.runAsync(
      () => AuthApi.instance.getTradingGroups(type: 'real'),
    );
    expect(
      (response?['data'] as Map<String, dynamic>)['trading_groups'],
      hasLength(3),
    );
    addTearDown(() async {
      await AuthApi.instance.resetForTesting();
    });

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: BrokerAccountsPage(
          onSelectPage: (_) {},
          accounts: const [],
          onAccountCreated: (_) {},
          onAccountSelected: (_) {},
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Create Live account'));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();

    final groupDropdown = find.byType(DropdownButton<String>);
    expect(tester.widget<DropdownButton<String>>(groupDropdown).onChanged, isNotNull);
    await tester.tap(groupDropdown);
    await tester.pumpAndSettle();

    expect(find.text('VIP - Recommended (Default)'), findsOneWidget);
    expect(find.text('ECN'), findsOneWidget);

    await tester.tap(find.text('VIP - Recommended (Default)'));
    await tester.pumpAndSettle();
    expect(find.text('VIP - Recommended (Default)'), findsOneWidget);
  });

  testWidgets('Trading group dropdown opens when one alias group is available', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await _mockTradingGroups(
      '{"groups":['
      '{"group_id":1,"group_name":"Standard","group_alias":"KRISNA Standard","is_active":true}'
      ']}',
    );
    await tester.runAsync(
      () => AuthApi.instance.getTradingGroups(type: 'real'),
    );
    addTearDown(() async {
      await AuthApi.instance.resetForTesting();
    });

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: BrokerAccountsPage(
          onSelectPage: (_) {},
          accounts: const [],
          onAccountCreated: (_) {},
          onAccountSelected: (_) {},
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Live account'));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();

    final groupDropdown = find.byType(DropdownButton<String>);
    expect(tester.widget<DropdownButton<String>>(groupDropdown).onChanged, isNotNull);
    await tester.tap(groupDropdown);
    await tester.pumpAndSettle();
    expect(find.text('KRISNA Standard'), findsNWidgets(2));
  });
}
