import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import 'app_haptics.dart';
import 'services/auth_api.dart';
import 'services/flutter_app_websocket_service.dart';

export 'app_haptics.dart';
export 'widgets/app_copy_button.dart';
export 'widgets/app_skeletonizer.dart';
export 'widgets/shake_feedback.dart';

final GlobalKey<ScaffoldMessengerState> appScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

enum AppFeedbackType { info, success, error, warning }

OverlayEntry? _appMessageEntry;
Timer? _appMessageTimer;

/// Shows a top-centered app toast with tactile and visual confirmation.
void showAppMessage(
  String message, {
  AppFeedbackType type = AppFeedbackType.info,
}) {
  switch (type) {
    case AppFeedbackType.error:
      unawaited(AppHaptics.heavyImpact());
      break;
    case AppFeedbackType.success:
      unawaited(AppHaptics.lightImpact());
      break;
    case AppFeedbackType.warning:
      unawaited(AppHaptics.mediumImpact());
      break;
    case AppFeedbackType.info:
      unawaited(AppHaptics.selectionClick());
      break;
  }

  final overlay = appNavigatorKey.currentState?.overlay;
  if (overlay == null) return;

  _dismissAppMessage();
  final (icon, iconColor) = switch (type) {
    AppFeedbackType.success => (
      LucideIcons.circleCheck,
      const Color(0xFF2B292E),
    ),
    AppFeedbackType.error => (
      LucideIcons.circleAlert,
      const Color(0xFFF87171),
    ),
    AppFeedbackType.warning => (
      LucideIcons.triangleAlert,
      const Color(0xFFFBBF24),
    ),
    AppFeedbackType.info => (
      LucideIcons.info,
      const Color(0xFF60A5FA),
    ),
  };
  final screenWidth =
      MediaQuery.maybeOf(overlay.context)?.size.width ?? 360;
  final toastWidth = (screenWidth - 32).clamp(0.0, 320.0).toDouble();

  final entry = OverlayEntry(
    builder: (context) => Positioned(
      top: MediaQuery.of(context).padding.top + 8,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: 1),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            builder: (context, progress, child) => Opacity(
              opacity: progress,
              child: Transform.translate(
                offset: Offset(0, -8 * (1 - progress)),
                child: child,
              ),
            ),
            child: Semantics(
              liveRegion: true,
              child: SizedBox(
                width: toastWidth,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xF02B292E),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.1),
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x40000000),
                        blurRadius: 18,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 13,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 24,
                          height: 24,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            icon,
                            color: iconColor,
                            size: type == AppFeedbackType.success ? 16 : 14,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            message,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  decoration: TextDecoration.none,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  _appMessageEntry = entry;
  overlay.insert(entry);
  _appMessageTimer = Timer(
    Duration(
      seconds: type == AppFeedbackType.error
          ? 4
          : type == AppFeedbackType.success
          ? 2
          : 3,
    ),
    _dismissAppMessage,
  );
}

void _dismissAppMessage() {
  _appMessageTimer?.cancel();
  _appMessageTimer = null;
  _appMessageEntry?.remove();
  _appMessageEntry?.dispose();
  _appMessageEntry = null;
}

class AppNotificationItem {
  AppNotificationItem({
    required this.id,
    required this.title,
    required this.body,
    required this.timestamp,
    required this.category,
    required this.icon,
    this.isUnread = true,
    this.isGold = false,
    this.actionUrl,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  final String id;
  final String title;
  final String body;
  final String timestamp;
  final String category;
  final IconData icon;
  bool isUnread;
  final bool isGold;
  final String? actionUrl;
  final DateTime createdAt;
}

class AppNotificationCenter {
  AppNotificationCenter._();
  static final AppNotificationCenter instance = AppNotificationCenter._();

  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  bool _isPluginInitialized = false;
  bool isLoading = false;
  String? lastLoadError;
  final ValueNotifier<String?> trackedPositionNotifier = ValueNotifier<String?>(null);
  String? _trackedAccountId;
  int _nextNotificationId = 1000;
  Timer? _portfolioMonitorTimer;
  Future<bool>? _portfolioStartFuture;
  bool _portfolioNativeServiceActive = false;
  bool _portfolioMonitorEnabled = false;
  int _portfolioMonitorRevision = 0;
  List<Map<String, dynamic>> _portfolioAccounts = <Map<String, dynamic>>[];
  Map<String, String>? _portfolioMonitorConfig;
  StreamSubscription<Map<String, dynamic>>? _flutterWsMessagesSubscription;
  bool _flutterWsConnectionListenerAttached = false;
  bool _monitorSubscriptionSent = false;
  bool _positionMonitoringPaused = false;
  final ValueNotifier<List<Map<String, dynamic>>> portfolioPositionsNotifier =
      ValueNotifier<List<Map<String, dynamic>>>(<Map<String, dynamic>>[]);
  bool hasPortfolioSnapshot = false;

  bool monitorsAccount(String accountId) => _portfolioAccounts.any(
    (account) => (account['accountId'] ?? '').toString() == accountId,
  );
  int _monitorFrameVersion = 0;
  int get monitorFrameVersion => _monitorFrameVersion;
  final Map<String, ({double sl, double tp})> _knownPositionProtections =
      <String, ({double sl, double tp})>{};
  final Map<String, ({double? sl, double? tp})> _wsObservedProtections =
      <String, ({double? sl, double? tp})>{};
  final Map<
    String,
    ({double sl, double tp, double? prevSl, double? prevTp, DateTime updatedAt})
  >
  _confirmedProtectionEdits =
      <
        String,
        ({
          double sl,
          double tp,
          double? prevSl,
          double? prevTp,
          DateTime updatedAt,
        })
      >{};
  static const Duration _protectionSyncGraceWindow = Duration(seconds: 20);
  static const Set<String> _canonicalSlKeys = <String>{
    'sl',
    'stoploss',
    'pricesl',
    'slprice',
    'stoplossprice',
    'sllevel',
  };
  static const Set<String> _canonicalTpKeys = <String>{
    'tp',
    'takeprofit',
    'pricetp',
    'tpprice',
    'takeprofitprice',
    'tplevel',
  };

  /// Account IDs represented by the active portfolio snapshot source.
  /// Empty-position accounts are included because this comes from the monitor
  /// subscription, not from the position rows themselves.
  Set<String> get monitoredPortfolioAccountIds => _portfolioAccounts
      .map((account) => (account['accountId'] ?? '').toString())
      .where((accountId) => accountId.isNotEmpty)
      .toSet();

  /// Adaptive polling intervals:
  /// - 15s fast poll for accounts with active open positions
  /// - 60s long poll for idle accounts (0 open positions)
  static const Duration fastPollInterval = Duration(seconds: 15);
  static const Duration longPollInterval = Duration(seconds: 60);

  final Map<String, DateTime> _accountLastPolledTimes = <String, DateTime>{};
  final Map<String, int> _accountOpenPositionCounts = <String, int>{};
  final Map<String, List<Map<String, dynamic>>> _accountCachedPositions =
      <String, List<Map<String, dynamic>>>{};
  bool _hasActiveLiveUpdateNotification = false;

  /// Whether a Live Update notification is currently active (true only when >=1 open position exists).
  bool get hasActiveLiveUpdateNotification => _hasActiveLiveUpdateNotification;

  /// Returns the adaptive poll interval for an account based on whether it has open positions.
  Duration getPollIntervalForAccount(String accountId) {
    final count = _accountOpenPositionCounts[accountId] ?? 0;
    return count > 0 ? fastPollInterval : longPollInterval;
  }

  /// Returns the known open position count for an account.
  int getOpenPositionCountForAccount(String accountId) {
    return _accountOpenPositionCounts[accountId] ?? 0;
  }

  /// Injects open position count for testing adaptive polling behavior.
  void setAccountPositionCountForTesting(String accountId, int count) {
    _accountOpenPositionCounts[accountId] = count;
    _accountLastPolledTimes[accountId] = DateTime.now();
  }

  final ValueNotifier<List<AppNotificationItem>> notificationsNotifier =
      ValueNotifier<List<AppNotificationItem>>([]);

  final ValueNotifier<int> unreadCountNotifier = ValueNotifier<int>(0);

  List<AppNotificationItem> get notifications => notificationsNotifier.value;
  int get unreadCount => unreadCountNotifier.value;

  /// Initialize local notification plugin and register Android notification channels
  Future<void> initialize() async {
    if (kIsWeb) return;

    try {
      try {
        FlutterLocalNotificationsPlatform.instance;
      } catch (_) {
        return;
      }

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      const initSettings = InitializationSettings(
        android: androidInit,
        iOS: darwinInit,
        macOS: darwinInit,
      );

      await _localNotifications.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: (response) {
          // Handle notification click if needed
        },
      );

      final androidPlugin = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (androidPlugin != null) {
        // 1. Standard notifications channel (deposits, executions, security alerts)
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            'vt_index_alerts_v2',
            'VT Index Alerts',
            description:
                'High-priority trading, funding, and security alerts for VT Index CRM',
            importance: Importance.high,
            enableVibration: true,
          ),
        );

        // 2. Native OS Live Updates channel (promoted to status bar pill / Moto Live Updates / lockscreen)
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            'vt_live_updates_channel',
            'VT Index Live Updates',
            description: 'Real-time ongoing live status updates for open trades and orders',
            importance: Importance.max,
            enableVibration: false,
            enableLights: true,
          ),
        );

