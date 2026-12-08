import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

class AppAttestationHeaders {
  AppAttestationHeaders._();

  static const String appId = String.fromEnvironment(
    'VT_APP_ID',
    defaultValue: 'com.vtindex.crm',
  );

  static const String _signingSecret = String.fromEnvironment(
    'VT_APP_SIGNING_SECRET',
    defaultValue: 'vti-flutter-app-gate-2026-hmac-v1',
  );

  static Map<String, String> build({
    required String method,
    required String path,
  }) {
    final timestamp = (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000)
        .toString();
    final normalizedMethod = method.toUpperCase();
    final payload = utf8.encode('$appId:$timestamp:$normalizedMethod:$path');
    final key = Uint8List.fromList(utf8.encode(_signingSecret));

    final hmac = HMac(SHA256Digest(), 64)..init(KeyParameter(key));
    final digest = hmac.process(Uint8List.fromList(payload));
    final signature = digest
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();

    return <String, String>{
      'X-VT-App-Id': appId,
      'X-VT-App-Timestamp': timestamp,
      'X-VT-App-Signature': signature,
    };
  }
}
