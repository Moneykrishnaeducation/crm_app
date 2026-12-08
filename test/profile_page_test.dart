import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crm_app/app_notifications.dart';
import 'package:crm_app/pages/profile_page.dart';
import 'package:crm_app/services/auth_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:pointycastle/export.dart' hide Padding, State;
import 'package:shared_preferences/shared_preferences.dart';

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

void _noop() {}
void _noopSelect(String _) {}

Widget _buildProfile({
  ThemeData? theme,
  int initialTabIndex = 0,
  Future<String?> Function(String documentType)? pickVerificationFile,
}) => MaterialApp(
  theme: theme,
  scaffoldMessengerKey: appScaffoldMessengerKey,
  home: Scaffold(
    body: BrokerProfilePage(
      onBack: _noop,
      onSelectPage: _noopSelect,
      initialTabIndex: initialTabIndex,
      pickVerificationFile: pickVerificationFile,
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
}
