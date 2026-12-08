class LoginHistoryEntry {
  final String id;
  final String ipAddress;
  final String deviceLabel;
  final String userAgent;
  final String status;
  final DateTime createdAt;

  const LoginHistoryEntry({
    required this.id,
    required this.ipAddress,
    required this.deviceLabel,
    required this.userAgent,
    required this.status,
    required this.createdAt,
  });

  bool get isSuccess => status == 'success';

  factory LoginHistoryEntry.fromJson(Map<String, dynamic> json) {
    final rawDate = json['createdAt'] as String?;
    return LoginHistoryEntry(
      id: (json['id'] as String?) ?? '',
      ipAddress: (json['ipAddress'] as String?) ?? 'Nieznane IP',
      deviceLabel: (json['deviceLabel'] as String?) ?? 'Nieznane urządzenie',
      userAgent: (json['userAgent'] as String?) ?? '',
      status: (json['status'] as String?) ?? 'success',
      createdAt: rawDate != null
          ? (DateTime.tryParse(rawDate)?.toLocal() ?? DateTime.now())
          : DateTime.now(),
    );
  }
}
