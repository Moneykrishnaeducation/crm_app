import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crm_app/app_notifications.dart';
import 'package:crm_app/biometric_sign_in.dart';
import 'package:crm_app/pages/profile_page.dart';
import 'package:crm_app/services/auth_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pointycastle/export.dart' hide Padding, State;
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDocumentBiometricSignIn extends BiometricSignIn {
  _FakeDocumentBiometricSignIn({
    this.enabled = false,
    this.available = false,
    this.authenticated = false,
  });

  bool enabled;
  bool available;
  bool authenticated;
  int authenticateCalls = 0;

  @override
  Future<bool> isEnabled() async => enabled;

  @override
  Future<bool> isAvailable({TargetPlatform? platform}) async => available;

  @override
  Future<bool> isSigningKeyAvailable() async => false;

  @override
  Future<bool> authenticate({required String localizedReason}) async {
    authenticateCalls += 1;
    return authenticated;
  }
}

class _TestRsaKeypair {
  _TestRsaKeypair({required this.publicKeyPem, required this.privateKey});

  final String publicKeyPem;
  final RSAPrivateKey privateKey;
}

_TestRsaKeypair _buildTestRsaKeypair() {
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
  final pair = generator.generateKeyPair();
  final publicKey = pair.publicKey;
  final privateKey = pair.privateKey;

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
      0x2a,
      0x86,
      0x48,
      0x86,
      0xf7,
      0x0d,
      0x01,
      0x01,
      0x01,
    ]),
    ...derValue(0x05, const <int>[]),
  ]);
  final spki = derValue(0x30, <int>[
    ...rsaEncryptionAlgorithm,
    ...derValue(0x03, <int>[0, ...rsaPublicKey]),
  ]);

  final pem =
      '-----BEGIN PUBLIC KEY-----\n${base64Encode(spki)}\n-----END PUBLIC KEY-----';
  return _TestRsaKeypair(publicKeyPem: pem, privateKey: privateKey);
}

Map<String, dynamic> _decryptProfileRequestBody(
  String rawBody,
  RSAPrivateKey privateKey,
) {
  final envelope = jsonDecode(rawBody) as Map<String, dynamic>;
  if (envelope['encrypted'] != true) return envelope;

  const aadText = 'vtindex:profile-request:v1';
  final aad = Uint8List.fromList(utf8.encode(aadText));
  final wrappedKey = base64Decode(envelope['wrapped_key'] as String);
  final nonce = base64Decode(envelope['nonce'] as String);
  final ciphertext = base64Decode(envelope['ciphertext'] as String);

  final oaep = OAEPEncoding.withCustomDigest(
    () => SHA256Digest(),
    RSAEngine(),
    aad,
  )..init(false, PrivateKeyParameter<RSAPrivateKey>(privateKey));
  final aesKey = oaep.process(wrappedKey);

  final gcm = GCMBlockCipher(AESEngine())
    ..init(false, AEADParameters(KeyParameter(aesKey), 128, nonce, aad));
  final plaintextBytes = gcm.process(ciphertext);
  return jsonDecode(utf8.decode(plaintextBytes)) as Map<String, dynamic>;
}

Future<void> _pumpUi(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump();
}

Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    if (finder.evaluate().isNotEmpty) return;
  }
}

Future<void> _pumpUntilGone(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 40; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    if (finder.evaluate().isEmpty) return;
  }
}

void _noop() {}
void _noopSelect(String _) {}

Widget _buildProfile({
  ThemeData? theme,
  int initialTabIndex = 0,
  Future<String?> Function(String documentType)? pickVerificationFile,
  ProfileImagePickerCallback? pickProfileImage,
  BiometricSignIn? biometricSignIn,
}) => MaterialApp(
  theme: theme,
  scaffoldMessengerKey: appScaffoldMessengerKey,
  home: Scaffold(
    body: BrokerProfilePage(
      onBack: _noop,
      onSelectPage: _noopSelect,
      initialTabIndex: initialTabIndex,
      pickVerificationFile: pickVerificationFile,
      pickProfileImage: pickProfileImage,
      biometricSignIn: biometricSignIn,
    ),
  ),
);

