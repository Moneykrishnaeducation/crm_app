import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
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

  static String? _resolvedUserAgent;
  static bool _resolvingUserAgent = false;

  static String get userAgent {
    if (_resolvedUserAgent != null) return _resolvedUserAgent!;
    _triggerUserAgentResolve();
    return _buildFallbackUserAgent();
  }

  static void _triggerUserAgentResolve() {
    if (_resolvingUserAgent || kIsWeb) return;
    _resolvingUserAgent = true;
    PackageInfo.fromPlatform().then((info) {
      final ver = info.version.trim().isNotEmpty ? info.version.trim() : '1.0.0';
      final build = info.buildNumber.trim().isNotEmpty ? '+${info.buildNumber.trim()}' : '';
      _resolvedUserAgent = _formatUserAgent('$ver$build');
    }).catchError((_) {
      _resolvedUserAgent ??= _buildFallbackUserAgent();
    });
  }

  static String _buildFallbackUserAgent() => _formatUserAgent('1.0.0');

  static String _formatUserAgent(String appVersion) {
    if (kIsWeb) return 'VTIndex-Mobile/$appVersion (Web; $appId)';
    final osRaw = Platform.operatingSystem.toLowerCase();
    final osLabel = switch (osRaw) {
      'android' => 'Android',
      'ios' => 'iOS',
      'windows' => 'Windows',
      'macos' => 'macOS',
      'linux' => 'Linux',
      _ => Platform.operatingSystem,
    };
    final osVer = Platform.operatingSystemVersion
        .replaceAll(RegExp(r'[\r\n\t()]+'), ' ')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    final osPart = osVer.isNotEmpty ? '$osLabel $osVer' : osLabel;
    final dartVer = Platform.version.split(' ').first.trim();
    return 'VTIndex-Mobile/$appVersion ($osPart; $appId; Dart/$dartVer)';
  }

  static final Random _secureRandom = Random.secure();

  static String _generateNonce() {
    final bytes = List<int>.generate(16, (_) => _secureRandom.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static Map<String, String> build({
    required String method,
    required String path,
  }) {
    final timestamp = (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000)
        .toString();
    final nonce = _generateNonce();
    final normalizedMethod = method.toUpperCase();
    final payload = utf8.encode(
      '$appId:$timestamp:$nonce:$normalizedMethod:$path',
    );
    final key = Uint8List.fromList(utf8.encode(_signingSecret));

    final hmac = HMac(SHA256Digest(), 64)..init(KeyParameter(key));
    final digest = hmac.process(Uint8List.fromList(payload));
    final signature = digest
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();

    return <String, String>{
      'X-VT-App-Id': appId,
      'X-VT-App-Timestamp': timestamp,
      'X-VT-App-Nonce': nonce,
      'X-VT-App-Signature': signature,
    };
  }
}
