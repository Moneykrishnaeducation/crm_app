import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'auth_api.dart';

/// Authenticated connection-only WebSocket client for the Flutter application.
///
/// This service deliberately exposes no business-event API in this phase.
/// The server sends a connection_established frame after successful auth;
/// this client sends lightweight ping frames to keep the connection healthy.
class FlutterAppWebSocketService {
  FlutterAppWebSocketService._();

  static final FlutterAppWebSocketService instance =
      FlutterAppWebSocketService._();

  static const Duration _connectTimeout = Duration(seconds: 12);
  static const Duration _pingInterval = Duration(seconds: 25);

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _pingTimer;
  Future<bool>? _connecting;
  bool _manualDisconnect = false;
  bool _connected = false;
  int _connectionGeneration = 0;
  bool _disposed = false;

  final ValueNotifier<bool> connectionState = ValueNotifier<bool>(false);
  final StreamController<Map<String, dynamic>> _messages =
      StreamController<Map<String, dynamic>>.broadcast();

  /// Stream of server frames. Currently only connection lifecycle frames
  /// (connection_established, pong, heartbeat_ack, error) are expected.
  Stream<Map<String, dynamic>> get messages => _messages.stream;

  bool get isConnected => _connected;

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
    await AuthApi.instance.restoreSession();
    final token = await AuthApi.instance.getClientAccessToken();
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
        },
      );
      candidate = socket;

      await socket.ready.timeout(_connectTimeout);
      if (_manualDisconnect || generation != _connectionGeneration) {
        await socket.sink.close();
        return false;
      }

      _channel = socket;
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
      if (generation == _connectionGeneration) _setConnected(false);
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
        debugPrint('[FlutterWS] Authenticated connection established.');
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
  }

  void _setConnected(bool value) {
    _connected = value;
    if (connectionState.value != value) connectionState.value = value;
  }

  /// Close the active socket. Calling connect() later will create a new one.
  Future<void> disconnect() async {
    _manualDisconnect = true;
    _connectionGeneration++;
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