void main() {
  late _TestRsaKeypair rsaKeypair;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    rsaKeypair = _buildTestRsaKeypair();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await AuthApi.instance.resetForTesting();
  });

  tearDown(() async {
    await AuthApi.instance.resetForTesting();
  });

  testWidgets('profile overview does not invent identity or verification data', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_buildProfile());
    await _pumpUi(tester);
    expect(find.byType(BrokerProfilePage), findsOneWidget);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Personal'), findsOneWidget);
    expect(find.text('Verification'), findsOneWidget);
    expect(find.text('Payments'), findsOneWidget);
    expect(find.text('INR-DEVOP B'), findsNothing);
    expect(find.text('iyyanar@vtindex.com'), findsNothing);
    expect(find.text('7894561235'), findsNothing);
    expect(find.text('Verified'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('personal details and verification tabs show API-backed states', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_buildProfile());
    await _pumpUi(tester);
    await tester.tap(find.text('Personal'));
    await _pumpUi(tester);
    expect(find.text('Full Legal Name'), findsOneWidget);
    expect(find.text('Residential Address'), findsOneWidget);
    await tester.tap(find.text('Verification'));
    await _pumpUi(tester);
    expect(find.text('Verification Documents'), findsOneWidget);
    expect(find.text('IDENTITY PROOF'), findsOneWidget);
    expect(find.text('ADDRESS PROOF'), findsOneWidget);
    expect(find.text('Approved'), findsNothing);
    expect(find.text('Document file'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('personal tab only skeletonizes its content while loading', (
    tester,
  ) async {
    final profileResponse = Completer<http.Response>();
    AuthApi.instance.setHttpClientForTesting(
      MockClient((_) => profileResponse.future),
    );

    await tester.pumpWidget(_buildProfile(initialTabIndex: 1));

    final skeletonizers = tester
        .widgetList<AppSkeletonizer>(find.byType(AppSkeletonizer))
        .toList();
    expect(skeletonizers, hasLength(2));
    expect(skeletonizers[0].enabled, isFalse);
    expect(skeletonizers[1].enabled, isTrue);
    expect(find.text('My profile'), findsOneWidget);
    expect(find.text('Personal Information'), findsOneWidget);

    profileResponse.complete(
      http.Response(
        '{}',
        200,
        headers: const <String, String>{'content-type': 'application/json'},
      ),
    );
    await _pumpUi(tester);
  });

  testWidgets('payment methods do not display sample bank or crypto details', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_buildProfile());
    await _pumpUi(tester);
    await tester.tap(find.text('Payments'));
    await _pumpUi(tester);
    expect(find.text('Payments'), findsWidgets);
    expect(find.text('State Bank of India (SBI)'), findsNothing);
    expect(find.text('****3456'), findsNothing);
    expect(find.text('UNANG · 123456789asd'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile remains usable on narrow and desktop widths', (tester) async {
    for (final size in const [Size(320, 800), Size(1024, 900)]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(_buildProfile());
      await _pumpUi(tester);
      expect(find.byType(BrokerProfilePage), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  });

  testWidgets(
    'edit personal details uses readable dark-mode colors, saves changes, and updates personal details tab',
    (tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final tempDir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('crm_profile_personal_'),
      );
      addTearDown(() async {
        if (tempDir != null) {
          await tester.runAsync(() async {
            if (await tempDir.exists()) {
              await tempDir.delete(recursive: true);
            }
          });
        }
      });
      final idFile = File('${tempDir!.path}/id_proof.pdf');
      await tester.runAsync(
        () => idFile.writeAsBytes(utf8.encode('%PDF-1.4 id')),
      );

      Map<String, dynamic>? savedPayload;
      var uploadedIdentity = false;
      AuthApi.instance.setSessionForTesting(accessToken: 'test-token');
      AuthApi.instance.setHttpClientForTesting(
        MockClient((request) async {
          final path = request.url.path;
          if (path.endsWith('/profile/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'user': <String, dynamic>{
                  'name': 'Test Client',
                  'email': 'client@example.com',
                  'phone_number': '5550101234',
                  'dob': '1995-05-15',
                  'address': '123 Market St',
                  'city': '',
                  'state': '',
                  'country': '',
                  'zip_code': '',
                },
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.contains('request-encryption-key')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'key_id': 'kid-profile-1',
                'public_key': rsaKeypair.publicKeyPem,
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.endsWith('/profile/edit/')) {
            savedPayload = _decryptProfileRequestBody(
              request.body,
              rsaKeypair.privateKey,
            );
            return http.Response(
              jsonEncode(<String, dynamic>{
                'message': 'Profile information updated successfully',
                'user': <String, dynamic>{
                  'phone_number': savedPayload!['phone_number'],
                  'dob': savedPayload!['dob'],
                  'address': savedPayload!['address'],
                  'city': savedPayload!['city'],
                  'state': savedPayload!['state'],
                  'country': savedPayload!['country'],
                  'zip_code': savedPayload!['zip_code'],
                },
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.endsWith('/profile/documents/identity/')) {
            uploadedIdentity = true;
            return http.Response(
              jsonEncode(<String, dynamic>{'message': 'Uploaded', 'status': 'pending'}),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.endsWith('/profile/documents/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'documents': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'document_type': 'identity',
                    'status': uploadedIdentity ? 'pending' : 'not_submitted',
                    'document': uploadedIdentity ? 'id_proof.pdf' : '',
                  },
                ],
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.contains('/profile/banner/')) {
            return http.Response('', 404);
          }
          return http.Response(
            '{}',
            200,
            headers: const <String, String>{'content-type': 'application/json'},
          );
        }),
      );

      await tester.pumpWidget(
        _buildProfile(
          theme: ThemeData.dark(),
          pickVerificationFile: (_) async => idFile.path,
        ),
      );
      await _pumpUntilFound(tester, find.text('Test Client'));
      await _pumpUi(tester);

      await tester.tap(find.text('Edit details').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 350));

      // Verify dark-mode text contrast in the Edit Personal Details sheet.
      final titleText = tester.widget<Text>(find.text('Edit Personal Details'));
      expect(titleText.style?.color, const Color(0xFFF2F5FA));
      expect(find.text('Verification Documents (Next Step)'), findsOneWidget);

      final fields = tester.widgetList<TextField>(find.byType(TextField)).toList();
      expect(fields.length, 9);
      expect(fields[0].readOnly, isTrue);
      expect(fields[0].style?.color, const Color(0xFF94A3B8));
      expect(fields[2].readOnly, isFalse);
      expect(fields[2].style?.color, const Color(0xFFF2F5FA));

      // Edit phone, city, state, country and zip code.
      await tester.enterText(find.byType(TextField).at(2), '5550198765');
      await tester.enterText(find.byType(TextField).at(5), 'Austin');
      await tester.enterText(find.byType(TextField).at(6), 'Texas');
      await tester.ensureVisible(find.byType(TextField).at(7));
      await tester.enterText(find.byType(TextField).at(7), 'USA');
      await tester.ensureVisible(find.byType(TextField).at(8));
      await tester.enterText(find.byType(TextField).at(8), '78701');

      await tester.tap(find.text('Save Changes'));
      await _pumpUntilFound(tester, find.text('Update Verification Documents'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 350));

      expect(savedPayload, isNotNull);
      expect(savedPayload!['phone_number'], '5550198765');
      expect(savedPayload!['dob'], '15-05-1995');
      expect(savedPayload!['address'], '123 Market St');
      expect(savedPayload!['city'], 'Austin');
      expect(savedPayload!['state'], 'Texas');
      expect(savedPayload!['country'], 'USA');
      expect(savedPayload!['zip_code'], '78701');

      // The next bottom popup modal opens for verification documents on the Verification tab.
      expect(find.text('Update Verification Documents'), findsOneWidget);
      expect(find.text('Verification Documents'), findsOneWidget);

      await tester.tap(find.text('Choose verification document').first);
      await _pumpUntilFound(tester, find.text('id_proof.pdf'));

      await tester.tap(find.text('Save Changes'));
      await _pumpUntilFound(tester, find.text('Edit document'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 350));

      expect(uploadedIdentity, isTrue);
      expect(find.text('Update Verification Documents'), findsNothing);
      expect(find.text('Pending'), findsOneWidget);

      // Switch to Personal Details tab and confirm the saved data is displayed.
      await tester.tap(find.text('Personal'));
      await _pumpUi(tester);

      expect(find.text('Personal Information'), findsOneWidget);
      expect(find.text('5550198765'), findsWidgets);
      expect(find.text('15-05-1995'), findsOneWidget);
      expect(find.text('123 Market St'), findsOneWidget);
      expect(find.text('Austin'), findsOneWidget);
      expect(find.text('Texas'), findsOneWidget);
      expect(find.text('USA'), findsOneWidget);
      expect(find.text('78701'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'verification tab opens edit modal and saves document changes',
    (tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final tempDir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('crm_profile_test_'),
      );
      addTearDown(() async {
        if (tempDir != null) {
          await tester.runAsync(() async {
            if (await tempDir.exists()) {
              await tempDir.delete(recursive: true);
            }
          });
        }
      });
      final docFile = File('${tempDir!.path}/id_document.pdf');
      await tester.runAsync(
        () => docFile.writeAsBytes(utf8.encode('%PDF-1.4 test')),
      );

      var uploadedIdentity = false;
      AuthApi.instance.setSessionForTesting(accessToken: 'test-token');
      AuthApi.instance.setHttpClientForTesting(
        MockClient((request) async {
          final path = request.url.path;
          if (path.endsWith('/profile/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'user': <String, dynamic>{
                  'name': 'Test Client',
                  'email': 'client@example.com',
                },
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.endsWith('/profile/documents/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'documents': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'document_type': 'identity',
                    'status': uploadedIdentity ? 'pending' : 'not_submitted',
                    'document': uploadedIdentity ? 'id_document.pdf' : '',
                  },
                ],
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.endsWith('/profile/documents/identity/')) {
            uploadedIdentity = true;
            return http.Response(
              jsonEncode(<String, dynamic>{'message': 'Uploaded', 'status': 'pending'}),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.contains('/profile/banner/')) {
            return http.Response('', 404);
          }
          return http.Response(
            '{}',
            200,
            headers: const <String, String>{'content-type': 'application/json'},
          );
        }),
      );

      await tester.pumpWidget(
        _buildProfile(
          theme: ThemeData.dark(),
          initialTabIndex: 2,
          pickVerificationFile: (_) async => docFile.path,
        ),
      );
      await _pumpUntilFound(tester, find.text('Not Submitted'));
      await _pumpUi(tester);

      await tester.tap(find.text('Upload document').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('Edit Identity Verification'), findsOneWidget);
      expect(find.text('Save Changes'), findsOneWidget);

      // Tapping Save Changes without selecting a file shows inline validation.
      await tester.tap(find.text('Save Changes'));
      await tester.pump();
      expect(
        find.text('Please choose a document file before saving.'),
        findsOneWidget,
      );

      // Pick file and tap Save Changes.
      await tester.tap(find.text('Choose verification document'));
      await _pumpUntilFound(tester, find.text('id_document.pdf'));

      await tester.tap(find.text('Save Changes'));
      await _pumpUntilFound(tester, find.text('Edit document'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 350));

      expect(uploadedIdentity, isTrue);
      expect(find.text('Edit Identity Verification'), findsNothing);
      expect(find.text('Pending'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test('profile image, banner, and verification uploads send explicit MIME content types', () async {
    final tempDir = await Directory.systemTemp.createTemp('crm_upload_mime_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    final jpgFile = File('${tempDir.path}/avatar.jpg')
      ..writeAsBytesSync(<int>[0xFF, 0xD8, 0xFF, 0xE0]);
    final pngFile = File('${tempDir.path}/banner.png')
      ..writeAsBytesSync(<int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    final pdfFile = File('${tempDir.path}/proof.pdf')
      ..writeAsBytesSync(utf8.encode('%PDF-1.4'));

    final capturedBodies = <String, String>{};
    AuthApi.instance.setSessionForTesting(accessToken: 'test-token');
    AuthApi.instance.setHttpClientForTesting(
      MockClient((request) async {
        capturedBodies[request.url.path] =
            utf8.decode(request.bodyBytes, allowMalformed: true).toLowerCase();
        return http.Response(
          jsonEncode(<String, dynamic>{'status': 'ok'}),
          200,
          headers: const <String, String>{'content-type': 'application/json'},
        );
      }),
    );

    await AuthApi.instance.uploadProfileImage(jpgFile.path);
    await AuthApi.instance.uploadProfileBanner(pngFile.path);
    await AuthApi.instance.uploadVerificationDocument(
      documentType: 'identity',
      filePath: pdfFile.path,
    );

    expect(
      capturedBodies['/client/api/profile/image/'],
      contains('content-type: image/jpeg'),
    );
    expect(
      capturedBodies['/client/api/profile/banner/'],
      contains('content-type: image/png'),
    );
    expect(
      capturedBodies['/client/api/profile/documents/identity/'],
      contains('content-type: application/pdf'),
    );
  });

  testWidgets(
    'tapping profile avatar or banner opens preview lightbox and switches between Profile and Banner',
    (tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      AuthApi.instance.setSessionForTesting(accessToken: 'test-token');
      AuthApi.instance.setHttpClientForTesting(
        MockClient((request) async {
          final path = request.url.path;
          if (path.endsWith('/profile/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'user': <String, dynamic>{
                  'name': 'Alex Mercer',
                  'email': 'alex@example.com',
                },
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.contains('/profile/banner/')) {
            return http.Response('', 404);
          }
          return http.Response(
            '{}',
            200,
            headers: const <String, String>{'content-type': 'application/json'},
          );
        }),
      );

      await tester.pumpWidget(_buildProfile());
      await _pumpUntilFound(tester, find.text('Alex Mercer'));
      await _pumpUi(tester);

      // Tap the profile avatar to open the preview in Profile mode.
      await tester.tap(find.bySemanticsLabel('Preview profile photo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Avatar Accent Preview'), findsNothing);
      expect(find.text('1.0x'), findsNothing);
      expect(find.byKey(const ValueKey('profile_avatar_zoom_in')), findsNothing);
      expect(find.byKey(const ValueKey('profile_avatar_zoom_out')), findsNothing);
      expect(
        find.byKey(const ValueKey('profile_avatar_zoom_reset')),
        findsNothing,
      );
      expect(find.text('Change Photo'), findsOneWidget);

      // Double-tap to zoom in and double-tap again to reset on the circular profile preview.
      final initialCircleRect = tester.getRect(
        find.byKey(const ValueKey('profile_avatar_zoom_surface')),
      );
      final initialCenter = initialCircleRect.center;

      await tester.tapAt(initialCenter);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(initialCenter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      final zoomedInCircleRect = tester.getRect(
        find.byKey(const ValueKey('profile_avatar_zoom_surface')),
      );
      expect(zoomedInCircleRect.width, greaterThan(initialCircleRect.width * 2.0));

      await tester.tapAt(initialCenter);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(initialCenter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      final resetCircleRect = tester.getRect(
        find.byKey(const ValueKey('profile_avatar_zoom_surface')),
      );
      expect(resetCircleRect.width, closeTo(initialCircleRect.width, 0.5));

      // Switch to Banner preview inside the lightbox.
      await tester.tap(find.text('Banner'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Cosmic Landscape Theme'), findsOneWidget);
      expect(find.text('Profile Card Preview'), findsNothing);
      expect(find.text('Edit Cover'), findsOneWidget);

      // Tapping Edit Cover closes preview and opens Customize Profile Banner sheet.
      await tester.tap(find.text('Edit Cover'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('Customize Profile Banner'), findsOneWidget);
      expect(find.text('Live Theme Preview'), findsOneWidget);

      // Selecting Deep Ocean Aurora updates preview and reveals Apply Theme.
      await tester.tap(find.text('Deep Ocean Aurora'));
      await tester.pump();
      expect(find.text('Apply Theme'), findsOneWidget);

      await tester.tap(find.text('Apply Theme'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('Customize Profile Banner'), findsNothing);

      // Tapping the header banner opens preview showing the applied theme.
      await tester.tap(find.bySemanticsLabel('Preview profile banner'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Deep Ocean Aurora Theme'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'customize photo and banner sheets preview selected images before uploading',
    (tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final tempDir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('crm_profile_media_preview_'),
      );
      addTearDown(() async {
        if (tempDir != null) {
          await tester.runAsync(() async {
            if (await tempDir.exists()) {
              await tempDir.delete(recursive: true);
            }
          });
        }
      });

      const valid1x1Png = <int>[
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
        0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
        0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
        0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
        0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
        0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
        0x42, 0x60, 0x82,
      ];
      final avatarFile = File('${tempDir!.path}/avatar_preview.png');
      final bannerFile = File('${tempDir.path}/banner_preview.png');
      await tester.runAsync(() async {
        await avatarFile.writeAsBytes(valid1x1Png);
        await bannerFile.writeAsBytes(valid1x1Png);
      });

      var uploadedAvatar = false;
      var uploadedBanner = false;
      AuthApi.instance.setSessionForTesting(accessToken: 'test-token');
      AuthApi.instance.setHttpClientForTesting(
        MockClient((request) async {
          final path = request.url.path;
          if (path.endsWith('/profile/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'user': <String, dynamic>{
                  'name': 'Alex Mercer',
                  'email': 'alex@example.com',
                },
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.endsWith('/profile/image/')) {
            uploadedAvatar = true;
            return http.Response(
              jsonEncode(<String, dynamic>{'status': 'ok'}),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.endsWith('/profile/banner/') && request.method == 'POST') {
            uploadedBanner = true;
            return http.Response(
              jsonEncode(<String, dynamic>{'status': 'ok'}),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.contains('/profile/banner/')) {
            return http.Response('', 404);
          }
          return http.Response(
            '{}',
            200,
            headers: const <String, String>{'content-type': 'application/json'},
          );
        }),
      );

      await tester.pumpWidget(
        _buildProfile(
          pickProfileImage: ({required source, required isBanner}) async => (
            path: isBanner ? bannerFile.path : avatarFile.path,
            mimeType: 'image/png',
          ),
        ),
      );
      await _pumpUntilFound(tester, find.text('Alex Mercer'));
      await _pumpUi(tester);

      // Open banner customization via "Edit cover".
      await tester.tap(find.text('Edit cover'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('Customize Profile Banner'), findsOneWidget);
      await tester.tap(find.text('Upload Custom Image'));
      await _pumpUntilFound(tester, find.text('New Image Preview'));

      // Image is staged in preview only; not uploaded until Save Banner is tapped.
      expect(uploadedBanner, isFalse);
      expect(find.text('Save Banner'), findsOneWidget);

      await tester.tap(find.text('Save Banner'));
      await _pumpUntilGone(tester, find.text('Customize Profile Banner'));
      await tester.pump(const Duration(milliseconds: 350));

      expect(uploadedBanner, isTrue);
      expect(find.text('Customize Profile Banner'), findsNothing);

      // Open photo preview, tap Change Photo, stage an avatar image, and save.
      await tester.tap(find.byKey(const ValueKey('profile_avatar_preview_trigger')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Change Photo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('Change Profile Picture'), findsOneWidget);
      expect(find.text('Live Avatar Preview'), findsOneWidget);

      await tester.tap(find.text('Choose from Gallery'));
      await _pumpUntilFound(tester, find.text('New Photo Preview'));

      expect(uploadedAvatar, isFalse);
      expect(find.text('Save Photo'), findsOneWidget);

      await tester.tap(find.text('Save Photo'));
      await _pumpUntilGone(tester, find.text('Change Profile Picture'));
      await tester.pump(const Duration(milliseconds: 350));

      expect(uploadedAvatar, isTrue);
      expect(find.text('Change Profile Picture'), findsNothing);

      // Re-opening preview now reflects both custom banner and custom photo.
      await tester.tap(find.byKey(const ValueKey('profile_avatar_preview_trigger')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Custom Photo · Pinch to zoom'), findsNothing);
      expect(find.text('1.0x'), findsNothing);

      // Double-tap the circle to zoom in, then double-tap again to reset.
      final customInitialRect = tester.getRect(
        find.byKey(const ValueKey('profile_avatar_zoom_surface')),
      );
      final avatarCenter = customInitialRect.center;
      await tester.tapAt(avatarCenter);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(avatarCenter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      final doubleTapRect = tester.getRect(
        find.byKey(const ValueKey('profile_avatar_zoom_surface')),
      );
      expect(doubleTapRect.width, greaterThan(customInitialRect.width * 2.0));

      await tester.tapAt(avatarCenter);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(avatarCenter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      final resetRect = tester.getRect(
        find.byKey(const ValueKey('profile_avatar_zoom_surface')),
      );
      expect(resetRect.width, closeTo(customInitialRect.width, 0.5));

      await tester.tap(find.text('Banner'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.text('Custom Profile Banner · Pinch to zoom'), findsNothing);
      expect(find.text('Profile Card Preview'), findsNothing);
      expect(find.text('Edit Cover'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'document viewer uses biometrics when enabled to open preview directly',
    (tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const valid1x1Png = <int>[
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
        0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
        0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
        0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
        0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
        0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
        0x42, 0x60, 0x82,
      ];

      Map<String, dynamic>? viewPayload;
      final fakeBio = _FakeDocumentBiometricSignIn(
        enabled: true,
        available: true,
        authenticated: true,
      );

      AuthApi.instance.setSessionForTesting(accessToken: 'test-token');
      AuthApi.instance.setHttpClientForTesting(
        MockClient((request) async {
          final path = request.url.path;
          if (path.endsWith('/profile/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'user': <String, dynamic>{
                  'name': 'Alex Mercer',
                  'email': 'alex@example.com',
                },
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.endsWith('/profile/documents/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'documents': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'document_type': 'identity',
                    'status': 'approved',
                    'document': 'id_card.png',
                  },
                ],
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.endsWith('/profile/documents/identity/view/')) {
            viewPayload = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response.bytes(
              valid1x1Png,
              200,
              headers: const <String, String>{
                'content-type': 'image/png',
                'content-disposition': 'inline; filename="id_card.png"',
              },
            );
          }
          if (path.contains('/profile/banner/')) {
            return http.Response('', 404);
          }
          return http.Response(
            '{}',
            200,
            headers: const <String, String>{'content-type': 'application/json'},
          );
        }),
      );

      await tester.pumpWidget(
        _buildProfile(
          initialTabIndex: 2,
          biometricSignIn: fakeBio,
        ),
      );
      await _pumpUntilFound(tester, find.text('View securely'));
      await _pumpUi(tester);

      await tester.tap(find.text('View securely'));
      await _pumpUntilFound(tester, find.text('id_card.png'));

      expect(fakeBio.authenticateCalls, 1);
      expect(viewPayload?['biometric_verified'], isTrue);
      expect(find.text('Verify password and view'), findsNothing);
      expect(find.text('id_card.png'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'document viewer shows CRM password view when biometric is disabled or cancelled',
    (tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const valid1x1Png = <int>[
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
        0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
        0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
        0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
        0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
        0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
        0x42, 0x60, 0x82,
      ];

      String? submittedPassword;
      final disabledBio = _FakeDocumentBiometricSignIn(
        enabled: false,
        available: true,
        authenticated: false,
      );

      AuthApi.instance.setSessionForTesting(accessToken: 'test-token');
      AuthApi.instance.setHttpClientForTesting(
        MockClient((request) async {
          final path = request.url.path;
          if (path.endsWith('/profile/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'user': <String, dynamic>{
                  'name': 'Alex Mercer',
                  'email': 'alex@example.com',
                },
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.endsWith('/profile/documents/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'documents': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'document_type': 'identity',
                    'status': 'approved',
                    'document': 'id_card.png',
                  },
                ],
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.endsWith('/profile/documents/identity/view/')) {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            submittedPassword = body['password'] as String?;
            return http.Response.bytes(
              valid1x1Png,
              200,
              headers: const <String, String>{
                'content-type': 'image/png',
                'content-disposition': 'inline; filename="id_card.png"',
              },
            );
          }
          if (path.contains('/profile/banner/')) {
            return http.Response('', 404);
          }
          return http.Response(
            '{}',
            200,
            headers: const <String, String>{'content-type': 'application/json'},
          );
        }),
      );

      // Case 1: Biometric disabled -> opens CRM password view directly.
      await tester.pumpWidget(
        _buildProfile(
          initialTabIndex: 2,
          biometricSignIn: disabledBio,
        ),
      );
      await _pumpUntilFound(tester, find.text('View securely'));
      await _pumpUi(tester);

      await tester.tap(find.text('View securely'));
      await _pumpUntilFound(tester, find.text('Verify password and view'));
      await tester.pump(const Duration(milliseconds: 350));

      expect(disabledBio.authenticateCalls, 0);
      expect(find.text('CRM password'), findsOneWidget);
      expect(find.text('Use Biometrics instead'), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextField, 'CRM password'),
        'MySecretPass123',
      );
      await tester.pump();
      await tester.ensureVisible(find.text('Verify password and view'));
      await tester.tap(find.text('Verify password and view'));
      await _pumpUntilFound(tester, find.text('id_card.png'));

      expect(submittedPassword, 'MySecretPass123');
      expect(find.text('id_card.png'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'document viewer falls back to CRM password view when biometric is cancelled',
    (tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final cancelledBio = _FakeDocumentBiometricSignIn(
        enabled: true,
        available: true,
        authenticated: false,
      );

      AuthApi.instance.setSessionForTesting(accessToken: 'test-token');
      AuthApi.instance.setHttpClientForTesting(
        MockClient((request) async {
          final path = request.url.path;
          if (path.endsWith('/profile/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'user': <String, dynamic>{
                  'name': 'Alex Mercer',
                  'email': 'alex@example.com',
                },
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.endsWith('/profile/documents/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'documents': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'document_type': 'identity',
                    'status': 'approved',
                    'document': 'id_card.png',
                  },
                ],
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.contains('/profile/banner/')) {
            return http.Response('', 404);
          }
          return http.Response(
            '{}',
            200,
            headers: const <String, String>{'content-type': 'application/json'},
          );
        }),
      );

      await tester.pumpWidget(
        _buildProfile(
          initialTabIndex: 2,
          biometricSignIn: cancelledBio,
        ),
      );
      await _pumpUntilFound(tester, find.text('View securely'));
      await _pumpUi(tester);

      await tester.tap(find.text('View securely'));
      await _pumpUntilFound(tester, find.text('Verify password and view'));

      expect(cancelledBio.authenticateCalls, 1);
      expect(
        find.text(
          'Biometric verification was not completed. Enter your CRM password to view.',
        ),
        findsOneWidget,
      );
      expect(find.text('Use Biometrics instead'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'loads only active tab APIs on startup and lazily fetches Verification and Payments when switched',
    (tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var profileCalls = 0;
      var documentCalls = 0;
      var bankCalls = 0;
      var cryptoCalls = 0;

      AuthApi.instance.setSessionForTesting(accessToken: 'test-token');
      AuthApi.instance.setHttpClientForTesting(
        MockClient((request) async {
          final path = request.url.path;
          if (path.endsWith('/profile/')) {
            profileCalls += 1;
            return http.Response(
              jsonEncode(<String, dynamic>{
                'user': <String, dynamic>{
                  'name': 'Tab Tester',
                  'email': 'tabs@example.com',
                  'city': 'Mumbai',
                  'country': 'India',
                },
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.endsWith('/profile/documents/')) {
            documentCalls += 1;
            return http.Response(
              jsonEncode(<String, dynamic>{
                'documents': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'document_type': 'identity',
                    'status': 'approved',
                    'document': 'id.pdf',
                  },
                ],
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.endsWith('/profile/bank-details/')) {
            bankCalls += 1;
            return http.Response(
              jsonEncode(<String, dynamic>{
                'bank_name': 'Axis Bank',
                'account_number': '1234567890',
                'ifsc_code': 'UTIB0000123',
                'branch_name': 'Fort',
                'status': 'approved',
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.endsWith('/profile/crypto-details/')) {
            cryptoCalls += 1;
            return http.Response(
              jsonEncode(<String, dynamic>{
                'wallet_address': 'TQn9Y2khEsLJW1ChVWFMSMeRDow5KcbLSE',
                'currency': 'USDT-TRC20',
                'status': 'approved',
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.contains('/profile/banner/')) {
            return http.Response('', 404);
          }
          return http.Response(
            '{}',
            200,
            headers: const <String, String>{'content-type': 'application/json'},
          );
        }),
      );

      // Start on Personal tab (index 1): only /profile/ is requested.
      await tester.pumpWidget(_buildProfile(initialTabIndex: 1));
      await _pumpUntilFound(tester, find.text('Tab Tester'));
      await _pumpUi(tester);

      expect(profileCalls, 1);
      expect(documentCalls, 0);
      expect(bankCalls, 0);
      expect(cryptoCalls, 0);

      // Switching to Verification triggers /profile/documents/ only.
      await tester.tap(find.text('Verification'));
      await _pumpUntilFound(tester, find.text('View securely'));
      await _pumpUi(tester);

      expect(profileCalls, 1);
      expect(documentCalls, 1);
      expect(bankCalls, 0);
      expect(cryptoCalls, 0);

      // Switching to Payments triggers /profile/bank-details/ and /profile/crypto-details/.
      await tester.tap(find.text('Payments'));
      await _pumpUntilFound(tester, find.text('Axis Bank'));
      await _pumpUi(tester);

      expect(profileCalls, 1);
      expect(documentCalls, 1);
      expect(bankCalls, 1);
      expect(cryptoCalls, 1);
      expect(find.text('USDT-TRC20'), findsOneWidget);

      // Switching to Overview reuses loaded data without duplicate calls.
      await tester.tap(find.text('Overview'));
      await _pumpUi(tester);

      expect(profileCalls, 1);
      expect(documentCalls, 1);
      expect(bankCalls, 1);
      expect(cryptoCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'edit existing identity document uses biometrics when enabled to unlock edit modal',
    (tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fakeBio = _FakeDocumentBiometricSignIn(
        enabled: true,
        available: true,
        authenticated: true,
      );

      AuthApi.instance.setSessionForTesting(accessToken: 'test-token');
      AuthApi.instance.setHttpClientForTesting(
        MockClient((request) async {
          final path = request.url.path;
          if (path.endsWith('/profile/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'user': <String, dynamic>{
                  'name': 'Alex Mercer',
                  'email': 'alex@example.com',
                },
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.endsWith('/profile/documents/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'documents': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'document_type': 'identity',
                    'status': 'approved',
                    'document': 'existing_id.pdf',
                  },
                ],
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.contains('/profile/banner/')) {
            return http.Response('', 404);
          }
          return http.Response(
            '{}',
            200,
            headers: const <String, String>{'content-type': 'application/json'},
          );
        }),
      );

      await tester.pumpWidget(
        _buildProfile(
          initialTabIndex: 2,
          biometricSignIn: fakeBio,
        ),
      );
      await _pumpUntilFound(tester, find.text('Edit document'));
      await _pumpUi(tester);

      await tester.tap(find.text('Edit document').first);
      await _pumpUntilFound(tester, find.text('Choose replacement document'));
      await tester.pump(const Duration(milliseconds: 350));

      expect(fakeBio.authenticateCalls, 1);
      expect(find.text('Edit Identity Verification'), findsOneWidget);
      expect(find.text('Verify password and continue'), findsNothing);
      expect(find.text('Save Changes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'edit existing identity document requires CRM password when biometric is disabled and saves after verification',
    (tester) async {
      tester.view.physicalSize = const Size(430, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final tempDir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('crm_edit_doc_auth_'),
      );
      addTearDown(() async {
        if (tempDir != null) {
          await tester.runAsync(() async {
            if (await tempDir.exists()) {
              await tempDir.delete(recursive: true);
            }
          });
        }
      });
      final docFile = File('${tempDir!.path}/updated_id.pdf');
      await tester.runAsync(
        () => docFile.writeAsBytes(utf8.encode('%PDF-1.4 updated')),
      );

      Map<String, dynamic>? verifiedPasswordPayload;
      var uploadedIdentity = false;
      final disabledBio = _FakeDocumentBiometricSignIn(
        enabled: false,
        available: true,
        authenticated: false,
      );

      AuthApi.instance.setSessionForTesting(accessToken: 'test-token');
      AuthApi.instance.setHttpClientForTesting(
        MockClient((request) async {
          final path = request.url.path;
          if (path.endsWith('/profile/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'user': <String, dynamic>{
                  'name': 'Alex Mercer',
                  'email': 'alex@example.com',
                },
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.endsWith('/profile/documents/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'documents': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'document_type': 'identity',
                    'status': uploadedIdentity ? 'pending' : 'approved',
                    'document': 'existing_id.pdf',
                  },
                ],
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.contains('request-encryption-key')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'key_id': 'kid-doc-edit-1',
                'public_key': rsaKeypair.publicKeyPem,
              }),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.endsWith('/profile/security/verify-password/')) {
            verifiedPasswordPayload = _decryptProfileRequestBody(
              request.body,
              rsaKeypair.privateKey,
            );
            return http.Response(
              jsonEncode(<String, dynamic>{'verified': true}),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.endsWith('/profile/documents/identity/')) {
            uploadedIdentity = true;
            return http.Response(
              jsonEncode(<String, dynamic>{'message': 'Uploaded', 'status': 'pending'}),
              200,
              headers: const <String, String>{'content-type': 'application/json'},
            );
          }
          if (path.contains('/profile/banner/')) {
            return http.Response('', 404);
          }
          return http.Response(
            '{}',
            200,
            headers: const <String, String>{'content-type': 'application/json'},
          );
        }),
      );

      await tester.pumpWidget(
        _buildProfile(
          initialTabIndex: 2,
          biometricSignIn: disabledBio,
          pickVerificationFile: (_) async => docFile.path,
        ),
      );
      await _pumpUntilFound(tester, find.text('Edit document'));
      await _pumpUi(tester);

      await tester.tap(find.text('Edit document').first);
      await _pumpUntilFound(tester, find.text('Verify password and continue'));
      await tester.pump(const Duration(milliseconds: 350));

      expect(disabledBio.authenticateCalls, 0);
      expect(
        find.text('Confirm your CRM password to edit this verification document.'),
        findsOneWidget,
      );
      expect(find.text('Choose replacement document'), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextField, 'CRM password'),
        'EditDocPass123',
      );
      await tester.pump();
      await tester.ensureVisible(find.text('Verify password and continue'));
      await tester.tap(find.text('Verify password and continue'));
      await _pumpUntilFound(tester, find.text('Choose replacement document'));

      expect(verifiedPasswordPayload?['password'], 'EditDocPass123');
      expect(find.text('Save Changes'), findsOneWidget);

      await tester.tap(find.text('Choose replacement document'));
      await _pumpUntilFound(tester, find.text('updated_id.pdf'));

      await tester.ensureVisible(find.text('Save Changes'));
      await tester.tap(find.text('Save Changes'));
      await _pumpUntilGone(tester, find.text('Edit Identity Verification'));
      await tester.pump(const Duration(milliseconds: 350));

      expect(uploadedIdentity, isTrue);
      expect(find.text('Pending'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
