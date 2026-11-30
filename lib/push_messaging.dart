import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'app_notifications.dart';
import 'services/auth_api.dart';

/// Firebase configuration is supplied locally through google-services.json.
class PushMessagingService {
  PushMessagingService._();
  static final PushMessagingService instance = PushMessagingService._();

  bool _initialized = false;
  bool _acceptingEvents = true;
  final Set<Future<void>> _tokenRegistrationTasks = <Future<void>>{};
  final ValueNotifier<String?> pendingActionUrl = ValueNotifier<String?>(null);
  StreamSubscription<String>? _tokenSubscription;
  StreamSubscription<RemoteMessage>? _foregroundSubscription;
  StreamSubscription<RemoteMessage>? _openedSubscription;

  Future<void> initializeAndRegister() async {
    if (kIsWeb || !AuthApi.instance.hasToken) return;
    try {
      if (Firebase.apps.isEmpty) {
        // Android's google-services.json supplies the native default app.
        await Firebase.initializeApp();
      }
      if (!_initialized) {
        await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );
        _foregroundSubscription = FirebaseMessaging.onMessage.listen(_showForegroundPush);
        _openedSubscription = FirebaseMessaging.onMessageOpenedApp.listen(_handlePushOpen);
        _acceptingEvents = true;
        _tokenSubscription = FirebaseMessaging.instance.onRegistered.listen(
          (token) {
            if (token.isNotEmpty) _scheduleTokenRegistration(token);
          },
        );
        _initialized = true;
      }
      try {
        await FirebaseMessaging.instance.register();
      } catch (_) {}
      final initialMessage = await FirebaseMessaging.instance.getInitialMessage();
      if (initialMessage != null) _handlePushOpen(initialMessage);
    } catch (error) {
      debugPrint('PushMessagingService: Firebase is not ready: $error');
    }
  }

  void _scheduleTokenRegistration(String token) {
    if (!_acceptingEvents || !AuthApi.instance.hasToken) return;
    late final Future<void> task;
    task = _registerToken(token).whenComplete(() {
      _tokenRegistrationTasks.remove(task);
    });
    _tokenRegistrationTasks.add(task);
    unawaited(task);
  }

  Future<void> _registerToken(String token) async {
    if (!_acceptingEvents || !AuthApi.instance.hasToken) return;
    final platform = defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
    try {
      await AuthApi.instance.registerPushDeviceToken(token: token, platform: platform);
    } catch (error) {
      debugPrint('PushMessagingService: token registration failed: $error');
    }
  }

  Future<void> _showForegroundPush(RemoteMessage message) async {
    if (!_acceptingEvents || !AuthApi.instance.hasToken) return;
    final title = message.notification?.title ?? message.data['title']?.toString();
    final body = message.notification?.body ?? message.data['body']?.toString();
    if (title == null || title.isEmpty) return;
    await AppNotificationCenter.instance.sendNotification(
      title: title,
      body: body ?? '',
      category: _category(message.data['notification_type']?.toString()),
      sendToMobilePanel: true,
      updateLivePill: false,
    );
    unawaited(AppNotificationCenter.instance.refreshFromBackend());
  }

  void _handlePushOpen(RemoteMessage message) {
    if (!_acceptingEvents || !AuthApi.instance.hasToken) return;
    unawaited(AppNotificationCenter.instance.refreshFromBackend());
    final action = message.data['action_url']?.toString();
    if (action != null && action.isNotEmpty) pendingActionUrl.value = action;
  }

  String _category(String? type) {
    switch ((type ?? '').toUpperCase()) {
      case 'BANK':
      case 'CRYPTO':
        return 'Funds';
      case 'ACCOUNT':
        return 'Trading';
      case 'PROFILE':
      case 'DOCUMENT':
      case 'IB':
        return 'Security';
      default:
        return 'General';
    }
  }

  Future<void> dispose() async {
    // Stop accepting callbacks before cancelling streams. Drain any token
    // registration already started so logout cannot race a late registration.
    _acceptingEvents = false;
    await _tokenSubscription?.cancel();
    await _foregroundSubscription?.cancel();
    await _openedSubscription?.cancel();
    _tokenSubscription = null;
    _foregroundSubscription = null;
    _openedSubscription = null;
    if (_tokenRegistrationTasks.isNotEmpty) {
      await Future.wait(_tokenRegistrationTasks.toList());
    }
    pendingActionUrl.value = null;
    _initialized = false;
  }
}
