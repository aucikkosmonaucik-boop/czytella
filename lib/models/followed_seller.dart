class FollowedSeller {
  final String sellerId;
  final String sellerName;
  final DateTime followedAt;

  const FollowedSeller({
    required this.sellerId,
    required this.sellerName,
    required this.followedAt,
  });

  Map<String, dynamic> toJson() {
    return {
      'sellerId': sellerId,
      'sellerName': sellerName,
      'followedAt': followedAt.toIso8601String(),
    };
  }

  factory FollowedSeller.fromJson(Map<String, dynamic> json) {
    return FollowedSeller(
      sellerId: json['sellerId']?.toString() ?? '',
      sellerName: json['sellerName']?.toString() ?? 'Sprzedawca',
      followedAt: json['followedAt'] != null
          ? DateTime.tryParse(json['followedAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}
