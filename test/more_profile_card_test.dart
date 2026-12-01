import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crm_app/main.dart';
import 'package:crm_app/services/auth_api.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
    if (finder.evaluate().isNotEmpty) return;
  }
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await AuthApi.instance.resetForTesting();
  });

  tearDown(() async {
    await AuthApi.instance.resetForTesting();
  });

  testWidgets('BrokerMorePage renders redesigned _MoreProfileCard with all elements', (tester) async {
    AuthApi.instance.setHttpClientForTesting(
      MockClient((_) async => http.Response('{"detail":"Unauthorized"}', 401)),
    );
    String? navigatedTo;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: BrokerMorePage(
            onSelectPage: (page) => navigatedTo = page,
          ),
        ),
      ),
    );
    // Initial loading state does not show premature unavailable labels
    expect(find.text('Checking KYC…'), findsOneWidget);
    expect(find.text('KYC status unavailable'), findsNothing);

    await _pumpUntilFound(tester, find.text('KYC status unavailable'));

    // Profile data is loaded from the API; do not require seeded identity data.
    expect(find.text('INR-DEVOP B'), findsNothing);
    expect(find.text('Verified'), findsNothing);
    expect(find.text('KYC status unavailable'), findsOneWidget);
    expect(find.byIcon(LucideIcons.badgeCheck), findsNothing);
    expect(find.text('Live MT5 Trader'), findsOneWidget);
    expect(find.byIcon(LucideIcons.crown), findsOneWidget);
    expect(find.byTooltip('Retry loading profile'), findsOneWidget);

    // Tap card to navigate to Profile
    await tester.tap(find.text('KYC status unavailable'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(navigatedTo, 'Profile');
  });

  testWidgets('BrokerMorePage loads verified profile summary from API and renders View profile', (tester) async {
    AuthApi.instance.setSessionForTesting(accessToken: 'test-token');
    AuthApi.instance.setHttpClientForTesting(
      MockClient((request) async {
        if (request.url.path.endsWith('/profile/')) {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'data': <String, dynamic>{
                'profile': <String, dynamic>{
                  'full_name': 'Alex Morgan',
                  'email': 'alex@vtindex.com',
                  'client_id': 'VT99210',
                  'verification_status': 'approved',
                  'account_tier': 'VIP MT5 Trader',
                },
              },
            }),
            200,
            headers: <String, String>{'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 200);
      }),
    );

    String? navigatedTo;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: BrokerMorePage(
            onSelectPage: (page) => navigatedTo = page,
          ),
        ),
      ),
    );
    await _pumpUntilFound(tester, find.text('Alex Morgan'));

    expect(find.text('Alex Morgan'), findsOneWidget);
    expect(find.text('alex@vtindex.com'), findsOneWidget);
    expect(find.text('Client ID: VT99210'), findsOneWidget);
    expect(find.text('Verified'), findsOneWidget);
    expect(find.text('VIP MT5 Trader'), findsOneWidget);
    expect(find.byIcon(LucideIcons.badgeCheck), findsOneWidget);
    expect(find.text('View profile'), findsOneWidget);

    await tester.tap(find.text('View profile'));
    await tester.pump();
    expect(navigatedTo, 'Profile');
  });

  testWidgets('BrokerMorePage menu rows navigate to all expected sections', (tester) async {
    AuthApi.instance.setHttpClientForTesting(
      MockClient((_) async => http.Response('{"detail":"Unauthorized"}', 401)),
    );
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final navigated = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: BrokerMorePage(
            onSelectPage: navigated.add,
          ),
        ),
      ),
    );
    await tester.pump();

    const menuTargets = <String, String>{
      'PAMM': 'PAMM Account',
      'MAM': 'MAM Account',
      'Partnership': 'Partnership',
      'Download Center': 'Platform',
      'Security Center': 'Security Center',
      'Settings': 'Settings',
      'Tickets': 'Tickets',
    };

    for (final entry in menuTargets.entries) {
      await tester.ensureVisible(find.text(entry.key));
      await tester.tap(find.text(entry.key));
      await tester.pump();
    }

    expect(navigated, menuTargets.values.toList());
  });

  testWidgets('_MoreProfileCard renders in dark theme without overflow', (tester) async {
    AuthApi.instance.setHttpClientForTesting(
      MockClient((_) async => http.Response('{"detail":"Unauthorized"}', 401)),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: BrokerMorePage(
            onSelectPage: (_) {},
          ),
        ),
      ),
    );
    await _pumpUntilFound(tester, find.text('KYC status unavailable'));

    expect(find.text('INR-DEVOP B'), findsNothing);
    expect(find.text('KYC status unavailable'), findsOneWidget);
    expect(find.text('Live MT5 Trader'), findsOneWidget);
  });

  testWidgets('_MoreProfileCard adapts to ultra-narrow 320px screen without overflow', (tester) async {
    AuthApi.instance.setHttpClientForTesting(
      MockClient((_) async => http.Response('{"detail":"Unauthorized"}', 401)),
    );
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Scaffold(
          body: BrokerMorePage(
            onSelectPage: (_) {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    expect(find.text('INR-DEVOP B'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
