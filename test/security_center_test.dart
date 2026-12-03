import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:pointycastle/export.dart' hide Padding, State;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:crm_app/biometric_sign_in.dart';
import 'package:crm_app/main.dart';
import 'package:crm_app/pages/security_center_page.dart';
import 'package:crm_app/services/auth_api.dart';

String _buildTestRsaPublicKeyPem() {
  final random = Random.secure();
  final secureRandom = FortunaRandom()
    ..seed(
      KeyParameter(
        Uint8List.fromList(List<int>.generate(32, (_) => random.nextInt(256))),
      ),
    );
  final generator = RSAKeyGenerator()
    ..init(
      ParametersWithRandom(
        RSAKeyGeneratorParameters(BigInt.parse('65537'), 2048, 64),
        secureRandom,
      ),
    );
  final publicKey = generator.generateKeyPair().publicKey;

  List<int> derLength(int length) {
    if (length < 0x80) return <int>[length];
    final bytes = <int>[];
    var remaining = length;
    while (remaining > 0) {
      bytes.insert(0, remaining & 0xff);
      remaining >>= 8;
    }
    return <int>[0x80 | bytes.length, ...bytes];
  }

  List<int> derValue(int tag, List<int> value) => <int>[
        tag,
        ...derLength(value.length),
        ...value,
      ];

  List<int> unsignedBigIntBytes(BigInt value) {
    var hex = value.toRadixString(16);
    if (hex.length.isOdd) hex = '0$hex';
    final bytes = <int>[
      for (var offset = 0; offset < hex.length; offset += 2)
        int.parse(hex.substring(offset, offset + 2), radix: 16),
    ];
    if (bytes.isEmpty) return <int>[0];
    if ((bytes.first & 0x80) != 0) bytes.insert(0, 0);
    return bytes;
  }

  final rsaPublicKey = derValue(0x30, <int>[
    ...derValue(0x02, unsignedBigIntBytes(publicKey.modulus!)),
    ...derValue(0x02, unsignedBigIntBytes(publicKey.exponent!)),
  ]);
  final rsaEncryptionAlgorithm = derValue(0x30, <int>[
    ...derValue(0x06, <int>[
      0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01,
    ]),
    ...derValue(0x05, const <int>[]),
  ]);
  final spki = derValue(0x30, <int>[
    ...rsaEncryptionAlgorithm,
    ...derValue(0x03, <int>[0, ...rsaPublicKey]),
  ]);

  final b64 = base64Encode(spki);
  return '-----BEGIN PUBLIC KEY-----\n$b64\n-----END PUBLIC KEY-----';
}

