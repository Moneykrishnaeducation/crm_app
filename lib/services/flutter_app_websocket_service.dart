import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'app_attestation_headers.dart';
import 'auth_api.dart';

/// Snapshot of a symbol and its latest quote captured from QuotesPage / WS.
class CachedQuoteEntry {
  const CachedQuoteEntry({
    required this.symbol,
    required this.category,
    required this.digits,
    required this.accountLogin,
    required this.groupAlias,
    this.sellPrice = 0,
    this.buyPrice = 0,
    this.sellDisplay = '—',
    this.buyDisplay = '—',
    this.marketClosed = false,
    this.hasLiveQuote = false,
  });

  final String symbol;
  final String category;
  final int digits;
  final String accountLogin;
  final String groupAlias;
  final double sellPrice;
  final double buyPrice;
  final String sellDisplay;
  final String buyDisplay;
  final bool marketClosed;
  final bool hasLiveQuote;
}

/// Authenticated WebSocket client for the Flutter application.
///
/// Carries lifecycle frames and portfolio-monitor subscribe/update events.
/// Authentication uses the client access JWT in the Authorization header.
class FlutterAppWebSocketService {
  FlutterAppWebSocketService._();

  static final FlutterAppWebSocketService instance =
      FlutterAppWebSocketService._();

  static const Duration _connectTimeout = Duration(seconds: 12);
  static const Duration _pingInterval = Duration(seconds: 25);

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _pingTimer;
  Timer? _reconnectTimer;
  int _reconnectAttempt = 0;
  Future<bool>? _connecting;
  bool _manualDisconnect = false;
  bool _connected = false;
  int _connectionGeneration = 0;
  DateTime? _socketReadyAt;
  bool _disposed = false;
  int _requestCounter = 0;

  final ValueNotifier<bool> connectionState = ValueNotifier<bool>(false);
  final StreamController<Map<String, dynamic>> _messages =
      StreamController<Map<String, dynamic>>.broadcast();

  final Map<String, Map<String, dynamic>> _latestSymbolsListByAccount =
      <String, Map<String, dynamic>>{};
  Map<String, dynamic>? _latestSymbolsList;
  final Map<String, Map<String, dynamic>> _latestQuoteBySymbol =
      <String, Map<String, dynamic>>{};
  final Map<String, Map<String, dynamic>> _latestQuoteByAccountSymbol =
      <String, Map<String, dynamic>>{};
  String _lastSymbolsRequestAccountId = '';
  String _lastSubscribedQuotesAccountId = '';
  Map<String, dynamic>? _activeSymbolSubscription;
  final Map<String, List<CachedQuoteEntry>> _quotesPageEntriesByAccount =
      <String, List<CachedQuoteEntry>>{};
  String _latestQuotesPageAccountLogin = '';

  /// Stream of JSON server frames including lifecycle and portfolio updates.
  Stream<Map<String, dynamic>> get messages => _messages.stream;

  bool get isConnected => _connected;

  String get latestQuotesAccountLogin => _latestQuotesPageAccountLogin;

  List<CachedQuoteEntry> get latestQuoteEntries =>
      cachedQuoteEntriesForAccount('');

  void recordQuotesPageSnapshot({
    required String accountLogin,
    required List<CachedQuoteEntry> entries,
  }) {
    final trimmed = accountLogin.trim();
    if (trimmed.isEmpty) return;
    _latestQuotesPageAccountLogin = trimmed;
    _quotesPageEntriesByAccount[trimmed] = List<CachedQuoteEntry>.unmodifiable(
      entries,
    );
  }

  List<CachedQuoteEntry> cachedQuoteEntriesForAccount(String accountLogin) {
    final trimmed = accountLogin.trim();
    if (trimmed.isNotEmpty) {
      final exact = _quotesPageEntriesByAccount[trimmed];
      if (exact != null && exact.isNotEmpty) return exact;
    }
    if (_latestQuotesPageAccountLogin.isNotEmpty) {
      return _quotesPageEntriesByAccount[_latestQuotesPageAccountLogin] ??
          const <CachedQuoteEntry>[];
    }
    return const <CachedQuoteEntry>[];
  }

  CachedQuoteEntry? cachedQuoteEntry(String symbol, {String? accountLogin}) {
    final upper = symbol.trim().toUpperCase();
    if (upper.isEmpty) return null;
    final entries = cachedQuoteEntriesForAccount(accountLogin ?? '');
    CachedQuoteEntry? related;
    for (final entry in entries) {
      final candidate = entry.symbol.trim().toUpperCase();
      if (candidate == upper) return entry;
      if (related == null &&
          ((upper.length >= 4 && candidate.startsWith(upper)) ||
              (candidate.length >= 4 && upper.startsWith(candidate)))) {
        related = entry;
      }
    }
    return related;
  }

