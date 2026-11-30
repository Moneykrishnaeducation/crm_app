import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:crm_app/services/auth_api.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await AuthApi.instance.resetForTesting();
  });

  tearDown(() async {
    await AuthApi.instance.resetForTesting();
  });

  group('AuthApi Quick Actions Integration Tests', () {
    test('AuthApi exposes all required Quick Action API methods', () {
      final api = AuthApi.instance;
      expect(api.getTradingGroups, isA<Function>());
      expect(api.createTradingAccount, isA<Function>());
      expect(api.createDemoAccount, isA<Function>());
      expect(api.getNonDemoAccounts, isA<Function>());
      expect(api.createInternalTransfer, isA<Function>());
      expect(api.getUsdInrRate, isA<Function>());
      expect(api.getWithdrawalInfo, isA<Function>());
      expect(api.requestWithdrawal, isA<Function>());
      expect(api.initiateCheesePay, isA<Function>());
      expect(api.initiateUsdtDeposit, isA<Function>());
      expect(api.submitManualDeposit, isA<Function>());
      expect(api.getBankDetails, isA<Function>());
      expect(api.getCryptoDetails, isA<Function>());
    });

    test('getUsdInrRate does not invent a rate when the server is unavailable', () async {
      final requestedPaths = <String>[];
      AuthApi.instance.setHttpClientForTesting(
        MockClient((request) async {
          requestedPaths.add(request.url.path);
          return http.Response('{"error":"Rate service unavailable"}', 503);
        }),
      );

      final rate = await AuthApi.instance.getUsdInrRate();

      expect(rate, isNull);
      expect(requestedPaths, hasLength(1));
      expect(requestedPaths.single, endsWith('/get-usd-inr-rate/'));
    }, timeout: const Timeout(Duration(seconds: 15)));

    test('AuthApiException correctly captures endpoint errors', () {
      const ex = AuthApiException('Transfer failed', statusCode: 400, data: {'error': 'Insufficient funds'});
      expect(ex.message, 'Transfer failed');
      expect(ex.statusCode, 400);
      expect(ex.data?['error'], 'Insufficient funds');
      expect(ex.toString(), 'Transfer failed');
    });
  });
}
