import 'dart:convert';

import 'package:crm_app/pages/funds_action_dialog.dart';
import 'package:crm_app/services/auth_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump();
    if (finder.evaluate().isNotEmpty) return;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await AuthApi.instance.resetForTesting();
    AuthApi.instance.setSessionForTesting(
      accessToken: 'test-token',
      cookies: const <String, String>{'client_access_token': 'test-token'},
    );
  });

  tearDown(() async {
    await AuthApi.instance.resetForTesting();
  });

  testWidgets(
    'entering USD deposit amount displays converted INR amount in Cheese Pay and Manual tabs',
    (tester) async {
      tester.view.physicalSize = const Size(430, 950);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      AuthApi.instance.setHttpClientForTesting(
        MockClient((request) async {
          final path = request.url.path;
          if (path.contains('get-usd-inr-rate')) {
            return http.Response(
              jsonEncode(<String, dynamic>{'rate': '94.29'}),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.contains('trading-accounts')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'accounts': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'account_id': '3311',
                    'balance': 1200.0,
                    'equity': 1200.0,
                    'group_name': 'Standard',
                  },
                ],
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          return http.Response(
            '{}',
            200,
            headers: const <String, String>{'content-type': 'application/json'},
          );
        }),
      );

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

      await _pumpUntilFound(tester, find.text('1 USD = 94.29 INR'));
      expect(tester.takeException(), isNull, reason: 'initial load');

      // Enter 10 USD on Cheese Pay (default USD currency).
      await tester.enterText(find.byType(TextField).first, '10');
      await tester.pump();

      expect(find.text('YOU WILL PAY (INR)'), findsOneWidget);
      expect(find.text('₹ 942.90'), findsOneWidget);
      expect(find.text('₹942.90 INR'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'after entering 10 USD');

      // Switch to INR currency and confirm USD equivalent is shown.
      await tester.tap(find.text('INR'));
      await tester.pump();
      await tester.enterText(find.byType(TextField).first, '942.90');
      await tester.pump();

      expect(find.text('YOU WILL GET (USD)'), findsOneWidget);
      expect(find.text('\$ 10.00'), findsOneWidget);
      expect(find.text('\$10.00 USD'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'after entering INR');

      // Switch back to USD and check Manual tab displays INR equivalent too.
      await tester.tap(find.text('USD'));
      await tester.pump();
      await tester.tap(find.text('MANUAL'));
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'after switching to MANUAL');
      await tester.enterText(find.byType(TextField).first, '10');
      await tester.pump();

      expect(find.text('INR EQUIVALENT'), findsOneWidget);
      expect(find.text('₹ 942.90'), findsOneWidget);
      expect(find.text('₹942.90 INR'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'after entering 10 USD on MANUAL');
    },
  );
}