  Map<String, dynamic>? cachedSymbolsList({String? accountId}) {
    final trimmed = accountId?.trim() ?? '';
    if (trimmed.isNotEmpty) {
      return _latestSymbolsListByAccount[trimmed];
    }
    return _latestSymbolsList;
  }

  bool _accountListContainsSymbol(String accountId, String upperSymbol) {
    final symbolsList = _latestSymbolsListByAccount[accountId];
    final rawSymbols = symbolsList?['symbols'];
    if (rawSymbols is List) {
      for (final raw in rawSymbols) {
        if (raw is Map &&
            (raw['symbol'] ?? '').toString().trim().toUpperCase() ==
                upperSymbol) {
          return true;
        }
      }
    }
    final snapshot = _quotesPageEntriesByAccount[accountId];
    if (snapshot != null) {
      for (final entry in snapshot) {
        if (entry.symbol.trim().toUpperCase() == upperSymbol) return true;
      }
    }
    return false;
  }

  Map<String, dynamic>? cachedSymbolQuote(String symbol, {String? accountId}) {
    final upper = symbol.trim().toUpperCase();
    if (upper.isEmpty) return null;
    final trimmedAccount = accountId?.trim() ?? '';
    if (trimmedAccount.isNotEmpty) {
      // Never fall back to a global cache for account-scoped quote reads.
      return _latestQuoteByAccountSymbol['$trimmedAccount:$upper'];
    }
    return _latestQuoteBySymbol[upper];
  }

  void _clearQuoteCaches() {
    _latestSymbolsListByAccount.clear();
    _latestSymbolsList = null;
    _latestQuoteBySymbol.clear();
    _latestQuoteByAccountSymbol.clear();
    _lastSymbolsRequestAccountId = '';
    _lastSubscribedQuotesAccountId = '';
    _quotesPageEntriesByAccount.clear();
    _latestQuotesPageAccountLogin = '';
  }

  void _cacheFrame(Map<String, dynamic> message) {
    final type = (message['type'] ?? '').toString();
    if (type == 'symbols_list') {
      final rawAccount = (message['account_id'] ?? '').toString().trim();
      final effectiveAccount = rawAccount.isNotEmpty
          ? rawAccount
          : _lastSymbolsRequestAccountId;
      _latestSymbolsList = message;
      if (effectiveAccount.isNotEmpty) {
        _latestSymbolsListByAccount[effectiveAccount] = message;
      }
      return;
    }
    if (type == 'symbol_quote') {
      final symbol = (message['symbol'] ?? '').toString().trim().toUpperCase();
      if (symbol.isEmpty) return;
      final quoteAccount = (message['account_id'] ?? '').toString().trim();
      final effectiveAccount = quoteAccount.isNotEmpty
          ? quoteAccount
          : _lastSubscribedQuotesAccountId;
      if (effectiveAccount.isNotEmpty) {
        _latestQuoteByAccountSymbol['$effectiveAccount:$symbol'] = message;
      } else {
        _latestQuoteBySymbol[symbol] = message;
      }
    }
  }

  @visibleForTesting
  Future<Map<String, dynamic>> Function(Map<String, dynamic> payload)?
  requestHandlerForTesting;

  @visibleForTesting
  void clearCachedQuotesForTesting() => _clearQuoteCaches();

  @visibleForTesting
  void injectMessageForTesting(Map<String, dynamic> message) {
    _cacheFrame(message);
    if (!_messages.isClosed) {
      _messages.add(message);
    }
  }

  /// Sends a correlated JSON request over `/ws/flutter/` and awaits its response frame.
  /// Requests historical OHLC bars for a symbol from the authenticated MT5 socket.
  Future<Map<String, dynamic>> requestChartHistory({
    required String accountId,
    required String symbol,
    required String timeframe,
    int limit = 500,
    int? beforeTime,
  }) => request(<String, dynamic>{
    'type': 'chart_history_request',
    'account_id': accountId,
    'symbol': symbol,
    'timeframe': timeframe,
    'limit': limit,
    if (beforeTime != null) 'before_time': beforeTime,
  }, responseType: 'chart_history', timeout: const Duration(seconds: 30));

