import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'app_attestation_headers.dart';
import 'auth_api.dart';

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

  /// Stream of JSON server frames including lifecycle and portfolio updates.
  Stream<Map<String, dynamic>> get messages => _messages.stream;

  bool get isConnected => _connected;

  /// Sends a correlated JSON request over `/ws/flutter/` and awaits its response frame.
  Future<Map<String, dynamic>> request(
    Map<String, dynamic> payload, {
    required String responseType,
    Duration timeout = const Duration(seconds: 20),
  }) async {
    if (_disposed) {
      throw StateError('FlutterAppWebSocketService is disposed.');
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
        debugPrint('[FlutterWS] Server rejected a frame: ${message['message']}');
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
