import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crm_app/app_notifications.dart';
import 'package:crm_app/services/auth_api.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await AuthApi.instance.resetForTesting();
    AppNotificationCenter.instance.resetToDefault();
  });

  tearDown(() async {
    AppNotificationCenter.instance.resetToDefault();
    await AuthApi.instance.resetForTesting();
  });

  group('Adaptive Live Update Polling', () {
    test('account with 0 open positions uses longPollInterval (60s)', () {
      final center = AppNotificationCenter.instance;

      expect(AppNotificationCenter.fastPollInterval, const Duration(seconds: 15));
      expect(AppNotificationCenter.longPollInterval, const Duration(seconds: 60));

      // Account with 0 positions (or unknown) defaults to 60s long poll
      final interval = center.getPollIntervalForAccount('acc_idle_1');
      expect(interval, const Duration(seconds: 60));
      expect(center.getOpenPositionCountForAccount('acc_idle_1'), 0);
    });

    test('account with active open positions (>0) adapts to fastPollInterval (15s)', () {
      final center = AppNotificationCenter.instance;

      // When account has 1 or more open positions, polling switches to 15s
      center.setAccountPositionCountForTesting('acc_active_1', 3);

      expect(center.getOpenPositionCountForAccount('acc_active_1'), 3);
      expect(
        center.getPollIntervalForAccount('acc_active_1'),
        const Duration(seconds: 15),
      );
    });

    test('multi-account setup: account with trades polls at 15s while idle account long-polls at 60s', () {
      final center = AppNotificationCenter.instance;

      // Account A has 2 active open positions
      center.setAccountPositionCountForTesting('acc_A', 2);
      // Account B has 0 open positions (no trade)
      center.setAccountPositionCountForTesting('acc_B', 0);

      // Account A is polled at 15s fast interval
      expect(center.getPollIntervalForAccount('acc_A'), const Duration(seconds: 15));
      expect(center.getOpenPositionCountForAccount('acc_A'), 2);

      // Account B is polled at 60s long interval
      expect(center.getPollIntervalForAccount('acc_B'), const Duration(seconds: 60));
      expect(center.getOpenPositionCountForAccount('acc_B'), 0);
    });

    test('dynamic adaptation: transitions between 15s and 60s when trades open or close', () {
      final center = AppNotificationCenter.instance;

      // Start with Account B idle (0 trades -> 60s)
      center.setAccountPositionCountForTesting('acc_B', 0);
      expect(center.getPollIntervalForAccount('acc_B'), const Duration(seconds: 60));

      // User opens a new trade on Account B (1 trade -> switches to 15s)
      center.setAccountPositionCountForTesting('acc_B', 1);
      expect(center.getPollIntervalForAccount('acc_B'), const Duration(seconds: 15));

      // User closes all trades on Account B (0 trades -> switches back to 60s)
      center.setAccountPositionCountForTesting('acc_B', 0);
      expect(center.getPollIntervalForAccount('acc_B'), const Duration(seconds: 60));
    });

    test('resetToDefault resets adaptive polling state', () {
      final center = AppNotificationCenter.instance;
      center.setAccountPositionCountForTesting('acc_test', 5);
      expect(center.getOpenPositionCountForAccount('acc_test'), 5);
      expect(center.getPollIntervalForAccount('acc_test'), const Duration(seconds: 15));

      center.resetToDefault();

      // After reset, account count is cleared and reverts to 60s long poll default
      expect(center.getOpenPositionCountForAccount('acc_test'), 0);
      expect(center.getPollIntervalForAccount('acc_test'), const Duration(seconds: 60));
    });

    test('0 open positions does not create a Live Update notification during long polling', () async {
      AuthApi.instance.setSessionForTesting(accessToken: 'test-token');
      AuthApi.instance.setHttpClientForTesting(
        MockClient((request) async {
          if (request.url.path.endsWith('/user-trading-accounts/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'accounts': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'account_id': '1001',
                    'account_name': 'Standard Live',
                    'account_type': 'Standard',
                    'is_demo': false,
                  },
                ],
              }),
              200,
              headers: <String, String>{'content-type': 'application/json'},
            );
          }
          if (request.url.path.contains('/open-positions/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{'positions': const []}),
              200,
              headers: <String, String>{'content-type': 'application/json'},
            );
          }
          return http.Response('{}', 200);
        }),
      );

      final center = AppNotificationCenter.instance;
      final started = await center.startPortfolioMonitoring();
      expect(started, isTrue);
      expect(center.getOpenPositionCountForAccount('1001'), 0);
      expect(center.getPollIntervalForAccount('1001'), const Duration(seconds: 60));
      expect(center.hasActiveLiveUpdateNotification, isFalse);

      await center.stopPortfolioMonitoring();
    });

    test('Live Update notification activates when positions exist and clears when 0 positions remain', () async {
      var hasTrade = true;
      AuthApi.instance.setSessionForTesting(accessToken: 'test-token');
      AuthApi.instance.setHttpClientForTesting(
        MockClient((request) async {
          if (request.url.path.endsWith('/user-trading-accounts/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'accounts': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'account_id': '1001',
                    'account_name': 'Standard Live',
                    'account_type': 'Standard',
                    'is_demo': false,
                  },
                ],
              }),
              200,
              headers: <String, String>{'content-type': 'application/json'},
            );
          }
          if (request.url.path.contains('/open-positions/')) {
            return http.Response(
              jsonEncode(<String, dynamic>{
                'positions': hasTrade
                    ? <Map<String, dynamic>>[
                        <String, dynamic>{
                          'ticket': '9001',
                          'symbol': 'XAUUSD',
                          'type': 'BUY',
                          'volume': 0.1,
                          'profit': 25.5,
                        },
                      ]
                    : const [],
              }),
              200,
              headers: <String, String>{'content-type': 'application/json'},
            );
          }
          return http.Response('{}', 200);
        }),
      );

      final center = AppNotificationCenter.instance;
      await center.startPortfolioMonitoring();
      expect(center.getOpenPositionCountForAccount('1001'), 1);
      expect(center.getPollIntervalForAccount('1001'), const Duration(seconds: 15));
      expect(center.hasActiveLiveUpdateNotification, isTrue);

      // Simulate closing the trade and restarting/resuming monitoring
      hasTrade = false;
      await center.resumePositionMonitoring();
      expect(center.getOpenPositionCountForAccount('1001'), 0);
      expect(center.getPollIntervalForAccount('1001'), const Duration(seconds: 60));
      expect(center.hasActiveLiveUpdateNotification, isFalse);

      await center.stopPortfolioMonitoring();
    });
  });
}
