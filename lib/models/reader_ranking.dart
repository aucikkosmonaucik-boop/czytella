class ReaderRankingEntry {
  final String userId;
  final String name;
  final String city;
  final String? avatarUrl;
  final double rating;
  final int completedExchanges;
  final int listingsCount;
  final int commentsCount;
  final int likesReceived;
  final int reviewsWrittenCount;
  final int sellerReviewsReceivedCount;
  final int activityScore;
  final int reviewerScore;
  final int sellerScore;

  const ReaderRankingEntry({
    required this.userId,
    required this.name,
    this.city = '',
    this.avatarUrl,
    this.rating = 5.0,
    this.completedExchanges = 0,
    this.listingsCount = 0,
    this.commentsCount = 0,
    this.likesReceived = 0,
    this.reviewsWrittenCount = 0,
    this.sellerReviewsReceivedCount = 0,
    this.activityScore = 0,
    this.reviewerScore = 0,
    this.sellerScore = 0,
  });

  factory ReaderRankingEntry.fromJson(Map<String, dynamic> json) {
    final rawAvatar = json['avatarUrl']?.toString().trim();
    return ReaderRankingEntry(
      userId: json['userId']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Czytelnik',
      city: json['city']?.toString() ?? '',
      avatarUrl:
          (rawAvatar != null && rawAvatar.isNotEmpty) ? rawAvatar : null,
      rating: (json['rating'] as num?)?.toDouble() ?? 5.0,
      completedExchanges: (json['completedExchanges'] as num?)?.toInt() ?? 0,
      listingsCount: (json['listingsCount'] as num?)?.toInt() ?? 0,
      commentsCount: (json['commentsCount'] as num?)?.toInt() ?? 0,
      likesReceived: (json['likesReceived'] as num?)?.toInt() ?? 0,
      reviewsWrittenCount: (json['reviewsWrittenCount'] as num?)?.toInt() ?? 0,
      sellerReviewsReceivedCount:
          (json['sellerReviewsReceivedCount'] as num?)?.toInt() ?? 0,
      activityScore: (json['activityScore'] as num?)?.toInt() ?? 0,
      reviewerScore: (json['reviewerScore'] as num?)?.toInt() ?? 0,
      sellerScore: (json['sellerScore'] as num?)?.toInt() ?? 0,
    );
  }
}

class ReaderRankingsData {
  final List<ReaderRankingEntry> mostActive;
  final List<ReaderRankingEntry> topReviewers;
  final List<ReaderRankingEntry> topSellers;
  final int totalUsers;

  const ReaderRankingsData({
    required this.mostActive,
    required this.topReviewers,
    required this.topSellers,
    this.totalUsers = 0,
  });

  factory ReaderRankingsData.fromJson(Map<String, dynamic> json) {
    List<ReaderRankingEntry> parseList(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .map((e) =>
              ReaderRankingEntry.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    }

    return ReaderRankingsData(
      mostActive: parseList(json['mostActive']),
      topReviewers: parseList(json['topReviewers']),
      topSellers: parseList(json['topSellers']),
      totalUsers: (json['totalUsers'] as num?)?.toInt() ?? 0,
    );
  }
}
