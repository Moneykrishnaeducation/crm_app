import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:crm_app/biometric_sign_in.dart';
import 'package:crm_app/main.dart';
import 'package:crm_app/services/auth_api.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    await AuthApi.instance.resetForTesting();
  });

  tearDown(() async {
    await AuthApi.instance.resetForTesting();
  });

  test('biometric preference defaults off and can be persisted', () async {
    final biometricSignIn = BiometricSignIn();
    expect(await biometricSignIn.isEnabled(), isFalse);

    await biometricSignIn.setEnabled(true);
    expect(await biometricSignIn.isEnabled(), isTrue);

    await biometricSignIn.setEnabled(false);
    expect(await biometricSignIn.isEnabled(), isFalse);
  });

  test('clearEnrollment removes the local key and disables biometric sign-in', () async {
    final biometricSignIn = BiometricSignIn();
    await biometricSignIn.setEnabled(true);
    expect(await biometricSignIn.isEnabled(), isTrue);

    await biometricSignIn.clearEnrollment();

    expect(await biometricSignIn.isEnabled(), isFalse);
  });

  test(
    'legacy account password material is deleted and never readable',
    () async {
      FlutterSecureStorage.setMockInitialValues({
        'vtindex_biometric_identifier': 'trader@vtindex.com',
        'vtindex_biometric_password': 'OldReusablePassword!',
      });
      final biometricSignIn = BiometricSignIn();

      await biometricSignIn.clearCredentials();

      expect(await biometricSignIn.hasStoredCredentials(), isFalse);
      expect(await biometricSignIn.readCredentials(), isNull);
      const storage = FlutterSecureStorage();
      expect(await storage.read(key: 'vtindex_biometric_identifier'), isNull);
      expect(await storage.read(key: 'vtindex_biometric_password'), isNull);
    },
  );

  test('legacy credential save API never persists a password', () async {
    final biometricSignIn = BiometricSignIn();

    await biometricSignIn.saveCredentials(
      identifier: 'trader@vtindex.com',
      password: 'DoNotPersistThis!',
    );

    expect(await biometricSignIn.hasStoredCredentials(), isFalse);
    expect(await biometricSignIn.readCredentials(), isNull);
  });

  testWidgets(
    'enabled biometric sign-in is shown but never prompts automatically',
    (tester) async {
      final biometricSignIn = _FakeBiometricSignIn(
        enabled: true,
        available: true,
        authenticated: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: LoginPage(onLogin: () {}, biometricSignIn: biometricSignIn),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.fingerprint), findsOneWidget);
      expect(biometricSignIn.authenticationCount, 0);
      expect(biometricSignIn.readCredentialsCount, 0);
    },
  );

  testWidgets(
    'biometric action requires the remembered account identifier and never submits a stored password',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final biometricSignIn = _FakeBiometricSignIn(
        enabled: true,
        available: true,
        authenticated: true,
      );
      var credentialLoginCalled = false;
      var loginCalled = false;

      await tester.pumpWidget(
        MaterialApp(
          home: LoginPage(
            onLogin: () => loginCalled = true,
            biometricSignIn: biometricSignIn,
            credentialLogin:
                ({
                  required identifier,
                  required password,
                  required rememberMe,
                }) async {
                  credentialLoginCalled = true;
                  return {'authenticated': true};
                },
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.fingerprint));
      await tester.pumpAndSettle();

      expect(biometricSignIn.authenticationCount, 0);
      expect(biometricSignIn.signCount, 0);
      expect(biometricSignIn.readCredentialsCount, 0);
      expect(credentialLoginCalled, isFalse);
      expect(loginCalled, isFalse);
    },
  );

  testWidgets('biometric sign-in is hidden when the preference is disabled', (
    tester,
  ) async {
    final biometricSignIn = _FakeBiometricSignIn(
      enabled: false,
      available: true,
      authenticated: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: LoginPage(onLogin: () {}, biometricSignIn: biometricSignIn),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.fingerprint), findsNothing);
    expect(biometricSignIn.authenticationCount, 0);
  });
}

class _FakeBiometricSignIn extends BiometricSignIn {
  _FakeBiometricSignIn({
    required this.enabled,
    required this.available,
    required this.authenticated,
  });

  bool enabled;
  final bool available;
  final bool authenticated;
  int authenticationCount = 0;
  int signCount = 0;
  int readCredentialsCount = 0;

  @override
  Future<bool> isEnabled() async => enabled;

  @override
  Future<bool> isAvailable({TargetPlatform? platform}) async => available;

  @override
  Future<bool> isSigningKeyAvailable() async => true;

  @override
  Future<String> signMessage(String message) async {
    signCount += 1;
    return 'test-signature';
  }

  @override
  Future<bool> authenticate({required String localizedReason}) async {
    authenticationCount += 1;
    return authenticated;
  }

  @override
  Future<void> setEnabled(bool value) async {
    enabled = value;
  }

  @override
  Future<BiometricCredentials?> readCredentials() async {
    readCredentialsCount += 1;
    return null;
  }

  @override
  Future<bool> hasStoredCredentials() async => false;

  @override
  Future<void> clearCredentials() async {}
}
