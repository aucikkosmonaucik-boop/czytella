class ChatSseEvent {
  final String event;
  final Map<String, dynamic> data;

  const ChatSseEvent({
    required this.event,
    required this.data,
  });
}

abstract class ChatSseConnection {
  void close();
}
