import 'package:crm_app/services/auth_api.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await AuthApi.instance.resetForTesting();
    AuthApi.instance.setSessionForTesting(
      accessToken: 'test-token',
      cookies: <String, String>{'client_access_token': 'test-token'},
    );
  });

  tearDown(() async {
    await AuthApi.instance.resetForTesting();
  });

  test('loads MT5 schedules from the source calendar endpoint', () async {
    final paths = <String>[];
    AuthApi.instance.setHttpClientForTesting(
      MockClient((request) async {
        paths.add(request.url.path);
        return http.Response(
          '[{"symbol":"EURUSD","category":"forex","sessions":[]}]',
          200,
        );
      }),
    );

    final schedules = await AuthApi.instance.getSymbolMarketSessions();

    expect(paths, hasLength(1));
    expect(paths.single, endsWith('/client/api/symbol-timing/'));
    expect(schedules, hasLength(1));
    expect(schedules.single['symbol'], 'EURUSD');
  });

  test('rejects a response that does not contain a schedule list', () async {
    AuthApi.instance.setHttpClientForTesting(
      MockClient((_) async => http.Response('{"results":[]}', 200)),
    );

    await expectLater(
      AuthApi.instance.getSymbolMarketSessions(),
      throwsA(isA<AuthApiException>()),
    );
  });
}