  Future<Map<String, dynamic>> request(
    Map<String, dynamic> payload, {
    required String responseType,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    if (_disposed) {
      throw StateError('FlutterAppWebSocketService is disposed.');
    }
    final testHandler = requestHandlerForTesting;
    if (testHandler != null) {
      return testHandler(payload);
    }
    if (!_connected) {
      final ok = await connect();
      if (!ok || !_connected) {
        throw StateError('Unable to connect to Flutter WebSocket.');
      }
    }
    final requestId =
        'ws_${DateTime.now().microsecondsSinceEpoch}_${++_requestCounter}';
    final completer = Completer<Map<String, dynamic>>();
    late final StreamSubscription<Map<String, dynamic>> sub;
    sub = messages.listen((Map<String, dynamic> msg) {
      if (completer.isCompleted) return;
      if (msg['request_id'] == requestId && msg['type'] == responseType) {
        completer.complete(msg);
        unawaited(sub.cancel());
      }
    });

    final sent = sendJson(<String, dynamic>{
      ...payload,
      'request_id': requestId,
    });
    if (!sent) {
      await sub.cancel();
      throw StateError('Failed to send WebSocket request.');
    }

    try {
      return await completer.future.timeout(timeout);
    } finally {
      if (!completer.isCompleted) {
        await sub.cancel();
      }
    }
  }

  /// Sends a JSON application frame over the authenticated Flutter socket.
  /// Returns false when the socket is not currently connected.
  bool sendJson(Map<String, dynamic> payload) {
    final type = (payload['type'] ?? '').toString();
    if (type == 'symbols_list_request') {
      _lastSymbolsRequestAccountId =
          (payload['account_id'] ?? '').toString().trim();
    } else if (type == 'symbols_subscribe') {
      final nextAccountId = (payload['account_id'] ?? '').toString().trim();
      if (_lastSubscribedQuotesAccountId.isNotEmpty &&
          _lastSubscribedQuotesAccountId != nextAccountId) {
        // Do not let a quote from the previously selected trading account
        // seed the next account's chart.
        _latestQuoteByAccountSymbol.clear();
        _latestQuoteBySymbol.clear();
      }
      _lastSubscribedQuotesAccountId = nextAccountId;
      _activeSymbolSubscription = Map<String, dynamic>.from(payload);
    } else if (type == 'symbols_unsubscribe') {
      _lastSubscribedQuotesAccountId = '';
      _activeSymbolSubscription = null;
    }
    final channel = _channel;
    if (!_connected || channel == null) return false;
    try {
      channel.sink.add(jsonEncode(payload));
      return true;
    } catch (error) {
      debugPrint('[FlutterWS] Failed to send application frame: $error');
      _finishConnection(channel);
      return false;
    }
  }

  /// Establish the dedicated /ws/flutter/ connection using the existing
  /// client access JWT in the Authorization header (never a query parameter).
  Future<bool> connect() {
    if (_disposed) return Future<bool>.value(false);
    if (_connected) return Future<bool>.value(true);
    final ongoing = _connecting;
    if (ongoing != null) return ongoing;

    _manualDisconnect = false;
    final generation = ++_connectionGeneration;
    final future = _connectInternal(generation);
    _connecting = future;
    return future.whenComplete(() {
      if (identical(_connecting, future)) _connecting = null;
    });
  }

  Future<bool> _connectInternal(int generation) async {
    final connectWatch = Stopwatch()..start();
    debugPrint('[FlutterWS] Connect attempt started.');
    await AuthApi.instance.restoreSession();
    final token = await AuthApi.instance.getClientAccessToken();
    debugPrint(
      '[FlutterWS] Session/token ready after ${connectWatch.elapsedMilliseconds}ms.',
    );
    if (token == null || token.isEmpty) {
      debugPrint('[FlutterWS] No authenticated client access token; skip connect.');
      _setConnected(false);
      return false;
    }

    final apiUri = AuthApi.instance.baseUri;
    final wsScheme = apiUri.scheme == 'https' ? 'wss' : 'ws';
    final wsUri = apiUri.replace(
      scheme: wsScheme,
      path: '/ws/flutter/',
      query: null,
      fragment: null,
    );

    WebSocketChannel? candidate;
    try {
      final socket = IOWebSocketChannel.connect(
        wsUri,
        protocols: const <String>[],
        headers: <String, dynamic>{
          'Authorization': 'Bearer $token',
          if (!kIsWeb) 'User-Agent': AppAttestationHeaders.userAgent,
          ...AppAttestationHeaders.build(method: 'WS', path: wsUri.path),
        },
      );
      candidate = socket;

      await socket.ready.timeout(_connectTimeout);
      _socketReadyAt = DateTime.now();
      debugPrint(
        '[FlutterWS] Transport handshake completed after ${connectWatch.elapsedMilliseconds}ms.',
      );
      if (_manualDisconnect || generation != _connectionGeneration) {
        await socket.sink.close();
        return false;
      }

      _channel = socket;
      _reconnectAttempt = 0;
      _reconnectTimer?.cancel();
      _reconnectTimer = null;
      _setConnected(true);
      _subscription = socket.stream.listen(
        _handleFrame,
        onError: (Object error, StackTrace stackTrace) {
          debugPrint('[FlutterWS] Stream error: $error');
          _finishConnection(socket);
        },
        onDone: () {
          debugPrint('[FlutterWS] Server closed the connection.');
          _finishConnection(socket);
        },
        cancelOnError: true,
      );
      _startPing();
      final activeSubscription = _activeSymbolSubscription;
      if (activeSubscription != null) {
        // Restore chart quote delivery after an unexpected socket reconnect.
        sendJson(Map<String, dynamic>.from(activeSubscription));
      }
      return true;
    } catch (error) {
      debugPrint('[FlutterWS] Connection failed: $error');
      if (candidate != null) {
        try {
          await candidate.sink.close();
        } catch (_) {}
      }
      if (generation == _connectionGeneration) {
        _setConnected(false);
        _scheduleReconnect();
      }
      return false;
    }
  }

  void _handleFrame(dynamic frame) {
    if (frame is! String) return;
    try {
      final decoded = jsonDecode(frame);
      if (decoded is! Map) return;
      final message = decoded.map(
        (key, value) => MapEntry(key.toString(), value),
      );
      _cacheFrame(message);
      if (!_messages.isClosed) _messages.add(message);

      final type = message['type'];
      if (type == 'connection_established') {
        final readyAt = _socketReadyAt;
        final authDelay = readyAt == null
            ? null
            : DateTime.now().difference(readyAt).inMilliseconds;
        debugPrint(
          authDelay == null
              ? '[FlutterWS] Authenticated connection established.'
              : '[FlutterWS] Authenticated connection established ${authDelay}ms after transport ready.',
        );
        _socketReadyAt = null;
      } else if (type == 'error') {
        debugPrint('[FlutterWS] Server rejected event ${message['event_type'] ?? 'unknown'}: ${message['message']}');
      }
    } catch (error) {
      debugPrint('[FlutterWS] Ignoring invalid server frame: $error');
    }
  }

  void _startPing() {
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(_pingInterval, (_) {
      if (!_connected || _channel == null) return;
      try {
        _channel!.sink.add(jsonEncode(<String, dynamic>{'type': 'ping'}));
      } catch (error) {
        debugPrint('[FlutterWS] Ping failed: $error');
        _finishConnection(_channel);
      }
    });
  }

  void _finishConnection(WebSocketChannel? source) {
    // Ignore completion callbacks from an obsolete socket after reconnect.
    if (source == null || !identical(source, _channel)) return;
    _pingTimer?.cancel();
    _pingTimer = null;
    _subscription = null;
    _channel = null;
    _clearQuoteCaches();
    _setConnected(false);
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_manualDisconnect || _disposed || _reconnectTimer != null) return;
    var seconds = 2 << _reconnectAttempt.clamp(0, 5).toInt();
    if (seconds > 60) seconds = 60;
    _reconnectAttempt = (_reconnectAttempt + 1).clamp(0, 6).toInt();
    _reconnectTimer = Timer(Duration(seconds: seconds), () {
      _reconnectTimer = null;
      if (!_manualDisconnect && !_disposed) {
        unawaited(connect());
      }
    });
  }

  void _setConnected(bool value) {
    _connected = value;
    if (connectionState.value != value) connectionState.value = value;
  }

  /// Force a fresh socket after the app returns from the background.
  /// Background suspension can leave a socket marked connected locally even
  /// though the OS/network has already dropped its transport.
  Future<bool> reconnect() async {
    if (_disposed) return false;
    await disconnect();
    // Invalidate any in-flight connect attempt. Its generation is already
    // obsolete, so it will close its candidate socket when it completes.
    _connecting = null;
    return connect();
  }

  /// Close the active socket. Calling connect() later will create a new one.
  Future<void> disconnect() async {
    _manualDisconnect = true;
    _connectionGeneration++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _pingTimer?.cancel();
    _pingTimer = null;

    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) {
      await subscription.cancel();
    }

    final channel = _channel;
    _channel = null;
    _clearQuoteCaches();
    _setConnected(false);
    if (channel != null) {
      try {
        await channel.sink.close();
      } catch (error) {
        debugPrint('[FlutterWS] Error while closing socket: $error');
      }
    }
  }

  /// Release resources when the app-level service is permanently disposed.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await disconnect();
    await _messages.close();
    connectionState.dispose();
  }
}
