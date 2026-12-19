import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'chat_sse_event.dart';

class _IoChatSseConnection implements ChatSseConnection {
  final Uri uri;
  final void Function(ChatSseEvent event) onEvent;
  final void Function(bool connected)? onConnectionChange;
  final void Function()? onUnauthorized;

  bool _closed = false;
  http.Client? _client;
  StreamSubscription<String>? _lineSub;
  Timer? _reconnectTimer;
  Timer? _heartbeatTimer;

  static const Duration _heartbeatTimeout = Duration(seconds: 45);
  static const Duration _connectTimeout = Duration(seconds: 15);

  _IoChatSseConnection(
    this.uri, {
    required this.onEvent,
    this.onConnectionChange,
    this.onUnauthorized,
  }) {
    _connect();
  }

  void _resetHeartbeatWatchdog() {
    _heartbeatTimer?.cancel();
    if (_closed) return;
    _heartbeatTimer = Timer(_heartbeatTimeout, () {
      if (_closed) return;
      debugPrint('Chat SSE heartbeat timeout — reconnecting');
      onConnectionChange?.call(false);
      _scheduleReconnect();
    });
  }

  Future<void> _connect() async {
    if (_closed) return;
    _cleanupCurrent();
    final client = http.Client();
    _client = client;

    try {
      final request = http.Request('GET', uri);
      request.headers['Accept'] = 'text/event-stream';
      request.headers['Cache-Control'] = 'no-cache';

      final response = await client.send(request).timeout(_connectTimeout);
      if (_closed) {
        client.close();
        return;
      }
      if (response.statusCode == 401) {
        onConnectionChange?.call(false);
        onUnauthorized?.call();
        _cleanupCurrent();
        return;
      }
      if (response.statusCode != 200) {
        onConnectionChange?.call(false);
        _scheduleReconnect();
        return;
      }

      onConnectionChange?.call(true);
      _resetHeartbeatWatchdog();
      String currentEvent = 'message';
      final dataLines = <String>[];

      _lineSub = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
        (line) {
          if (_closed) return;
          _resetHeartbeatWatchdog();
          if (line.isEmpty) {
            if (dataLines.isNotEmpty) {
              final rawData = dataLines.join('\n');
              dataLines.clear();
              _emitParsed(currentEvent, rawData);
            }
            currentEvent = 'message';
            return;
          }
          if (line.startsWith(':')) {
            // Heartbeat / comment
            return;
          }
          if (line.startsWith('event:')) {
            currentEvent = line.substring(6).trim();
          } else if (line.startsWith('data:')) {
            dataLines.add(line.substring(5).trim());
          }
        },
        onError: (Object err) {
          debugPrint('Chat SSE stream error: $err');
          onConnectionChange?.call(false);
          _scheduleReconnect();
        },
        onDone: () {
          onConnectionChange?.call(false);
          _scheduleReconnect();
        },
        cancelOnError: true,
      );
    } catch (e) {
      debugPrint('Chat SSE connect error: $e');
      onConnectionChange?.call(false);
      _scheduleReconnect();
    }
  }

  void _emitParsed(String eventName, String rawData) {
    try {
      final decoded = json.decode(rawData);
      if (decoded is Map<String, dynamic>) {
        onEvent(ChatSseEvent(event: eventName, data: decoded));
      } else if (decoded is Map) {
        onEvent(ChatSseEvent(
          event: eventName,
          data: Map<String, dynamic>.from(decoded),
        ));
      }
    } catch (_) {}
  }

  void _scheduleReconnect() {
    if (_closed) return;
    _cleanupCurrent();
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 3), _connect);
  }

  void _cleanupCurrent() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _lineSub?.cancel();
    _lineSub = null;
    _client?.close();
    _client = null;
  }

  @override
  void close() {
    _closed = true;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _cleanupCurrent();
    onConnectionChange?.call(false);
  }
}

ChatSseConnection createChatSseConnection(
  Uri uri, {
  required void Function(ChatSseEvent event) onEvent,
  void Function(bool connected)? onConnectionChange,
  void Function()? onUnauthorized,
}) {
  return _IoChatSseConnection(
    uri,
    onEvent: onEvent,
    onConnectionChange: onConnectionChange,
    onUnauthorized: onUnauthorized,
  );
}
