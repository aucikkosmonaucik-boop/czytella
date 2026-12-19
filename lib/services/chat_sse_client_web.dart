import 'dart:convert';
import 'dart:js_interop';
import 'package:web/web.dart' as web;
import 'chat_sse_event.dart';

class _WebChatSseConnection implements ChatSseConnection {
  final void Function(ChatSseEvent event) onEvent;
  final void Function(bool connected)? onConnectionChange;
  web.EventSource? _source;
  bool _closed = false;

  _WebChatSseConnection(
    Uri uri, {
    required this.onEvent,
    this.onConnectionChange,
  }) {
    final source = web.EventSource(uri.toString());
    _source = source;

    source.addEventListener(
      'connected',
      ((web.Event _) {
        if (!_closed) onConnectionChange?.call(true);
      }).toJS,
    );

    void registerEvent(String eventName) {
      source.addEventListener(
        eventName,
        ((web.MessageEvent e) {
          if (_closed) return;
          try {
            final raw = (e.data as JSString?)?.toDart;
            if (raw == null || raw.isEmpty) return;
            final decoded = json.decode(raw);
            if (decoded is Map) {
              onEvent(ChatSseEvent(
                event: eventName,
                data: Map<String, dynamic>.from(decoded),
              ));
            }
          } catch (_) {}
        }).toJS,
      );
    }

    registerEvent('new_message');
    registerEvent('proposal_updated');
    registerEvent('messages_read');

    source.onerror = ((web.Event _) {
      if (!_closed) {
        onConnectionChange?.call(false);
      }
    }).toJS;
  }

  @override
  void close() {
    _closed = true;
    _source?.close();
    _source = null;
    onConnectionChange?.call(false);
  }
}

ChatSseConnection createChatSseConnection(
  Uri uri, {
  required void Function(ChatSseEvent event) onEvent,
  void Function(bool connected)? onConnectionChange,
  void Function()? onUnauthorized,
}) {
  return _WebChatSseConnection(
    uri,
    onEvent: onEvent,
    onConnectionChange: onConnectionChange,
  );
}
