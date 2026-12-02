class SellerReview {
  final String id;
  final String sellerId;
  final String reviewerId;
  final String reviewerName;
  final int rating;
  final String comment;
  final String? listingId;
  final DateTime createdAt;
  final DateTime updatedAt;

  const SellerReview({
    required this.id,
    required this.sellerId,
    required this.reviewerId,
    required this.reviewerName,
    required this.rating,
    required this.comment,
    this.listingId,
    required this.createdAt,
    required this.updatedAt,
  });

  factory SellerReview.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    return SellerReview(
      id: json['id']?.toString() ?? '',
      sellerId: json['sellerId']?.toString() ?? '',
      reviewerId: json['reviewerId']?.toString() ?? '',
      reviewerName: json['reviewerName']?.toString() ?? 'Czytelnik',
      rating: (json['rating'] as num?)?.toInt() ?? 5,
      comment: json['comment']?.toString() ?? '',
      listingId: json['listingId']?.toString(),
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString()) ?? now
          : now,
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString()) ?? now
          : now,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'sellerId': sellerId,
      'reviewerId': reviewerId,
      'reviewerName': reviewerName,
      'rating': rating,
      'comment': comment,
      'listingId': listingId,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }
}
