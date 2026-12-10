class AppNotification {
  final String id;
  final String? targetEmail;
  final String title;
  final String message;
  final String type; // 'info', 'warning', 'important', 'success'
  final String? senderEmail;
  final String? listingId;
  final DateTime createdAt;
  final bool isRead;

  const AppNotification({
    required this.id,
    this.targetEmail,
    required this.title,
    required this.message,
    this.type = 'info',
    this.senderEmail,
    this.listingId,
    required this.createdAt,
    this.isRead = false,
  });

  bool get isBroadcast => targetEmail == null || targetEmail!.isEmpty;

  AppNotification copyWith({
    String? id,
    String? targetEmail,
    String? title,
    String? message,
    String? type,
    String? senderEmail,
    String? listingId,
    DateTime? createdAt,
    bool? isRead,
  }) {
    return AppNotification(
      id: id ?? this.id,
      targetEmail: targetEmail ?? this.targetEmail,
      title: title ?? this.title,
      message: message ?? this.message,
      type: type ?? this.type,
      senderEmail: senderEmail ?? this.senderEmail,
      listingId: listingId ?? this.listingId,
      createdAt: createdAt ?? this.createdAt,
      isRead: isRead ?? this.isRead,
    );
  }

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: json['id'] as String? ?? '',
      targetEmail: json['targetEmail'] as String?,
      title: json['title'] as String? ?? '',
      message: json['message'] as String? ?? '',
      type: json['type'] as String? ?? 'info',
      senderEmail: json['senderEmail'] as String?,
      listingId: json['listingId'] as String?,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'] as String) ?? DateTime.now()
          : DateTime.now(),
      isRead: json['isRead'] as bool? ?? false,
    );
  }
}
