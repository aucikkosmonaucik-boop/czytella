class AuctionBid {
  final String id;
  final String listingId;
  final String bidderId;
  final String bidderName;
  final String? bidderAvatarUrl;
  final double amount;
  final DateTime createdAt;

  const AuctionBid({
    required this.id,
    required this.listingId,
    required this.bidderId,
    required this.bidderName,
    this.bidderAvatarUrl,
    required this.amount,
    required this.createdAt,
  });

  factory AuctionBid.fromJson(Map<String, dynamic> json) {
    return AuctionBid(
      id: (json['id'] ?? '').toString(),
      listingId: (json['listingId'] ?? '').toString(),
      bidderId: (json['bidderId'] ?? '').toString(),
      bidderName: (json['bidderName'] ?? 'Czytelnik').toString(),
      bidderAvatarUrl: json['bidderAvatarUrl'] as String?,
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'listingId': listingId,
      'bidderId': bidderId,
      'bidderName': bidderName,
      'bidderAvatarUrl': bidderAvatarUrl,
      'amount': amount,
      'createdAt': createdAt.toIso8601String(),
    };
  }
}
