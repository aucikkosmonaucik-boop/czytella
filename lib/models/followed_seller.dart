class FollowedSeller {
  final String sellerId;
  final String sellerName;
  final String? sellerAvatarUrl;
  final DateTime followedAt;

  const FollowedSeller({
    required this.sellerId,
    required this.sellerName,
    this.sellerAvatarUrl,
    required this.followedAt,
  });

  Map<String, dynamic> toJson() {
    return {
      'sellerId': sellerId,
      'sellerName': sellerName,
      if (sellerAvatarUrl != null) 'sellerAvatarUrl': sellerAvatarUrl,
      'followedAt': followedAt.toIso8601String(),
    };
  }

  factory FollowedSeller.fromJson(Map<String, dynamic> json) {
    final rawAvatar = json['sellerAvatarUrl'] ?? json['avatarUrl'];
    final cleanAvatar = rawAvatar?.toString().trim();
    return FollowedSeller(
      sellerId: json['sellerId']?.toString() ?? '',
      sellerName: json['sellerName']?.toString() ?? 'Sprzedawca',
      sellerAvatarUrl:
          (cleanAvatar != null && cleanAvatar.isNotEmpty) ? cleanAvatar : null,
      followedAt: json['followedAt'] != null
          ? DateTime.tryParse(json['followedAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}
