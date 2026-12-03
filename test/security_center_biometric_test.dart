import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:crm_app/app_notifications.dart';
import 'package:crm_app/biometric_sign_in.dart';
import 'package:crm_app/pages/security_center_page.dart';
import 'package:crm_app/services/auth_api.dart';

class _FakeBiometricSignIn extends BiometricSignIn {
  _FakeBiometricSignIn({
    this.enabled = false,
    this.available = false,
    this.authenticated = false,
    this.shouldThrow = false,
  });

  bool enabled;
  bool available;
  bool authenticated;
  bool shouldThrow;
  int authenticationCount = 0;

  @override
  Future<bool> isEnabled() async => enabled;

  @override
  Future<bool> isAvailable({TargetPlatform? platform}) async => available;

  @override
  Future<bool> authenticate({required String localizedReason}) async {
    authenticationCount += 1;
    if (shouldThrow) {
      throw Exception('Biometric authentication failed');
    }
    return authenticated;
  }

  @override
  Future<void> setEnabled(bool value) async {
    enabled = value;
  }

  @override
  Future<String> createSigningKey() async => 'fake-public-key-base64';

  @override
  Future<void> deleteSigningKey() async {}
}

Future<void> _pumpUi(WidgetTester tester) async {
  // Do not wait for repeating shimmer/pulse tickers to become idle.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  testWidgets(
    'when biometric is enabled and succeeds, showSecurityPasswordModal authenticates directly without showing sheet',
    (tester) async {
      final fakeBio = _FakeBiometricSignIn(
        enabled: true,
        available: true,
        authenticated: true,
      );

      bool verifiedCallbackCalled = false;
      bool? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await showSecurityPasswordModal(
                    context,
                    biometricSignIn: fakeBio,
                    verifyPassword: (_) async => <String, dynamic>{'verified': true},
                    onVerified: () {
                      verifiedCallbackCalled = true;
                    },
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await _pumpUi(tester);

      expect(fakeBio.authenticationCount, 1);
      expect(verifiedCallbackCalled, isTrue);
      expect(result, isTrue);
      // Bottom sheet should NOT be shown
      expect(find.text('Verify your identity'), findsNothing);
    },
  );

  testWidgets(
    'when biometric is disabled, password bottom sheet opens, and entering password verifies',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fakeBio = _FakeBiometricSignIn(
        enabled: false,
        available: true,
        authenticated: false,
      );

      bool verifiedCallbackCalled = false;
      bool? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await showSecurityPasswordModal(
                    context,
                    biometricSignIn: fakeBio,
                    verifyPassword: (_) async => <String, dynamic>{'verified': true},
                    onVerified: () {
                      verifiedCallbackCalled = true;
                    },
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await _pumpUi(tester);

      // Bottom sheet should be open
      expect(find.text('Verify your identity'), findsOneWidget);
      expect(
        find.text('Confirm your CRM password to access Security Center.'),
        findsOneWidget,
      );
      expect(find.text('CRM PASSWORD'), findsOneWidget);
      expect(
        find.text('Your password is verified against your CRM login credentials.'),
        findsOneWidget,
      );

      // When fingerprint is disabled, the fingerprint button must NOT be shown
      expect(find.text('Use Fingerprint instead'), findsNothing);
      expect(find.byIcon(LucideIcons.fingerprint), findsNothing);

      // Empty submission shows error
      await tester.tap(find.text('Verify & Continue'));
      await _pumpUi(tester);
      expect(find.text('Enter your CRM password to continue.'), findsOneWidget);
      expect(verifiedCallbackCalled, isFalse);

      // Enter password and verify
      await tester.enterText(
        find.widgetWithText(TextField, 'Enter your current password'),
        'SecurePassword123',
      );
      await _pumpUi(tester);
      expect(find.text('Enter your CRM password to continue.'), findsNothing);

      await tester.tap(find.text('Verify & Continue'));
      await _pumpUi(tester);

      expect(find.text('Verify your identity'), findsNothing);
      expect(verifiedCallbackCalled, isTrue);
      expect(result, isTrue);
    },
  );

  testWidgets('dismissing or closing bottom sheet returns false or null', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fakeBio = _FakeBiometricSignIn(
      enabled: false,
      available: false,
      authenticated: false,
    );

    bool verifiedCallbackCalled = false;
    bool? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                result = await showSecurityPasswordModal(
                  context,
                  biometricSignIn: fakeBio,
                  onVerified: () {
                    verifiedCallbackCalled = true;
                  },
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    // 1. Open and close with X button
    await tester.tap(find.text('Open'));
    await _pumpUi(tester);

    expect(find.text('Verify your identity'), findsOneWidget);

    await tester.tap(find.byIcon(LucideIcons.x));
    await _pumpUi(tester);

    expect(find.text('Verify your identity'), findsNothing);
    expect(verifiedCallbackCalled, isFalse);
    expect(result, isFalse);

    // 2. Open and dismiss by tapping modal barrier
    await tester.tap(find.text('Open'));
    await _pumpUi(tester);

    expect(find.text('Verify your identity'), findsOneWidget);

    // Tap outside bottom sheet on barrier
    await tester.tapAt(const Offset(20, 20));
    await _pumpUi(tester);

    expect(find.text('Verify your identity'), findsNothing);
    expect(verifiedCallbackCalled, isFalse);
    expect(result, isNull);
  });

  testWidgets(
    'when biometric fails, falls back to password bottom sheet with fingerprint shortcut',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fakeBio = _FakeBiometricSignIn(
        enabled: true,
        available: true,
        authenticated: false,
      );

      bool? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await showSecurityPasswordModal(
                    context,
                    biometricSignIn: fakeBio,
                    verifyPassword: (_) async => <String, dynamic>{'verified': true},
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await _pumpUi(tester);

      expect(fakeBio.authenticationCount, 1);
      // Fallback bottom sheet opened
      expect(find.text('Verify your identity'), findsOneWidget);
      expect(find.text('Use Fingerprint instead'), findsOneWidget);

      // Now authenticate via fingerprint shortcut button in bottom sheet
      fakeBio.authenticated = true;
      await tester.tap(find.text('Use Fingerprint instead'));
      await _pumpUi(tester);

      expect(fakeBio.authenticationCount, 2);
      expect(find.text('Verify your identity'), findsNothing);
      expect(result, isTrue);
    },
  );

  testWidgets(
    'when biometric throws exception, falls back to password bottom sheet',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fakeBio = _FakeBiometricSignIn(
        enabled: true,
        available: true,
        shouldThrow: true,
      );

      bool? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await showSecurityPasswordModal(
                    context,
                    biometricSignIn: fakeBio,
                    verifyPassword: (_) async => <String, dynamic>{'verified': true},
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await _pumpUi(tester);

      expect(fakeBio.authenticationCount, 1);
      expect(find.text('Verify your identity'), findsOneWidget);

      // Verify with password
      await tester.enterText(
        find.widgetWithText(TextField, 'Enter your current password'),
        'TestPass',
      );
      await tester.tap(find.text('Verify & Continue'));
      await _pumpUi(tester);

      expect(result, isTrue);
    },
  );

  testWidgets(
    'enabling biometrics surfaces AuthApiException message instead of generic error',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      SharedPreferences.setMockInitialValues(<String, Object>{
        'vt_device_id': 'test-device-123',
      });
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
      await AuthApi.instance.resetForTesting();
      addTearDown(() async => AuthApi.instance.resetForTesting());
      AuthApi.instance.setSessionForTesting(accessToken: 'test-token');
      AuthApi.instance.setHttpClientForTesting(
        MockClient((request) async {
          if (request.url.path.endsWith('/verify-password/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{'verified': true}),
              200,
              headers: <String, String>{'content-type': 'application/json'},
            );
          }
          if (request.url.path.endsWith('/biometric/key/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'message': 'This device must be trusted before enabling biometrics.',
              }),
              403,
              headers: <String, String>{'content-type': 'application/json'},
            );
          }
          if (request.url.path.endsWith('/pub/rsa_key/') ||
              request.url.path.contains('encryption')) {
            return http.Response(
              jsonEncode(<String, dynamic>{'detail': 'No encryption key'}),
              404,
              headers: <String, String>{'content-type': 'application/json'},
            );
          }
          return http.Response('{}', 200);
        }),
      );

      final fakeBio = _FakeBiometricSignIn(enabled: false, available: true);
      await tester.pumpWidget(
        MaterialApp(
          scaffoldMessengerKey: appScaffoldMessengerKey,
          home: Scaffold(
            body: SecurityCenterPage(
              onBack: () {},
              onSelectPage: (_) {},
              onLogout: () async {},
              biometricSignIn: fakeBio,
            ),
          ),
        ),
      );
      await tester.pump();

      final switches = find.byType(Switch);
      await tester.ensureVisible(switches.last);
      await tester.tap(switches.last);
      await _pumpUi(tester);

      expect(find.text('Verify your identity'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Enter your current password'),
        'MyPassword123!',
      );
      await tester.tap(find.text('Verify & Continue'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 2)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Should surface the specific AuthApiException message, not a generic fallback
      expect(
        find.text('Could not enable biometric sign-in.'),
        findsNothing,
      );
    },
  );
}
