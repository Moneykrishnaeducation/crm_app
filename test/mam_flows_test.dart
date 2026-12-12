import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crm_app/pages/mam/mam_page.dart';
import 'package:crm_app/pages/mam/models/mam_models.dart';
import 'package:crm_app/pages/mam/widgets/mam_master_node_workspace.dart';
import 'package:crm_app/pages/mam/widgets/mam_tab_views.dart';
import 'package:crm_app/services/auth_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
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

void main() {
  late _TestRsaKeypair rsaKeypair;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    rsaKeypair = _buildTestRsaKeypair();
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
      MockClient((_) async => http.Response('{}', 200)),
    );
    await AuthApi.instance.getProfile().catchError((_) => <String, dynamic>{});
    AuthApi.instance.setHttpClientForTesting(null);
  });

  tearDown(() async {
    await AuthApi.instance.resetForTesting();
  });

  Widget wrap(Widget child) => MaterialApp(home: child);

  Future<void> pumpAsync(WidgetTester tester, {int ticks = 6}) async {
    for (var i = 0; i < ticks; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  group('mam_models.dart', () {
    test(
      'formatMamCurrency formats positive, zero, negative, and non-finite',
      () {
        expect(formatMamCurrency(0), r'$0.00');
        expect(formatMamCurrency(1234.5), r'$1234.50');
        expect(formatMamCurrency(-45.67), r'-$45.67');
        expect(formatMamCurrency(-0.001), r'$0.00');
        expect(formatMamCurrency(double.nan), r'$0.00');
        expect(formatMamCurrency(double.infinity), r'$0.00');
      },
    );

    test('formatMamCompactCurrency formats M, K, and small values', () {
      expect(formatMamCompactCurrency(1250000), r'$1.25M');
      expect(formatMamCompactCurrency(12500), r'$12.5K');
      expect(formatMamCompactCurrency(500), r'$500');
      expect(formatMamCompactCurrency(-1500), r'-$1.5K');
      expect(formatMamCompactCurrency(double.nan), r'$0');
    });

    test(
      'mamLeverageText normalizes 500, 1:500, 1:1:500, and empty values',
      () {
        expect(mamLeverageText('500'), '1:500');
        expect(mamLeverageText('1:500'), '1:500');
        expect(mamLeverageText('1:1:500'), '1:500');
        expect(mamLeverageText(''), '—');
        expect(mamLeverageText('—'), '—');
        expect(mamLeverageText(null), '—');
      },
    );

    test('mamMasterAccountFromMap maps active and paused master accounts', () {
      final active = mamMasterAccountFromMap(<String, dynamic>{
        'account_id': '8401001',
        'account_name': 'Alpha Quant Master',
        'profit_sharing_percentage': '25.5',
        'leverage': '1:1:500',
        'balance': '15000.00',
        'is_trading_enabled': true,
        'risk_level': 'medium',
        'payout_frequency': 'daily',
        'investors_count': 12,
        'total_aum': 95000,
        'is_algo_enabled': true,
      });
      expect(active.login, '8401001');
      expect(active.name, 'Alpha Quant Master');
      expect(active.profitShare, 25.5);
      expect(active.leverage, '1:500');
      expect(active.balance, 15000.0);
      expect(active.status, 'Active');
      expect(active.risk, 'Medium');
      expect(active.payout, 'Daily');
      expect(active.investorsCount, 12);
      expect(active.totalAum, 95000.0);
      expect(active.algoTrading, 'Enabled');

      final paused = mamMasterAccountFromMap(<String, dynamic>{
        'login': '8401002',
        'is_trading_enabled': false,
        'status': 'paused',
      });
      expect(paused.login, '8401002');
      expect(paused.name, 'MAM Account 8401002');
      expect(paused.status, 'Paused');
    });

    test('availableMamPoolFromMap maps available pool fields cleanly', () {
      final pool = availableMamPoolFromMap(<String, dynamic>{
        'mam_account_id': '7701',
        'account_name': 'Global Growth',
        'manager_name': 'Alex Vance',
        'risk_level': 'HIGH',
        'leverage': '500',
        'profit_sharing_percentage': 20,
        'current_balance': 50000,
        'current_equity': 52000,
        'growth_percentage': '+18.4%',
        'is_enabled': true,
        'is_verified': true,
      });
      expect(pool.id, '7701');
      expect(pool.name, 'Global Growth');
      expect(pool.managerName, 'Alex Vance');
      expect(pool.riskScore, 'High');
      expect(pool.leverage, '1:500');
      expect(pool.profitSharingPercentage, 20.0);
      expect(pool.balance, 50000.0);
      expect(pool.equity, 52000.0);
      expect(pool.historicalGrowth, '+18.4%');
      expect(pool.isEnabled, isTrue);
      expect(pool.isVerified, isTrue);
    });

    test('mamInvestorAccountFromMap maps status, alias, and copy settings', () {
      final inv = mamInvestorAccountFromMap(<String, dynamic>{
        'trading_account_id': '9042101',
        'master_account_id': '8401001',
        'name': 'Alpha Investment #9042101',
        'current_balance': '4250.75',
        'total_profit': '310.25',
        'profit_sharing_percentage': 20,
        'status': 'copying',
        'copy_mode': 'fixed_multiple',
        'copy_factor': 1.5,
        'dual_trade_enabled': true,
        'multi_trade_count': 8,
      });
      expect(inv.accountId, '9042101');
      expect(inv.masterAccountId, '8401001');
      expect(inv.alias, 'Alpha Investment 9042101');
      expect(inv.balance, 4250.75);
      expect(inv.totalProfit, 310.25);
      expect(inv.profitShare, 20.0);
      expect(inv.isCopying, isTrue);
      expect(inv.copyMode, 'fixed_multiple');
      expect(inv.copyFactor, 1.5);
      expect(inv.dualTradeEnabled, isTrue);
      expect(inv.multiTradeCount, 5);
    });

    test(
      'extractMamRows handles results, accounts, nested data, and empty maps',
      () {
        expect(
          extractMamRows(<String, dynamic>{
            'results': [
              {'id': 1},
            ],
          }),
          [
            {'id': 1},
          ],
        );
        expect(
          extractMamRows(<String, dynamic>{
            'data': {
              'accounts': [
                {'id': 2},
              ],
            },
          }),
          [
            {'id': 2},
          ],
        );
        expect(extractMamRows(<String, dynamic>{'empty': true}), isEmpty);
      },
    );
  });

  group('EstablishMasterMamSheet', () {
    testWidgets(
      'sends Daily and Annually payout frequencies cleanly and locks dismissal while submitting',
      (tester) async {
        tester.view.physicalSize = const Size(500, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final capturedPayloads = <Map<String, dynamic>>[];
        Completer<http.Response>? createCompleter;

        AuthApi.instance.setHttpClientForTesting(
          MockClient((request) async {
            final path = request.url.path;
            if (path.contains('request-encryption-key')) {
              return http.Response(
                jsonEncode({
                  'key_id': 'kid-mam-1',
                  'public_key': rsaKeypair.publicKeyPem,
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            if (path.endsWith('/mam-accounts/create/')) {
              capturedPayloads.add(
                _decryptProfileRequestBody(request.body, rsaKeypair.privateKey),
              );
              final pendingCompleter = createCompleter;
              if (pendingCompleter != null) {
                return pendingCompleter.future;
              }
              return http.Response(
                jsonEncode({
                  'account_id': '88002',
                  'account_name': 'Annual Alpha',
                }),
                200,
                headers: {'content-type': 'application/json'},
              );
            }
            return http.Response('{}', 200);
          }),
        );

        MamMasterAccount? createdMaster;
        createCompleter = Completer<http.Response>();

        await tester.pumpWidget(
          wrap(
            Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => showEstablishMasterMamSheet(
                    context,
                    onCreated: (m) => createdMaster = m,
                  ),
                  child: const Text('Open Establish'),
                ),
              ),
            ),
          ),
        );

        // 1. Submit Daily and verify dismissal is locked while in flight.
        await tester.tap(find.text('Open Establish'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).first, 'Daily Alpha');
        await tester.tap(find.text('Weekly (Default)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Daily').last);
        await tester.pumpAndSettle();

        await tester.tap(find.text('ESTABLISH MASTER ACCOUNT'));
        await pumpAsync(tester, ticks: 3);

        expect(find.text('CREATING MT5 ACCOUNT…'), findsOneWidget);

        // Attempt dismissal while submitting via Close button and maybePop.
        final closeButton = tester.widget<IconButton>(
          find.ancestor(
            of: find.byIcon(LucideIcons.x),
            matching: find.byType(IconButton),
          ),
        );
        expect(closeButton.onPressed, isNull);
        final popScope = tester.widget<PopScope>(find.byType(PopScope));
        expect(popScope.canPop, isFalse);

        // Complete the in-flight request.
        createCompleter.complete(
          http.Response(
            jsonEncode({'account_id': '88001', 'account_name': 'Daily Alpha'}),
            200,
            headers: {'content-type': 'application/json'},
          ),
        );
        createCompleter = null;
        await pumpAsync(tester, ticks: 4);
        await tester.pumpAndSettle();

        expect(capturedPayloads, hasLength(1));
        expect(capturedPayloads.first['payout_frequency'], 'daily');
        expect(createdMaster?.login, '88001');
        expect(createdMaster?.payout, 'Daily');
        expect(find.text('Establish Master MAM'), findsNothing);

        // 2. Re-open and submit Annually.
        await tester.tap(find.text('Open Establish'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).first, 'Annual Alpha');
        await tester.tap(find.text('Weekly (Default)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Annually').last);
        await tester.pumpAndSettle();

        await tester.tap(find.text('ESTABLISH MASTER ACCOUNT'));
        await pumpAsync(tester, ticks: 5);
        await tester.pumpAndSettle();

        expect(capturedPayloads, hasLength(2));
        expect(capturedPayloads[1]['payout_frequency'], 'annually');
        expect(createdMaster?.login, '88002');
        expect(createdMaster?.payout, 'Annually');
      },
    );
  });

  group('EditCopyMultipliersModal', () {
    testWidgets(
      'BALANCE RATIO bypasses factor validation when factor text is invalid/empty, while FIXED RATIO validates factor and supports 1x-5x',
      (tester) async {
        tester.view.physicalSize = const Size(540, 1100);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final deployments = <(String, double, bool, int)>[];

        await tester.pumpWidget(
          wrap(
            Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => showEditCopyMultipliersModal(
                    context,
                    initialMethod: 'FIXED RATIO',
                    initialFactor: 1.0,
                    initialOrderCloning: false,
                    initialCloneCount: 1,
                    onDeploy: (method, factor, orderCloning, cloneCount) async {
                      deployments.add((
                        method,
                        factor,
                        orderCloning,
                        cloneCount,
                      ));
                    },
                  ),
                  child: const Text('Open Multipliers'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Multipliers'));
        await tester.pumpAndSettle();

        // Invalid factor in FIXED RATIO must block deploy.
        await tester.enterText(find.byType(TextField), '');
        await tester.tap(find.text('DEPLOY CONFIGURATION'));
        await tester.pump();
        expect(
          find.text('Please enter a valid copy multiplier greater than 0.'),
          findsOneWidget,
        );
        expect(deployments, isEmpty);

        // Switch to BALANCE RATIO with empty/invalid factor text -> submits cleanly.
        await tester.tap(find.text('BALANCE RATIO'));
        await tester.pump();
        await tester.tap(find.text('DEPLOY CONFIGURATION'));
        await tester.pumpAndSettle();

        expect(deployments, [('BALANCE RATIO', 1.0, false, 1)]);

        // Re-open, configure FIXED RATIO with 2.50x and 4x clone count.
        await tester.tap(find.text('Open Multipliers'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), '2.50');
        await tester.tap(find.byType(Switch));
        await tester.pump();
        for (final label in ['1x', '2x', '3x', '4x', '5x']) {
          expect(find.text(label), findsOneWidget);
        }
        await tester.tap(find.text('4x'));
        await tester.pump();
        await tester.tap(find.text('DEPLOY CONFIGURATION'));
        await tester.pumpAndSettle();

        expect(deployments.last, ('FIXED RATIO', 2.5, true, 4));
      },
    );
  });

  group('MamMasterNodeWorkspace', () {
    for (final viewport in [const Size(390, 844), const Size(1000, 900)]) {
      testWidgets(
        'renders Active/Paused status, Pause/Resume button, and profit summary on ${viewport.width.toInt()}px viewport',
        (tester) async {
          tester.view.physicalSize = viewport;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          AuthApi.instance.setHttpClientForTesting(
            MockClient((request) async {
              final path = request.url.path;
              if (path.endsWith('/mam/profit/summary/')) {
                return http.Response(
                  jsonEncode({
                    'pending_amount': 420.50,
                    'total_settled': 1250.75,
                    'trade_count': 18,
                  }),
                  200,
                );
              }
              if (path.contains('toggle-mam-status/')) {
                return http.Response(
                  jsonEncode({
                    'is_trading_enabled': false,
                    'message': 'Master node paused.',
                  }),
                  200,
                );
              }
              return http.Response('{}', 200);
            }),
          );

          final master = MamMasterAccount(
            name: 'Quant Prime Master',
            login: '8401001',
            profitShare: 20,
            leverage: '1:500',
            balance: 25000,
            status: 'Active',
            risk: 'Medium',
            payout: 'Weekly',
          );

          await tester.pumpWidget(wrap(MamMasterNodeWorkspace(master: master)));
          await pumpAsync(tester);

          expect(find.text('ACTIVE'), findsOneWidget);
          expect(find.text('Master Node Active'), findsOneWidget);
          expect(find.text('Pause'), findsOneWidget);
          expect(find.text(r'$420.50'), findsWidgets);
          expect(find.text(r'$1250.75'), findsWidgets);
          await tester.scrollUntilVisible(
            find.text('18'),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.text('18'), findsOneWidget);

          await tester.scrollUntilVisible(
            find.text('Pause'),
            -300,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.ensureVisible(find.text('Pause'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Pause'));
          await pumpAsync(tester);

          expect(find.text('PAUSED'), findsOneWidget);
          expect(find.text('Master Node Paused'), findsOneWidget);
          expect(find.text('Resume'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('MamInvestorPage', () {
    testWidgets(
      'reads results payload current_balance and renders Trade Pattern Analysis cleanly with 0 closed trades',
      (tester) async {
        tester.view.physicalSize = const Size(420, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        AuthApi.instance.setHttpClientForTesting(
          MockClient((request) async {
            final path = request.url.path;
            if (path.endsWith('/user-investments/')) {
              return http.Response(
                jsonEncode({
                  'results': [
                    {
                      'trading_account_id': '3511',
                      'master_account_id': '8401001',
                      'name': 'Apex Investor',
                      'current_balance': '7450.25',
                      'profit': '450.00',
                      'profit_sharing_percentage': 20,
                      'status': 'copying',
                      'risk_level': 'Medium',
                      'leverage': '1:500',
                    },
                  ],
                }),
                200,
              );
            }
            if (path.contains('open-positions/')) {
              return http.Response(jsonEncode({'positions': []}), 200);
            }
            if (path.contains('trade-pattern-analysis/')) {
              return http.Response(jsonEncode({'patterns': []}), 200);
            }
            return http.Response('{}', 200);
          }),
        );

        await tester.pumpWidget(
          wrap(const MamInvestorPage(initialAccountId: '3511')),
        );
        await pumpAsync(tester);

        expect(find.text(r'$ 7450.25 USD'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Trade Pattern Analysis'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Trade Pattern Analysis'));
        await tester.pumpAndSettle();
        expect(find.text('Trade Pattern Analysis'), findsOneWidget);
        expect(find.text('0 trades'), findsOneWidget);

        await tester.tap(find.text('Trade Pattern Analysis'));
        await pumpAsync(tester);

        expect(
          find.text('No closed-trade analytics available yet.'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('MamInvestorLivePositionsPage', () {
    testWidgets(
      'renders live positions without 0.0 missing-price artifacts and refreshes manually',
      (tester) async {
        tester.view.physicalSize = const Size(420, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        var fetchCount = 0;
        AuthApi.instance.setHttpClientForTesting(
          MockClient((request) async {
            if (request.url.path.contains('get-trading-positions/')) {
              fetchCount++;
              if (fetchCount == 1) {
                return http.Response(
                  jsonEncode({
                    'positions': [
                      {
                        'ticket': 'T-101',
                        'symbol': 'EURUSD',
                        'type': 'BUY',
                        'volume': '0.25',
                        'open_price': null,
                        'current_price': '',
                        'profit': 42.5,
                      },
                    ],
                  }),
                  200,
                );
              }
              return http.Response(
                jsonEncode({
                  'positions': [
                    {
                      'ticket': 'T-102',
                      'symbol': 'XAUUSD',
                      'type': 'SELL',
                      'volume': '0.50',
                      'open_price': '2340.10',
                      'current_price': '2335.50',
                      'profit': 230.0,
                    },
                  ],
                }),
                200,
              );
            }
            return http.Response('{}', 200);
          }),
        );

        await tester.pumpWidget(
          wrap(
            const MamInvestorLivePositionsPage(
              accountId: '3511',
              accountName: 'Apex Investor',
            ),
          ),
        );
        await pumpAsync(tester);

        expect(find.text('EURUSD'), findsOneWidget);
        expect(find.text('0.0'), findsNothing);
        expect(find.text('—'), findsAtLeastNWidgets(2));

        await tester.tap(find.byTooltip('Refresh positions'));
        await pumpAsync(tester);

        expect(fetchCount, greaterThanOrEqualTo(2));
        expect(find.text('XAUUSD'), findsOneWidget);
        expect(find.text('2340.10'), findsOneWidget);
        expect(find.text('2335.50'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(wrap(const SizedBox.shrink()));
      },
    );
  });

  group('MamPage navigation & back stack', () {
    testWidgets(
      'popSubView closes Master and Investor detail sub-views and Explore Available Managers switches to Tab 2',
      (tester) async {
        tester.view.physicalSize = const Size(420, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        var returnInvestments = false;
        AuthApi.instance.setHttpClientForTesting(
          MockClient((request) async {
            final path = request.url.path;
            if (path.endsWith('/user-mam-accounts/')) {
              return http.Response(
                jsonEncode({
                  'results': [
                    {
                      'account_id': '8401001',
                      'account_name': 'Alpha Master Node',
                      'profit_sharing_percentage': 20,
                      'leverage': '1:500',
                      'balance': 10000,
                      'is_trading_enabled': true,
                      'risk_level': 'medium',
                      'payout_frequency': 'weekly',
                    },
                  ],
                }),
                200,
              );
            }
            if (path.endsWith('/user-investments/')) {
              return http.Response(
                jsonEncode({
                  'results': returnInvestments
                      ? [
                          {
                            'trading_account_id': '9042101',
                            'master_account_id': '8401001',
                            'name': 'Alpha Investor Node',
                            'current_balance': 5000,
                            'profit': 150,
                            'profit_sharing_percentage': 20,
                            'status': 'copying',
                          },
                        ]
                      : [],
                }),
                200,
              );
            }
            if (path.endsWith('/available-mam-managers/')) {
              return http.Response(
                jsonEncode({'results': [], 'count': 0}),
                200,
              );
            }
            if (path.endsWith('/mam/profit/summary/')) {
              return http.Response(
                jsonEncode({
                  'pending_amount': 0,
                  'total_settled': 0,
                  'trade_count': 0,
                }),
                200,
              );
            }
            if (path.contains('open-positions/') ||
                path.contains('get-trading-positions/')) {
              return http.Response(jsonEncode({'positions': []}), 200);
            }
            if (path.contains('trade-pattern-analysis/')) {
              return http.Response(jsonEncode({'patterns': []}), 200);
            }
            return http.Response('{}', 200);
          }),
        );

        final mamKey = GlobalKey<MamPageState>();
        await tester.pumpWidget(wrap(MamPage(key: mamKey, initialTab: 0)));
        await pumpAsync(tester);

        expect(mamKey.currentState!.hasActiveSubView, isFalse);

        // Open Master detail sub-view and pop via popSubView().
        final masterDetailsBtn = find.descendant(
          of: find.byType(MamManagerTabView),
          matching: find.text('Account Details'),
        );
        await tester.ensureVisible(masterDetailsBtn.first);
        await tester.tap(masterDetailsBtn.first);
        await pumpAsync(tester);

        expect(mamKey.currentState!.hasActiveSubView, isTrue);
        expect(find.byType(MamMasterNodeWorkspace), findsOneWidget);
        expect(find.text('Master Node Workspace'), findsNothing);
        expect(find.text('MT5 Master #8401001'), findsNothing);

        expect(mamKey.currentState!.popSubView(), isTrue);
        await pumpAsync(tester, ticks: 2);

        expect(mamKey.currentState!.hasActiveSubView, isFalse);
        expect(find.text('MANAGED AUM'), findsOneWidget);

        // Switch to Investor tab with empty investments and tap Explore Available Managers.
        await tester.tap(find.text('Investor'));
        await pumpAsync(tester);

        final exploreBtn = find.descendant(
          of: find.byType(MamInvestorTabView),
          matching: find.text('Explore Available Managers'),
        );
        expect(exploreBtn, findsOneWidget);
        await tester.ensureVisible(exploreBtn);
        await tester.tap(exploreBtn);
        await pumpAsync(tester);

        expect(tester.widget<IndexedStack>(find.byType(IndexedStack)).index, 2);
        expect(find.text('AVAILABLE MANAGERS'), findsOneWidget);
        expect(find.text('No Master Pools Found'), findsOneWidget);

        // Now test Investor detail sub-view + popSubView().
        returnInvestments = true;
        await tester.tap(find.text('Investor'));
        await pumpAsync(tester);
        await tester.tap(
          find.descendant(
            of: find.byType(MamInvestorTabView),
            matching: find.byTooltip('Refresh'),
          ),
        );
        await pumpAsync(tester);

        expect(find.text('Alpha Investor Node'), findsOneWidget);
        final investorDetailsBtn = find.descendant(
          of: find.byType(MamInvestorTabView),
          matching: find.text('Account Details'),
        );
        await tester.ensureVisible(investorDetailsBtn.first);
        await tester.tap(investorDetailsBtn.first);
        await pumpAsync(tester);

        expect(mamKey.currentState!.hasActiveSubView, isTrue);
        expect(find.byType(MamInvestorPage), findsOneWidget);

        expect(mamKey.currentState!.popSubView(), isTrue);
        await pumpAsync(tester, ticks: 2);

        expect(mamKey.currentState!.hasActiveSubView, isFalse);
        expect(find.byType(MamInvestorPage), findsNothing);
        expect(find.text('Investor Accounts'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
