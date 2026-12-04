import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:crm_app/app_notifications.dart';
import 'package:crm_app/services/auth_api.dart';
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

  group('WebSocket Live Update monitor', () {
    test('adaptive intervals remain 15s active and 60s idle', () {
      final center = AppNotificationCenter.instance;
      expect(center.getPollIntervalForAccount('idle'), const Duration(seconds: 60));
      center.setAccountPositionCountForTesting('active', 2);
      expect(center.getPollIntervalForAccount('active'), const Duration(seconds: 15));
      center.setAccountPositionCountForTesting('active', 0);
      expect(center.getPollIntervalForAccount('active'), const Duration(seconds: 60));
    });

    test('monitor state resets cleanly', () {
      final center = AppNotificationCenter.instance;
      center.setAccountPositionCountForTesting('account', 4);
      expect(center.getOpenPositionCountForAccount('account'), 4);
      center.resetToDefault();
      expect(center.getOpenPositionCountForAccount('account'), 0);
      expect(center.getPollIntervalForAccount('account'), const Duration(seconds: 60));
    });

    test('empty server snapshot does not activate a Live Update', () async {
      final center = AppNotificationCenter.instance;
      center.setPortfolioAccountsForTesting(<Map<String, dynamic>>[
        <String, dynamic>{'accountId': '1001', 'isDemo': false},
      ]);
      center.handleMonitorFrameForTesting(<String, dynamic>{
        'type': 'open_positions_update',
        'positions': const <Map<String, dynamic>>[],
      });
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(center.getOpenPositionCountForAccount('1001'), 0);
      expect(center.hasActiveLiveUpdateNotification, isFalse);
    });

    test('server position snapshot updates count and activates Live Update', () async {
      final center = AppNotificationCenter.instance;
      center.setPortfolioAccountsForTesting(<Map<String, dynamic>>[
        <String, dynamic>{'accountId': '1001', 'accountName': 'Live', 'isDemo': false},
      ]);
      center.handleMonitorFrameForTesting(<String, dynamic>{
        'type': 'open_positions_update',
        'positions': <Map<String, dynamic>>[
          <String, dynamic>{
            '_accountId': '1001',
            '_accountName': 'Live',
            '_isDemo': false,
            'ticket': '9001',
            'symbol': 'XAUUSD',
            'type': 'BUY',
            'volume': 0.1,
            'profit': 25.5,
          },
        ],
      });
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(center.getOpenPositionCountForAccount('1001'), 1);
      expect(center.getPollIntervalForAccount('1001'), const Duration(seconds: 15));
      expect(center.hasActiveLiveUpdateNotification, isTrue);

      center.handleMonitorFrameForTesting(<String, dynamic>{
        'type': 'open_positions_update',
        'positions': const <Map<String, dynamic>>[],
      });
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(center.getOpenPositionCountForAccount('1001'), 0);
      expect(center.hasActiveLiveUpdateNotification, isFalse);
    });
  });
}