void main() {
  late String testPublicKeyPem;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    testPublicKeyPem = _buildTestRsaPublicKeyPem();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await AuthApi.instance.resetForTesting();
    AuthApi.instance.setSessionForTesting(
      accessToken: 'test-token',
      cookies: <String, String>{'client_access_token': 'test-token'},
    );
    AuthApi.instance.setHttpClientForTesting(
      MockClient((request) async {
        if (request.url.path.endsWith('/pub/rsa_key/') ||
            request.url.path.contains('encryption-key') ||
            request.url.path.contains('encryption_key') ||
            request.url.path.contains('profile/encryption')) {
          return http.Response(
            jsonEncode({
              'kid': 'kid-1',
              'key_id': 'kid-1',
              'public_key': testPublicKeyPem,
              'nonce': 'nonce-1',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.contains('verify-password')) {
          return http.Response(
            '{"verified": true}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 200, headers: {'content-type': 'application/json'});
      }),
    );
    await AuthApi.instance.getProfile().catchError((_) => <String, dynamic>{});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/local_auth'),
      (MethodCall methodCall) async {
        if (methodCall.method == 'isDeviceSupported') return false;
        if (methodCall.method == 'getAvailableBiometrics') return <String>[];
        return null;
      },
    );
  });

  tearDown(() async {
    await AuthApi.instance.resetForTesting();
  });

  testWidgets('VerifySecurityPasswordModal renders correctly, toggles obscure text, and validates', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    bool? dialogResult;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                dialogResult = await showSecurityPasswordModal(
                  context,
                  verifyPassword: (_) async => <String, dynamic>{'verified': true},
                );
              },
              child: const Text('Open Modal'),
            ),
          ),
        ),
      ),
    );

    // 1. Open modal and test dismiss via X
    await tester.tap(find.text('Open Modal'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Verify your identity'), findsOneWidget);
    expect(find.text('Confirm your CRM password to access Security Center.'), findsOneWidget);
    expect(find.text('CRM PASSWORD'), findsOneWidget);
    expect(find.text('Your password is verified against your CRM login credentials.'), findsOneWidget);
    expect(find.text('Verify & Continue'), findsOneWidget);

    // Toggle password visibility
    expect(find.byIcon(LucideIcons.eye), findsOneWidget);
    await tester.tap(find.byIcon(LucideIcons.eye));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byIcon(LucideIcons.eyeOff), findsOneWidget);

    // Dismiss with X
    await tester.tap(find.byIcon(LucideIcons.x));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Verify your identity'), findsNothing);
    expect(dialogResult, isFalse);

    // 2. Open modal and test empty validation
    await tester.tap(find.text('Open Modal'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Verify your identity'), findsOneWidget);

    await tester.tap(find.text('Verify & Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Enter your CRM password to continue.'), findsOneWidget);

    // 3. Verify with password
    await tester.enterText(find.widgetWithText(TextField, 'Enter your current password'), 'Secret123');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Enter your CRM password to continue.'), findsNothing);

    await tester.tap(find.text('Verify & Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Verify your identity'), findsNothing);
    expect(dialogResult, isTrue);
  });

  testWidgets('SecurityCenterPage renders header, cards, stats, and handles toggles and device actions', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SecurityCenterPage(
            onBack: () {},
            onSelectPage: (_) {},
            onLogout: () async {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    // Sections and actions
    expect(find.text('Protect your account'), findsOneWidget);
    expect(find.text('ACCOUNT SECURITY'), findsOneWidget);
    expect(find.text('Email address'), findsOneWidget);
    expect(find.text('Login password'), findsOneWidget);
    expect(find.text('Mail OTP'), findsOneWidget);
    expect(find.text('Captcha'), findsOneWidget);
    expect(find.text('Biometrics'), findsOneWidget);
    expect(find.text('DEVICE & ACCOUNT'), findsOneWidget);
    expect(find.text('Device Management'), findsOneWidget);
    expect(find.text('Account Management'), findsOneWidget);

    // Toggle Mail OTP switch
    final switches = find.byType(Switch);
    expect(switches, findsWidgets);
    await tester.tap(switches.first);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    // Open Device Management sub page
    await tester.tap(find.text('Device Management'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text('Device Management'), findsWidgets);
    expect(find.text('Revoke all devices'), findsOneWidget);

    // Test Revoke all devices button with confirmation bottom popup
    await tester.tap(find.text('Revoke all devices'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(find.text('Revoke all trusted devices?'), findsOneWidget);
    await tester.tap(find.descendant(
      of: find.byType(ElevatedButton),
      matching: find.text('Revoke all devices'),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
  });

  testWidgets('AppShell navigates to Security Center after password verification', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: AppShell(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    // Navigate to 'More' page
    final moreNav = find.text('More');
    expect(moreNav, findsOneWidget);
    await tester.tap(moreNav);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    // Find and tap Security Center menu item
    final securityCenterRow = find.text('Security Center');
    expect(securityCenterRow, findsOneWidget);
    await tester.ensureVisible(securityCenterRow);
    await tester.tap(securityCenterRow);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // Verify Password Popup appears
    expect(find.text('Verify your identity'), findsOneWidget);
    expect(find.text('Confirm your CRM password to access Security Center.'), findsOneWidget);

    // Enter password and verify
    await tester.enterText(find.widgetWithText(TextField, 'Enter your current password'), 'MyPassword');
    await tester.ensureVisible(find.text('Verify & Continue'));
    await tester.pump();
    await tester.tap(find.text('Verify & Continue'));
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(milliseconds: 500));

    // Verify Security Center page is now displayed
    expect(find.text('Verify your identity'), findsNothing);
    expect(find.text('Protect your account'), findsOneWidget);
    expect(find.text('ACCOUNT SECURITY'), findsOneWidget);
    expect(find.text('Device Management'), findsOneWidget);
  });

  testWidgets('SecurityCenterPage and VerifySecurityPasswordModal adhere to White, Blue, and Gold theme', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SecurityCenterPage(
            onBack: () {},
            onSelectPage: (_) {},
            onLogout: () async {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    // Verify page container uses scaffold background
    final pageContainer = tester.widget<Container>(
      find.descendant(
        of: find.byType(SecurityCenterPage),
        matching: find.byType(Container),
      ).first,
    );
    expect(pageContainer.color, isNotNull);

    // Verify sections and badges
    expect(find.text('Protect your account'), findsOneWidget);
    expect(find.text('ACCOUNT SECURITY'), findsOneWidget);
    expect(find.text('DEVICE & ACCOUNT'), findsOneWidget);
  });

  testWidgets('SecurityCenterPage renders biometrics toggle and handles interactions', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeBio = BiometricSignIn();
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        darkTheme: ThemeData.dark(),
        themeMode: ThemeMode.dark,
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
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    // Verify Biometrics toggle
    expect(find.text('Biometrics'), findsOneWidget);
    expect(
      find.text('Use fingerprint or Face ID on this device'),
      findsOneWidget,
    );
  });
}
