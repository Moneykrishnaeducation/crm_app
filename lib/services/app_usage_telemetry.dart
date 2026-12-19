import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_api.dart';

/// Privacy-minimized usage telemetry for the VTIndex Android application.
///
/// Events are associated with the authenticated CRM user by the API session.
/// The installation identifier is random and app-scoped; no hardware IDs,
/// financial data, passwords, OTPs, or free-form user input are collected.
class AppUsageTelemetry with WidgetsBindingObserver {
  AppUsageTelemetry._();

  static final AppUsageTelemetry instance = AppUsageTelemetry._();

  static const _installationKey = 'vtindex_app_usage_installation_v1';

  final List<Map<String, dynamic>> _queue = <Map<String, dynamic>>[];
  final Random _random = Random.secure();

  String? _installationId;
  String? _appVersion;
  String? _androidVersion;
  String? _deviceModel;
  String? _sessionId;
  String _currentScreen = 'dashboard';

  Timer? _flushTimer;
  Timer? _heartbeatTimer;

  bool _initialized = false;
  bool _enabled = false;
  bool _flushing = false;
  bool _disposed = false;

  String _uuidV4() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20, 32)}';
  }

  Future<void> initialize() async {
    if (_initialized || kIsWeb || !Platform.isAndroid) return;
    _initialized = true;
    try {
      final preferences = await SharedPreferences.getInstance();
      _installationId = preferences.getString(_installationKey);
      if (_installationId == null || _installationId!.isEmpty) {
        _installationId = _uuidV4();
        await preferences.setString(_installationKey, _installationId!);
      }

      final info = await PackageInfo.fromPlatform();
      _appVersion = info.version;
      _androidVersion = Platform.operatingSystemVersion;
      _deviceModel = ''; // Avoid collecting unnecessary device fingerprints.

      WidgetsBinding.instance.addObserver(this);
      _enabled = true;
      _flushTimer = Timer.periodic(
        const Duration(seconds: 20),
        (_) => unawaited(flush()),
      );

      if (AuthApi.instance.hasToken) {
        await startSession();
      }
    } catch (_) {
      // Telemetry is deliberately non-critical to app operation.
    }
  }

  Future<void> startSession() async {
    if (!_enabled || !AuthApi.instance.hasToken || _sessionId != null) return;
    _sessionId = _uuidV4();
    _record('session_start', screen: _currentScreen);
    _record('app_foreground', screen: _currentScreen);
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _record('session_heartbeat', screen: _currentScreen),
    );
    await flush();
  }

  /// Called immediately after a successful interactive or auto login.
  Future<void> onAuthenticated() async {
    if (!_enabled) return;
    await startSession();
    trackScreen(_currentScreen);
    await flush();
  }

  void endSession() {
    if (!_enabled || _sessionId == null) return;
    _record('session_end', screen: _currentScreen);
    _record('app_background', screen: _currentScreen);
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    // Keep the ending session ID on its queued events; a new session may start
    // immediately after resume without changing those queued event records.
    _sessionId = null;
    unawaited(flush());
  }

  void trackScreen(String screen) {
    if (!_enabled || screen.trim().isEmpty) return;
    final normalized = _slug(screen);
    if (normalized == _currentScreen) return;
    _currentScreen = normalized;
    _record('screen_view', screen: normalized);
  }

  void trackFeature(String feature, {String action = 'open'}) {
    if (!_enabled || feature.trim().isEmpty) return;
    _record(
      'feature_open',
      screen: _currentScreen,
      feature: _slug(feature),
      properties: <String, dynamic>{'action': _slug(action)},
    );
  }

  String _slug(String input) {
    final value = input.toLowerCase().trim().replaceAll(
      RegExp(r'[^a-z0-9_.:-]+'),
      '_',
    );
    final compact = value.replaceAll(RegExp(r'_+'), '_');
    return compact.length > 64 ? compact.substring(0, 64) : compact;
  }

  void _record(
    String event, {
    String? screen,
    String? feature,
    Map<String, dynamic>? properties,
  }) {
    if (!_enabled || _sessionId == null || !AuthApi.instance.hasToken) return;
    _queue.add(<String, dynamic>{
      'event': event,
      'session_id': _sessionId,
      'screen': screen ?? _currentScreen,
      'feature': feature ?? '',
      'duration_ms': 0,
      if (properties != null) 'properties': properties,
    });
    if (_queue.length >= 10) unawaited(flush());
  }

  Future<void> flush() async {
    if (!_enabled || _flushing || _queue.isEmpty ||
        !AuthApi.instance.hasToken || _installationId == null) {
      return;
    }
    _flushing = true;
    final batch = _queue.take(30).toList(growable: false);
    _queue.removeRange(0, batch.length);
    try {
      await AuthApi.instance.trackAppUsageEvents(
        installationId: _installationId!,
        sessionId: (batch.first['session_id'] ?? _sessionId ?? _uuidV4()).toString(),
        appVersion: _appVersion ?? '',
        androidVersion: _androidVersion ?? '',
        deviceModel: _deviceModel ?? '',
        events: batch,
      );
    } catch (_) {
      // Requeue failed events without blocking UI. Keep the queue bounded.
      _queue.insertAll(0, batch);
      if (_queue.length > 300) {
        _queue.removeRange(300, _queue.length);
      }
    } finally {
      _flushing = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_enabled) return;
    if (state == AppLifecycleState.resumed) {
      unawaited(startSession());
      _record('app_foreground', screen: _currentScreen);
      unawaited(flush());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _record('app_background', screen: _currentScreen);
      unawaited(flush());
      endSession();
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    endSession();
    await flush();
    WidgetsBinding.instance.removeObserver(this);
    _flushTimer?.cancel();
    _heartbeatTimer?.cancel();
    _disposed = true;
    _initialized = false;
    _enabled = false;
  }
}