        await androidPlugin.requestNotificationsPermission();
      }

      _isPluginInitialized = true;
      await _restoreNativePositionState();

      // A tracked trade is now owned by the Android foreground service.
      // Do not clear notification 7777 during Flutter process startup: the
      // service may still be running after the activity process is recreated.
    } catch (e) {
      debugPrint(
        'AppNotificationCenter: platform notification init warning: $e',
      );
    }
  }

  String _categoryForType(String type) {
    switch (type.toUpperCase()) {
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

  IconData _iconForNotification(String type, String title) {
    final text = title.toLowerCase();
    if (text.contains('withdraw')) return LucideIcons.arrowUpRight;
    if (text.contains('deposit')) return LucideIcons.wallet;
    if (text.contains('transfer')) return LucideIcons.arrowLeftRight;
    if (text.contains('document') || type == 'DOCUMENT' || type == 'IB' || type == 'PROFILE') {
      return LucideIcons.shieldCheck;
    }
    if (type == 'ACCOUNT') return LucideIcons.trendingUp;
    if (type == 'CRYPTO' || type == 'BANK') return LucideIcons.wallet;
    return LucideIcons.bell;
  }

  String _relativeTimestamp(DateTime createdAt) {
    final difference = DateTime.now().difference(createdAt);
    if (difference.inSeconds < 60) return 'Just now';
    if (difference.inMinutes < 60) return '${difference.inMinutes} min ago';
    if (difference.inHours < 24) return '${difference.inHours} hr ago';
    if (difference.inDays == 1) return 'Yesterday';
    if (difference.inDays < 7) return '${difference.inDays} days ago';
    return '${createdAt.day.toString().padLeft(2, '0')}/${createdAt.month.toString().padLeft(2, '0')}/${createdAt.year}';
  }

  AppNotificationItem _fromApi(Map<String, dynamic> data) {
    final type = (data['notification_type'] ?? 'GENERAL').toString().toUpperCase();
    final title = (data['title'] ?? 'Notification').toString();
    final body = (data['message'] ?? '').toString();
    final createdAt = DateTime.tryParse((data['created_at'] ?? '').toString())?.toLocal() ?? DateTime.now();
    final status = (data['status'] ?? '').toString().toLowerCase();
    return AppNotificationItem(
      id: (data['id'] ?? '').toString(),
      title: title,
      body: body,
      timestamp: _relativeTimestamp(createdAt),
      category: _categoryForType(type),
      icon: _iconForNotification(type, title),
      isUnread: data['is_read'] != true,
      isGold: status == 'approved' || status == 'completed',
      actionUrl: data['action_url']?.toString(),
      createdAt: createdAt,
    );
  }

  Future<void> refreshFromBackend({int limit = 50}) async {
    if (isLoading) return;
    isLoading = true;
    lastLoadError = null;
    try {
      if (!AuthApi.instance.hasToken) return;
      final response = await AuthApi.instance.getNotifications(limit: limit);
      dynamic payload = response;
      for (var depth = 0; depth < 4 && payload is Map; depth++) {
        final map = payload.cast<String, dynamic>();
        final items = map['notifications'] ?? map['results'];
        if (items is List) {
          final parsed = items
              .whereType<Map>()
              .map((item) => _fromApi(item.cast<String, dynamic>()))
              .where((item) => item.id.isNotEmpty)
              .toList(growable: false);
          notificationsNotifier.value = parsed;
          final count = map['unread_count'];
          unreadCountNotifier.value = count is num
              ? count.toInt()
              : parsed.where((item) => item.isUnread).length;
          return;
        }
        payload = map['data'] ?? map['result'] ?? map['payload'];
      }
      throw const FormatException('Unexpected notifications response.');
    } catch (error) {
      lastLoadError = error.toString();
      debugPrint('AppNotificationCenter: backend refresh failed: $error');
    } finally {
      isLoading = false;
    }
  }

  String? get trackedAccountId => _trackedAccountId;
  String? get trackedPositionId => trackedPositionNotifier.value;

  double _number(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value.replaceAll(',', '').trim()) ?? 0;
    return 0;
  }

  /// Starts portfolio-wide monitoring automatically; the legacy position entry
  /// point delegates here so older callers cannot accidentally track one ticket.
  Future<bool> startPositionMonitoring({
    required String accountId,
    required String positionId,
    required String symbol,
    required bool isBuy,
    required double lots,
    required String openTime,
  }) => startPortfolioMonitoring();

  Future<bool> startPortfolioMonitoring() {
    final activeStart = _portfolioStartFuture;
    if (activeStart != null) return activeStart;

    // Multiple app/page lifecycle entry points can request monitoring.
    // Keep an already-active monitor idempotent instead of resetting its
    // subscription flag and sending duplicate monitor_subscribe frames.
    if (_portfolioMonitorEnabled && _portfolioAccounts.isNotEmpty) {
      final socket = FlutterAppWebSocketService.instance;
      if (socket.isConnected) {
        _sendPortfolioMonitorSubscription();
      } else {
        _ensureFlutterMonitorSocket();
      }
      return Future<bool>.value(true);
    }

    final future = _startPortfolioMonitoring();
    _portfolioStartFuture = future;
    return future.whenComplete(() {
      if (identical(_portfolioStartFuture, future)) {
        _portfolioStartFuture = null;
      }
    });
  }

  Future<bool> _startPortfolioMonitoring() async {
    if (!AuthApi.instance.hasToken) await AuthApi.instance.restoreSession();
    if (!AuthApi.instance.hasToken) return false;
    final revision = ++_portfolioMonitorRevision;
    final startupWatch = Stopwatch()..start();

    // Begin the WebSocket handshake while account-monitor configuration is
    // being loaded. The subscription is sent once the account IDs are ready.
    _ensureFlutterMonitorSocket();
    debugPrint('[PortfolioMonitor] Socket/config startup started.');

    try {
      final config = await AuthApi.instance.getNativePortfolioMonitorConfig();
      debugPrint(
        '[PortfolioMonitor] Monitor config loaded in ${startupWatch.elapsedMilliseconds}ms.',
      );
      if (revision != _portfolioMonitorRevision) return false;
      if (config == null) {
        await stopPortfolioMonitoring();
        return false;
      }
      final decoded = jsonDecode(config['accountsJson'] ?? '[]');
      _portfolioAccounts = decoded is List
          ? decoded.whereType<Map>().map((row) => row.cast<String, dynamic>()).toList()
          : <Map<String, dynamic>>[];
      if (_portfolioAccounts.isEmpty) {
        await stopPortfolioMonitoring();
        return false;
      }
      _portfolioMonitorConfig = Map<String, String>.from(config);
      _portfolioMonitorEnabled = true;
      _monitorSubscriptionSent = false;
      // If the socket connected during config loading, subscribe immediately.
      _sendPortfolioMonitorSubscription();
      // On foreground return, refresh the native service's account list and JWT.
      if (_hasActiveLiveUpdateNotification && defaultTargetPlatform == TargetPlatform.android) {
        await _startNativePortfolioService();
      }
      // No per-account HTTP polling here. /ws/flutter/ delivers server-pushed snapshots.
      return true;
    } catch (error) {
      debugPrint('AppNotificationCenter: portfolio monitor start failed: $error');
      return false;
    }
  }

  void _ensureFlutterMonitorSocket() {
    final socket = FlutterAppWebSocketService.instance;
    _flutterWsMessagesSubscription ??= socket.messages.listen(_handleFlutterWsMessage);
    if (!_flutterWsConnectionListenerAttached) {
      socket.connectionState.addListener(_handleFlutterWsConnectionState);
      _flutterWsConnectionListenerAttached = true;
    }
    unawaited(AuthApi.instance.connectFlutterWebSocket().then((connected) {
      if (connected) _sendPortfolioMonitorSubscription();
    }));
  }

  void _handleFlutterWsConnectionState() {
    final socket = FlutterAppWebSocketService.instance;
    if (!socket.isConnected) {
      _monitorSubscriptionSent = false;
      return;
    }
    _sendPortfolioMonitorSubscription();
  }

  void _sendPortfolioMonitorSubscription() {
    if (!_portfolioMonitorEnabled || _monitorSubscriptionSent) return;
    final accountIds = _portfolioAccounts
        .map((account) => (account['accountId'] ?? '').toString())
        .where((id) => id.isNotEmpty)
        .toList(growable: false);
    if (accountIds.isEmpty) return;
    final sent = FlutterAppWebSocketService.instance.sendJson(<String, dynamic>{
      'type': 'monitor_subscribe',
      'account_ids': accountIds,
    });
    if (sent) {
      _monitorSubscriptionSent = true;
      debugPrint('[PortfolioMonitor] Subscribed over Flutter WebSocket (${accountIds.length} accounts).');
    }
  }

  void _handleFlutterWsMessage(Map<String, dynamic> message) {
    final type = message['type'];
    if (type == 'monitor_subscribed') {
      debugPrint('[PortfolioMonitor] Server subscription confirmed.');
      return;
    }
    if (type == 'monitor_error') {
      _monitorSubscriptionSent = false;
      debugPrint('[PortfolioMonitor] WebSocket monitor error: ${message['message']}');
      return;
    }
    if (type != 'open_positions_update') return;

    final rawPositions = message['positions'];
    if (rawPositions is! List) return;
    final revision = _portfolioMonitorRevision;
    final now = DateTime.now();
    _accountCachedPositions.clear();
    _accountOpenPositionCounts.clear();
    for (final account in _portfolioAccounts) {
      final accountId = (account['accountId'] ?? '').toString();
      if (accountId.isEmpty) continue;
      _accountCachedPositions[accountId] = <Map<String, dynamic>>[];
      _accountOpenPositionCounts[accountId] = 0;
      _accountLastPolledTimes[accountId] = now;
    }
    final activeKeys = <String>{};
    final normalizedRows = rawPositions.whereType<Map>().map((raw) {
      final row = Map<String, dynamic>.from(raw);
      final accountId = (row['_accountId'] ?? '').toString();
      final ticket = _positionTicket(row);
      final key = accountId.isNotEmpty && ticket.isNotEmpty
          ? '$accountId:$ticket'
          : '';
      if (key.isNotEmpty) {
        activeKeys.add(key);
        _reconcileIncomingProtectionRow(
          row,
          key: key,
          now: now,
          fromMonitorStream: true,
        );
      }
      final account = _portfolioAccounts.firstWhere(
        (item) => (item['accountId'] ?? '').toString() == accountId,
        orElse: () => <String, dynamic>{},
      );
      row['_isDemo'] = account['isDemo'] == true;
      return row;
    }).toList(growable: false);
    _knownPositionProtections.removeWhere((key, _) => !activeKeys.contains(key));
    _wsObservedProtections.removeWhere((key, _) => !activeKeys.contains(key));
    _confirmedProtectionEdits.removeWhere((key, _) => !activeKeys.contains(key));
    for (final row in normalizedRows) {
      final accountId = (row['_accountId'] ?? '').toString();
      if (!_accountCachedPositions.containsKey(accountId)) continue;
      _accountCachedPositions[accountId]!.add(row);
      _accountOpenPositionCounts[accountId] =
          (_accountOpenPositionCounts[accountId] ?? 0) + 1;
    }
    portfolioPositionsNotifier.value = normalizedRows;
    _monitorFrameVersion++;
    hasPortfolioSnapshot = true;
    unawaited(_renderPortfolioSnapshot(revision));
  }

  String _positionTicket(Map<String, dynamic> row) =>
      '${row['ticket'] ?? row['position_ticket'] ?? row['position_id'] ?? row['id'] ?? ''}'
          .trim();

  double? _extractOptionalProtectionLevel(
    Map<String, dynamic> row,
    Set<String> canonicalKeys,
  ) {
    double? firstNumeric;
    for (final entry in row.entries) {
      final canonical = entry.key
          .trim()
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]'), '');
      if (!canonicalKeys.contains(canonical)) continue;
      final value = entry.value;
      if (value == null) continue;
      if (value is String && value.trim().isEmpty) continue;
      final parsed = value is num ? value.toDouble() : _number(value);
      if (!parsed.isFinite) continue;
      firstNumeric ??= parsed;
      if (parsed > 0) return parsed;
    }
    return firstNumeric;
  }

  void _writeProtectionFields(
    Map<String, dynamic> row, {
    required double stopLoss,
    required double takeProfit,
  }) {
    row['sl'] = stopLoss;
    row['tp'] = takeProfit;
    row['stop_loss'] = stopLoss;
    row['take_profit'] = takeProfit;
  }

  void _reconcileIncomingProtectionRow(
    Map<String, dynamic> row, {
    required String key,
    required DateTime now,
    required bool fromMonitorStream,
  }) {
    final incomingSl = _extractOptionalProtectionLevel(row, _canonicalSlKeys);
    final incomingTp = _extractOptionalProtectionLevel(row, _canonicalTpKeys);
    final prevWs = _wsObservedProtections[key];
    if (fromMonitorStream) {
      _wsObservedProtections[key] = (sl: incomingSl, tp: incomingTp);
    }

    final pending = _confirmedProtectionEdits[key];
    final known = _knownPositionProtections[key];

    double resolvedSl;
    double resolvedTp;

    if (pending != null &&
        now.difference(pending.updatedAt) <= _protectionSyncGraceWindow) {
      final slMatches =
          incomingSl != null && (incomingSl - pending.sl).abs() < 1e-9;
      final tpMatches =
          incomingTp != null && (incomingTp - pending.tp).abs() < 1e-9;
      if (slMatches && tpMatches) {
        _confirmedProtectionEdits.remove(key);
        resolvedSl = incomingSl;
        resolvedTp = incomingTp;
      } else {
        final slIsStale =
            incomingSl == null ||
            (pending.prevSl != null &&
                (incomingSl - pending.prevSl!).abs() < 1e-9) ||
            (pending.sl > 0 && incomingSl == 0);
        final tpIsStale =
            incomingTp == null ||
            (pending.prevTp != null &&
                (incomingTp - pending.prevTp!).abs() < 1e-9) ||
            (pending.tp > 0 && incomingTp == 0);
        resolvedSl = slIsStale ? pending.sl : incomingSl;
        resolvedTp = tpIsStale ? pending.tp : incomingTp;
      }
    } else {
      if (pending != null) {
        _confirmedProtectionEdits.remove(key);
      }
      if (incomingSl != null && incomingSl > 0) {
        resolvedSl = incomingSl;
      } else if (incomingSl == null) {
        resolvedSl = known?.sl ?? 0;
      } else if (fromMonitorStream && (prevWs?.sl ?? 0) <= 0 && (known?.sl ?? 0) > 0) {
        // The live monitor stream never observed a non-zero SL for this ticket;
        // do not let a monitor placeholder 0 wipe out an authoritative SL.
        resolvedSl = known!.sl;
      } else {
        resolvedSl = incomingSl;
      }

      if (incomingTp != null && incomingTp > 0) {
        resolvedTp = incomingTp;
      } else if (incomingTp == null) {
        resolvedTp = known?.tp ?? 0;
      } else if (fromMonitorStream && (prevWs?.tp ?? 0) <= 0 && (known?.tp ?? 0) > 0) {
        resolvedTp = known!.tp;
      } else {
        resolvedTp = incomingTp;
      }
    }

    _knownPositionProtections[key] = (sl: resolvedSl, tp: resolvedTp);
    if (incomingSl != null ||
        incomingTp != null ||
        resolvedSl > 0 ||
        resolvedTp > 0) {
      _writeProtectionFields(
        row,
        stopLoss: resolvedSl,
        takeProfit: resolvedTp,
      );
    }
  }

  /// Updates cached live snapshot protection levels immediately after a confirmed
  /// MT5 position modification so Activity and Account detail views stay in sync.
  void updatePositionProtection({
    required String accountId,
    required String ticket,
    required double stopLoss,
    required double takeProfit,
  }) {
    final cleanAccount = accountId.trim();
    final cleanTicket = ticket.trim();
    if (cleanAccount.isEmpty || cleanTicket.isEmpty) return;
    final key = '$cleanAccount:$cleanTicket';
    final previous = _knownPositionProtections[key];
    _confirmedProtectionEdits[key] = (
      sl: stopLoss,
      tp: takeProfit,
      prevSl: previous?.sl,
      prevTp: previous?.tp,
      updatedAt: DateTime.now(),
    );
    _knownPositionProtections[key] = (sl: stopLoss, tp: takeProfit);

    var changed = false;
    final updated = portfolioPositionsNotifier.value
        .map((raw) {
          final rowAccount = (raw['_accountId'] ?? '').toString().trim();
          final rowTicket = _positionTicket(raw);
          if (rowAccount != cleanAccount || rowTicket != cleanTicket) {
            return raw;
          }
          changed = true;
          final copy = Map<String, dynamic>.from(raw);
          _writeProtectionFields(
            copy,
            stopLoss: stopLoss,
            takeProfit: takeProfit,
          );
          return copy;
        })
        .toList(growable: false);

    if (changed) {
      _accountCachedPositions[cleanAccount] = updated
          .where((row) => (row['_accountId'] ?? '').toString().trim() == cleanAccount)
          .toList();
      portfolioPositionsNotifier.value = updated;
    }
  }

  /// Merges authoritative SL/TP values returned by `open_positions_request`
  /// into the live portfolio snapshot without clearing un-polled accounts.
  void syncAccountPositionProtections(
    String accountId,
    List<Map<String, dynamic>> rows,
  ) {
    final cleanAccount = accountId.trim();
    if (cleanAccount.isEmpty) return;
    final now = DateTime.now();
    final byTicket = <String, ({double sl, double tp})>{};
    for (final raw in rows) {
      final ticket = _positionTicket(raw);
      if (ticket.isEmpty) continue;
      final key = '$cleanAccount:$ticket';
      final copy = Map<String, dynamic>.from(raw);
      _reconcileIncomingProtectionRow(
        copy,
        key: key,
        now: now,
        fromMonitorStream: false,
      );
      final sl = _extractOptionalProtectionLevel(copy, _canonicalSlKeys) ?? 0;
      final tp = _extractOptionalProtectionLevel(copy, _canonicalTpKeys) ?? 0;
      byTicket[ticket] = (sl: sl, tp: tp);
    }
    if (byTicket.isEmpty || portfolioPositionsNotifier.value.isEmpty) return;

    var changed = false;
    final updated = portfolioPositionsNotifier.value
        .map((raw) {
          final rowAccount = (raw['_accountId'] ?? '').toString().trim();
          if (rowAccount != cleanAccount) return raw;
          final ticket = _positionTicket(raw);
          final synced = byTicket[ticket];
          if (synced == null) return raw;
          final existingSl = _extractOptionalProtectionLevel(raw, _canonicalSlKeys);
          final existingTp = _extractOptionalProtectionLevel(raw, _canonicalTpKeys);
          if (existingSl != null &&
              existingTp != null &&
              (existingSl - synced.sl).abs() < 1e-9 &&
              (existingTp - synced.tp).abs() < 1e-9) {
            return raw;
          }
          changed = true;
          final copy = Map<String, dynamic>.from(raw);
          _writeProtectionFields(
            copy,
            stopLoss: synced.sl,
            takeProfit: synced.tp,
          );
          return copy;
        })
        .toList(growable: false);

    if (changed) {
      _accountCachedPositions[cleanAccount] = updated
          .where((row) => (row['_accountId'] ?? '').toString().trim() == cleanAccount)
          .toList();
      portfolioPositionsNotifier.value = updated;
    }
  }

  Future<void> _renderPortfolioSnapshot(int revision) async {
    if (revision != _portfolioMonitorRevision || !_portfolioMonitorEnabled) return;
    final allRows = <Map<String, dynamic>>[];
    for (final account in _portfolioAccounts) {
      final accountId = (account['accountId'] ?? '').toString();
      final cached = _accountCachedPositions[accountId];
      if (cached != null && cached.isNotEmpty) allRows.addAll(cached);
    }
    final demo = allRows.where((row) => row['_isDemo'] == true).toList();
    final live = allRows.where((row) => row['_isDemo'] != true).toList();

    if (demo.isEmpty && live.isEmpty) {
      if (_hasActiveLiveUpdateNotification) {
        _hasActiveLiveUpdateNotification = false;
        await stopLiveUpdate(7777);
      }
      if (defaultTargetPlatform == TargetPlatform.android) {
        _portfolioNativeServiceActive = false;
        try { await _nativeChannel.invokeMethod('stopPositionService'); } catch (_) {}
      }
      return;
    }

    double sum(List<Map<String, dynamic>> rows) => rows.fold<double>(
      0, (total, row) => total + _number(row['profit']),
    );
    final demoPnl = sum(demo);
    final livePnl = sum(live);
    final totalPnl = demoPnl + livePnl;
    final demoAccountCount = _portfolioAccounts.where((account) => account['isDemo'] == true).length;
    final liveAccountCount = _portfolioAccounts.length - demoAccountCount;
    String money(double value) {
      final sign = value >= 0 ? '+' : '-';
      return sign + String.fromCharCode(36) + value.abs().toStringAsFixed(2);
    }
    String plural(int count, String word) => '$count $word${count == 1 ? '' : 's'}';
    String detailHtml(Map<String, dynamic> row, {bool showAccountTag = false}) {
      final ticket = (row['ticket'] ?? row['position_ticket'] ?? row['position_id'] ?? row['id'] ?? '').toString();
      final symbol = (row['symbol'] ?? 'Trade').toString();
      final sideRaw = (row['type'] ?? row['side'] ?? '').toString().toUpperCase();
      final side = sideRaw.contains('SELL') ? 'SELL' : 'BUY';
      final volume = _number(row['volume'] ?? row['lots']).toStringAsFixed(2);
      final pnl = _number(row['profit']);
      final pnlColor = pnl >= 0 ? '#10B981' : '#EF4444';
      final acct = showAccountTag ? ' · #${row['_accountId']}' : '';
      return '<b>$symbol</b> $side $volume  <font color="$pnlColor"><b>${money(pnl)}</b></font>  · #$ticket$acct';
    }
    final multiAccount = _portfolioAccounts.length > 1;
    final lines = <String>[
      if (demo.isNotEmpty) ...[
        '<b>DEMO</b> · ${plural(demoAccountCount, 'account')} · ${plural(demo.length, 'position')} · <b>${money(demoPnl)}</b>',
        ...demo.take(4).map((row) => detailHtml(row, showAccountTag: multiAccount)),
        if (demo.length > 4) '+${demo.length - 4} more demo positions',
      ],
      if (live.isNotEmpty) ...[
        '<b>LIVE</b> · ${plural(liveAccountCount, 'account')} · ${plural(live.length, 'position')} · <b>${money(livePnl)}</b>',
        ...live.take(4).map((row) => detailHtml(row, showAccountTag: multiAccount)),
        if (live.length > 4) '+${live.length - 4} more live positions',
      ],
    ];
    final body = lines.join('<br/>');
    String compactPnl(double val, {required bool withDollar, required int maxLen}) {
      final sign = val >= 0 ? '+' : '-';
      final absVal = val.abs();
      final prefix = withDollar ? '$sign\$' : sign;
      if (absVal >= 1000) {
        final k = '$prefix${(absVal / 1000).toStringAsFixed(1)}k';
        if (k.length <= maxLen) return k;
        return '$prefix${(absVal / 1000).round()}k';
      }
      if (absVal < 10) {
        final oneDec = '$prefix${absVal.toStringAsFixed(1)}';
        if (oneDec.length <= maxLen) return oneDec;
      }
      return '$prefix${absVal.round()}';
    }
    final tag = [
      if (demo.isNotEmpty) 'D${demo.length}',
      if (live.isNotEmpty) 'L${live.length}',
    ].join();
    final pnlBudget = (7 - tag.length).clamp(2, 7);
    final withDollar = pnlBudget >= (totalPnl.abs() >= 100 ? 5 : 4);
    final short = '$tag${compactPnl(totalPnl, withDollar: withDollar, maxLen: pnlBudget)}';
    final totalPositions = demo.length + live.length;

    await updateLiveUpdate(
      id: 7777,
      title: 'Portfolio Live · ${money(totalPnl)}',
      body: body,
      subText: plural(totalPositions, 'OPEN POSITION').toUpperCase(),
      shortText: short,
      colorHex: totalPnl >= 0 ? '#10B981' : '#EF4444',
      iconType: 'trade',
      usesChronometer: false,
    );
    _hasActiveLiveUpdateNotification = true;

    // Keep a native foreground WebSocket listener alive after Android backgrounds
    // the Flutter Activity. It receives the same server-pushed snapshots; no REST polling.
    if (defaultTargetPlatform == TargetPlatform.android && !_portfolioNativeServiceActive) {
      await _startNativePortfolioService();
    }
  }

  Future<void> _stopNativePortfolioService() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _nativeChannel.invokeMethod('stopPositionService');
    } catch (error) {
      debugPrint('AppNotificationCenter: native portfolio service stop warning: $error');
    }
    _portfolioNativeServiceActive = false;
  }

  Future<void> _restoreNativePositionState() async {
    // Re-issue the current authenticated config after the first foreground
    // snapshot. This also restarts a sticky service if Android killed it.
    _portfolioNativeServiceActive = false;
  }

  Future<void> _startNativePortfolioService() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    final config = _portfolioMonitorConfig;
    if (config == null || config['wsUrl'] == null || config['wsUrl']!.isEmpty ||
        config['accessToken'] == null || config['accessToken']!.isEmpty) {
      return;
    }
    try {
      final started = await _nativeChannel.invokeMethod<bool>(
        'startPositionService',
        <String, dynamic>{
          ...config,
          'startedAt': DateTime.now().millisecondsSinceEpoch,
        },
      ) ?? false;
      _portfolioNativeServiceActive = started;
      if (started) {
        debugPrint('[PortfolioMonitor] Native background WebSocket service started.');
      }
    } catch (error) {
      _portfolioNativeServiceActive = false;
      debugPrint('AppNotificationCenter: native background monitor start failed: $error');
    }
  }

  Future<void> pausePositionMonitoring() async {
    _positionMonitoringPaused = true;
    _portfolioMonitorEnabled = false;
    _portfolioMonitorTimer?.cancel();
    _portfolioMonitorTimer = null;
    final socket = FlutterAppWebSocketService.instance;
    socket.sendJson(<String, dynamic>{'type': 'monitor_unsubscribe'});
    _monitorSubscriptionSent = false;

    // Stop automatic reconnects while Android has suspended the activity.
    // reconnect() on resume creates a fresh transport and resets the
    // manual-disconnect flag.
    await socket.disconnect();
  }

  Future<void> resumePositionMonitoring() async {
    final wasPaused = _positionMonitoringPaused;
    _positionMonitoringPaused = false;

    if (wasPaused) {
      // Re-establish the transport first. Starting the monitor before this
      // would initiate one connection and then immediately replace it,
      // creating avoidable connection/subscription churn.
      final reconnected =
          await FlutterAppWebSocketService.instance.reconnect();
      if (!reconnected) {
        debugPrint('[PortfolioMonitor] Resume reconnect failed; retry is scheduled.');
      }
    }

    // Refresh the owned-account list on foreground return so newly created
    // accounts are included. The monitor subscribes on the connected socket.
    await startPortfolioMonitoring();
  }

  Future<void> stopPortfolioMonitoring() async {
    FlutterAppWebSocketService.instance.sendJson(<String, dynamic>{
      'type': 'monitor_unsubscribe',
    });
    _monitorSubscriptionSent = false;
    _portfolioMonitorRevision++;
    _portfolioMonitorTimer?.cancel();
    _portfolioMonitorTimer = null;
    _portfolioMonitorEnabled = false;
    _portfolioNativeServiceActive = false;
    _portfolioAccounts = <Map<String, dynamic>>[];
    _portfolioMonitorConfig = null;
    _accountLastPolledTimes.clear();
    _accountOpenPositionCounts.clear();
    _accountCachedPositions.clear();
    _knownPositionProtections.clear();
    _wsObservedProtections.clear();
    _confirmedProtectionEdits.clear();
    portfolioPositionsNotifier.value = <Map<String, dynamic>>[];
    hasPortfolioSnapshot = false;
    _monitorFrameVersion = 0;
    _hasActiveLiveUpdateNotification = false;
    if (defaultTargetPlatform == TargetPlatform.android) {
      try { await _nativeChannel.invokeMethod('stopPositionService'); } catch (_) {}
    }
    await stopLiveUpdate(7777);
  }

  Future<void> stopPositionMonitoring() => stopPortfolioMonitoring();

  static const MethodChannel _nativeChannel = MethodChannel(
    'com.vtindex.crm/live_updates',
  );

  /// Starts an ongoing trade notification. Android 16+ may promote eligible
  /// notifications to Live Updates; older devices show the standard ongoing card.
  Future<void> startLiveUpdate({
    required int id,
    required String title,
    required String body,
    String subText = 'LIVE',
    String shortText = 'LIVE',
    String colorHex = '#10B981',
    String iconType = 'trade',
    bool usesChronometer = false,
    int? startedAtMillis,
  }) async {
    if (kIsWeb) return;

    // 1. Try native platform promoted live update channel first (triggers Android 16/17 & Moto Live Updates pill)
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final nativeResult = await _nativeChannel.invokeMethod<bool>('startLiveUpdate', {
          'id': id,
          'title': title,
          'body': body,
          'subText': subText,
          'shortText': shortText,
          'colorHex': colorHex,
          'iconType': iconType,
          'usesChronometer': usesChronometer,
          'startedAtMillis': ?startedAtMillis,
        });
        if (nativeResult == true) return;
      } catch (e) {
        debugPrint(
          'AppNotificationCenter: native startLiveUpdate channel failed, falling back to local notifications: $e',
        );
      }
    }

    // 2. Fallback to FlutterLocalNotifications
    try {
      try {
        FlutterLocalNotificationsPlatform.instance;
      } catch (_) {
        return;
      }

      if (!_isPluginInitialized) {
        await initialize();
      }

      final androidDetails = AndroidNotificationDetails(
        'vt_live_updates_channel',
        'VT Index Live Updates',
        channelDescription:
            'Real-time ongoing live status updates for open trades and orders',
        importance: Importance.max,
        priority: Priority.max,
        ongoing: true,
        autoCancel: false,
        category: AndroidNotificationCategory.status,
        subText: subText,
        showWhen: usesChronometer,
        usesChronometer: usesChronometer,
        when: startedAtMillis,
        icon: '@mipmap/ic_launcher',
        color: const Color(0xFF1658C9),
        playSound: false,
        enableVibration: false,
      );

      const darwinDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: false,
        presentSound: false,
      );

      final notificationDetails = NotificationDetails(
        android: androidDetails,
        iOS: darwinDetails,
        macOS: darwinDetails,
      );

      await _localNotifications.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: notificationDetails,
      );
    } catch (e) {
      debugPrint('AppNotificationCenter: startLiveUpdate error: $e');
    }
  }

  /// Dynamically updates an active Native OS Live Update notification (e.g. changing live P&L or status)
  Future<void> updateLiveUpdate({
    required int id,
    required String title,
    required String body,
    String subText = 'LIVE',
    String shortText = 'LIVE',
    String colorHex = '#10B981',
    String iconType = 'trade',
    bool usesChronometer = false,
    int? startedAtMillis,
  }) async {
    await startLiveUpdate(
      id: id,
      title: title,
      body: body,
      subText: subText,
      shortText: shortText,
      colorHex: colorHex,
      iconType: iconType,
      usesChronometer: usesChronometer,
      startedAtMillis: startedAtMillis,
    );
  }

  /// Cancels / dismisses the Native OS Live Update from the status bar pill and notification tray
  Future<void> stopLiveUpdate(int id) async {
    if (kIsWeb) return;

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await _nativeChannel.invokeMethod('stopLiveUpdate', {'id': id});
      } catch (_) {}
    }

    try {
      try {
        FlutterLocalNotificationsPlatform.instance;
      } catch (_) {
        return;
      }

      await _localNotifications.cancel(id: id);
    } catch (e) {
      debugPrint('AppNotificationCenter: stopLiveUpdate error: $e');
    }
  }

  String generatePillShortText(String title, String body, String category) {
    final lower = '$title $body'.toLowerCase();
    if (lower.contains('deposit')) {
      final match = RegExp(r'\$([0-9,]+)').firstMatch('$title $body');
      if (match != null) {
        final raw = match.group(1)!.replaceAll(',', '');
        final val = double.tryParse(raw);
        if (val != null && val >= 1000) {
          return 'DEP +${(val / 1000).toStringAsFixed(1)}k';
        }
        return 'DEP +$raw';
      }
      return 'DEP READY';
    }
    if (lower.contains('xau') || lower.contains('gold')) {
      final pnlMatch = RegExp(r'\+?\$?([0-9]+(?:\.[0-9]+)?)').firstMatch(body);
      final pnl = pnlMatch?.group(1);
      return pnl != null ? 'XAU ▲ +\$$pnl' : 'XAU UPDATE';
    }
    if (lower.contains('eur')) {
      return 'EUR UPDATE';
    }
    if (lower.contains('transfer')) {
      return 'XFER READY';
    }
    if (category == 'Security') {
      return 'SEC ALERT';
    }
    if (title.length <= 12) return title;
    return title.substring(0, 12);
  }

  String generatePillColorHex(
    String title,
    String body,
    bool isGold,
    String category,
  ) {
    final lower = '$title $body'.toLowerCase();
    if (lower.contains('deposit') ||
        lower.contains('profit') ||
        lower.contains('credited') ||
        lower.contains('bought')) {
      return '#10B981'; // Emerald Green
    }
    if (lower.contains('margin') ||
        lower.contains('warning') ||
        lower.contains('loss') ||
        lower.contains('failed')) {
      return '#EF4444'; // Crimson Red
    }
    if (isGold || category == 'Trading') {
      return '#D8A82E'; // Gold
    }
    return '#1658C9'; // VT Blue
  }

  /// Sends a new notification to:
  /// 1. The in-app notification selection list / center
  /// 2. The mobile device system notification panel (drawer/status bar)
  /// 3. Optionally starts a separate ongoing Live Update when explicitly requested
  Future<void> sendNotification({
    required String title,
    required String body,
    String category = 'Funds',
    IconData icon = LucideIcons.bell,
    bool isGold = false,
    bool sendToMobilePanel = true,
    bool updateLivePill = false,
    String? pillShortText,
    String? colorHex,
  }) async {
    // 1. Add to in-app notification selection list (at index 0)
    final newId = DateTime.now().millisecondsSinceEpoch.toString();
    final item = AppNotificationItem(
      id: newId,
      title: title,
      body: body,
      timestamp: 'Just now',
      category: category,
      icon: icon,
      isUnread: true,
      isGold: isGold,
    );

    final current = List<AppNotificationItem>.from(notificationsNotifier.value);
    current.insert(0, item);
    notificationsNotifier.value = current;
    unreadCountNotifier.value += 1;

    // 2. Dispatch to the native mobile notification panel
    if (sendToMobilePanel) {
      final color =
          colorHex ?? generatePillColorHex(title, body, isGold, category);
      await _dispatchSystemNotification(
        id: _nextNotificationId++,
        title: title,
        body: body,
        category: category,
        colorHex: color,
        isGold: isGold,
      );
    }

    // 3. Automatically promote to Native OS Live Update pill
    if (updateLivePill) {
      final short =
          pillShortText ?? generatePillShortText(title, body, category);
      final color =
          colorHex ?? generatePillColorHex(title, body, isGold, category);
      await startLiveUpdate(
        id: 7777,
        title: title,
        body: body,
        subText: category.toUpperCase(),
        shortText: short,
        colorHex: color,
        iconType: category == 'Trading' ? 'trade' : 'vt',
      );
    }
  }

  Future<void> _dispatchSystemNotification({
    required int id,
    required String title,
    required String body,
    String category = 'Trading',
    String colorHex = '#1658C9',
    bool isGold = false,
  }) async {
    if (kIsWeb) return;
    try {
      try {
        FlutterLocalNotificationsPlatform.instance;
      } catch (_) {
        return;
      }

      if (!_isPluginInitialized) {
        await initialize();
      }

      Color parsedColor;
      try {
        final hex = colorHex.replaceAll('#', '');
        parsedColor = Color(int.parse('FF$hex', radix: 16));
      } catch (_) {
        parsedColor = const Color(0xFF1658C9);
      }

      final isTrade = category.toLowerCase() == 'trading';
      final smallIcon = isTrade ? 'ic_stat_live' : 'ic_stat_vt';

      // Rich actionable notification buttons by category
      List<AndroidNotificationAction>? actions;
      if (isTrade) {
        actions = const [
          AndroidNotificationAction(
            'view_trade',
            'View Trade',
            showsUserInterface: true,
          ),
          AndroidNotificationAction(
            'dismiss',
            'Dismiss',
            cancelNotification: true,
          ),
        ];
      } else if (category.toLowerCase() == 'funds') {
        actions = const [
          AndroidNotificationAction(
            'view_wallet',
            'View Wallet',
            showsUserInterface: true,
          ),
          AndroidNotificationAction(
            'deposit',
            'Deposit',
            showsUserInterface: true,
          ),
        ];
      } else if (category.toLowerCase() == 'security') {
        actions = const [
          AndroidNotificationAction(
            'review_security',
            'Review',
            showsUserInterface: true,
          ),
        ];
      } else {
        actions = const [
          AndroidNotificationAction(
            'open_app',
            'Open App',
            showsUserInterface: true,
          ),
        ];
      }

      final androidDetails = AndroidNotificationDetails(
        'vt_index_alerts_v2',
        'VT Index Alerts',
        channelDescription:
            'High-priority trading, funding, and security alerts for VT Index CRM',
        importance: Importance.high,
        priority: Priority.high,
        icon: smallIcon,
        largeIcon: const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
        color: parsedColor,
        subText: category.toUpperCase(),
        groupKey: 'com.vtindex.crm.NOTIFICATIONS',
        styleInformation: BigTextStyleInformation(
          body,
          contentTitle: title,
          summaryText: category.toUpperCase(),
          htmlFormatBigText: true,
          htmlFormatContentTitle: true,
          htmlFormatSummaryText: true,
        ),
        actions: actions,
        playSound: true,
        enableVibration: true,
      );

      const darwinDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      final notificationDetails = NotificationDetails(
        android: androidDetails,
        iOS: darwinDetails,
        macOS: darwinDetails,
      );

      await _localNotifications.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: notificationDetails,
      );
    } catch (e) {
      debugPrint(
        'AppNotificationCenter: mobile notification panel dispatch warning: $e',
      );
    }
  }

  Future<void> markAllAsRead() async {
    await AuthApi.instance.markAllNotificationsRead();
    final updated = notificationsNotifier.value.map((item) {
      item.isUnread = false;
      return item;
    }).toList();
    notificationsNotifier.value = updated;
    unreadCountNotifier.value = 0;
  }

  Future<void> markAsRead(String id) async {
    AppNotificationItem? item;
    for (final candidate in notificationsNotifier.value) {
      if (candidate.id == id) {
        item = candidate;
        break;
      }
    }
    if (item == null || !item.isUnread) return;
    final response = await AuthApi.instance.markNotificationRead(id);
    item.isUnread = false;
    notificationsNotifier.value = List<AppNotificationItem>.from(notificationsNotifier.value);
    final serverCount = response['unread_count'];
    unreadCountNotifier.value = serverCount is num
        ? serverCount.toInt()
        : (unreadCountNotifier.value > 0 ? unreadCountNotifier.value - 1 : 0);
  }

  bool _clearingAll = false;

  Future<void> clearAll() async {
    if (_clearingAll) return;
    final ids = notificationsNotifier.value
        .map((item) => item.id)
        .where((id) => id.isNotEmpty)
        .toList(growable: false);
    if (ids.isEmpty) return;
    _clearingAll = true;
    final deletedIds = <String>{};
    Object? firstError;
    try {
      const batchSize = 8;
      for (var i = 0; i < ids.length; i += batchSize) {
        final batch = ids.sublist(i, (i + batchSize).clamp(0, ids.length));
        await Future.wait(
          batch.map((id) async {
            try {
              await AuthApi.instance.deleteNotification(id);
              deletedIds.add(id);
            } catch (error) {
              firstError ??= error;
            }
          }),
        );
      }
      if (deletedIds.isNotEmpty) {
        final remaining = notificationsNotifier.value
            .where((item) => !deletedIds.contains(item.id))
            .toList(growable: false);
        notificationsNotifier.value = remaining;
        unreadCountNotifier.value =
            remaining.where((item) => item.isUnread).length;
      }
      if (firstError != null) {
        throw firstError!;
      }
    } finally {
      _clearingAll = false;
    }
  }

  @visibleForTesting
  void setPortfolioAccountsForTesting(List<Map<String, dynamic>> accounts) {
    _portfolioAccounts = accounts;
    _portfolioMonitorEnabled = true;
    _portfolioMonitorRevision++;
  }

  @visibleForTesting
  void handleMonitorFrameForTesting(Map<String, dynamic> frame) {
    _handleFlutterWsMessage(frame);
  }

  void resetToDefault() {
    unawaited(_stopNativePortfolioService());
    FlutterAppWebSocketService.instance.sendJson(<String, dynamic>{
      'type': 'monitor_unsubscribe',
    });
    _monitorSubscriptionSent = false;
    _portfolioMonitorRevision++;
    _portfolioMonitorTimer?.cancel();
    _portfolioMonitorTimer = null;
    _portfolioStartFuture = null;
    _portfolioNativeServiceActive = false;
    _portfolioMonitorEnabled = false;
    _portfolioAccounts = <Map<String, dynamic>>[];
    _portfolioMonitorConfig = null;
    notificationsNotifier.value = [];
    unreadCountNotifier.value = 0;
    _accountLastPolledTimes.clear();
    _accountOpenPositionCounts.clear();
    _accountCachedPositions.clear();
    _knownPositionProtections.clear();
    _wsObservedProtections.clear();
    _confirmedProtectionEdits.clear();
    portfolioPositionsNotifier.value = <Map<String, dynamic>>[];
    hasPortfolioSnapshot = false;
    _monitorFrameVersion = 0;
    _hasActiveLiveUpdateNotification = false;
  }
}
