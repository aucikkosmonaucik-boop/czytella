import 'book.dart';

/// Builds a canonical key for a book title so comments under the same book
/// are shared across all listings and shelf entries.
String buildBookDiscussionKey(Book book) {
  final cleanIsbn = book.isbn.replaceAll(RegExp(r'[^0-9Xx]'), '').toUpperCase();
  if (cleanIsbn.length >= 10) {
    return 'isbn:$cleanIsbn';
  }
  final normTitle = book.title
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), ' ');
  final normAuthor = book.author
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), ' ');
  return 'title:$normTitle|$normAuthor';
}

class BookDiscussionComment {
  final String id;
  final String bookKey;
  final String bookTitle;
  final String bookAuthor;
  final String bookIsbn;
  final String? bookCoverUrl;
  final String userId;
  final String userName;
  final String? userAvatarUrl;
  final String comment;
  final String? parentId;
  final int likesCount;
  final bool likedByUser;
  final DateTime createdAt;

  const BookDiscussionComment({
    required this.id,
    required this.bookKey,
    required this.bookTitle,
    required this.bookAuthor,
    required this.bookIsbn,
    this.bookCoverUrl,
    required this.userId,
    required this.userName,
    this.userAvatarUrl,
    required this.comment,
    this.parentId,
    this.likesCount = 0,
    this.likedByUser = false,
    required this.createdAt,
  });

  BookDiscussionComment copyWith({
    int? likesCount,
    bool? likedByUser,
  }) {
    return BookDiscussionComment(
      id: id,
      bookKey: bookKey,
      bookTitle: bookTitle,
      bookAuthor: bookAuthor,
      bookIsbn: bookIsbn,
      bookCoverUrl: bookCoverUrl,
      userId: userId,
      userName: userName,
      userAvatarUrl: userAvatarUrl,
      comment: comment,
      parentId: parentId,
      likesCount: likesCount ?? this.likesCount,
      likedByUser: likedByUser ?? this.likedByUser,
      createdAt: createdAt,
    );
  }

  factory BookDiscussionComment.fromJson(Map<String, dynamic> json) {
    final rawAvatar = json['userAvatarUrl']?.toString().trim();
    final rawCover = json['bookCoverUrl']?.toString().trim();
    final rawParent = json['parentId']?.toString().trim();
    return BookDiscussionComment(
      id: json['id']?.toString() ?? '',
      bookKey: json['bookKey']?.toString() ?? '',
      bookTitle: json['bookTitle']?.toString() ?? '',
      bookAuthor: json['bookAuthor']?.toString() ?? '',
      bookIsbn: json['bookIsbn']?.toString() ?? '',
      bookCoverUrl: (rawCover != null && rawCover.isNotEmpty) ? rawCover : null,
      userId: json['userId']?.toString() ?? '',
      userName: json['userName']?.toString() ?? 'Czytelnik',
      userAvatarUrl:
          (rawAvatar != null && rawAvatar.isNotEmpty) ? rawAvatar : null,
      comment: json['comment']?.toString() ?? '',
      parentId: (rawParent != null && rawParent.isNotEmpty) ? rawParent : null,
      likesCount: (json['likesCount'] as num?)?.toInt() ?? 0,
      likedByUser: json['likedByUser'] == true,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

class BookDiscussionTopic {
  final String bookKey;
  final String bookTitle;
  final String bookAuthor;
  final String bookIsbn;
  final String? bookCoverUrl;
  final int commentCount;
  final DateTime lastActivityAt;
  final String lastCommentSnippet;
  final String lastUserName;

  const BookDiscussionTopic({
    required this.bookKey,
    required this.bookTitle,
    required this.bookAuthor,
    required this.bookIsbn,
    this.bookCoverUrl,
    required this.commentCount,
    required this.lastActivityAt,
    required this.lastCommentSnippet,
    required this.lastUserName,
  });

  factory BookDiscussionTopic.fromJson(Map<String, dynamic> json) {
    final rawCover = json['bookCoverUrl']?.toString().trim();
    return BookDiscussionTopic(
      bookKey: json['bookKey']?.toString() ?? '',
      bookTitle: json['bookTitle']?.toString() ?? '',
      bookAuthor: json['bookAuthor']?.toString() ?? '',
      bookIsbn: json['bookIsbn']?.toString() ?? '',
      bookCoverUrl: (rawCover != null && rawCover.isNotEmpty) ? rawCover : null,
      commentCount: (json['commentCount'] as num?)?.toInt() ?? 0,
      lastActivityAt: json['lastActivityAt'] != null
          ? DateTime.tryParse(json['lastActivityAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
      lastCommentSnippet: json['lastCommentSnippet']?.toString() ?? '',
      lastUserName: json['lastUserName']?.toString() ?? 'Czytelnik',
    );
  }
}
