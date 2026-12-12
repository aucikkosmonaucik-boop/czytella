import 'book.dart';

enum UserBookType {
  forExchange,
  forSale,
  both,
  auction,
}

extension UserBookTypeExtension on UserBookType {
  String get label {
    switch (this) {
      case UserBookType.forExchange:
        return 'Na wymianę';
      case UserBookType.forSale:
        return 'Na sprzedaż';
      case UserBookType.both:
        return 'Wymiana lub sprzedaż';
      case UserBookType.auction:
        return 'Aukcja';
    }
  }

  static UserBookType fromString(String? value) {
    switch (value) {
      case 'forExchange':
      case 'Na wymianę':
        return UserBookType.forExchange;
      case 'forSale':
      case 'Na sprzedaż':
        return UserBookType.forSale;
      case 'auction':
      case 'Aukcja':
        return UserBookType.auction;
      case 'both':
      case 'Wymiana lub sprzedaż':
      default:
        return UserBookType.both;
    }
  }
}

class UserBook {
  final String id;
  final Book book;
  final UserBookType type;
  final double? price; // Price in PLN if forSale or both
  final double? originalPrice; // Price in PLN before discount
  final bool isListed;
  final DateTime addedAt;
  final String? preferredExchangeGenres;
  final double minBidIncrement;
  final double? buyNowPrice;
  final int auctionDurationDays;
  final String? rarityNote;

  UserBook({
    required this.id,
    required this.book,
    this.type = UserBookType.both,
    this.price,
    this.originalPrice,
    this.isListed = false,
    DateTime? addedAt,
    this.preferredExchangeGenres,
    this.minBidIncrement = 5.0,
    this.buyNowPrice,
    this.auctionDurationDays = 7,
    this.rarityNote,
  }) : addedAt = addedAt ?? DateTime.now();

  bool get hasDiscount =>
      originalPrice != null &&
      price != null &&
      originalPrice! > price! &&
      originalPrice! > 0;

  int get discountPercent => hasDiscount
      ? (((originalPrice! - price!) / originalPrice!) * 100)
          .round()
          .clamp(1, 99)
      : 0;

  UserBook copyWith({
    String? id,
    Book? book,
    UserBookType? type,
    double? price,
    bool clearPrice = false,
    double? originalPrice,
    bool clearOriginalPrice = false,
    bool? isListed,
    DateTime? addedAt,
    String? preferredExchangeGenres,
    bool clearPreferredExchangeGenres = false,
    double? minBidIncrement,
    double? buyNowPrice,
    bool clearBuyNowPrice = false,
    int? auctionDurationDays,
    String? rarityNote,
  }) {
    return UserBook(
      id: id ?? this.id,
      book: book ?? this.book,
      type: type ?? this.type,
      price: clearPrice ? null : (price ?? this.price),
      originalPrice:
          clearOriginalPrice ? null : (originalPrice ?? this.originalPrice),
      isListed: isListed ?? this.isListed,
      addedAt: addedAt ?? this.addedAt,
      preferredExchangeGenres: clearPreferredExchangeGenres
          ? null
          : (preferredExchangeGenres ?? this.preferredExchangeGenres),
      minBidIncrement: minBidIncrement ?? this.minBidIncrement,
      buyNowPrice:
          clearBuyNowPrice ? null : (buyNowPrice ?? this.buyNowPrice),
      auctionDurationDays: auctionDurationDays ?? this.auctionDurationDays,
      rarityNote: rarityNote ?? this.rarityNote,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'book': book.toJson(),
      'type': type.name,
      'price': price,
      'originalPrice': originalPrice,
      'isListed': isListed,
      'addedAt': addedAt.toIso8601String(),
      'preferredExchangeGenres': preferredExchangeGenres,
      'minBidIncrement': minBidIncrement,
      'buyNowPrice': buyNowPrice,
      'auctionDurationDays': auctionDurationDays,
      'rarityNote': rarityNote,
    };
  }

  factory UserBook.fromJson(Map<String, dynamic> json) {
    return UserBook(
      id: json['id'] ?? '',
      book: Book.fromJson(json['book'] ?? {}),
      type: UserBookTypeExtension.fromString(json['type']),
      price: (json['price'] as num?)?.toDouble(),
      originalPrice: (json['originalPrice'] as num?)?.toDouble(),
      isListed: json['isListed'] ?? false,
      addedAt: json['addedAt'] != null
          ? DateTime.parse(json['addedAt'])
          : DateTime.now(),
      preferredExchangeGenres: json['preferredExchangeGenres'],
      minBidIncrement: (json['minBidIncrement'] as num?)?.toDouble() ?? 5.0,
      buyNowPrice: (json['buyNowPrice'] as num?)?.toDouble(),
      auctionDurationDays: (json['auctionDurationDays'] as num?)?.toInt() ?? 7,
      rarityNote: json['rarityNote'],
    );
  }
}
